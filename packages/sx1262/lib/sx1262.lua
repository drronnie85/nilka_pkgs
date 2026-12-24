-- sx1262 — драйвер радіочипа LoRa SX1262 поверх пінів ext: однаково працює на пінах самої плати (LilyGO T-Deck — чип на
-- шині екрана) і через модуль розширення (кеп LoRa на S3-cap-модулі). Кожна команда — одне повідомлення ext (чекати BUSY,
-- CS, байти), тож через радіо модуля це кілька мілісекунд. DIO1 не потрібен: стан читаємо з самого чипа, пакет лежить у
-- його буфері, доки не заберемо.
--
--   local SX1262 = require("sx1262")
--   local r = SX1262.new()                               -- піни: налаштування пакета, інакше — типові для цього пристрою
--   assert(r:begin{mhz = 433.875, bw = 250, sf = 11, cr = 5, sync = 0x2B, preamble = 16, power = 10})
--   assert(r:receive())                                  -- безперервний прийом
--   local data, rssi, snr = r:poll()                     -- кликати часто (~50 мс); nil — нічого нового; nil, err — біда: знову begin()
--   if not r:busy_air() then r:send("hello") end             -- чекає кінця передачі, далі знову слухає
--   r:close()
--
-- Частота — в МГц: у nilka Lua 32-бітна, герци з запасом туди не лізуть.
local M = {}
M.__index = M

-- Типові піни: власні плати, якщо вона їх має (LORA_*), інакше S3-cap-модуль
M.BOARD = {sck = "LORA_SCK", miso = "LORA_MISO", mosi = "LORA_MOSI", cs = "LORA_CS", busy = "LORA_BUSY", rst = "LORA_RST"}
M.MODULE = {sck = "EXT 3", miso = "EXT 5", mosi = "EXT 4", cs = "EXT 6", busy = "EXT 2", rst = "EXT 13"}
M.SETTINGS = "/usr/apps/sx1262/sx1262.lua" -- скрипт, у чиєму @config живуть піни
M.MAX = 255 -- найдовший пакет

local IRQ_TX, IRQ_RX, IRQ_PREAMBLE, IRQ_HEADER, IRQ_HEADER_ERR, IRQ_CRC, IRQ_CAD, IRQ_CAD_BUSY =
  0x001, 0x002, 0x004, 0x010, 0x020, 0x040, 0x080, 0x100
local IRQ_ALL = 0x3FF
local MODE_RX = 5
local TCXO = {["1.6"] = 0, ["1.7"] = 1, ["1.8"] = 2, ["2.2"] = 3, ["2.4"] = 4, ["2.7"] = 5, ["3.0"] = 6, ["3.3"] = 7}
local BW = {[62] = 0x03, [125] = 0x04, [250] = 0x05, [500] = 0x06}
local CHUNK = 128 -- буфер — частинами: повідомлення ext — до 240 байтів

local function filled(v) return v ~= nil and v ~= "" end

-- Новий драйвер: типові піни <- налаштування пакета <- opts
function M.new(opts)
  local self = setmetatable({}, M)
  local ok, saved = pcall(sys.app_config, M.SETTINGS)
  if not ok or type(saved) ~= "table" then saved = {} end
  opts = opts or {}
  for k, v in pairs(ext.pin(M.BOARD.cs) and M.BOARD or M.MODULE) do
    self[k] = filled(opts[k]) and opts[k] or filled(saved[k]) and saved[k] or v
  end
  self.tcxo = opts.tcxo or saved.tcxo or "auto"
  return self
end

function M:error() return self.err or "?" end

function M:_fail(e)
  self.err = e
  return nil, e
end

