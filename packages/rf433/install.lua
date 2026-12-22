-- Пакет nilka: Remotes (пульти 433 МГц). app/ -> /usr/apps/rf433 (застосунок + ярлик). Радіо — пакет cc1101
-- (бібліотека й піни), ставиться залежністю.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("rf433.lua"))
end

return {
    name = "rf433",
    version = "2.1",
    title = { en = "Remotes", uk = "Пульти" },
    desc = { en = "Record, replay and manage 433 MHz OOK remotes (CC1101)",
             uk = "Запис, відтворення й керування пультами 433 МГц (CC1101)" },
    requires = { "ext" },
    depends = { "cc1101>=1.0" },
    author = "nilka",
    main = "rf433.lua",
    folder = "Radio", -- тека на робочому столі
    install = files,
    upgrade = files,
}
