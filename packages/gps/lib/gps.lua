-- gps — GPS-приймач для будь-якої програми. Порт читає один сервіс `gps` (/usr/apps/gps), а ця бібліотека бере в нього
-- готовий стан: скільки завгодно програм одночасно, без прав і без порту. Де приймач і як з ним говорити — налаштування
-- застосунку «GPS».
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
-- "no_link" (модуль не на зв'язку), "no_pin" (пін RX не вибрано), "no_perm" (сервісу не дали дозвіл pins), "error", "off" (сервіс не працює), "denied" (застосунку
-- не дали дозвіл gps: у його маніфесті має бути -- @permission gps "навіщо").
-- Підмінені координати — лише у fake = {lat, lon}: lat, lon, lat_e7, lon_e7 тоді nil, а position() нічого не дає.
local M = {}

M.SERVICE = "gps"
M.CACHE_MS = 100 -- частіше сервіс не питаємо

local INT = {lat_e7 = true, lon_e7 = true, sats = true, view = true, snr = true, good = true, bad = true, baud = true, at = true}
local STR = {proto = true, source = true, error = true, utc = true}

-- Рядок стану сервісу "fix lat_e7=504495300 ... error=текст" -> таблиця
function M.parse(s)
  local g = {state = s:match("^[%l_]+") or "no_data"}
  local head, err = s:match("^(.-) error=(.*)$")
  g.error = err
  for k, v in (head or s):gmatch("([%w_]+)=(%S+)") do
    if STR[k] then g[k] = v else g[k] = INT[k] and math.tointeger(v) or tonumber(v) end
  end
  if g.lat_e7 and g.lon_e7 then g.lat, g.lon = g.lat_e7 / 10000000, g.lon_e7 / 10000000 end
  if g.fake then
    g.fake = {lat = g.lat, lon = g.lon}
    g.lat, g.lon, g.lat_e7, g.lon_e7 = nil, nil, nil, nil
  end
  if g.utc then
    local n = {}
    for v in g.utc:gmatch("%d+") do n[#n + 1] = math.tointeger(v) end
    g.utc = {year = n[1], month = n[2], day = n[3], hour = n[4], min = n[5], sec = n[6]}
  end
  return g
end

local cached, cached_at

function M.read()
  local now = sys.millis()
  if not cached or now - cached_at >= M.CACHE_MS then
    local i = service.info(M.SERVICE)
    -- без дозволу gps (-- @permission gps) сервіс видно, а координат немає
    cached = i and i.denied and {state = "denied"} or i and i.running and M.parse(i.status) or {state = "off"}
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

local TEXT = {
  en = {fix = "Fix", spoof = "Likely spoofed", no_fix = "No signal", no_data = "No data", garbage = "Unreadable data", no_link = "Module offline",
    no_pin = "RX pin is not set", no_perm = "Pins not allowed", error = "Error", off = "Service is off", denied = "No permission"},
  uk = {fix = "Є сигнал", spoof = "Схоже на підміну", no_fix = "Немає сигналу", no_data = "Немає даних", garbage = "Дані нечитні",
    no_link = "Модуль не на зв'язку", no_pin = "Виберіть пін RX", no_perm = "Піни не дозволено", error = "Помилка",
    off = "Сервіс вимкнено", denied = "Немає дозволу"},
}

-- Стан (типово — поточний) коротким підписом мовою системи
function M.text(state)
  state = state or M.read().state
  return (TEXT[nilka.lang] or TEXT.en)[state] or state
end

-- Відстань (м) і напрямок (градуси, 0 — північ) між точками {lat_e7, lon_e7} (або сам gps). Плоске наближення:
-- до сотень кілометрів похибка < 1 %
function M.distance(a, b)
  local k = 0.0111319 -- м на 1e-7 градуса
  local dy = (b.lat_e7 - a.lat_e7) * k
  local dl = b.lon_e7 / 10000000 - a.lon_e7 / 10000000
  local dx
  if math.abs(dl) < 1 then
    dx = (b.lon_e7 - a.lon_e7) * k
  else
    if dl > 180 then dl = dl - 360 elseif dl < -180 then dl = dl + 360 end
    dx = dl * 111319
  end
  dx = dx * math.cos(math.rad((a.lat_e7 / 2 + b.lat_e7 / 2) / 10000000))
  return math.sqrt(dx * dx + dy * dy), (math.deg(math.atan(dx, dy)) + 360) % 360
end

return M