-- Одна команда: out — байти, n — скільки ще прочитати. Повертає прочитане ("" — нічого) або nil, err
function M:_cmd(out, n)
  if not self.bus then return self:_fail("radio is closed") end
  local steps = {{"wait", self.busy, 0, 60000}, {"select", self.cs}, {"write", out}}
  if n then steps[4] = {"read", n} end
  steps[#steps + 1] = {"deselect"}
  local r = ext.spi_run(self.bus, steps)
  if not r then return self:_fail(ext.error()) end
  return r
end

local function reg(a) return string.pack(">I2", a) end
function M:_write_reg(a, s) return self:_cmd("\x0D" .. reg(a) .. s) end
function M:_read_reg(a) -- один байт
  local r, e = self:_cmd("\x1D" .. reg(a) .. "\0", 1)
  if not r then return nil, e end
  return r:byte()
end
function M:_change_reg(a, clear, set)
  local v, e = self:_read_reg(a)
  if not v then return nil, e end
  return self:_write_reg(a, string.char(v & ~clear & 0xFF | set))
end

function M:_irq() -- прапорці, режим чипа
  local r, e = self:_cmd("\x12", 3)
  if not r then return nil, e end
  local st, hi, lo = r:byte(1, 3)
  return hi << 8 | lo, st >> 4 & 7
end
function M:_clear() return self:_cmd("\x02" .. reg(IRQ_ALL)) end

function M:_reset()
  if not (ext.mode(self.rst, "out", 1) and ext.write(self.rst, 0)) then return self:_fail(ext.error()) end
  sys.sleep(5)
  if not ext.write(self.rst, 1) then return self:_fail(ext.error()) end
  sys.sleep(15)
  return self:_cmd("\x80\x00") -- STDBY_RC
end

-- Кварц чи TCXO від DIO3: volts — рядок з TCXO або nil. true, коли генератор завівся
function M:_clock(volts)
  if volts and not self:_cmd("\x97" .. string.char(TCXO[volts]) .. "\x00\x01\x40") then return nil end -- до 5 мс
  if not self:_cmd("\x07\x00\x00") or not self:_cmd("\x89\x7F") then return nil end -- забути помилки, калібрувати все
  sys.sleep(15)
  if not self:_cmd("\x80\x01") then return nil end -- STDBY_XOSC: справжня перевірка генератора
  sys.sleep(10)
  local r = self:_cmd("\x17", 3)
  if not r then return nil end
  local hi, lo = r:byte(2, 3)
  if (hi << 8 | lo) & 0x20 ~= 0 then return self:_fail("oscillator does not start") end -- XOSC_START_ERR
  return true
end

-- cfg: mhz, bw (62 125 250 500 кГц), sf 7..12, cr 5..8, sync, preamble, power (дБм, -9..22). true | nil, err
function M:begin(cfg)
  self:close()
  self.cfg = cfg
  if not BW[cfg.bw] then return self:_fail("unknown bandwidth") end
  for _i, k in ipairs({"sck", "miso", "mosi", "cs", "busy", "rst"}) do
    if not ext.pin(self[k]) then return self:_fail("unknown pin " .. tostring(self[k])) end
  end
  if not ext.mode(self.cs, "out", 1) or not ext.mode(self.busy, "in") then return self:_fail(ext.error()) end
  self.bus = ext.spi_begin(self.sck, self.miso, self.mosi, 4000000, 0)
  if not self.bus then return self:_fail(ext.error()) end
  local ok, e = self:_setup()
  if not ok then
    self:close()
    return self:_fail(e or self.err)
  end
  return true
end

function M:_setup()
  local cfg = self.cfg
  if not self:_reset() then return nil, "no chip: " .. self.err end
  -- Синхрослово 0xXY -> X4 Y4; воно ж — перевірка, що чип на місці
  local s = cfg.sync or 0x12
  local word = string.char(s & 0xF0 | 4, (s & 0x0F) << 4 | 4)
  if not self:_write_reg(0x0740, word) then return nil end
  if self:_read_reg(0x0740) ~= word:byte(1) or self:_read_reg(0x0741) ~= word:byte(2) then return nil, "no chip" end
  if self.tcxo == "none" then
    if not self:_clock() then return nil end
  elseif TCXO[self.tcxo] then
    if not self:_clock(self.tcxo) then return nil end
  elseif not self:_clock("1.8") then -- auto: модулі бувають з TCXO і зі звичайним кварцом
    if not self:_reset() or not self:_clock() then return nil end
  end
  if not self:_write_reg(0x0740, word) then return nil end -- скидання могло його стерти
  local ldro = (1 << cfg.sf) / cfg.bw >= 16 and 1 or 0
  self.sym_ms = (1 << cfg.sf) / cfg.bw
  self.ldro = ldro
  local f = math.floor(cfg.mhz * 1048576) -- f * 2^25 / 32 МГц
  local img = cfg.mhz < 446 and "\x6B\x6F" or cfg.mhz < 520 and "\x75\x81" or cfg.mhz < 800 and "\xC1\xC5"
    or cfg.mhz < 900 and "\xD7\xDB" or "\xE1\xE9"
  local power = math.max(-9, math.min(22, math.floor(cfg.power or 10)))
  for _i, c in ipairs({
    "\x9D\x01",                                                  -- DIO2 перемикає антену
    "\x96\x01",                                                  -- живлення: DC-DC
    "\x98" .. img,                                               -- калібрування під смугу
    "\x8A\x01",                                                  -- LoRa
    "\x86" .. string.pack(">I4", f),
    "\x95\x04\x07\x00\x01",                                      -- підсилювач SX1262
    "\x0D\x08\xE7\x38",                                          -- межа струму 140 мА
    "\x8E" .. string.char(power & 0xFF, 0x04),                   -- потужність, фронт 200 мкс
    "\x8F\x00\x00",                                              -- буфер: і TX, і RX з нуля
    "\x8B" .. string.char(cfg.sf, BW[cfg.bw], cfg.cr - 4, ldro),
    "\x88\x02" .. string.char(cfg.sf + 13) .. "\x0A\x00\x00\x00\x00", -- CAD: 4 символи
    "\x08" .. reg(IRQ_ALL) .. "\x00\x00\x00\x00\x00\x00",        -- прапорці — лише читаємо, без DIO
    "\x0D\x08\xAC\x96",                                          -- чутливіший приймач
  }) do
    if not self:_cmd(c) then return nil end
  end
  -- Обхід помилок чипа (розділ 15 даташита): потужність, смуга 500 кГц
  return self:_change_reg(0x08D8, 0, 0x1E)
    and self:_change_reg(0x0889, cfg.bw == 500 and 4 or 0, cfg.bw == 500 and 0 or 4)
end

-- Довжина пакета: у прийомі — найбільша
function M:_packet(n)
  return self:_cmd("\x8C" .. string.pack(">I2", self.cfg.preamble or 8) .. "\x00" .. string.char(n) .. "\x01\x00")
    and self:_change_reg(0x0736, 0, 4) -- обхід помилки з полярністю IQ (15.4)
end

function M:receive()
  self.heard_at = nil
  return self:_cmd("\x80\x00") and self:_packet(M.MAX) and self:_clear() and self:_cmd("\x82\xFF\xFF\xFF") and true or nil, self.err
end

-- Новий пакет: дані, rssi (дБм), snr (дБ). nil — немає; nil, err — чип не відповідає
function M:poll()
  local irq, mode = self:_irq()
  if not irq then return nil, mode end
  if mode ~= MODE_RX then -- скинувся (живлення) — налаштування втрачено, потрібен begin(); мовчить — 0 або 7
    return self:_fail((mode == 0 or mode == 7) and "no chip" or "radio restarted")
  end
  if irq & (IRQ_HEADER_ERR | IRQ_CRC) ~= 0 then
    self.bad = (self.bad or 0) + 1
    self:_clear()
    return nil
  end
  if irq & IRQ_RX == 0 then return nil end
  local b, e = self:_cmd("\x13", 3)
  local p = b and self:_cmd("\x14", 4)
  if not p then return nil, e or self.err end
  local _s, n, at = b:byte(1, 3)
  local _s2, rssi, snr = p:byte(1, 3)
  local t = {}
  for i = 0, n - 1, CHUNK do -- буфер кільцевий: 256 байтів
    t[#t + 1] = self:_cmd("\x1E" .. string.char((at + i) & 0xFF) .. "\0", math.min(CHUNK, n - i))
    if not t[#t] then return nil, self.err end
  end
  if not self:_clear() then return nil, self.err end
  if n == 0 then return nil end
  return table.concat(t), -rssi / 2, (snr > 127 and snr - 256 or snr) / 4
end

-- Чи хтось говорить: true (чип слухає далі) | false (не слухає: далі — send() або receive())
function M:busy_air()
  local irq = self:_irq()
  if not irq then return true end
  if irq & (IRQ_RX | IRQ_HEADER_ERR | IRQ_CRC) ~= 0 then return true end -- ще не забрали: poll()
  if irq & (IRQ_PREAMBLE | IRQ_HEADER) ~= 0 then -- саме приймаємо — чи завада: тоді кінця не буде, тож чекаємо не вічно
    local now = sys.millis()
    self.heard_at = self.heard_at or now
    local limit = irq & IRQ_HEADER ~= 0 and self:airtime(M.MAX) or self.sym_ms * ((self.cfg.preamble or 8) + 20)
    if now - self.heard_at < limit then return true end
  end
  self.heard_at = nil
  if not (self:_cmd("\x80\x00") and self:_clear() and self:_cmd("\xC5")) then return true end
  local till = sys.millis() + math.ceil(self.sym_ms * 8) + 50
  repeat
    sys.sleep(5)
    irq = self:_irq() or 0
  until irq & IRQ_CAD ~= 0 or sys.millis() - till > 0
  if irq & IRQ_CAD_BUSY == 0 then return false end
  self:receive()
  return true
end

-- Передати й повернутись до прийому: true | nil, err
function M:send(data)
  local n = #data
  if n == 0 or n > M.MAX then return self:_fail("packet size") end
  if not (self:_cmd("\x80\x00") and self:_packet(n)) then return nil, self.err end
  for i = 0, n - 1, CHUNK do
    if not self:_cmd("\x0E" .. string.char(i) .. data:sub(i + 1, i + CHUNK)) then return nil, self.err end
  end
  if not (self:_clear() and self:_cmd("\x83\x00\x00\x00")) then return nil, self.err end
  local till = sys.millis() + self:airtime(n) + 1000
  local sent
  repeat
    sys.sleep(10)
    local irq, e = self:_irq()
    if not irq then return nil, e end
    sent = irq & IRQ_TX ~= 0
  until sent or sys.millis() - till > 0
  local ok, e = self:receive()
  if not sent then return self:_fail("transmission did not finish") end
  if not ok then return nil, e end
  return true
end

-- Скільки мс займе в ефірі пакет з n байтів
function M:airtime(n)
  local c = self.cfg
  local de = (1 << c.sf) / c.bw >= 16 and 2 or 0
  local bits = 8 * n - 4 * c.sf + 28 + 16
  local sym = 8 + math.max(0, math.ceil(bits / (4 * (c.sf - de)))) * c.cr
  return math.ceil((sym + (c.preamble or 8) + 4.25) * (1 << c.sf) / c.bw)
end

function M:close()
  if not self.bus then return end
  self:_cmd("\x80\x00") -- не слухати дарма
  ext.spi_end(self.bus)
  self.bus = nil
end

return M
