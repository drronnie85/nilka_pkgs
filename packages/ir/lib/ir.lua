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
ir.PROTOCOLS = {"NEC", "NECext", "Samsung32", "SIRC", "SIRC15", "SIRC20", "RC5", "RC5X", "RC6", "Kaseikyo", "JVC", "Pioneer", "RCA", "NEC42", "NEC42ext"}
local GAP = 15000    -- мкс тиші, що завершує прийнятий кадр (найдовша частина сигналу — 9 мс)

-- Частина бібліотеки за потребою: довкола розбору файлу — прибирання, без PSRAM його сміття (кілька КБ) — вже багато
local function part(name)
  local m = package.loaded[name]
  if not m then
    collectgarbage()
    m = require(name)
    collectgarbage()
  end
  return m
end

-- Код -> тривалості (мкс; перша — позначка), {hz, period, count}. toggle — біт повторного натискання RC5 / RC6
function ir.encode(code, toggle)
  local name = code.protocol or ""
  local d, p = part((name:find("^SIRC") or name:find("^RC[56]")) and "ir_bits" or "ir_distance").encode(code, toggle)
  if d then return d, p end
  return nil, "unknown protocol: " .. name
end

-- Тривалості (перша — позначка) -> код або nil (невідомий протокол). Розбір — окремо: потрібен лише приймачу
function ir.decode(d) return part("ir_decode")(d, part("ir_distance").TIMING, part("ir_bits").SIRC) end

-- Короткий опис коду для людини
function ir.describe(code)
  if code.data or code.raw then
    local _s, n = (part("ir_file").data(code) or ""):gsub("%d+", "")
    return string.format("raw %d", n)
  end
  return string.format("%s %X:%X", code.protocol, code.address, code.command)
end

-- Файли .ir ------------------------------------------------------------------------------------------------

-- Окремим файлом (ir_file): самому списку кнопок протоколи не потрібні
-- load(path) -> {{name =, protocol =, address =, command =} | {name =, frequency =, duty =, data =}, ...} | nil, помилка
function ir.load(path) return part("ir_file").load(path) end
-- Сирі сигнали load у пам'ять не бере: data(кнопка) -> "9000 4500 ..." читає з файлу, send робить це сам
function ir.data(b) return part("ir_file").data(b) end
function ir.save(path, list) return part("ir_file").save(path, list) end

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

-- Передати код; count — скільки разів (типово — як велить протокол); held — та сама кнопка ще натиснута (біт повторного
-- натискання RC5 / RC6 не міняється). Чекає кінця передачі. -> true | nil, помилка
function Dev:send(code, count, held)
  if not self.tx then return nil, "no IR transmitter pin" end
  local d, p
  if code.data or code.raw then
    d = part("ir_file").data(code)
    if not d then return nil, "Send failed" end
    p = {hz = code.frequency or 38000}
  else
    if not held then self.toggle = not self.toggle end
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
  local d, first = ext.pulse_in(self.rx, {timeout = o and o.timeout or 5000, gap = GAP, min = 100})
  if not d then return nil, ext.error() end
  if first == 1 then table.remove(d, 1) end -- вихід приймача: 0 — є сигнал
  if #d % 2 == 0 then d[#d] = nil end
  if #d < 11 then return nil end -- завада або «повтор» NEC (9000 2250 560)
  local code = ir.decode(d)
  if code then return code end
  return {frequency = 38000, duty = 0.33, data = table.concat(d, " ")}
end

return ir
