-- Пакет nilka: Drummer Cat. Типове встановлення: app/ -> /usr/apps/cat, ярлик на робочому столі.
return {
    name = "cat",
    version = "1.5",
    requires = { "screen" },
    title = { en = "Drummer Cat", uk = "Кіт-барабанщик" },
    desc = { en = "The cat taps along with your presses", uk = "Кіт б'є лапами під твої натискання" },
    author = "nilka",
    main = "cat.lua",
    folder = "Games", -- тека на робочому столі
    desktop = { "cat.lua" },
}
