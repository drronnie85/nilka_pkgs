-- @name GPS
-- @desc GPS receiver: state and connection settings for all apps
-- @author nilka
-- @version 1.0
-- @icon icon.png
-- @requires uart|ext
-- @config source select "Source" default=auto options=auto,board,module help="Where the receiver is wired: board pins or the extension module. Auto: the board if it has UART pins"
-- @config baud select "Baud rate" default=auto options=auto,4800,9600,19200,38400,57600,115200 help="Auto: tries the usual rates until the data makes sense"
-- @config proto select "Protocol" default=auto options=auto,nmea,ubx help="NMEA: text, every receiver. UBX: binary u-blox, reports the real accuracy. Auto: whatever comes. To switch a u-blox receiver its RX must be wired to our TX"
-- @config mod_rx number "Module RX" default=20 min=0 max=48 help="Module GPIO wired to the receiver TX"
-- @config mod_tx number "Module TX" default=-1 min=-1 max=48 help="Module GPIO wired to the receiver RX. Only needed to switch the protocol. -1: not connected"
-- @config mod_port number "Module port" default=0 min=0 max=2 help="UART number on the module (C3: 0 or 1)"
-- @config rx number "Board RX" default=-1 min=-1 max=48 help="GPIO wired to the receiver TX. -1: the default pin of the board"
-- @config tx number "Board TX" default=-1 min=-1 max=48 help="GPIO wired to the receiver RX. -1: the default pin of the board"
--
-- Один скрипт — і застосунок, і сервіс (--service).
if arg[1] == "--service" then
  require("serve")()
  return
end

nilka.need_gui()
-- Саме файл: require("gps") спершу шукає в папці скрипта, тобто знайшов би цей
local gps = dofile("/usr/lib/gps.lua")

local m = ui.Menu("GPS")
local i_state = m:add("refresh", "...", "")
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
m:add("settings", _("Settings"), function() ui.config() end)
local i_run

local function refresh()
  local g = gps.read()
  local s = g.state
  m:set(i_state, {icon = s == "fix" and "ok" or (s == "no_fix" or s == "no_data") and "refresh" or "warning",
    text = gps.text(), value = ""})
  local function f(i, v, fmt, ...) m:set_value(i, v and string.format(fmt, v, ...) or "-") end
  f(i_lat, g.lat, "%.5f")
  f(i_lon, g.lon, "%.5f")
  f(i_acc, g.acc, "%.1f %s", _("m"))
  m:set_value(i_sats, g.sats and (g.view and g.sats .. " / " .. g.view or tostring(g.sats)) or "-")
  f(i_snr, g.snr, "%d %s", _("dB"))
  f(i_alt, g.alt, "%.0f %s", _("m"))
  f(i_speed, g.speed, "%.1f %s", _("km/h"))
  local u = g.utc
  m:set_value(i_time, u and string.format("%02d:%02d:%02d", u.hour, u.min, u.sec) or "-")
  m:set_value(i_link, g.proto and g.proto:upper() .. " " .. g.baud or g.baud and tostring(g.baud) or "-")
  m:set_value(i_run, s == "off" and _("off") or _("on"))
end

i_run = m:add("power", _("Service"), "", function()
  local on = gps.read().state ~= "off"
  local ok, res, err = ui.require_admin(on and service.disable or service.enable, gps.SERVICE, true)
  if ok and not res then ui.notify(err or "?", 3000, "error") end
  refresh()
end)
m.interval = 1000
m.on_show = refresh
m.on_tick = refresh
m:show()
