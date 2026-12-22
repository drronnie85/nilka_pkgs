-- Пакет nilka: BLE Spam Detector. app/ -> /usr/apps/blespam, ярлик на робочому столі.
-- Суто захисний: ловить радіосигнатуру спаму сполучення (багато адрес з одним відбитком). Відбитки — у blelib.
-- Передавач для перевірки — окремий пакет blespamgen.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("blespam.lua"))
end

return {
    name = "blespam",
    version = "2.0",
    title = { en = "BLE Spam Detector", uk = "Детектор BLE-спаму" },
    desc = { en = "Detects BLE pairing-popup spam (Apple, Fast Pair, Swift Pair, Samsung, iBeacon) by its over-the-air signature",
             uk = "Виявляє спам BLE-спливайок сполучення (Apple, Fast Pair, Swift Pair, Samsung, iBeacon) за радіосигнатурою" },
    requires = { "screen", "ble" },
    depends = { "blelib>=1.0" },
    author = "nilka",
    main = "blespam.lua",
    folder = "Radio", -- тека на робочому столі
    install = files,
    upgrade = files,
}
