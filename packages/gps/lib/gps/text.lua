-- Стан -> короткий підпис мовою системи; вантажить бібліотека gps, коли знадобиться
local TEXT
if nilka.lang == "uk" then
  TEXT = {fix = "Є сигнал", spoof = "Схоже на підміну", no_fix = "Немає сигналу", no_data = "Немає даних", garbage = "Дані нечитні",
    no_link = "Модуль не на зв'язку", no_pin = "Виберіть пін RX", no_perm = "Піни не дозволено", no_memory = "Вимкніть WiFi", error = "Помилка",
    off = "Сервіс вимкнено", denied = "Немає дозволу"}
else
  TEXT = {fix = "Fix", spoof = "Likely spoofed", no_fix = "No signal", no_data = "No data", garbage = "Unreadable data", no_link = "Module offline",
    no_pin = "RX pin is not set", no_perm = "Pins not allowed", no_memory = "Turn WiFi off", error = "Error", off = "Service is off", denied = "No permission"}
end

return function(state)
  return TEXT[state] or state
end
