-- Пакет nilka: ha — пульт для Home Assistant. app/ -> /usr/apps/ha, ярлик на робочому столі.
return {
    name = "ha",
    version = "1.0",
    title = { en = "Home Assistant", uk = "Home Assistant" },
    desc = { en = "Lights, switches, climate, covers, media and scenes of your Home Assistant, by room",
             uk = "Світло, вимикачі, клімат, штори, плеєри та сцени вашого Home Assistant — за кімнатами" },
    requires = { "screen", "wifi" },
    author = "nilka",
    main = "ha.lua",
    desktop = { "ha.lua" },
}
