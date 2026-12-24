-- Протокол Meshtastic: пакет LoRa <-> таблиця. Без заліза й файлів.
-- Пакет: 16 байтів заголовка (to, from, id, прапорці, хеш каналу, next_hop, relay) + зашифрований protobuf Data.
-- Канали — AES-CTR ключем каналу; особисті — X25519 + AES-256-CCM (сучасна прошивка особисті, зашифровані ключем каналу,
-- відкидає). Номери вузлів і пакетів — uint32, а цілі Lua тут знакові 32-бітні: порівнювати лише на рівність, друкувати %08x.
local P = {}

P.BROADCAST = -1 -- 0xFFFFFFFF
P.TEXT, P.NODEINFO, P.ROUTING = 1, 4, 5
P.PKI_EXTRA = 12 -- тег 8 + випадкове 4
P.MAX = 255 - 16 -- тіло пакета
P.NO_CHANNEL, P.PKI_FAILED, P.UNKNOWN_KEY = 6, 34, 35 -- Routing.Error: одержувач не зміг розшифрувати

P.PRESETS = { -- смуга кГц, SF, CR; назва — вона ж ім'я каналу за замовчуванням
  LongFast = {250, 11, 5}, LongSlow = {125, 12, 8}, LongMod = {125, 11, 8}, LongTurbo = {500, 11, 8},
  MediumFast = {250, 9, 5}, MediumSlow = {250, 10, 5},
  ShortFast = {250, 7, 5}, ShortSlow = {250, 8, 5}, ShortTurbo = {500, 7, 5},
}
P.REGIONS = { -- межі МГц, дозволена потужність дБм, частка часу в ефірі %
  UA_433 = {433.0, 434.7, 10, 10}, EU_433 = {433.0, 434.0, 10, 10},
  UA_868 = {868.0, 868.6, 14, 1}, EU_868 = {869.4, 869.65, 27, 10},
}

local DEFAULT_KEY = "\xd4\xf1\xbb\x3a\x20\x29\x07\x59\xf0\xbc\xff\xab\xcf\x4e\x69\x01"
local ZERO16 = ("\0"):rep(16)

-- ------------------------------------------------------------- частота
local function djb2(s)
  local h = 5381
  for i = 1, #s do h = h * 33 + s:byte(i) end
  return h
end

-- Залишок від h як беззнакового (n — мале)
local function umod(h, n) return ((h >> 16 & 0xFFFF) % n * (65536 % n) + (h & 0xFFFF)) % n end

-- slot: 1.. або 0 — за назвою основного каналу. Повертає МГц, слот, скільки їх
function P.frequency(region, preset, name, slot)
  local r, bw = P.REGIONS[region], P.PRESETS[preset][1] / 1000
  local count = math.max(1, math.floor((r[2] - r[1]) / bw + 0.01)) -- +0.01: 0.25 / 0.25 у float32 буває 0.99999
  local n = slot > 0 and (slot - 1) % count or umod(djb2(name), count)
  return r[1] + bw / 2 + n * bw, n + 1, count
end

-- ------------------------------------------------------------- канали
local function xor(s)
  local h = 0
  for i = 1, #s do h = h ~ s:byte(i) end
  return h
end

