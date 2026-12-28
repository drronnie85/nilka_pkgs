-- @name GPS
-- @desc GPS receiver: state and connection settings for all apps
-- @author nilka
-- @version 1.1
-- @icon icon.png
-- @requires ext
-- @permission pins "Read the GPS receiver"
-- @provides gps "GPS coordinates" icon=gps config
-- @config rx pin "RX" need=in help="Our pin wired to the receiver TX"
-- @config tx pin "TX" need=out help="Our pin wired to the receiver RX. Only needed to switch the protocol"
-- @config baud select "Baud rate" default=auto options=auto,4800,9600,19200,38400,57600,115200 help="Auto: tries the usual rates until the data makes sense"
-- @config proto select "Protocol" default=auto options=auto,nmea,ubx help="NMEA: text, every receiver. UBX: binary u-blox, reports the real accuracy. Auto: whatever comes. To switch a u-blox receiver its RX must be wired to our TX"
--
-- Один скрипт — і застосунок, і сервіс (--service).
if arg[1] == "--service" then
  return require("serve")() -- саме return: код екрана нижче сервіс тоді в пам'яті не тримає
end

nilka.need_gui()
-- Саме файл: require("gps") спершу шукає в папці скрипта, тобто знайшов би цей
local gps = dofile("/usr/lib/gps.lua")

-- Сервіс працює у фоні й сам не питає: питаємо тут. Йому діє лише збережена відповідь («Запам'ятати»)
local function allow()
  if nilka.request("pins") then return true end
  if nilka.permission("pins") == "denied" then
    ui.notify(_("Pins not allowed") .. "\n" .. _("Settings / Apps / Permissions"), 5000, "error")
  end
  return false
end

-- Тут дозволили, а сервіс досі без дозволу — відповідь не зберегли; удруге за цей запуск система не спитає
local lost_at, hinted
local function running()
  local i = service.info(gps.SERVICE)
  return i and i.running or false
end

local function check_saved()
  if not running() or gps.read().state ~= "no_perm" or nilka.permission("pins") ~= "granted" then
    lost_at = nil
    return
  end
  lost_at = lost_at or sys.millis()
  if not hinted and sys.millis() - lost_at > 4000 then
    hinted = true
    ui.notify(_("The service needs a saved answer: open the app again and tick Remember"), 7000, "error")
  end
end

local m = ui.Menu("GPS")
local i_state = m:add("refresh", "...", "", function() -- помилка — докладно
  if gps.read().state == "no_perm" then
    allow()
    return
  end
  if gps.read().state == "spoof" then
    ui.view_text(gps.text(), _("The satellite time does not match the clock of this device, so someone is probably faking the GPS signal (jamming nearby). The coordinates, speed and altitude below are false.\n\nOther apps do not get them. When the real signal returns, everything recovers by itself; if not, power the receiver off for a minute."))
    return
  end
  local e = gps.read().error
  if e then ui.notify(e, 5000, "error") end
end)
local i_lat = m:add("gps", _("Lat"), "-")
local i_lon = m:add("gps", _("Lon"), "-")
local i_acc = m:add("ok", _("Accuracy"), "-")
local i_sats = m:add("wifi", _("Satellites"), "-")
local i_snr = m:add("volume", _("Signal"), "-")
local i_alt = m:add("up", _("Altitude"), "-")
local i_speed = m:add("play", _("Speed"), "-")
local i_time = m:add("bell", "UTC", "-")
local i_link = m:add("usb", _("Link"), "-")
m:separator()
m:add("settings", _("Settings"), function()
  allow()
  ui.config()
end)
local i_run

local function refresh()
  local g = gps.read()
  local s = g.state
  m:set(i_state, {icon = s == "fix" and "ok" or (s == "no_fix" or s == "no_data") and "refresh" or "warning",
    text = gps.text(), value = ""})
  local function f(i, v, fmt, ...) m:set_value(i, v and string.format(fmt, v, ...) or "-") end
  local at = g.fake or g
  f(i_lat, at.lat, "%.5f")
  f(i_lon, at.lon, "%.5f")
  f(i_acc, g.acc, "%.1f %s", _("m"))
  m:set_value(i_sats, g.sats and (g.view and g.sats .. " / " .. g.view or tostring(g.sats)) or "-")
  f(i_snr, g.snr, "%d %s", _("dB"))
  f(i_alt, g.alt, "%.0f %s", _("m"))
  f(i_speed, g.speed, "%.1f %s", _("km/h"))
  local u = g.utc
  m:set_value(i_time, u and string.format("%02d:%02d:%02d", u.hour, u.min, u.sec) or "-")
  m:set_value(i_link, g.proto and g.proto:upper() .. " " .. g.baud or g.baud and tostring(g.baud) or "-")
  m:set_value(i_run, running() and _("on") or _("off"))
end

i_run = m:add("power", _("Service"), "", function()
  local on = running()
  if not on and not allow() then return end
  gps.close() -- порт — сервісу
  local ok, res, err = ui.require_admin(on and service.disable or service.enable, gps.SERVICE, true)
  if ok and not res then ui.notify(err or "?", 3000, "error") end
  refresh()
end)
if not running() and gps.read().state ~= "no_pin" then allow() end -- читатимемо порт самі
m.interval = 1000
m.on_show = refresh
m.on_tick = function()
  refresh()
  check_saved()
end
m:show()
