-- Пакет nilka: Climate. Типове встановлення: app/ -> /usr/apps/climate, ярлик на робочому столі.
return {
    name = "climate",
    version = "1.6",
    requires = { "screen", "wifi" },
    title = { en = "Climate", uk = "Клімат" },
    desc = { en = "Home Assistant air conditioners over MQTT", uk = "Кондиціонери Home Assistant через MQTT" },
    author = "nilka",
    main = "climate.lua",
    folder = "Tools", -- тека на робочому столі
    desktop = { "climate.lua" },
}
