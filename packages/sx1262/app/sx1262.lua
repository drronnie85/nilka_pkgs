-- @name    SX1262
-- @desc    SX1262 LoRa radio library: pins and a chip check. Used by apps such as Meshtastic
-- @author  nilka
-- @version 1.0
-- @icon    wifi
-- @requires ext
-- @permission pins "Talk to the radio chip"
-- @config  cs pin "CS (NSS)" need=out help="Empty: the built-in radio, or EXT 6 on the S3 module"
-- @config  busy pin "BUSY" need=in help="Empty: the built-in radio, or EXT 2 on the S3 module"
-- @config  rst pin "RESET" need=out help="Empty: the built-in radio, or EXT 13 on the S3 module"
-- @config  sck pin "SPI SCK" need=out help="Empty: the built-in radio, or EXT 3 on the S3 module"
-- @config  miso pin "SPI MISO" need=in help="Empty: the built-in radio, or EXT 5 on the S3 module"
-- @config  mosi pin "SPI MOSI" need=out help="Empty: the built-in radio, or EXT 4 on the S3 module"
-- @config  tcxo select "TCXO" default=auto options=auto,none,1.6,1.7,1.8,2.2,2.4,2.7,3.0,3.3 help="Oscillator voltage from DIO3. Auto: 1.8 V, then a plain crystal"
--
-- Налаштування бібліотеки sx1262 (/usr/lib/sx1262.lua): драйвер читає їх через sys.app_config.
nilka.need_gui()
local SX1262 = dofile("/usr/lib/sx1262.lua") -- require спершу знайшов би цей скрипт

local m = ui.Menu("SX1262")
local i_chip = m:add("refresh", _("Chip"), "…", function(m) m.check(true) end)
m:separator(_("Pins"))
local rows = {}
for _i, k in ipairs({"cs", "busy", "rst", "sck", "miso", "mosi"}) do rows[k] = m:add("charge", k:upper(), "") end
m:separator()
m:add("settings", _("Settings"), function(m)
  if ui.config() then m.check(true) end
end)

function m.check(verbose)
  local r = SX1262.new()
  for k, i in pairs(rows) do m:set_value(i, r[k]) end
  local s = service.info("meshtastic")
  if s and s.running then -- два хазяї на одному чипі заважали б один одному
    m:set(i_chip, {icon = "ok", value = _("used by Meshtastic")})
    return
  end
  m:set(i_chip, {icon = "refresh", value = "…"})
  local ok, err = r:begin({mhz = 433.875, bw = 250, sf = 11, cr = 5, sync = 0x2B, preamble = 16, power = 0})
  r:close()
  m:set(i_chip, {icon = ok and "ok" or "warning", value = ok and _("found") or _("not found")})
  if not ok and verbose then ui.notify(err or _("not found"), 5000, "error") end
end

m.check(false)
m:show()
