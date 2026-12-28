-- gps.distance(a, b): вантажить бібліотека gps, коли знадобиться
-- Відстань (м) і напрямок (градуси, 0 — північ) між точками {lat_e7, lon_e7} (або сам gps). Плоске наближення:
-- до сотень кілометрів похибка < 1 %
return function(a, b)
  local k = 0.0111319 -- м на 1e-7 градуса
  local dy = (b.lat_e7 - a.lat_e7) * k
  local dl = b.lon_e7 / 10000000 - a.lon_e7 / 10000000
  local dx
  if math.abs(dl) < 1 then
    dx = (b.lon_e7 - a.lon_e7) * k
  else
    if dl > 180 then dl = dl - 360 elseif dl < -180 then dl = dl + 360 end
    dx = dl * 111319
  end
  dx = dx * math.cos(math.rad((a.lat_e7 / 2 + b.lat_e7 / 2) / 10000000))
  return math.sqrt(dx * dx + dy * dy), (math.deg(math.atan(dx, dy)) + 360) % 360
end
