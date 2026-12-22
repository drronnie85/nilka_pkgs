-- Пакет nilka: blelib — спільна бібліотека BLE для blespam/blespamgen.
-- lib/ble/adv.lua -> /usr/lib/ble/adv.lua (require("ble.adv")) — розбір AD-структур і класифікація;
-- lib/ble/spam.lua -> /usr/lib/ble/spam.lua (require("ble.spam")) — відбитки спаму сполучення (каталог за Bruce FW).
-- Ярлика немає: це бібліотека.
local function files(pkg)
    assert(pkg.copy("lib", pkg.dirs().lib))
end

return {
    name = "blelib",
    version = "1.0",
    title = { en = "BLE library", uk = "Бібліотека BLE" },
    desc = { en = "Shared BLE library: advert parser/classifier and pairing-spam fingerprint catalog (Bruce FW)",
             uk = "Спільна бібліотека BLE: розбір реклами й каталог відбитків спаму сполучення (за Bruce FW)" },
    requires = { "ble" },
    author = "nilka",
    install = files,
    upgrade = files,
}
