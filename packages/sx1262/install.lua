-- Пакет nilka: sx1262 — бібліотека радіо LoRa SX1262. lib/sx1262.lua -> /usr/lib (require("sx1262")),
-- app/sx1262.lua -> /usr/apps/sx1262: налаштування пінів (@config) і перевірка чипа. Ярлика на столі немає: це бібліотека.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
end

return {
    name = "sx1262",
    version = "1.0",
    title = { en = "SX1262", uk = "SX1262" },
    desc = { en = "SX1262 LoRa radio library with pin settings; board pins (T-Deck) or extension module",
             uk = "Бібліотека радіо LoRa SX1262 з налаштуванням пінів; піни плати (T-Deck) або модуль розширення" },
    requires = { "ext" },
    author = "nilka",
    main = "sx1262.lua",
    install = files,
    upgrade = files,
}
