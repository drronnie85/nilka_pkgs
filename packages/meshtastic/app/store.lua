-- Файли Meshtastic: спільні для сервісу (пише) й застосунку (читає; пише лише out/ і read).
--   identity   номер вузла і закритий ключ: "%08x hex"
--   nodes      знайомі вузли, рядок: id, ключ, коли чули, коротке ім'я, ім'я (через TAB)
--   chat/ID    переписка. ID: "c1".."c3" — канал, "%08x" — вузол. Рядки "+ id час від стан текст" і "= id стан" (через TAB)
--   out/N      доручення сервісу: перший рядок — чат, далі текст
--   read       останнє прочитане: "чат id"
-- Стан повідомлення: in — прийняте; wait — чекає черги чи ключа; sent — передано; mesh — хтось ретранслював;
-- ok — одержувач підтвердив; fail — не доставлено.
local S = {}
S.__index = S

local KEEP, TRIM = 100, 200 -- повідомлень у чаті: обрізаємо до KEEP, коли набралось TRIM рядків
S.NODES = 100

function S.open(dir)
  local self = setmetatable({dir = dir}, S)
  fs.mkdir(dir .. "/chat")
  fs.mkdir(dir .. "/out")
  return self
end

local function esc(s) return (s:gsub("[\\\t\n]", {["\\"] = "\\\\", ["\t"] = "\\t", ["\n"] = "\\n"})) end
local function unesc(s) return (s:gsub("\\(.)", {["\\"] = "\\", t = "\t", n = "\n"})) end
local function hex(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end
local function unhex(s) return (s:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)) end
function S.id(s) return string.unpack(">i4", unhex(s)) end -- "%08x" -> знакове ціле (tonumber дав би float)

local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

-- Через тимчасовий файл: зникне живлення — лишиться старий
local function write(path, s)
  local f = io.open(path .. ".tmp", "wb")
  if not f then return false end
  local ok = f:write(s)
  f:close()
  if not ok then return false end
  os.remove(path)
  return os.rename(path .. ".tmp", path)
end

local function append(path, s)
  local f = io.open(path, "ab")
  if not f then return end
  f:write(s)
  f:close()
end

function S:identity()
  for _i, name in ipairs({"/identity", "/identity.tmp"}) do
    local id, key = (read(self.dir .. name) or ""):match("^(%x%x%x%x%x%x%x%x) (%x+)$")
    if id and #key == 64 then return S.id(id), unhex(key) end
  end
end
function S:set_identity(id, key) return write(self.dir .. "/identity", string.format("%08x %s", id, hex(key))) end

function S:nodes()
  local out = {}
  for line in (read(self.dir .. "/nodes") or read(self.dir .. "/nodes.tmp") or ""):gmatch("[^\n]+") do
    local id, key, seen, short, long = line:match("^(%x+)\t(%x*)\t(%-?%d+)\t(.-)\t(.*)$")
    if id then
      out[S.id(id)] = {key = #key == 64 and unhex(key) or nil, seen = math.tointeger(tonumber(seen)) or 0,
        short = unesc(short), long = unesc(long)}
    end
  end
  return out
end
function S:set_nodes(nodes)
  local t = {}
  for id, n in pairs(nodes) do
    t[#t + 1] = string.format("%08x\t%s\t%d\t%s\t%s\n", id, n.key and hex(n.key) or "", n.seen, esc(n.short), esc(n.long))
  end
  return write(self.dir .. "/nodes", table.concat(t))
end

local function line(m) return string.format("+\t%08x\t%d\t%08x\t%s\t%s\n", m.id, m.time, m.from, m.state, esc(m.text)) end

-- Повідомлення чату від старих до нових: {id, time, from, state, text}; і скільки рядків у файлі
function S:messages(chat)
  local out, by, lines = {}, {}, 0
  local path = self.dir .. "/chat/" .. chat
  for l in (read(path) or read(path .. ".tmp") or ""):gmatch("[^\n]+") do
    lines = lines + 1
    local id, t, from, state, text = l:match("^%+\t(%x+)\t(%-?%d+)\t(%x+)\t(%l+)\t(.*)$")
    if id then
      local m = {id = S.id(id), time = math.tointeger(tonumber(t)) or 0, from = S.id(from), state = state, text = unesc(text)}
      out[#out + 1] = m
      by[m.id] = m
    else
      id, state = l:match("^=\t(%x+)\t(%l+)$")
      local m = id and by[S.id(id)]
      if m then m.state = state end
    end
  end
  return out, lines
end

function S:add(chat, m)
  local path = self.dir .. "/chat/" .. chat
  append(path, line(m))
  local list, lines = self:messages(chat)
  if lines < TRIM then return end
  local t = {}
  for i = math.max(1, #list - KEEP + 1), #list do t[#t + 1] = line(list[i]) end
  write(path, table.concat(t))
end
function S:set_state(chat, id, state) append(self.dir .. "/chat/" .. chat, string.format("=\t%08x\t%s\n", id, state)) end
function S:forget(chat) os.remove(self.dir .. "/chat/" .. chat) end

-- Доручення: застосунок кладе, сервіс забирає
function S:post(chat, text)
  local name = string.format("%s/out/%08x%04x", self.dir, sys.millis(), math.random(0, 0xFFFF))
  return write(name, chat .. "\n" .. text)
end
function S:take()
  local names = {}
  for _i, f in ipairs(fs.list(self.dir .. "/out") or {}) do
    if not f.dir and not f.name:find("%.tmp$") then names[#names + 1] = f.name end
  end
  if #names == 0 then return names end
  table.sort(names)
  local out = {}
  for _i, n in ipairs(names) do
    local chat, text = (read(self.dir .. "/out/" .. n) or ""):match("^(%w+)\n(.+)$")
    os.remove(self.dir .. "/out/" .. n)
    if chat then out[#out + 1] = {chat = chat, text = text} end
  end
  return out
end

function S:read_marks()
  local t = {}
  for chat, id in (read(self.dir .. "/read") or ""):gmatch("(%w+) (%x+)") do t[chat] = S.id(id) end
  return t
end
function S:mark_read(chat, id)
  local marks = self:read_marks()
  if marks[chat] == id then return end
  marks[chat] = id
  local t = {}
  for c, v in pairs(marks) do t[#t + 1] = string.format("%s %08x\n", c, v) end
  write(self.dir .. "/read", table.concat(t))
end

-- Скільки прийнятих після позначки
function S.unread(list, mark)
  local n = 0
  for i = #list, 1, -1 do
    if list[i].id == mark then break end
    if list[i].state == "in" then n = n + 1 end
  end
  return n
end

return S
