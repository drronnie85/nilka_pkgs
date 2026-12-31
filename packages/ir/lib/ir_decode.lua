-- Розбір прийнятого ІЧ-сигналу для ir.lua: тривалості (мкс; перша — позначка) -> {protocol, address, command} або nil

local function inv(b) return ~b & 0xFF end

local function near(v, want) return v and math.abs(v - want) <= want // 4 + 120 end

local function read_distance(d, p)
  if #d < p.bits * 2 + 3 or not near(d[1], p.hm) or not near(d[2], p.hs) then return end
  local bytes = {}
  for i = 0, p.bits - 1 do
    local s = d[i * 2 + 4]
    if not near(d[i * 2 + 3], p.m) or s > p.s1 * 3 // 2 then return end
    local k = i // 8 + 1
    bytes[k] = (bytes[k] or 0) | (s > (p.s0 + p.s1) // 2 and 1 or 0) << i % 8
  end
  return bytes
end

local function read_manchester(d, from, unit, first)
  local out = first or {}
  for i = from, #d do
    local n = (d[i] + unit // 2) // unit
    if n < 1 then return end
    for _k = 1, math.min(n, 4) do out[#out + 1] = i % 2 == 1 end
    if n > 4 then break end
  end
  return out
end

local function read_bits(l, pos, n, one)
  local v = 0
  for _i = 1, n do
    local x, y = l[pos], l[pos + 1]
    if y == nil then y = false end -- остання пауза злилася з тишею
    if x == nil or x == y then return end
    v = v << 1 | (x == one and 1 or 0)
    pos = pos + 2
  end
  return v, pos
end

return function(d, DISTANCE, SIRC)
  local b = read_distance(d, DISTANCE.nec42)
  if b then
    local a, c = b[1] | b[2] << 8 | b[3] << 16 | (b[4] & 3) << 24, b[4] >> 2 | b[5] << 6 | b[6] << 14
    if a & 0x1FFF == ~(a >> 13) & 0x1FFF and c & 0xFF == inv(c >> 8) then return {protocol = "NEC42", address = a & 0x1FFF, command = c & 0xFF} end
    return {protocol = "NEC42ext", address = a, command = c}
  end
  b = read_distance(d, DISTANCE.nec)
  if b then
    if b[1] == inv(b[2]) and b[3] == inv(b[4]) then return {protocol = "NEC", address = b[1], command = b[3]} end
    return {protocol = "NECext", address = b[1] | b[2] << 8, command = b[3] | b[4] << 8}
  end
  b = read_distance(d, DISTANCE.samsung)
  if b and b[1] == b[2] and b[3] == inv(b[4]) then return {protocol = "Samsung32", address = b[1], command = b[3]} end
  b = read_distance(d, DISTANCE.rca)
  if b then
    local v = b[1] | b[2] << 8 | b[3] << 16
    if v & 0xFFF == ~(v >> 12) & 0xFFF then return {protocol = "RCA", address = v & 15, command = v >> 4 & 0xFF} end
  end
  b = read_distance(d, DISTANCE.kaseikyo)
  if b and b[6] == b[3] ~ b[4] ~ b[5] then
    return {protocol = "Kaseikyo", address = (b[5] >> 6) << 24 | b[2] << 16 | b[1] << 8 | (b[3] >> 4) << 4 | b[4] & 15,
            command = b[4] >> 4 | (b[5] & 63) << 4}
  end
  if #d < 40 then
    b = read_distance(d, DISTANCE.jvc)
    if b then return {protocol = "JVC", address = b[1], command = b[2]} end
  end
  if near(d[1], 2400) and near(d[2], 600) then -- SIRC: біт — довжина позначки
    local v, n = 0, 0
    for i = 2, #d - 1, 2 do
      if d[i] > 1000 then break end
      if n >= 20 then return end
      v = v | (d[i + 1] > 900 and 1 or 0) << n
      n = n + 1
    end
    for name, bits in pairs(SIRC) do
      if n == bits + 7 then return {protocol = name, address = v >> 7, command = v & 127} end
    end
    return
  end
  if near(d[1], 2666) and near(d[2], 889) then -- RC6, режим 0
    local l = read_manchester(d, 3, 444)
    if not l then return end
    local head, pos = read_bits(l, 1, 4, true)
    if head ~= 8 or l[pos] ~= l[pos + 1] then return end
    local a, c
    a, pos = read_bits(l, pos + 4, 8, true)
    if a then c = read_bits(l, pos, 8, true) end
    if c then return {protocol = "RC6", address = a, command = c} end
    return
  end
  if near(d[1], 889) or near(d[1], 1778) then
    local l = read_manchester(d, 1, 889, {false})
    if not l then return end
    local v = read_bits(l, 1, 14, false)
    if v and v >> 13 == 1 then
      local c = v & 63
      if v >> 12 & 1 == 0 then return {protocol = "RC5X", address = v >> 6 & 31, command = c | 64} end
      return {protocol = "RC5", address = v >> 6 & 31, command = c}
    end
  end
end
