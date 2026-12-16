-- Розбір відповіді siren.pp.ua і рішення, коли звучати. Без мережі й екрана — щоб перевіряти окремо.
local M = {}

M.RED, M.YELLOW, M.CLEAR = 2, 1, 0
M.NAMES = {[0] = "clear", "yellow", "red"}

local regions = require("regions")

-- id -> {id, name, path = запит, want = {id -> назва району | true}, total = районів}
-- Тривогу майже завжди оголошують по районах, і запит лише на область її НЕ бачить: для всієї області беремо загальний
-- список і шукаємо в ньому область, її райони й окреме місто. Район успадковує тривогу області сам (так віддає сервер).
function M.region(id)
  for _i, s in ipairs(regions) do
    if s[1] == id then
      if #s[3] == 0 then return {id = id, name = s[2], path = "alerts/" .. id, single = true, total = 0} end
      local want = {[id] = true}
      for _j, d in ipairs(s[3]) do want[d[1]] = d[2] end
      if s[4] then want[s[4]] = true end
      return {id = id, name = s[2], path = "alerts", want = want, total = #s[3]}
    end
    for _j, d in ipairs(s[3]) do
      if d[1] == id then
        return {id = id, name = d[2], path = "alerts/" .. id, single = true, total = 0}
      end
    end
  end
end

-- "2026-12-16T06:14:56.2Z" -> секунди (як os.time), nil
local function utc(s)
  local y, mo, d, h, mi, se = (s or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then return nil end
  local now = os.time()
  local offset = os.time(os.date("*t", now)) - os.time(os.date("!*t", now))
  return os.time{year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi),
    sec = tonumber(se)} + offset
end

-- Тіло відповіді -> {level, since, areas = {назви районів}, whole} | nil — незрозуміла відповідь (НЕ «відбій»)
function M.parse(body, r)
  if type(body) ~= "string" or not body:match("^%s*%[.*%]%s*$") then return nil end
  local res = {level = M.CLEAR, areas = {}, whole = false}
  local seen = 0
  for obj in body:gmatch("%b{}") do
    local id = obj:match('"regionId"%s*:%s*"(%d+)"')
    local alerts = obj:match('"activeAlerts"%s*:%s*(%b[])')
    if not id or not alerts then return nil end
    seen = seen + 1
    local area
    if r.single then
      if id ~= r.id then return nil end
      area = true
    else
      area = r.want[id]
    end
    if area then
      local level = M.CLEAR
      for a in alerts:gmatch("%b{}") do
        if a:match('"type"%s*:%s*"(%u[%u_]*)"') == "AIR" then
          local l = M.CLEAR
          for name in a:gmatch('"alertLevel"%s*:%s*"(%a+)"') do
            l = math.max(l, name:lower() == "yellow" and M.YELLOW or M.RED)
          end
          if l == M.CLEAR then l = M.RED end -- тривога без рівня — вважаємо найгіршим
          level = math.max(level, l)
          local t = utc(a:match('"createdAt"%s*:%s*"([^"]+)"') or a:match('"lastUpdate"%s*:%s*"([^"]+)"'))
          if t and (not res.since or t < res.since) then res.since = t end
        end
      end
      if level > M.CLEAR then
        res.level = math.max(res.level, level)
        if area == true then res.whole = true else res.areas[#res.areas + 1] = area end
      end
    end
  end
  -- Порожнього загального списку не буває (у Криму й на Луганщині тривога постійна) — це збій сервера
  if seen == 0 then return nil end
  return res
end

-- Стан між запитами. step(st, level | nil) -> подія: "red" "yellow" (звук), "down" (червоний -> жовтий), "clear",
-- "lost" / "back" (зв'язок), nil — нічого нового
M.CONFIRM = 2 -- стільки відповідей підряд «тривоги немає», щоб оголосити відбій
M.LOST = 4 -- стільки невдалих запитів підряд — «немає даних»

function M.new() return {level = nil, clear = 0, fails = 0, lost = false} end

function M.step(st, level)
  if not level then
    st.fails = st.fails + 1
    if st.fails >= M.LOST and not st.lost then
      st.lost = true
      return "lost"
    end
    return nil
  end
  local back = st.lost
  st.fails, st.lost = 0, false
  local old = st.level
  if level == M.CLEAR then
    if old and old > M.CLEAR then
      st.clear = st.clear + 1
      if st.clear < M.CONFIRM then return back and "back" or nil end
      st.level, st.clear = M.CLEAR, 0
      return "clear"
    end
    st.level = M.CLEAR
    return back and "back" or nil
  end
  st.clear = 0
  st.level = level
  if not old or level > old then return M.NAMES[level] end
  if level < old then return "down" end
  return back and "back" or nil
end

-- Години тиші: from..to (може через північ); однакові — вимкнено
function M.quiet(hour, from, to)
  if not hour or from == to then return false end
  if from < to then return hour >= from and hour < to end
  return hour >= from or hour < to
end

return M
