-- Пакет nilka: ir — інфрачервоні пульти. lib/ir.lua -> /usr/lib (require("ir")), app/ -> /usr/apps/ir: застосунок «ІЧ-пульт»,
-- у його ж налаштуваннях — піни передавача й приймача для всіх, хто користується бібліотекою.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
    assert(pkg.desktop("remote.lua"))
end

return {
    name = "ir",
    version = "1.2",
    title = { en = "IR Remote", uk = "ІЧ-пульт" },
    desc = { en = "Infrared remotes: TV buttons on the screen, Flipper-IRDB .ir files, learning (needs a receiver); board pins or the extension module",
             uk = "Інфрачервоні пульти: кнопки телевізора на екрані, файли .ir з Flipper-IRDB, запис із пульта (треба приймач); піни плати або модуль" },
    requires = { "screen", "ext" },
    author = "nilka",
    main = "remote.lua",
    install = files,
    upgrade = files,
}
