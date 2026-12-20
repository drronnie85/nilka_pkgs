-- cc1101 — драйвер радіочипа CC1101 поверх пінів ext (модуль розширення або власні піни плати: SPI + імпульси).
-- Асинхронний OOK: сирі імпульси приймаються й передаються через GDO0 — їх точно, до мікросекунди, міряє й
-- відтворює сам модуль (RMT), бо через радіо такі таймінги не передати. Регістри й команди — по SPI.
--
-- Піни — з налаштувань пакета cc1101 (Пакети -> cc1101 -> Налаштування, тобто @config у /usr/apps/cc1101/cc1101.lua);
-- типові — кеп Hydra RF у гнізді S3-cap-модуля (hardware/s3-cap-module). Будь-який пін ext: модуля ("EXT 4") чи
-- самої плати ("P3" на Лілці) — API однаковий.
--
--   local CC1101 = require("cc1101")
--   local rf = CC1101.new()                       -- піни з налаштувань; або CC1101.new{cs = "EXT 12", mhz = 433.92}
--   assert(rf:begin())                            -- шина, скидання, перевірка чипа, базова OOK-конфігурація
--   rf:receive()                                  -- режим прийому
--   local durs, first = rf:capture{timeout = 5000} -- тривалості (мкс) і рівень першої
--   rf:send(durs, {first_high = first == 1, count = 5})
--   rf:close()

local cc1101 = {}
cc1101.__index = cc1101

-- Типові піни й параметри (Hydra RF на S3-cap-модулі)
cc1101.DEFAULTS = {
  sck = "EXT 3", miso = "EXT 5", mosi = "EXT 4", -- шина SPI
  cs = "EXT 12",                                 -- вибір CC1101 (активний нулем)
  gdo0 = "EXT 6",                                -- сирі дані: вихід приймача / вхід передавача
  mhz = 433.92,                                  -- несуча, МГц
  hz = 1000000,                                  -- такт SPI
  power = 0xC0,                                  -- PATABLE: потужність «1» в OOK (0xC0 — найбільша)
}

cc1101.VERSION_ID = 0x14 -- регістр VERSION у справжнього CC1101

-- Строби — команди без даних
local SRES, SRX, STX, SIDLE, SFRX = 0x30, 0x34, 0x35, 0x36, 0x3A
local IOCFG0 = 0x02
local GDO_ASYNC_OUT = 0x0D -- GDO0: вихід асинхронних даних (прийом)
local GDO_HIZ = 0x2E       -- GDO0 вільний — ним керує модуль (передавання)

-- Базова конфігурація для асинхронного OOK: без пакетного движка, дані напряму на GDO0.
-- Перевірено на залізі: приймає й передає пульти 433.92 МГц. Частота (0x0D..0x0F) — окремо, set_frequency.
local BASE = {
  {0x08, 0x32},                             -- PKTCTRL0: async serial, нескінченний пакет
  {0x0B, 0x06},                             -- FSCTRL1: проміжна частота
  {0x10, 0x87}, {0x11, 0x32},               -- MDMCFG4/3: смуга приймача ~200 кГц
  {0x12, 0x30},                             -- MDMCFG2: ASK/OOK, без синхрослова
  {0x18, 0x18},                             -- MCSM0: калібрування при переході з IDLE
  {0x1B, 0x03}, {0x1C, 0x00}, {0x1D, 0x91}, -- AGCCTRL2/1/0: під OOK (рекомендація TI)
  {0x22, 0x11},                             -- FREND0: OOK бере PATABLE[1] для «1»
  {0x23, 0xE9}, {0x24, 0x2A}, {0x25, 0x00}, {0x26, 0x1F}, -- FSCAL3..0
  {0x2C, 0x81}, {0x2D, 0x35}, {0x2E, 0x09}, -- TEST2/1/0
}

cc1101.SETTINGS = "/usr/apps/cc1101/cc1101.lua" -- скрипт, у чиєму @config живуть піни
local PINS = {"sck", "miso", "mosi", "cs", "gdo0"}

-- Піни з налаштувань пакета (поточного користувача); порожні — не задано
function cc1101.settings()
  local ok, c = pcall(sys.app_config, cc1101.SETTINGS)
  local out = {}
  if ok and type(c) == "table" then
    for _i, k in ipairs(PINS) do
      if c[k] and c[k] ~= "" then out[k] = c[k] end
    end
  end
  return out
end

-- Новий драйвер: DEFAULTS <- налаштування пакета <- opts (порожні рядки й nil — пропустити)
function cc1101.new(opts)
  local self = setmetatable({}, cc1101)
  local s = cc1101.settings()
  opts = opts or {}
  for k, v in pairs(cc1101.DEFAULTS) do
    local o = opts[k]
    if o == nil or o == "" then o = s[k] end
    self[k] = (o ~= nil and o ~= "") and o or v
  end
  return self
end

-- Регістри частоти: FREQ = f / 26 МГц * 2^16 (кварц 26 МГц). Обидві частоти в МГц — без великих проміжних
-- чисел: у nilka Lua 32-бітна, 433920000 точно не поміститься
function cc1101.freq_regs(mhz)
  local f = math.floor(mhz / 26 * 65536 + 0.5)
  return (f >> 16) & 0xFF, (f >> 8) & 0xFF, f & 0xFF
end

local function ready(self)
  return {"wait", self.miso, 0, 10000} -- CC1101 опускає MISO, коли готовий (кварц стабільний)
end

-- Кілька кроків SPI одним повідомленням; nil — помилка (текст — self:error())
function cc1101:_run(steps)
  if not self.bus then
    self.err = "cc1101: call begin() first"
    return nil
  end
  local r = ext.spi_run(self.bus, steps)
  if not r then self.err = ext.error() end
  return r
