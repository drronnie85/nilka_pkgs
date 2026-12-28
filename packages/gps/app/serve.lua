-- Сервіс gps: читає порт приймача для всіх програм одразу. Стан — рядком service.set_status (розбір — /usr/lib/gps.lua).
return function()
  local reader = require("gps.reader")()
  local seen, published_at, cleaned_at = nil, 0, 0
  while not service.stopping() do
    local now = sys.millis()
    if now - cleaned_at >= 2000 then
      cleaned_at = now
      collectgarbage() -- сервіс живе тижнями, а дрібне сміття Lua лежить у внутрішній RAM
    end
    local status, at = reader.step()
    if now - published_at >= 200 and (at ~= seen or now - published_at >= 1000) then
      seen, published_at = at, now
      service.set_status(status)
    end
    sys.sleep(100)
  end
  reader.close()
end
