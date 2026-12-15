-- Пакет nilka: Tracker. Типове встановлення: app/ -> /usr/apps/tracker, ярлик на робочому столі.
return {
    name = "tracker",
    version = "1.9",
    requires = { "screen", "wifi" },
    title = { en = "Tracker", uk = "Трекер" },
    desc = { en = "OSM map with GPS module coordinates (NMEA over UART); tiles are cached", uk = "Мапа OSM з координатами GPS-модуля (NMEA через UART); тайли кешуються" },
    author = "Андрій Ситников (drronnie85)",
    main = "tracker.lua",
    desktop = { "tracker.lua" },
}
