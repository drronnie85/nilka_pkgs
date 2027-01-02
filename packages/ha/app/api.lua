-- Home Assistant по HTTP: вхід, шаблони (/api/template), дії (/api/services).
-- Вхід — той самий, що на сторінці HA: логін і пароль міняються на refresh token. Зберігається лише він; відкликати його можна
-- тут («Вийти») або в HA: профіль -> Безпека. Відповіді — готовий текст із шаблону: увесь /api/states — сотні КБ, стільки пам'яті немає.
local M = {}

local FILE = fs.data_dir() .. "/account"
local access, expires -- токен доступу живе пів години

do
  local f = io.open(FILE)
  if f then
    M.url, M.refresh = f:read("l", "l")
    f:close()
  end
end

local ESC = {['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t"}
local function quote(s) return '"' .. s:gsub('[%c"\\]', function(c) return ESC[c] or ("\\u%04x"):format(c:byte()) end) .. '"' end

-- {ключ = рядок | число} -> JSON
local function json(t)
  local o = {}
  for k, v in pairs(t) do
    if type(v) == "table" then
      v = "[" .. table.concat(v, ",") .. "]"
    elseif type(v) == "string" then
      v = quote(v)
    else
      v = ("%g"):format(v)
    end
    o[#o + 1] = quote(k) .. ":" .. v
  end
  return "{" .. table.concat(o, ",") .. "}"
end
M.json = json

local function field(s, k) return s and s:match('"' .. k .. '"%s*:%s*"([^"]*)"') end

local function form(t)
  local o = {}
  for k, v in pairs(t) do
    o[#o + 1] = k .. "=" .. v:gsub("[^%w%-_.]", function(c) return ("%%%02X"):format(c:byte()) end)
  end
  return table.concat(o, "&")
end

-- Чому не вдалося — словами
local function reason(r)
  if r.code == 401 or r.code == 403 then return _("Not allowed. Is this user an administrator?") end
  if r.code > 0 then return _("Home Assistant answered %d", r.code) end
  if r.error == "no WiFi" then return _("No WiFi") end
  if tostring(r.error):find("^permission denied") then return _("The network is not allowed: Settings, Applications, Permissions") end
  return tostring(r.error)
end

-- "ha.local" -> "http://ha.local:8123"
function M.address(s)
  s = s:match("^%s*(.-)[%s/]*$")
  if s == "" then return end
  if not s:find("^https?://") then s = "http://" .. s end
  if s:find("^http://[^/]*$") and not s:find(":%d+$") then s = s .. ":8123" end
  return s
end

-- ask_code() — код двофакторного входу. -> true | nil, чому
function M.login(url, user, pass, ask_code)
  local id = url .. "/" -- програма представляється так само, як сторінка самого HA
  local function post(path, body)
    return http.execute{url = url .. path, method = "POST", body = json(body), headers = {["Content-Type"] = "application/json"}}
  end
  local r = post("/auth/login_flow", {client_id = id, redirect_uri = id, handler = {'"homeassistant"', "null"}})
  local flow = r.code == 200 and field(r.response, "flow_id")
  if not flow then return nil, (r.code == 200 or r.code == 404) and _("This is not Home Assistant") or reason(r) end
  r = post("/auth/login_flow/" .. flow, {client_id = id, username = user, password = pass})
  while r.code == 200 and field(r.response, "type") == "form" do
    if field(r.response, "step_id") ~= "mfa" then return nil, _("Wrong user name or password") end
    local code = ask_code()
    if not code or code == "" then return nil end
    r = post("/auth/login_flow/" .. flow, {client_id = id, code = code})
  end
  local code = r.code == 200 and field(r.response, "type") == "create_entry" and field(r.response, "result")
  if not code then return nil, r.code == 200 and _("Wrong user name or password") or reason(r) end
  r = http.execute{url = url .. "/auth/token", method = "POST", body = form{grant_type = "authorization_code", code = code, client_id = id}}
  local refresh = field(r.response, "refresh_token")
  if not refresh then return nil, reason(r) end
  M.url, M.refresh, access = url, refresh, field(r.response, "access_token")
  expires = sys.millis() + 25 * 60000
  local f = io.open(FILE, "w")
  local ok = f and f:write(url, "\n", refresh, "\n")
  if f then ok = f:close() and ok end
  return ok and true or nil, _("Could not save")
end

function M.logout()
  if M.refresh then http.execute{url = M.url .. "/auth/revoke", method = "POST", body = form{token = M.refresh}} end
  os.remove(FILE)
  M.refresh, access = nil, nil
end

-- -> заголовки з чинним токеном | nil, чому
local function headers()
  if not access or sys.millis() > expires then
    local r = http.execute{url = M.url .. "/auth/token", method = "POST",
      body = form{grant_type = "refresh_token", refresh_token = M.refresh, client_id = M.url .. "/"}}
    access, expires = field(r.response, "access_token"), sys.millis() + 25 * 60000
    if not access then
      if r.code == 400 or r.code == 403 then
        M.refresh = nil -- відкликано в HA
        return nil, _("Signed out in Home Assistant")
      end
      return nil, reason(r)
    end
  end
  return {Authorization = "Bearer " .. access, ["Content-Type"] = "application/json"}
end

local function request(path, body, file)
  local h, err = headers()
  if not h then return nil, err end
  return {url = M.url .. path, method = "POST", body = body, headers = h, file = file}
end

local function result(r)
  if r.code == 200 then return r.response or "" end
  if r.code == 401 then access = nil end
  return nil, reason(r)
end

-- Шаблон -> текст | nil, чому
function M.render(template)
  local q, err = request("/api/template", json{template = template})
  if not q then return nil, err end
  return result(http.execute(q))
end

-- Те саме у фоні: poll() -> nil, поки немає; далі — як render
function M.start(template)
  local q = request("/api/template", json{template = template})
  local job = q and http.request(q)
  return function()
    if not job then return false end
    if job:done() then return result(job:result()) end
  end
end

-- Дія: "light.turn_on", {entity_id = ...}. -> true | nil, чому
function M.call(service, data)
  -- у відповідь HA шле всі змінені стани — не в пам'ять
  local out = fs.cache_dir() .. "/answer"
  local q, err = request("/api/services/" .. service:gsub("%.", "/"), json(data), out)
  if not q then return nil, err end
  local r = http.execute(q)
  os.remove(out)
  if r.code == 200 then return true end
  return result(r)
end

return M
