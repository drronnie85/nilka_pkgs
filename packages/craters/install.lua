-- Пакет nilka: Craters. Типове встановлення: app/ -> /home/apps/craters, ярлик на робочому столі.
return {
    name = "craters",
    version = "1.1",
    title = { en = "Craters", uk = "Кратери" },
    desc = { en = "OSM map: tap to blow it up, the crater stays forever", uk = "Карта OSM, тап — вибух, а на місці лишається кратер назавжди" },
    author = "nilka",
    main = "craters.lua",
    desktop = { "craters.lua" },
    -- раніше лежав у /flash/lua: налаштування й стан переносяться
    migrate = { "/flash/lua/craters/craters.lua" },
}
