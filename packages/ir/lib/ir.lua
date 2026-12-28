-- ir — інфрачервоні пульти поверх пінів ext: власні піни плати (світлодіод Cardputer — "IR") або модуль розширення.
-- Несучу й таймінги тримає залізо (RMT). Коди — як у файлах .ir Flipper Zero: {protocol =, address =, command =} або
-- сирі тривалості {frequency =, duty =, data = "9000 4500 ..."}; такі файли бібліотека читає й пише.
--
--   local ir = require("ir")
--   local dev = ir.open()                      -- піни з налаштувань (Параметри застосунку «ІЧ-пульт») або ir.open{tx = "EXT 4", rx = "EXT 5"}
--   dev:send{protocol = "NEC", address = 0x04, command = 0x08}
--   local code, err = dev:receive{timeout = 5000}   -- потрібен приймач (TSOP38238, VS1838B); nil, nil — тиша
--   for _, b in ipairs(ir.load("/sd/tv.ir")) do print(b.name, ir.describe(b)) end

local ir = {}

ir.SETTINGS = "/usr/apps/ir/remote.lua" -- скрипт, у чиєму @config живуть піни tx і rx
ir.PROTOCOLS = {"NEC", "NECext", "Samsung32", "SIRC", "SIRC15", "SIRC20", "RC5", "RC5X", "RC6", "Kaseikyo", "JVC", "Pioneer"}
local GAP = 15000    -- мкс тиші, що завершує прийнятий кадр (найдовша частина сигналу — 9 мс)

-- Кодування паузою: заголовок hm/hs, біт — позначка m і пауза s0 або s1, наприкінці — позначка. period — мс між початками повторів
local DISTANCE = {
  nec     = {hm = 9000, hs = 4500, m = 560, s0 = 560, s1 = 1690, bits = 32, hz = 38000, period = 110},
  samsung = {hm = 4500, hs = 4500, m = 550, s0 = 550, s1 = 1650, bits = 32, hz = 38000, period = 108},
  pioneer = {hm = 8500, hs = 4225, m = 500, s0 = 500, s1 = 1500, bits = 32, hz = 40000, period = 91, count = 2},
  kaseikyo = {hm = 3456, hs = 1728, m = 432, s0 = 432, s1 = 1296, bits = 48, hz = 37000, period = 130},
  jvc     = {hm = 8400, hs = 4200, m = 525, s0 = 525, s1 = 1575, bits = 16, hz = 38000, period = 60, count = 3},
}
local SIRC = {SIRC = 5, SIRC15 = 8, SIRC20 = 13} -- бітів адреси

local function inv(b) return ~b & 0xFF end

-- Байти кадру (молодший біт — перший)
local BYTES = {
  NEC = function(a, c) return "nec", {a & 0xFF, inv(a), c & 0xFF, inv(c)} end,
  NECext = function(a, c) return "nec", {a & 0xFF, a >> 8 & 0xFF, c & 0xFF, c >> 8 & 0xFF} end,
  Samsung32 = function(a, c) return "samsung", {a & 0xFF, a & 0xFF, c & 0xFF, inv(c)} end,
  Pioneer = function(a, c) return "pioneer", {a & 0xFF, inv(a), c & 0xFF, inv(c)} end,
  JVC = function(a, c) return "jvc", {a & 0xFF, c & 0xFF} end,
  Kaseikyo = function(a, c) -- address: id << 24 | vendor << 8 | genre1 << 4 | genre2
    local v0, v1 = a >> 8 & 0xFF, a >> 16 & 0xFF
    local p = v0 ~ v1
    local b2 = (p ~ p >> 4) & 15 | (a >> 4 & 15) << 4
    local b3 = a & 15 | (c & 15) << 4
    local b4 = (a >> 24 & 3) << 6 | c >> 4 & 63
    return "kaseikyo", {v0, v1, b2, b3, b4, b2 ~ b3 ~ b4}
  end,
}

