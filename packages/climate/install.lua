-- Пакет nilka: Climate. Типове встановлення: app/ -> /home/apps/climate, ярлик на робочому столі.
return {
    name = "climate",
    version = "1.3",
    requires = { "screen", "wifi" },
    title = { en = "Climate", uk = "Клімат" },
    desc = { en = "Home Assistant air conditioners over MQTT", uk = "Кондиціонери Home Assistant через MQTT" },
    author = "nilka",
    main = "climate.lua",
    desktop = { "climate.lua" },
}