-- name "" — назва режиму; psk — base64, як у застосунку Meshtastic ("AQ==" — типовий ключ). nil, err — ключ непридатний
function P.channel(name, psk, preset)
  if name == "" then name = preset end
  local ok, k = pcall(crypto.base64_decode, psk)
  if not ok or not k then return nil, "bad key" end
  if #k == 1 then
    local i = k:byte()
    k = i == 0 and "" or DEFAULT_KEY:sub(1, 15) .. string.char(DEFAULT_KEY:byte(16) + i - 1 & 0xFF)
  elseif #k > 32 then
    return nil, "bad key"
  elseif #k > 0 then
    k = k .. ("\0"):rep((#k <= 16 and 16 or 32) - #k)
  end
  return {name = name, key = k, hash = xor(name) ~ xor(k)}
end

-- ------------------------------------------------------------- protobuf
local function varint(v)
  local t = {}
  while v & ~0x7F ~= 0 do
    t[#t + 1] = string.char(v & 0x7F | 0x80)
    v = v >> 7
  end
  t[#t + 1] = string.char(v)
  return table.concat(t)
end
local function f_int(n, v) return varint(n << 3) .. varint(v) end
local function f_bytes(n, s) return varint(n << 3 | 2) .. varint(#s) .. s end
local function f_fixed(n, v) return varint(n << 3 | 5) .. string.pack("<i4", v) end

-- Поля повідомлення: номер -> значення (останнє); nil — не protobuf
function P.fields(s)
  local out, i = {}, 1
  local function vint()
    local v, sh = 0, 0
    while true do
      local b = s:byte(i)
      if not b or sh > 63 then return nil end
      i = i + 1
      if sh < 32 then v = v | (b & 0x7F) << sh end
      if b < 0x80 then return v end
      sh = sh + 7
    end
  end
  while i <= #s do
    local tag = vint()
    if not tag or tag >> 3 == 0 then return nil end
    local kind, v = tag & 7, nil
    if kind == 0 then
      v = vint()
    elseif kind == 2 then
      local n = vint()
      if not n or n < 0 or n > #s - i + 1 then return nil end
      v = s:sub(i, i + n - 1)
      i = i + n
    elseif kind == 5 or kind == 1 then
      local n = kind == 5 and 4 or 8
      if i + n - 1 > #s then return nil end
      v = string.unpack("<i4", s, i)
      i = i + n
    end
    if v == nil then return nil end
    out[tag >> 3] = v
  end
  return out
end

-- Data: {port, payload, want_response, request_id}
function P.pack_data(d)
  return f_int(1, d.port) .. f_bytes(2, d.payload) .. (d.want_response and f_int(3, 1) or "")
    .. (d.request_id and f_fixed(6, d.request_id) or "")
end

local function str(v) return type(v) == "string" and v or nil end
local function num(v) return type(v) == "number" and v or nil end

local function unpack_data(s)
  local f = P.fields(s)
  local port = f and num(f[1])
  if not port or port < 1 or port > 511 then return nil end
  if f[2] ~= nil and type(f[2]) ~= "string" then return nil end
  return {port = port, payload = f[2] or "", want_response = f[3] == 1, request_id = num(f[6])}
end

function P.pack_user(u)
  return f_bytes(1, string.format("!%08x", u.id)) .. f_bytes(2, u.long) .. f_bytes(3, u.short) .. f_int(5, 255)
    .. f_bytes(8, u.key) -- 5 — модель PRIVATE_HW
end
function P.unpack_user(s)
  local f = P.fields(s)
  if not f then return nil end
  local key = str(f[8])
  return {long = str(f[2]) or "", short = str(f[3]) or "", key = key and #key == 32 and key or nil}
end

function P.pack_error(code) return "\x18" .. varint(code) end -- Routing.error_reason
function P.unpack_error(s) -- 0 — доставлено; nil — інше службове
  if s == "" then return 0 end
  local f = P.fields(s)
  return f and num(f[3])
end

-- ------------------------------------------------------------- шифри
local function ctr(key, id, from, data)
  return key == "" and data or crypto.aes_ctr(data, key, string.pack("<i4i4i4i4", id, 0, from, 0))
end

-- AES-CCM (RFC 3610): nonce 13, тег 8, без додаткових даних. Один блок AES — це CTR нулів з цим блоком у лічильнику
local function ccm(key, nonce, plain)
  local function block(x) return crypto.aes_ctr(ZERO16, key, x) end
  local x = block("\x19" .. nonce .. string.pack(">I2", #plain))
  local padded = plain .. ("\0"):rep(-#plain % 16)
  for i = 1, #padded, 16 do
    local a, b, c, d = string.unpack("<i4i4i4i4", x)
    local e, f, g, h = string.unpack("<i4i4i4i4", padded, i)
    x = block(string.pack("<i4i4i4i4", a ~ e, b ~ f, c ~ g, d ~ h))
  end
  return crypto.aes_ctr(x, key, "\x01" .. nonce .. "\0\0"):sub(1, 8)
end
local function ccm_ctr(key, nonce, data) return crypto.aes_ctr(data, key, "\x01" .. nonce .. "\0\1") end
local function pki_nonce(id, from, extra) return string.pack("<i4", id) .. extra .. string.pack("<i4", from) .. "\0" end

function P.seal(secret, id, from, plain)
  local extra = crypto.random(4)
  local n = pki_nonce(id, from, extra)
  return ccm_ctr(secret, n, plain) .. ccm(secret, n, plain) .. extra
end
function P.open(secret, id, from, body)
  if #body <= P.PKI_EXTRA then return nil end
  local n = pki_nonce(id, from, body:sub(-4))
  local plain = ccm_ctr(secret, n, body:sub(1, -13))
  return ccm(secret, n, plain) == body:sub(-12, -5) and plain or nil
end

-- Спільний ключ двох вузлів; nil — ключ співрозмовника непридатний
function P.shared(priv, peer)
  local s = crypto.x25519(priv, peer)
  return s and (crypto.sha256(s):gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)) or nil
end

-- ------------------------------------------------------------- пакет
-- p: to, from, id, hops, want_ack, data; ch — канал або secret — спільний ключ
function P.encode(p, ch, secret)
  local flags = p.hops | (p.want_ack and 8 or 0) | p.hops << 5 -- лишилось стрибків | ack | було на старті
  local plain = P.pack_data(p.data)
  local body = secret and P.seal(secret, p.id, p.from, plain) or ctr(ch.key, p.id, p.from, plain)
  if #body > P.MAX then return nil, "too long" end
  local relay = p.from & 0xFF
  return string.pack("<i4i4i4BBBB", p.to, p.from, p.id, flags, secret and 0 or ch.hash, 0, relay == 0 and 0xFF or relay) .. body
end

function P.header(s)
  if #s < 16 then return nil end
  local p = {}
  local flags
  p.to, p.from, p.id, flags, p.hash = string.unpack("<i4i4i4BB", s)
  if p.from == 0 then return nil end
  p.hops, p.want_ack, p.start = flags & 7, flags & 8 ~= 0, flags >> 5 & 7
  p.body = s:sub(17)
  return p
end

-- Розшифрувати: data, номер каналу (nil — особисте) | nil
function P.decode(p, channels, secret)
  if p.hash == 0 and secret then
    local plain = P.open(secret, p.id, p.from, p.body)
    if plain then return unpack_data(plain) end
  end
  for i, ch in ipairs(channels) do
    if ch.hash == p.hash then
      local d = unpack_data(ctr(ch.key, p.id, p.from, p.body))
      if d then return d, i end
    end
  end
end

-- ------------------------------------------------------------- текст
-- Лише правильний UTF-8 без керівних символів (крім переносу): чуже радіо може надіслати що завгодно
function P.clean(s)
  s = s:gsub("[%z\1-\9\11-\31\127]", " ")
  while true do
    local n, bad = utf8.len(s)
    if n then return s end
    s = s:sub(1, bad - 1) .. "?" .. s:sub(bad + 1)
  end
end

-- Поділити на частини до max байтів: між словами, а довге слово — між літерами (кирилиця — по 2 байти)
function P.split(s, max)
  local out = {}
  while #s > max do
    local cut = max
    while s:byte(cut + 1) & 0xC0 == 0x80 do cut = cut - 1 end
    local space = s:sub(1, cut + 1):match("^.*()%s")
    if space and space > max // 2 then
      out[#out + 1] = s:sub(1, space - 1)
      s = s:sub(space + 1)
    else
      out[#out + 1] = s:sub(1, cut)
      s = s:sub(cut + 1)
    end
  end
  if s ~= "" then out[#out + 1] = s end
  return out
end

return P
