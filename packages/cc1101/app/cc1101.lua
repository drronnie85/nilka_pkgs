-- @name    CC1101
-- @desc    CC1101 sub-GHz radio library: pins and a chip check. Used by apps such as Remotes
-- @author  nilka
-- @version 1.0
-- @icon    charge
-- @requires ext
-- @permission pins "Talk to the radio chip"
-- @config  cs pin "CS" need=out default="EXT 12" help="Chip select. Hydra RF cap on the S3 module: EXT 12"
-- @config  gdo0 pin "GDO0 (data)" need=out default="EXT 6" help="Raw pulses in and out. Hydra RF: EXT 6"
-- @config  sck pin "SPI SCK" need=out default="EXT 3" help="Hydra RF: EXT 3 (shared with nRF24)"
-- @config  miso pin "SPI MISO" need=in default="EXT 5" help="Hydra RF: EXT 5 (shared with nRF24)"
-- @config  mosi pin "SPI MOSI" need=out default="EXT 4" help="Hydra RF: EXT 4 (shared with nRF24)"
--
-- Налаштування бібліотеки cc1101 (/usr/lib/cc1101.lua): піни живуть у @config цього скрипта, драйвер читає їх
-- через sys.app_config. Відкритий — показує піни й перевіряє, чи відповідає чип.

nilka.need_gui()
local CC1101 = dofile("/usr/lib/cc1101.lua") -- require спершу знайшов би цей скрипт (те саме ім'я в його папці)

local m = ui.Menu("CC1101")
local i_chip = m:add("refresh", _("Chip"), "…", function(m) m.check(true) end)
m:separator(_("Pins"))
local rows = {}
for _i, k in ipairs({"cs", "gdo0", "sck", "miso", "mosi"}) do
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
  local rf = CC1101.new()
  show_pins(rf)
  m:set(i_chip, {icon = "refresh", value = "…"})
  local ok, err = rf:begin()
  if ok then
    m:set(i_chip, {icon = "ok", value = string.format("%s (0x%02X)", _("found"), CC1101.VERSION_ID)})
    rf:close()
  else
    m:set(i_chip, {icon = "warning", value = _("not found")})
    if verbose then ui.notify(err or _("not found"), 5000, "error") end
  end
end

m.check(false)
m:show()