local function distance(p, bytes)
  local d = {p.hm, p.hs}
  for i = 0, p.bits - 1 do
    d[#d + 1] = p.m
    d[#d + 1] = (bytes[i // 8 + 1] >> i % 8 & 1) == 1 and p.s1 or p.s0
  end
  d[#d + 1] = p.m
  return d
end

-- Манчестер: рівні півбітів -> тривалості; початкова пауза не передається, кінцева — теж
local function halves(levels, unit, d)
  d = d or {}
  local last = #d % 2 == 1 -- рівень останньої тривалості (непарна — позначка)
  if #d == 0 then last = false end
  for _i, l in ipairs(levels) do
    if l[1] == last then
      if #d > 0 then d[#d] = d[#d] + unit * l[2] end
    else
      d[#d + 1] = unit * l[2]
      last = l[1]
    end
  end
  if #d % 2 == 0 then d[#d] = nil end
  return d
end

local function field(out, v, bits, one, width)
  for i = bits - 1, 0, -1 do
    local b = (v >> i & 1) == 1
    out[#out + 1] = {b == one, width or 1}
    out[#out + 1] = {b ~= one, width or 1}
  end
end

-- Код -> тривалості (мкс; перша — позначка), {hz, period, count}. toggle — біт повторного натискання RC5 / RC6
function ir.encode(code, toggle)
  local name, a, c = code.protocol, code.address or 0, code.command or 0
  if BYTES[name] then
    local kind, bytes = BYTES[name](a, c)
    local p = DISTANCE[kind]
    return distance(p, bytes), p
  elseif SIRC[name] then
    local d = {2400}
    local function put(v, n)
      for i = 0, n - 1 do
        d[#d + 1] = 600
        d[#d + 1] = (v >> i & 1) == 1 and 1200 or 600
      end
    end
    put(c, 7)
    put(a, SIRC[name])
    return d, {hz = 40000, period = 45, count = 3}
  elseif name == "RC5" or name == "RC5X" then
    local l = {}
    field(l, 1, 1, false)
    field(l, name == "RC5X" and c & 64 ~= 0 and 0 or 1, 1, false)
    field(l, toggle and 1 or 0, 1, false)
    field(l, a, 5, false)
    field(l, c, 6, false)
    return halves(l, 889), {hz = 36000, period = 114}
  elseif name == "RC6" then
    local l = {}
    field(l, 8, 4, true) -- старт і режим 0
    field(l, toggle and 1 or 0, 1, true, 2)
    field(l, a, 8, true)
    field(l, c, 8, true)
    return halves(l, 444, {2666, 889}), {hz = 36000, period = 107}
  end
  return nil, "unknown protocol: " .. tostring(name)
end

-- Тривалості (перша — позначка) -> код або nil (невідомий протокол). Розбір — окремо: потрібен лише приймачу
function ir.decode(d) return require("ir_decode")(d, DISTANCE, SIRC) end

-- Короткий опис коду для людини
function ir.describe(code)
  if code.data then
    local _s, n = code.data:gsub("%d+", "")
    return string.format("raw %d", n)
  end
  return string.format("%s %X:%X", code.protocol, code.address, code.command)
end

-- Файли .ir ------------------------------------------------------------------------------------------------

-- Окремим файлом (ir_file): самому списку кнопок протоколи не потрібні
-- load(path) -> {{name =, protocol =, address =, command =} | {name =, frequency =, duty =, data =}, ...} | nil, помилка
function ir.load(path) return require("ir_file").load(path) end
function ir.save(path, list) return require("ir_file").save(path, list) end

-- Передавач і приймач --------------------------------------------------------------------------------------

local Dev = {}
Dev.__index = Dev

local function some(s) return type(s) == "string" and s ~= "" and s or nil end

-- o — {tx =, rx =}; чого немає — з налаштувань, tx — ще й вбудований світлодіод плати
function ir.open(o)
  o = o or {}
  local ok, c = pcall(sys.app_config, ir.SETTINGS)
  if not ok or type(c) ~= "table" then c = {} end
  return setmetatable({
    tx = some(o.tx) or some(c.tx) or ext.pin("IR"),
    rx = some(o.rx) or some(c.rx),
    toggle = false,
  }, Dev)
end

-- Передати код; count — скільки разів (типово — як велить протокол). Чекає кінця передачі. -> true | nil, помилка
function Dev:send(code, count)
  if not self.tx then return nil, "no IR transmitter pin" end
  local d, p
  if code.data then
    d = code.data
    p = {hz = code.frequency or 38000}
  else
    self.toggle = not self.toggle
    d, p = ir.encode(code, self.toggle)
    if not d then return nil, p end
  end
  local gap = 40000
  if p.period then
    local us = 0
    for _i, v in ipairs(d) do us = us + v end
    gap = math.max(p.period * 1000 - us, 10000)
  end
  count = math.max(count or 1, p.count or 1)
  local ok, us = ext.pulse_send(self.tx, d, {carrier = p.hz, duty = code.duty or 0.33, ["repeat"] = count, gap = gap})
  if not ok then return nil, ext.error() end
  sys.sleep(((us + gap) * count - gap) // 1000 + 10)
  return true
end

-- Прийняти один кадр: код (розпізнаний або сирий); nil, nil — за timeout мс нічого; nil, помилка
function Dev:receive(o)
  if not self.rx then return nil, "no IR receiver pin" end
  local d, first = ext.pulse_capture(self.rx, {timeout = o and o.timeout or 5000, gap = GAP, min = 100})
  if not d then return nil, ext.error() end
  if first == 1 then table.remove(d, 1) end -- вихід приймача: 0 — є сигнал
  if #d % 2 == 0 then d[#d] = nil end
  if #d < 11 then return nil end -- завада або «повтор» NEC (9000 2250 560)
  local code = ir.decode(d)
  if code then return code end
  return {frequency = 38000, duty = 0.33, data = table.concat(d, " ")}
end

return ir
