-- Протоколи ir.lua, де біт — довжина паузи: NEC, Samsung, Panasonic (Kaseikyo), JVC, Pioneer, RCA. Окремо — у пам'яті лише потрібні

-- Кодування паузою: заголовок hm/hs, біт — позначка m і пауза s0 або s1, наприкінці — позначка. period — мс між початками повторів
local DISTANCE = {
  nec     = {hm = 9000, hs = 4500, m = 560, s0 = 560, s1 = 1690, bits = 32, hz = 38000, period = 110},
  samsung = {hm = 4500, hs = 4500, m = 550, s0 = 550, s1 = 1650, bits = 32, hz = 38000, period = 108},
  pioneer = {hm = 8500, hs = 4225, m = 500, s0 = 500, s1 = 1500, bits = 32, hz = 40000, period = 91, count = 2},
  kaseikyo = {hm = 3456, hs = 1728, m = 432, s0 = 432, s1 = 1296, bits = 48, hz = 37000, period = 130},
  jvc     = {hm = 8400, hs = 4200, m = 525, s0 = 525, s1 = 1575, bits = 16, hz = 38000, period = 60, count = 3},
  rca     = {hm = 4000, hs = 4000, m = 500, s0 = 1000, s1 = 2000, bits = 24, hz = 38000, period = 64},
  nec42   = {hm = 9000, hs = 4500, m = 560, s0 = 560, s1 = 1690, bits = 42, hz = 38000, period = 110},
}

local function inv(b) return ~b & 0xFF end

local function nec42(a, c) -- 26 біт адреси, 16 команди
  return "nec42", {a & 0xFF, a >> 8 & 0xFF, a >> 16 & 0xFF, a >> 24 & 3 | (c & 63) << 2, c >> 6 & 0xFF, c >> 14 & 3}
end

-- Байти кадру (молодший біт — перший)
local BYTES = {
  NEC = function(a, c) return "nec", {a & 0xFF, inv(a), c & 0xFF, inv(c)} end,
  NECext = function(a, c) return "nec", {a & 0xFF, a >> 8 & 0xFF, c & 0xFF, c >> 8 & 0xFF} end,
  Samsung32 = function(a, c) return "samsung", {a & 0xFF, a & 0xFF, c & 0xFF, inv(c)} end,
  Pioneer = function(a, c) return "pioneer", {a & 0xFF, inv(a), c & 0xFF, inv(c)} end,
  RCA = function(a, c) -- 4 біти адреси, 8 команди, далі те саме навпаки
    local v = a & 15 | (c & 0xFF) << 4
    v = v | (~v & 0xFFF) << 12
    return "rca", {v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF}
  end,
  NEC42 = function(a, c) return nec42(a & 0x1FFF | (~a & 0x1FFF) << 13, c & 0xFF | inv(c) << 8) end, -- 13 + 13 біт адреси, 8 + 8 команди
  NEC42ext = function(a, c) return nec42(a & 0x3FFFFFF, c & 0xFFFF) end,
  JVC = function(a, c) return "jvc", {a & 0xFF, c & 0xFF} end,
  Kaseikyo = function(a, c) -- address: id << 24 | vendor << 8 | genre1 << 4 | genre2
    local v0, v1 = a >> 8 & 0xFF, a >> 16 & 0xFF
    local p = v0 ~ v1
    local b2 = (p ~ p >> 4) & 15 | (a >> 4 & 15) << 4
    local b3 = a & 15 | (c & 15) << 4
    local b4 = (a >> 24 & 3) << 6 | c >> 4 & 63
    return "kaseikyo", {v0, v1, b2, b3, b4, b2 ~ b3 ~ b4}
  end,
}

local function distance(p, bytes)
  local d = {p.hm, p.hs}
  for i = 0, p.bits - 1 do
    d[#d + 1] = p.m
    d[#d + 1] = (bytes[i // 8 + 1] >> i % 8 & 1) == 1 and p.s1 or p.s0
  end
  d[#d + 1] = p.m
  return d
end

-- encode(code) -> тривалості, {hz, period, count} | nil — не цей протокол; TIMING — ще й для розбору (ir_decode)
return {TIMING = DISTANCE, encode = function(code)
  local make = BYTES[code.protocol]
  if not make then return end
  local kind, bytes = make(code.address or 0, code.command or 0)
  return distance(DISTANCE[kind], bytes), DISTANCE[kind]
end}
