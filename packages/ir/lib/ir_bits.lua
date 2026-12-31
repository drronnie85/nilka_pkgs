-- Решта протоколів ir.lua: SIRC (Sony; біт — довжина позначки), RC5 і RC6 (Philips; манчестер). Окремо — у пам'яті лише потрібні

local SIRC = {SIRC = 5, SIRC15 = 8, SIRC20 = 13} -- бітів адреси


-- Манчестер: рівні півбітів -> тривалості; початкова пауза не передається, кінцева — теж
local function halves(levels, unit, d)
  d = d or {}
  local last = #d % 2 == 1 -- рівень останньої тривалості (непарна — позначка)
  if #d == 0 then last = false end
  for _i, l in ipairs(levels) do
    if l[1] == last then
      if #d > 0 then d[#d] = d[#d] + unit * l[2] end
    else
      d[#d + 1] = unit * l[2]
      last = l[1]
    end
  end
  if #d % 2 == 0 then d[#d] = nil end
  return d
end

local function field(out, v, bits, one, width)
  for i = bits - 1, 0, -1 do
    local b = (v >> i & 1) == 1
    out[#out + 1] = {b == one, width or 1}
    out[#out + 1] = {b ~= one, width or 1}
  end
end

-- encode(code, toggle) -> тривалості, {hz, period, count} | nil — не цей протокол; SIRC — ще й для розбору (ir_decode)
return {SIRC = SIRC, encode = function(code, toggle)
  local name, a, c = code.protocol, code.address or 0, code.command or 0
  if SIRC[name] then
    local d = {2400}
    local function put(v, n)
      for i = 0, n - 1 do
        d[#d + 1] = 600
        d[#d + 1] = (v >> i & 1) == 1 and 1200 or 600
      end
    end
    put(c, 7)
    put(a, SIRC[name])
    return d, {hz = 40000, period = 45, count = 3}
  elseif name == "RC5" or name == "RC5X" then
    local l = {}
    field(l, 1, 1, false)
    field(l, name == "RC5X" and c & 64 ~= 0 and 0 or 1, 1, false)
    field(l, toggle and 1 or 0, 1, false)
    field(l, a, 5, false)
    field(l, c, 6, false)
    return halves(l, 889), {hz = 36000, period = 114}
  elseif name == "RC6" then
    local l = {}
    field(l, 8, 4, true) -- старт і режим 0
    field(l, toggle and 1 or 0, 1, true, 2)
    field(l, a, 8, true)
    field(l, c, 8, true)
    return halves(l, 444, {2666, 889}), {hz = 36000, period = 107}
  end
end}
