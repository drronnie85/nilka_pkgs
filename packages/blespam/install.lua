-- Пакет nilka: BLE Spam Detector + Gen. app/ -> /usr/apps/blespam (два застосунки, обидва ярлики).
-- Детектор — суто захисний; генератор (передавач) — лише щоб перевіряти детектор, передає через вбудований BLE.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("blespam.lua"))
    assert(pkg.desktop("spamgen.lua"))
end

return {
    name = "blespam",
    version = "1.0",
    title = { en = "BLE Spam Detector", uk = "Детектор BLE-спаму" },
    desc = { en = "Detects BLE pairing-popup spam (Sour Apple, Fast Pair, Swift Pair, Samsung); includes a test generator",
             uk = "Виявляє спам BLE-спливайок сполучення (Sour Apple, Fast Pair, Swift Pair, Samsung); є тестовий генератор" },
    requires = { "screen", "ble" },
    author = "nilka",
    main = "blespam.lua",
    install = files,
    upgrade = files,
}
