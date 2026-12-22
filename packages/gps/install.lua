-- Пакет nilka: GPS. Сервіс gps читає приймач (app/ -> /usr/apps/gps), lib/gps.lua -> /usr/lib — require("gps") для всіх
-- програм, app/applet.lua — віджет статусбару gps (сам стає праворуч, перед значком модуля розширення).
local function place_widget(on)
    if not statusbar or not statusbar.layout then return end -- плата без екрана
    local l = statusbar.layout()
    for _, side in ipairs { "left", "center", "right" } do
        for i = #l[side], 1, -1 do
            if l[side][i] == "gps" then
                if on then return end
                table.remove(l[side], i)
            end
        end
    end
    if on then
        local at = 1
        for i, id in ipairs(l.right) do
            if id == "extension" then at = i end
        end
        table.insert(l.right, at, "gps")
    end
    statusbar.set_layout(l)
end

local function files(pkg)
    assert(pkg.copy("app"))
    assert(pkg.copy("lib", pkg.dirs().lib))
    assert(pkg.applet("applet.lua", "gps"))
    assert(pkg.desktop("gps.lua"))
    assert(pkg.service("gps", "gps.lua", { args = "--service", restart = "always", user = "nilka",
        desc = "GPS receiver" }))
end

return {
    name = "gps",
    version = "1.5",
    title = { en = "GPS", uk = "GPS" },
    desc = { en = "GPS receiver (NMEA, UBX): service with data for all apps, status bar widget",
             uk = "GPS-приймач (NMEA, UBX): сервіс з даними для всіх застосунків, віджет статусбару" },
    requires = { "ext" },
    author = "nilka",
    main = "gps.lua",
    folder = "Tools", -- тека на робочому столі
    install = function(pkg)
        files(pkg)
        place_widget(true)
    end,
    upgrade = files, -- розкладку статусбару не чіпаємо: віджет могли перенести або вимкнути
    remove = function() place_widget(false) end,
}
