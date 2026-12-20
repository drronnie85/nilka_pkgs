-- @name    BLE Spam Gen
-- @desc    Test transmitter for the spam detector: broadcasts pairing-popup adverts with a rotating MAC
-- @author  nilka
-- @version 1.0
-- @icon    icongen.png
-- @requires screen ble
-- @config  rate number "Packets per second" default=8 min=2 max=10 help="Нова адреса за пакет"
--
-- Генератор BLE-спаму — ТІЛЬКИ щоб перевіряти детектор. Передає рекламу сполучення (Apple-спливайка, AirPods, Fast
-- Pair, Swift Pair, Samsung), крутячи MAC-адресу на кожен пакет — саме це й ловить детектор. Реклама несполучна
-- (NONCONN): на справжні телефони спливайки не викликає (патчені iOS/Android їх і так ігнорують). Для перевірки
-- детектора потрібен другий пристрій nilka поруч.

nilka.need_gui()

local Spam = require("modules.spam")

local BRANDS = {"apple_pair", "apple_action", "apple_notmine", "fastpair", "swiftpair", "samsung", "beacon"}
local on = {}        -- вибрані бренди
for _i, k in ipairs(BRANDS) do on[k] = true end
local rate = math.max(2, math.min(10, math.floor(tonumber(config.rate) or 8)))
local running = false

local function selected()
  local any = false
  for _i, k in ipairs(BRANDS) do if on[k] then any = true end end
  return any and on or nil -- nil — усі
end

local function start()
  local p = Spam.payloads(selected())
  if #p == 0 then ui.notify(_("Pick at least one"), 2000, "error"); return end
  ble.advertise(p, 1 / rate)
  running = true
end

local function stop()
  ble.advertise({})
  running = false
end

local m = ui.Menu(_("BLE Spam Gen"))

if not ble.running() then
  m:add("warning", _("Bluetooth LE is off"))
  m:add("power", _("Turn on"), function()
    if ui.ask(_("Turn on Bluetooth LE?"), _("The device restarts. Bluetooth LE takes about 30 KB of RAM."), true) then
      ui.require_admin(function() ble.set_enabled(true); sys.reboot() end)
    end
  end)
  m:show()
  return
end

local r_state = m:add("bluetooth", _("Transmit"), _("off"), function(m, i)
  if running then stop() else start() end
end)
m:slider("bars", _("Rate"), {min = 2, max = 10, step = 1, value = rate, unit = "/s"}, function(m, i, v)
  rate = v
  if running then start() end -- перезапустити з новою частотою
end)
m:separator(_("Fingerprints"))
for _i, k in ipairs(BRANDS) do
  m:add("edit", _(Spam.BRAND[k]), on[k] and _("on") or _("off"), function(m, i)
    on[k] = not on[k]
    m:set_value(i, on[k] and _("on") or _("off"))
    if running then start() end
  end)
end
m:separator()
m:add("warning", _("For testing the detector — needs a second nilka"))

m.on_tick = function(m)
  m:set_value(r_state, ble.advertising() and _("ON") or _("off"))
end
m.interval = 1000
m.on_show = m.on_tick

m:show()
stop() -- вийшли — припинити передачу
