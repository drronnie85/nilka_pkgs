-- Пакет nilka: cc1101 — бібліотека радіо CC1101. lib/cc1101.lua -> /usr/lib (require("cc1101")),
-- app/cc1101.lua -> /usr/apps/cc1101: налаштування пінів (@config; Пакети -> cc1101 -> Налаштування) і перевірка чипа.
-- Ярлика на робочому столі немає: це бібліотека, а не застосунок.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
end

return {
    name = "cc1101",
    version = "1.0",
    title = { en = "CC1101", uk = "CC1101" },
    desc = { en = "CC1101 sub-GHz radio library (OOK record/replay) with pin settings; extension module or board pins",
             uk = "Бібліотека радіо CC1101 (запис/відтворення OOK) з налаштуванням пінів; модуль розширення або піни плати" },
    requires = { "ext" },
    author = "nilka",
    main = "cc1101.lua",
    install = files,
    upgrade = files,
}
