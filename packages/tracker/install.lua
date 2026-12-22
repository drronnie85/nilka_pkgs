-- Пакет nilka: Tracker. Типове встановлення: app/ -> /usr/apps/tracker, ярлик на робочому столі.
return {
    name = "tracker",
    version = "2.5",
    requires = { "screen", "wifi" },
    depends = { "gps>=1.0" },
    title = { en = "Tracker", uk = "Трекер" },
    desc = { en = "OSM map with GPS coordinates; tap, A or Start goes to them (connection: GPS app); tiles are cached", uk = "Мапа OSM з координатами GPS: дотик, A або Start — перейти на них (підключення — застосунок «GPS»); тайли кешуються" },
    author = "Андрій Ситников (drronnie85)",
    main = "tracker.lua",
    folder = "Tools", -- тека на робочому столі
    desktop = { "tracker.lua" },
}