end

function cc1101:strobe(cmd)
  return self:_run{{"select", self.cs}, ready(self), {"xfer", string.char(cmd)}, {"deselect"}}
end

function cc1101:write_reg(addr, val)
  return self:_run{{"select", self.cs}, ready(self), {"write", string.char(addr & 0x3F, val & 0xFF)}, {"deselect"}}
end

-- Регістр конфігурації (< 0x30) читається з бітом 0x80; статусні (0x30..0x3D) — у режимі burst (0xC0)
function cc1101:read_reg(addr)
  local a = addr < 0x30 and (addr | 0x80) or (addr | 0xC0)
  local r = self:_run{{"select", self.cs}, ready(self), {"xfer", string.char(a, 0)}, {"deselect"}}
  return r and r:byte(2)
end

function cc1101:write_burst(addr, bytes)
  return self:_run{{"select", self.cs}, ready(self), {"write", string.char((addr & 0x3F) | 0x40) .. bytes}, {"deselect"}}
end

-- Таблиця регістрів {{addr, val}, ...} — кількома повідомленнями (у одному — до ~240 байтів кроків)
function cc1101:write_table(t)
  local i = 1
  while i <= #t do
    local steps = {}
    for _j = 1, 8 do
      local r = t[i]
      if not r then break end
      steps[#steps + 1] = {"select", self.cs}
      steps[#steps + 1] = ready(self)
      steps[#steps + 1] = {"write", string.char(r[1] & 0x3F, r[2] & 0xFF)}
      steps[#steps + 1] = {"deselect"}
      i = i + 1
    end
    if not self:_run(steps) then return false end
  end
  return true
end

function cc1101:version() return self:read_reg(0x31) end
function cc1101:marcstate() return (self:read_reg(0x35) or 0) & 0x1F end -- 0x01 IDLE, 0x0D RX, 0x13 TX

function cc1101:set_frequency(mhz)
  local f2, f1, f0 = cc1101.freq_regs(mhz)
  if not self:write_table{{0x0D, f2}, {0x0E, f1}, {0x0F, f0}} then return false end
  self.mhz = mhz
  return true
end

function cc1101:set_power(p)
  if not self:write_burst(0x3E, string.char(0x00, p & 0xFF)) then return false end -- PATABLE: «0» — тиша, «1» — p
  self.power = p
  return true
end

-- Відкрити шину, скинути чип, перевірити, що це CC1101, і налаштувати OOK. -> true | nil, помилка
function cc1101:begin()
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
  if not ext.ready(self.cs) then -- пін модуля, а модуль не на зв'язку (пін плати — завжди готовий)
    self.err = "extension module offline"
    return nil, self.err
  end
  ext.mode(self.cs, "out", 1) -- CS угору до першого обміну: інакше чип слухав би шину
  self.bus = ext.spi_begin(self.sck, self.miso, self.mosi, self.hz)
  if not self.bus then
    self.err = ext.error()
    return nil, self.err
  end
  if not self:strobe(SRES) then return nil, self.err end
  sys.sleep(1)
  local v = self:version()
  if v ~= cc1101.VERSION_ID then
    local e = v and string.format("CC1101 not found (version 0x%02X)", v) or ("no reply: " .. (self.err or ""))
    self:close()
    self.err = e
    return nil, e
  end
  if not (self:write_table(BASE) and self:set_frequency(self.mhz) and self:set_power(self.power)) then
    return nil, self.err
  end
  self:idle()
  return true
end

function cc1101:idle() return self:strobe(SIDLE) end

-- Режим прийому: GDO0 — вихід асинхронних даних, модуль міряє його імпульси
function cc1101:receive()
  return self:write_reg(IOCFG0, GDO_ASYNC_OUT) and self:strobe(SIDLE) and self:strobe(SFRX)
         and self:strobe(SRX) and true or false
end

-- Захопити один кадр (блокує до timeout мс). -> {тривалості мкс}, рівень першої (0/1). Тиша — порожня таблиця.
-- gap — пауза, що завершує кадр; min — коротші за це імпульси вважати глітчем.
function cc1101:capture(opts)
  opts = opts or {}
  local durs, first = ext.pulse_capture(self.gdo0, {
    gap = opts.gap or 8000, min = opts.min or 100, timeout = opts.timeout or 5000, max = opts.max or 512,
  })
  if not durs then self.err = ext.error() end
  return durs, first
end

-- Передати сирі імпульси: CC1101 у TX, GDO0 звільнено — модуль жене ним дані; наприкінці — назад у IDLE.
-- opts: first_high (за замовч. true), count — повторів, gap — пауза між повторами (мкс).
function cc1101:send(durs, opts)
  opts = opts or {}
  if not (self:write_reg(IOCFG0, GDO_HIZ) and self:strobe(STX)) then return false end
  sys.sleep(1)
  local count = opts.count or 1
  local ok = ext.pulse_send(self.gdo0, durs, {
    first_high = opts.first_high ~= false, ["repeat"] = count, gap = opts.gap or 0,
  })
  if not ok then self.err = ext.error() end
  -- дочекатися, поки модуль відіграє всі повтори, і лише тоді вимкнути передавач
  local us = 0
  for i = 1, #durs do us = us + durs[i] end
  sys.sleep(math.ceil((us + (opts.gap or 0)) * count / 1000) + 30)
  self:idle()
  self:write_reg(IOCFG0, GDO_ASYNC_OUT)
  return ok
end

function cc1101:error() return self.err end

function cc1101:close()
  if self.bus then
    self:idle()
    ext.spi_end(self.bus)
    self.bus = nil
  end
end

return cc1101
