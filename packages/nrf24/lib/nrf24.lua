-- nrf24 — драйвер радіо nRF24L01(+) поверх пінів ext (модуль розширення або власні піни плати: SPI + CE).
-- Для аналізу спектра 2.4 ГГц: чип ставлять у прийом на кожному каналі й читають RPD (Received Power Detector,
-- регістр 0x09) — він ловить потужність > ~-64 дБм. Пробігши 0..125 канал, маємо карту завантаженості діапазону
-- (WiFi, BLE, миші/клавіатури, дрони). Передачі тут нема — лише слухаємо.
--
-- Канали nRF24: номер N -> несуча 2400 + N МГц (0..125 = 2400..2525 МГц). WiFi-канали 1/6/11 ≈ nRF 12/37/62.
--
-- CE і CSN — окремі піни (CSN вмикає обмін по SPI, CE вмикає приймач). Тайминг «CE вгору — послухати — CE вниз —
-- прочитати RPD» модуль робить сам усередині однієї SPI-послідовності (кроки pin/delay), тож один канал = один
-- тісний кадр, а блок каналів — одне повідомлення по ESP-NOW.
--
-- На кепі Hydra RF (hardware/s3-cap-module) CC1101 і nRF24 сидять на спільній шині (SCK/MISO/MOSI = EXT 3/5/4),
-- різняться лише вибором: nRF24 — CSN EXT 2, CE EXT 1; CC1101 — CS EXT 12, GDO0 EXT 6.
--
-- Піни — з налаштувань пакета nrf24 (Пакети -> nrf24 -> Налаштування, @config у /usr/apps/nrf24/nrf24.lua).
--
--   local NRF = require("nrf24")
--   local rf = NRF.new()                       -- піни з налаштувань; або NRF.new{ csn = "EXT 2", ce = "EXT 1" }
--   assert(rf:begin())                         -- шина, перевірка чипа, режим прийому
--   local bits = rf:scan_block(0, 7, 300)      -- RPD для каналів 0..7 (0/1), витримка 300 мкс
--   rf:close()

local nrf24 = {}
nrf24.__index = nrf24

-- Типові піни (кеп Hydra RF на S3-cap-модулі)
nrf24.DEFAULTS = {
  sck = "EXT 3", miso = "EXT 5", mosi = "EXT 4", -- шина SPI (спільна з CC1101)
  csn = "EXT 2",                                 -- вибір чипа (активний нулем)
  ce = "EXT 1",                                  -- дозвіл приймача/передавача
  hz = 4000000,                                  -- такт SPI (nRF24 тримає до 10 МГц)
  dwell = 200,                                   -- мкс на канал: переналаштування PLL + вимір RPD
}

nrf24.CHANNELS = 126 -- 0..125

-- Команди й регістри
local R_REG, W_REG = 0x00, 0x20
local FLUSH_RX, NOP = 0xE2, 0xFF
local CONFIG, EN_AA, EN_RXADDR, SETUP_AW, RF_SETUP, STATUS, RPD, TX_ADDR = 0x00, 0x01, 0x02, 0x03, 0x06, 0x07, 0x09, 0x10
local RF_CH = 0x05

-- Скільки каналів в одному SPI-повідомленні. CE тримаємо піднятим увесь прохід (приймач не вимикаємо),
-- тож на канал лишається 17 байтів кроків: вибір+RF_CH, пауза, читання RPD. Межа 242 -> 14.
nrf24.BLOCK = 14

nrf24.SETTINGS = "/usr/apps/nrf24/nrf24.lua" -- скрипт, у чиєму @config живуть піни
local PINS = {"sck", "miso", "mosi", "csn", "ce"}

-- Піни з налаштувань пакета (поточного користувача); порожні — не задано
function nrf24.settings()
  local ok, c = pcall(sys.app_config, nrf24.SETTINGS)
  local out = {}
  if ok and type(c) == "table" then
    for _i, k in ipairs(PINS) do
      if c[k] and c[k] ~= "" then out[k] = c[k] end
    end
  end
  return out
end

-- Новий драйвер: DEFAULTS <- налаштування пакета <- opts (порожні рядки й nil — пропустити)
function nrf24.new(opts)
  local self = setmetatable({}, nrf24)
  local s = nrf24.settings()
  opts = opts or {}
  for k, v in pairs(nrf24.DEFAULTS) do
    local o = opts[k]
    if o == nil or o == "" then o = s[k] end
    self[k] = (o ~= nil and o ~= "") and o or v
  end
  return self
end

-- Канал N -> несуча, МГц
function nrf24.freq(ch) return 2400 + ch end

-- Кілька кроків SPI одним повідомленням; nil — помилка (текст — self:error())
function nrf24:_run(steps)
  if not self.bus then
    self.err = "nrf24: call begin() first"
    return nil
  end
  local r = ext.spi_run(self.bus, steps)
  if not r then self.err = ext.error() end
  return r
end

-- nRF24 без «ready на MISO»: CSN можна смикати напряму
function nrf24:write_reg(addr, val)
  return self:_run{{"select", self.csn}, {"write", string.char(W_REG | (addr & 0x1F), val & 0xFF)}, {"deselect"}}
end

