-- Пакет nilka: Spectrum (аналізатор спектра 2.4 ГГц). app/ -> /usr/apps/spectrum (застосунок + ярлик). Радіо —
-- пакет nrf24 (бібліотека й піни), ставиться залежністю.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.desktop("spectrum.lua"))
end

return {
    name = "spectrum",
    version = "1.1",
    title = { en = "Spectrum", uk = "Спектр 2.4 ГГц" },
    desc = { en = "2.4 GHz spectrum analyzer on an nRF24L01+: WiFi, BLE and other traffic by channel",
             uk = "Аналізатор спектра 2.4 ГГц на nRF24L01+: WiFi, BLE та інший трафік по каналах" },
    requires = { "ext", "screen" },
    depends = { "nrf24>=1.1" },
    author = "nilka",
    main = "spectrum.lua",
    folder = "Radio", -- тека на робочому столі
    install = files,
    upgrade = files,
}
