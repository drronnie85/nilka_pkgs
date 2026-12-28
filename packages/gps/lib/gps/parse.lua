-- gps.parse(рядок): вантажить бібліотека gps, коли знадобиться
local INT = {lat_e7 = true, lon_e7 = true, sats = true, view = true, snr = true, good = true, bad = true, baud = true, at = true}
local STR = {proto = true, source = true, error = true, utc = true}

-- Рядок стану сервісу "fix lat_e7=504495300 ... error=текст" -> таблиця
return function(s)
  local g = {state = s:match("^[%l_]+") or "no_data"}
  local head, err = s:match("^(.-) error=(.*)$")
  g.error = err
  for k, v in (head or s):gmatch("([%w_]+)=(%S+)") do
    if STR[k] then g[k] = v else g[k] = INT[k] and math.tointeger(v) or tonumber(v) end
  end
  if g.lat_e7 and g.lon_e7 then g.lat, g.lon = g.lat_e7 / 10000000, g.lon_e7 / 10000000 end
  if g.fake then
    g.fake = {lat = g.lat, lon = g.lon}
    g.lat, g.lon, g.lat_e7, g.lon_e7 = nil, nil, nil, nil
  end
  if g.utc then
    local n = {}
    for v in g.utc:gmatch("%d+") do n[#n + 1] = math.tointeger(v) end
    g.utc = {year = n[1], month = n[2], day = n[3], hour = n[4], min = n[5], sec = n[6]}
  end
  return g
end
