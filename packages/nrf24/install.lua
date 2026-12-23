-- Пакет nilka: nrf24 — бібліотека радіо nRF24L01+. lib/nrf24.lua -> /usr/lib (require("nrf24")),
-- app/nrf24.lua -> /usr/apps/nrf24: налаштування пінів (@config; Пакети -> nrf24 -> Налаштування) і перевірка чипа.
-- Ярлика на робочому столі немає: це бібліотека, а не застосунок.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
end

return {
    name = "nrf24",
    version = "1.2",
    title = { en = "nRF24", uk = "nRF24" },
    desc = { en = "nRF24L01+ 2.4 GHz radio library (channel power scan) with pin settings; extension module or board pins",
             uk = "Бібліотека радіо nRF24L01+ 2.4 ГГц (потужність по каналах) з налаштуванням пінів; модуль розширення або піни плати" },
    requires = { "ext" },
    author = "nilka",
    main = "nrf24.lua",
    install = files,
    upgrade = files,
}
