-- Пакет nilka: Craters. Типове встановлення: app/ -> /usr/apps/craters, ярлик на робочому столі.
return {
    name = "craters",
    version = "1.10",
    requires = { "screen", "wifi" },
    title = { en = "Craters", uk = "Кратери" },
    desc = { en = "OSM map: tap to blow it up, the crater stays forever", uk = "Карта OSM, тап — вибух, а на місці лишається кратер назавжди" },
    author = "nilka",
    main = "craters.lua",
    folder = "Games", -- тека на робочому столі
    desktop = { "craters.lua" },
}
