-- Пакет nilka: BLE Spam Gen — передавач для перевірки детектора blespam. app/ -> /usr/apps/blespamgen, ярлик.
-- Передає відбитки спаму сполучення (каталог Bruce FW з blelib), крутячи MAC. Реклама НЕсполучна: телефони не чіпає,
-- це стенд для детектора на другому пристрої nilka.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("blespamgen.lua"))
end

return {
    name = "blespamgen",
    version = "1.0",
    title = { en = "BLE Spam Gen", uk = "Генератор BLE-спаму" },
    desc = { en = "Transmitter to test the BLE spam detector (Bruce FW fingerprint catalog, rotating MAC, non-connectable)",
             uk = "Передавач для перевірки детектора BLE-спаму (каталог відбитків Bruce FW, ротація MAC, несполучний)" },
    requires = { "screen", "ble" },
    depends = { "blelib>=1.0" },
    author = "nilka",
    main = "blespamgen.lua",
    folder = "Radio", -- тека на робочому столі
    install = files,
    upgrade = files,
}
