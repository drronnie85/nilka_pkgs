-- Пакет nilka: BLE Scanner (пристрої навколо й детектор трекерів). app/ -> /usr/apps/blescan (застосунок + ярлик).
-- Радіо — вбудований Bluetooth LE (Lua ble.*), нічого докуповувати не треба.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("blescan.lua"))
end

return {
    name = "blescan",
    version = "1.1",
    title = { en = "BLE Scanner", uk = "BLE-сканер" },
    desc = { en = "Bluetooth LE devices around you and a tracker detector (AirTag, SmartTag, Tile, Chipolo, Google Find Hub)",
             uk = "Bluetooth LE-пристрої навколо й детектор трекерів (AirTag, SmartTag, Tile, Chipolo, Google Find Hub)" },
    requires = { "screen", "ble" },
    author = "nilka",
    main = "blescan.lua",
    folder = "Radio", -- тека на робочому столі
    install = files,
    upgrade = files,
}
