-- Пакет nilka: Remotes (пульти 433 МГц). app/ -> /usr/apps/rf433 (застосунок + ярлик), lib/cc1101.lua -> /usr/lib
-- (require("cc1101") для будь-якої програми). Потрібен модуль розширення з кепом Hydra RF (CC1101).
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
    assert(pkg.desktop("rf433.lua"))
end

return {
    name = "rf433",
    version = "1.1",
    title = { en = "Remotes", uk = "Пульти" },
    desc = { en = "Record, replay and manage 433 MHz OOK remotes (CC1101 on the extension module)",
             uk = "Запис, відтворення й керування пультами 433 МГц (CC1101 на модулі розширення)" },
    requires = { "ext" },
    author = "nilka",
    main = "rf433.lua",
    install = files,
    upgrade = files,
}
