-- Пакет nilka: Meshtastic. app/ -> /usr/apps/meshtastic: застосунок і сервіс (той самий скрипт, --service). Радіо й піни —
-- пакет sx1262. Сервіс спершу вимкнений: він сам виходить в ефір, тож вмикають його з застосунку, вибравши регіон.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("meshtastic.lua"))
    assert(pkg.service("meshtastic", "meshtastic.lua", { args = "--service", restart = "always", user = "nilka",
        screen = true, enabled = false, desc = "Meshtastic LoRa messenger" }))
end

return {
    name = "meshtastic",
    version = "1.0",
    title = { en = "Meshtastic", uk = "Meshtastic" },
    desc = { en = "Meshtastic messenger over LoRa (SX1262): channels and direct messages, no internet needed",
             uk = "Месенджер Meshtastic через LoRa (SX1262): канали й особисті повідомлення, без інтернету" },
    requires = { "ext" },
    depends = { "sx1262>=1.0" },
    author = "nilka",
    main = "meshtastic.lua",
    install = files,
    upgrade = files,
}
