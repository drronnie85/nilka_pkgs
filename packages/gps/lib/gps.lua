-- gps — GPS-приймач для будь-якої програми. Дозвіл потрібен один: -- @permission gps "навіщо". Де приймач і як з ним говорити —
-- налаштування застосунку «GPS». Порт бібліотека читає сама, поки її кличуть; працює сервіс gps (він один на всіх: віджет, кілька
-- програм водночас) — бере готове в нього. Програмі байдуже, звідки дані.
--
--   local gps = require("gps")
--   local lat, lon = gps.position()        -- nil — свіжих координат немає
--   if not lat then print(gps.text()) end  -- чому: «Немає сигналу», «Модуль не на зв'язку»...
--   local g = gps.read()                   -- усе разом; таблиця завжди є, а чого не відомо — nil
--   print(g.sats, g.view, g.acc, g.speed)
--
-- read(): state, lat, lon (градуси; float 32 біти — ~0.4 м), lat_e7, lon_e7 (цілі, 1e-7 градуса), age (с від останніх
-- координат), alt (м), speed (км/год), course (градуси, 0 — північ), acc (м, точність: UBX — від приймача, NMEA — оцінка
-- hdop * 2.5), hdop, sats (у рішенні), view (чути), snr (найсильніший, дБГц), utc = {year, month, day, hour, min, sec}
-- (лише коли є сигнал: до того годинник приймача бреше), proto ("nmea" | "ubx"), baud, source ("board" | "module"),
-- good / bad (повідомлень прийнято / зіпсовано), error. Точка лишається й після втрати сигналу — дивіться age чи state.
-- state: "fix", "spoof" (сигнал підмінено: час супутників не збігається з нашим), "no_fix" (супутників мало), "no_data" (порт мовчить), "garbage" (дані є, та не розібрати: швидкість?),
-- "no_link" (модуль не на зв'язку), "no_pin" (пін RX не вибрано), "no_perm" (сервісу не дали дозвіл pins), "no_memory" (без PSRAM: поруч з WiFi не вміщається), "error", "off" (сервіс ще не стартував), "denied" (застосунку
-- не дали дозвіл gps: у його маніфесті має бути -- @permission gps "навіщо").
-- Підмінені координати — лише у fake = {lat, lon}: lat, lon, lat_e7, lon_e7 тоді nil, а position() нічого не дає.
local M = {}

M.SERVICE = "gps"
M.APP = "/usr/apps/gps/gps.lua" -- чиї налаштування
M.CACHE_MS = 100 -- частіше не питаємо

-- Частина бібліотеки з gps/NAME.lua: поки приймача немає, вони не потрібні, а пам'яті беруть удвічі більше за решту
local function part(name)
  local fn = require("gps." .. name)
  package.loaded["gps." .. name] = nil -- лишається сама функція
  return fn
end

local name -- стан -> підпис
local cached, cached_at
local own -- свій читач порту
local tried -- коли востаннє не вийшло: удруге — за 2 с

-- Читання бере ~30 КБ, ще стільки ж — екран програми: без PSRAM поруч із WiFi не вміститься, а впала б уся програма
local short -- не вистачило минулого разу
local function lack()
  short = not sys.has("psram") and util.free_ram() < 80 * 1024
  return short
end

-- Почати читати порт самим; nil, стан — чому ні
local function open()
  if short and lack() then return nil, "no_memory" end -- і на читання налаштувань може не бути
  local c = sys.app_config(M.APP)
  if not c then return nil, "denied" end
  if (c.rx or "") == "" then return nil, "no_pin" end
  if lack() then return nil, "no_memory" end
  return require("gps.reader")()
end

-- Віддати порт (далі read() відкриє його знову)
function M.close()
  if own then own.close() end
  own, cached, tried = nil, nil, nil
end

local function fetch(now)
  local i = service.info(M.SERVICE)
  if i and i.denied then return {state = "denied"} end
  if i and (i.running or i.enabled) then -- порт — його
    if own then M.close() end
    return i.running and M.parse(i.status) or {state = "off"}
  end
  if not own then
    if tried and now - tried < 2000 and cached then return cached end
    local why
    own, why = open()
    if not own then
      tried = now
      return {state = why}
    end
  end
  return M.parse((own.step()))
end

function M.read()
  local now = sys.millis()
  if not cached or now - cached_at >= M.CACHE_MS then
    cached = fetch(now)
    cached_at = now
  end
  local g = cached
  if g.at then g.age = (now - g.at) / 1000 end
  return g
end

-- Свіжі координати (не старші за max_age секунд, типово 5): lat, lon | nil
function M.position(max_age)
  local g = M.read()
  if g.lat and g.age and g.age <= (max_age or 5) then return g.lat, g.lon end
end

function M.fixed()
  return M.read().state == "fix"
end

-- Стан (типово — поточний) коротким підписом мовою системи
function M.text(state)
  name = name or part("text")
  return name(state or M.read().state)
end

-- parse(рядок), distance(a, b) — теж лише з першим зверненням
return setmetatable(M, {__index = function(_t, k)
  if k == "parse" or k == "distance" then
    M[k] = part(k)
    return M[k]
  end
end})