function nrf24:read_reg(addr)
  local r = self:_run{{"select", self.csn}, {"xfer", string.char(R_REG | (addr & 0x1F), 0)}, {"deselect"}}
  return r and r:byte(2)
end

function nrf24:strobe(cmd)
  return self:_run{{"select", self.csn}, {"write", string.char(cmd)}, {"deselect"}}
end

function nrf24:write_addr(addr, bytes)
  return self:_run{{"select", self.csn}, {"write", string.char(W_REG | (addr & 0x1F)) .. bytes}, {"deselect"}}
end

function nrf24:read_addr(addr, n)
  local r = self:_run{{"select", self.csn}, {"xfer", string.char(R_REG | (addr & 0x1F)) .. string.rep("\0", n)}, {"deselect"}}
  return r and r:sub(2, n + 1)
end

-- Чип на місці? У nRF24 нема регістра версії — пишемо 5-байтну адресу й читаємо назад
function nrf24:verify()
  local probe = "\xC2\xA5\x3C\x96\x69"
  if not self:write_addr(TX_ADDR, probe) then return false end
  return self:read_addr(TX_ADDR, 5) == probe
end

-- Відкрити шину, перевірити чип, налаштувати «сирий» прийом. -> true | nil, помилка
function nrf24:begin()
  if not ext.available then
    self.err = "no pins: no extension module or board pins"
    return nil, self.err
  end
  for _i, k in ipairs(PINS) do
    if not ext.pin(self[k]) then
      self.err = "unknown pin " .. k .. ": " .. tostring(self[k])
      return nil, self.err
    end
  end
  if not ext.ready(self.csn) then -- пін модуля, а модуль не на зв'язку (пін плати — завжди готовий)
    self.err = "extension module offline"
    return nil, self.err
  end
  ext.mode(self.csn, "out", 1) -- CSN угору до першого обміну
  ext.mode(self.ce, "out", 0)  -- CE внизу — приймач вимкнено
  self.bus = ext.spi_begin(self.sck, self.miso, self.mosi, self.hz)
  if not self.bus then
    self.err = ext.error()
    return nil, self.err
  end
  if not self:verify() then
    local e = "nRF24 not found (check wiring, 3.3 V)"
    self:close()
    self.err = e
    return nil, e
  end
  -- прийом без адрес і CRC: ловимо саму лише енергію в ефірі
  local ok = self:write_reg(CONFIG, 0x00)      -- вимкнути, CRC off, PRIM_RX поки 0
    and self:write_reg(EN_AA, 0x00)            -- без авто-ACK
    and self:write_reg(EN_RXADDR, 0x01)        -- труба 0 увімкнена (щоб приймач працював)
    and self:write_reg(SETUP_AW, 0x03)         -- адреса 5 байтів (типово)
    and self:write_reg(RF_SETUP, 0x06)         -- 1 Мбіт/с, 0 дБм
    and self:write_reg(STATUS, 0x70)           -- скинути прапори
    and self:strobe(FLUSH_RX)
    and self:write_reg(CONFIG, 0x03)           -- PWR_UP | PRIM_RX
  if not ok then
    local e = self.err
    self:close()
    return nil, e
  end
  sys.sleep(2)              -- старт генератора (~1.5 мс)
  ext.write(self.ce, 1)    -- CE вгору: приймач увімкнено на весь сеанс (хопимо канали, не глушачи RX)
  return true
end

-- RPD для каналів lo..hi: CE вже піднято (begin), для кожного каналу ставимо RF_CH, чекаємо dwell мкс на
-- переналаштування PLL і вимір потужності, читаємо регістр RPD. -> {[0]=біт, ...} (індекс = ch-lo), nil — помилка.
function nrf24:scan_block(lo, hi, dwell)
  dwell = dwell or self.dwell
  local steps = {}
  local function push(s) steps[#steps + 1] = s end
  for ch = lo, hi do
    push{"select", self.csn}
    push{"write", string.char(W_REG | RF_CH, ch & 0x7F)}
    push{"deselect"}
    push{"delay", dwell}                      -- PLL re-lock + вимір RPD (~130 мкс мінімум)
    push{"select", self.csn}
    push{"xfer", string.char(R_REG | RPD, 0)} -- 2 байти прийому: STATUS, RPD
    push{"deselect"}
  end
  local r = self:_run(steps)
  if not r then return nil end
  local out = {}
  for i = 0, hi - lo do
    local b = r:byte(i * 2 + 2) -- другий байт i-го xfer
    out[i] = b and (b & 1) or 0
  end
  return out
end

-- Повний прохід 0..CHANNELS-1 блоками по BLOCK; fn(ch, bit) на кожен канал. -> true | nil
function nrf24:sweep(fn, dwell)
  local ch = 0
  while ch < nrf24.CHANNELS do
    local hi = math.min(ch + nrf24.BLOCK - 1, nrf24.CHANNELS - 1)
    local bits = self:scan_block(ch, hi, dwell)
    if not bits then return nil end
    for i = 0, hi - ch do fn(ch + i, bits[i]) end
    ch = hi + 1
  end
  return true
end

function nrf24:error() return self.err end

function nrf24:close()
  if self.bus then
    ext.write(self.ce, 0)
    self:write_reg(CONFIG, 0x00) -- power down
    ext.spi_end(self.bus)
    self.bus = nil
  end
end

return nrf24
