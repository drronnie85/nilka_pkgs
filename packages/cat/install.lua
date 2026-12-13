-- Пакет nilka: Drummer Cat. Типове встановлення: app/ -> /home/apps/cat, ярлик на робочому столі.
return {
    name = "cat",
    version = "1.0",
    title = { en = "Drummer Cat", uk = "Кіт-барабанщик" },
    desc = { en = "The cat taps along with your presses", uk = "Кіт б'є лапами під твої натискання" },
    author = "nilka",
    main = "cat.lua",
    desktop = { "cat.lua" },
    -- раніше лежав у /flash/lua: налаштування й стан переносяться
    migrate = { "/flash/lua/cat/cat.lua" },
}
