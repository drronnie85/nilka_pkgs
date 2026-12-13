-- Пакет nilka: Climate. Типове встановлення: app/ -> /home/apps/climate, ярлик на робочому столі.
return {
    name = "climate",
    version = "1.2",
    title = { en = "Climate", uk = "Клімат" },
    desc = { en = "Home Assistant air conditioners over MQTT", uk = "Кондиціонери Home Assistant через MQTT" },
    author = "nilka",
    main = "climate.lua",
    desktop = { "climate.lua" },
    -- раніше лежав у /flash/lua: налаштування й стан переносяться
    migrate = { "/flash/lua/climate/climate.lua" },
}
