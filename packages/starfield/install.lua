-- Пакет nilka: Starfield — живі шпалери (Settings -> Екран -> Шпалери -> Lua). app/ -> /usr/apps/starfield, без ярлика.
return {
    name = "starfield",
    version = "1.0",
    requires = { "screen" },
    title = { en = "Starfield", uk = "Зоряне небо" },
    desc = { en = "Live wallpaper: a swirling flight through the stars", uk = "Живі шпалери: політ крізь зорі" },
    author = "nilka",
    main = "starfield.lua",
}
