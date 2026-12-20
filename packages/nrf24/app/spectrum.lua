-- @name    2.4 GHz
-- @desc    2.4 GHz band spectrum analyzer on an nRF24L01+ (extension module): see WiFi, BLE and other traffic
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires ext
-- @config  dwell number "Dwell per channel" default=200 min=50 max=1000 unit=us help="Longer = more sensitive, slower sweep"
-- @config  span number "Top channel" default=83 min=40 max=125 help="2.4 GHz ISM ends at ch 83 (2483 MHz); higher is rarely used"
-- @config  csn pin "nRF24 CSN" need=out help="SPI chip select. Hydra RF cap: EXT 2"
-- @config  ce pin "nRF24 CE" need=out help="RX/TX enable. Hydra RF cap: EXT 1"
-- @config  sck pin "SPI SCK" need=out help="EXT 3"
-- @config  miso pin "SPI MISO" need=in help="EXT 5"
-- @config  mosi pin "SPI MOSI" need=out help="EXT 4"
--
-- Аналізатор спектра 2.4 ГГц на nRF24L01+ через модуль розширення. Чип по черзі слухає кожен канал (2400..2525 МГц)
-- і каже, чи була там потужність (RPD). Смуги — завантаженість; що вище й червоніше — то більше активності.
-- Енкодер — витримка на каналі (чутливість/швидкість), тап/A — пауза, «назад» — вихід.

nilka.need_gui()
nilka.capture_back = true   -- «назад» ловимо самі, щоб коректно закрити радіо
nilka.spin_gestures = false -- кожен крок енкодера одразу

local NRF = require("nrf24")

local rf = NRF.new{ csn = config.csn, ce = config.ce, sck = config.sck, miso = config.miso, mosi = config.mosi }
local ok, err = rf:begin()

local dwell = tonumber(config.dwell) or 200
local MAXCH = math.max(20, math.min(125, math.floor(tonumber(config.span) or 83)))
local N = MAXCH + 1
local frozen = false

-- Рівень і пік-хол на кожен канал (0..1)
local lv, pk = {}, {}
for i = 0, MAXCH do lv[i], pk[i] = 0, 0 end

-- WiFi-канали 1/6/11 у номерах nRF (несуча WiFi - 2400)
local WIFI = { [12] = "1", [37] = "6", [62] = "11" }

-- Прохід роблять частинами по кадрах: кілька блоків за update, курсор їде по каналах — так ввід (енкодер,
-- «назад») лишається чуйним, а смуги наповнюються наживо, а не раз на півсекунди.
local BLOCKS_PER_FRAME = 2
local cur = 0

local function step_scan()
  for _ = 1, BLOCKS_PER_FRAME do
    if cur > MAXCH then cur = 0 end
    local hi = math.min(cur + NRF.BLOCK - 1, MAXCH)
    local bits = rf:scan_block(cur, hi, dwell)
    if bits then
      for i = 0, hi - cur do
        local c = cur + i
        if bits[i] == 1 then lv[c] = 1 else lv[c] = lv[c] * 0.90 end -- падіння смуги
        if pk[c] < lv[c] then pk[c] = lv[c] else pk[c] = pk[c] * 0.985 end
      end
    end
    cur = hi + 1
  end
end

-- Колір за рівнем: зелений -> жовтий -> червоний
local function heat(v)
  v = v < 0 and 0 or v > 1 and 1 or v
  local r, g
  if v < 0.5 then r, g = math.floor(v * 2 * 255), 210 else r, g = 255, math.floor((1 - (v - 0.5) * 2) * 210) end
  return (r << 16) | (g << 8) | 0x28
end

function nilka.update(dt)
  local s = controller.get_state()
  if s.back then rf:close() os.exit() end
  if not ok then return end
  if s.activate then frozen = not frozen end
  if s.rotate and s.rotate ~= 0 then
    dwell = math.max(50, math.min(1000, dwell + s.rotate * 25))
  end
  if not frozen then step_scan() end
end

local W, H = display.width, display.height

function nilka.draw()
  display.clear(0x05070a)

  if not ok then
    display.text("nRF24", W / 2, H / 2 - 48, 0xFF5555, 28, "center")
    display.text(err or _("Not found"), W / 2, H / 2 - 6, 0xC0C0C0, 14, "center")
    display.text(_("Back to exit"), W / 2, H / 2 + 26, 0x707070, 14, "center")
    display.render()
    return
  end

  -- поле графіка (з запасом під круглий екран)
  local left, right = W * 0.13, W * 0.87
  local base, top = H * 0.80, H * 0.30
  local plotw, ploth = right - left, base - top
  local barw = plotw / N

  -- сітка WiFi-каналів
  for ch, name in pairs(WIFI) do
    local x = left + (ch + 0.5) * barw
    display.line(x, top, x, base, 0x182230)
    display.text("W" .. name, x, base + 4, 0x3b4a5a, 14, "center")
  end
  display.line(left, base, right, base, 0x223040)

  -- смуги + пік-хол, пошук максимуму
  local maxv, maxch = 0, 0
  for ch = 0, N - 1 do
    local x = left + ch * barw
    local v = lv[ch]
    if v > maxv then maxv, maxch = v, ch end
    if v > 0.02 then
      local h = v * ploth
      display.fill_rect(x, base - h, math.max(1, barw - 0.5), h, heat(v))
    end
    if pk[ch] > 0.05 then
      local y = base - pk[ch] * ploth
      display.line(x, y, x + math.max(1, barw - 0.5), y, 0x5a6b7a)
    end
  end

  -- заголовок і підписи діапазону
  display.text("2.4 GHz", W / 2, top - 30, 0xE6ECF2, 28, "center")
  display.text("2400", left, base + 22, 0x4a5a6a, 14, "left")
  display.text(tostring(NRF.freq(MAXCH)), right, base + 22, 0x4a5a6a, 14, "right")

  -- стан: пік, витримка, пауза
  local line
  if maxv > 0.08 then
    line = string.format("%s %d · %d MHz", _("peak ch"), maxch, NRF.freq(maxch))
  else
    line = _("scanning…")
  end
  display.text(line, W / 2, base + 44, 0xA8B4C0, 14, "center")
  local foot = string.format("%d µs/ch", math.floor(dwell))
  if frozen then foot = _("PAUSED") .. " · " .. foot end
  display.text(foot, W / 2, H - 26, frozen and 0xFFC04a or 0x6a7a8a, 14, "center")

  display.render()
end
