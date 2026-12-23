-- @name    nRF24
-- @desc    nRF24L01+ 2.4 GHz radio library: pins and a chip check. Used by apps such as Spectrum
-- @author  nilka
-- @version 1.1
-- @icon    wifi
-- @requires ext
-- @permission pins "Talk to the radio chip"
-- @config  csn pin "CSN" need=out default="EXT 2" help="SPI chip select. Hydra RF cap on the S3 module: EXT 2"
-- @config  ce pin "CE" need=out default="EXT 1" help="RX/TX enable. Hydra RF: EXT 1"
-- @config  sck pin "SPI SCK" need=out default="EXT 3" help="Hydra RF: EXT 3 (shared with CC1101)"
-- @config  miso pin "SPI MISO" need=in default="EXT 5" help="Hydra RF: EXT 5 (shared with CC1101)"
-- @config  mosi pin "SPI MOSI" need=out default="EXT 4" help="Hydra RF: EXT 4 (shared with CC1101)"
--
-- Налаштування бібліотеки nrf24 (/usr/lib/nrf24.lua): піни живуть у @config цього скрипта, драйвер читає їх
-- через sys.app_config. Відкритий — показує піни й перевіряє, чи відповідає чип.

nilka.need_gui()
local NRF = dofile("/usr/lib/nrf24.lua") -- require спершу знайшов би цей скрипт (те саме ім'я в його папці)

local m = ui.Menu("nRF24")
local i_chip = m:add("refresh", _("Chip"), "…", function(m) m.check(true) end)
m:separator(_("Pins"))
local rows = {}
for _i, k in ipairs({"csn", "ce", "sck", "miso", "mosi"}) do
  rows[k] = m:add("charge", k:upper(), "")
end
m:separator()
m:add("settings", _("Settings"), function(m)
  if ui.config() then m.check(true) end
end)

local function show_pins(rf)
  for k, i in pairs(rows) do m:set_value(i, rf[k]) end
end

-- Перевірити чип; verbose — причину помилки повідомленням
function m.check(verbose)
  local rf = NRF.new()
  show_pins(rf)
  m:set(i_chip, {icon = "refresh", value = "…"})
  local ok, err = rf:begin()
  if ok then
    m:set(i_chip, {icon = "ok", value = _("found")})
    rf:close()
  else
    m:set(i_chip, {icon = "warning", value = _("not found")})
    if verbose then ui.notify(err or _("not found"), 5000, "error") end
  end
end

m.check(false)
m:show()
