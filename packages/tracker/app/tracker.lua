-- @name    Tracker
-- @desc    OSM map with GPS coordinates; tap, A or Start goes to them (connection: GPS app); tiles are cached
-- @author  Андрій Ситников (drronnie85)
-- @version 2.4
-- @icon    gps
-- @config  tiles text "Tile server" default=https://a.tile.openstreetmap.org/%s.png help="Tile URL; %s is z/x/y"
-- @requires screen wifi
-- @permission net "Download the map"
-- @permission location "Show where you are on the map"
nilka.need_gui() -- графічний: з оболонки — помилка
--[[

    Керування:
        Стрілки, палець   - переміщення
        C, D, енкодер     - маштабування
        Start, A, дотик   - перейти на координати з GPS (при наявності)
        B, ривок кільцем ліворуч - вихід (праворуч — як A)
    Стан (координати, масштаб) — state, тайли — fs.data_dir()/tiles (/home/nilka/appdata/usr/apps/tracker/...)
--]]

lilka.show_fps = true
lilka.show_ram = true
nilka.fullscreen = true -- без статусбару (до першого display.*: розміри екрана читає modules/tracker)
if screensaver then screensaver.inhibit(true) end -- на карту дивляться, не торкаючись: екран не гасити (у Keira такого немає)

-- Імена модулів — як файли (LittleFS розрізняє регістр)
local GPS = require("gps") -- пакет gps: приймач читає його сервіс, тут — лише готовий стан
Tracker = require("modules.tracker")

tracker = nil

function lilka.init()
    state = state or {
        latitude = 50.44953,
        longitude = 30.52537,
        zoom = 13,
    }
    
    tracker = Tracker:new({
        gps = GPS,
        zoom = math.clamp(state.zoom or 13, 0, 19), -- старий стан міг лишитись із 20
        latitude = state.latitude,
        longitude = state.longitude,
        inited = state.latitude ~= nil and state.longitude ~= nil
    })
end

function lilka.update(delta)
    tracker:update(delta)
    
    state.latitude = tracker.latitude
    state.longitude = tracker.longitude
    state.zoom = tracker.zoom

    if controller.get_state().b.pressed then
        util.exit()
    end
end

function lilka.draw()
    tracker:draw()
end