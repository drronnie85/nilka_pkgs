-- Пакет nilka: 2.4 GHz (аналізатор спектра на nRF24L01+). app/ -> /usr/apps/nrf24 (застосунок + ярлик),
-- lib/nrf24.lua -> /usr/lib (require("nrf24") для будь-якої програми). Потрібен модуль розширення з nRF24L01+ по SPI.
local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
    assert(pkg.desktop("spectrum.lua"))
end

return {
    name = "nrf24",
    version = "1.0",
    title = { en = "2.4 GHz", uk = "2.4 ГГц" },
    desc = { en = "2.4 GHz spectrum analyzer on an nRF24L01+ (extension module)",
             uk = "Аналізатор спектра 2.4 ГГц на nRF24L01+ (модуль розширення)" },
    requires = { "ext" },
    author = "nilka",
    main = "spectrum.lua",
    install = files,
    upgrade = files,
}
