-- Пакет nilka: Air alert. app/ -> /usr/apps/airalert, ярлик, сервіс airalert (той самий скрипт з --service),
-- віджет статусбару airalert (app/applet.lua; Параметри -> Екран і звук -> Статусбар, спершу в «Вимкнено»).
return {
    name = "airalert",
    version = "1.5",
    requires = { "wifi" },
    title = { en = "Air alert", uk = "Тривога" },
    desc = { en = "Air raid alerts in Ukraine: voice messages for the chosen region (siren.pp.ua)",
             uk = "Повітряна тривога: голосові повідомлення для вибраної області (siren.pp.ua)" },
    author = "nilka",
    main = "airalert.lua",
    folder = "Tools", -- тека на робочому столі
    desktop = { "airalert.lua" },
    applets = { "applet.lua" },
    services = { { name = "airalert", script = "airalert.lua", args = "--service", restart = "always",
                   user = "nilka", screen = true } },
}
