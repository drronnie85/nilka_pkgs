-- Пакет nilka: Tracker. Типове встановлення: app/ -> /home/apps/tracker, ярлик на робочому столі.
return {
    name = "tracker",
    version = "1.1",
    title = { en = "Tracker", uk = "Трекер" },
    desc = { en = "OSM map with GPS module coordinates (NMEA over UART); tiles are cached", uk = "Мапа OSM з координатами GPS-модуля (NMEA через UART); тайли кешуються" },
    author = "Андрій Ситников (drronnie85)",
    main = "tracker.lua",
    desktop = { "tracker.lua" },
    -- раніше лежав у /flash/lua: налаштування й стан переносяться
    migrate = { "/flash/lua/tracker/tracker.lua" },
}
