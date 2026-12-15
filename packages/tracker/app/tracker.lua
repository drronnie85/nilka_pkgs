-- @name    Tracker
-- @desc    OSM map with GPS module coordinates (NMEA over UART); tiles are cached
-- @author  Андрій Ситников (drronnie85)
-- @version 1.8
-- @icon    gps
-- @config  baud select "GPS baud rate" default=9600 options=4800,9600,19200,38400,57600,115200 help="UART speed of the GPS module (BN-220: 9600)"
-- @config  tiles text "Tile server" default=https://a.tile.openstreetmap.org/%s.png help="Tile URL; %s is z/x/y"
-- @requires screen wifi
nilka.need_gui() -- графічний: з оболонки — помилка
--[[

    Керування:
        Стрілки - переміщення
        C, D    - маштабування
        B       - вихід
        Start   - перейти на координати з GPS (при наявності)
    Стан (координати, масштаб) — state, тайли — fs.data_dir()/tiles (/home/nilka/appdata/usr/apps/tracker/...)
--]]

lilka.show_fps = true
lilka.show_ram = true
nilka.fullscreen = true -- без статусбару (до першого display.*: розміри екрана читає modules/tracker)

-- Імена модулів — як файли (LittleFS розрізняє регістр)
GPS = require("libs.gps")
Tracker = require("modules.tracker")

tracker = nil

function lilka.init()
    state = state or {
        latitude = 50.44953,
        longitude = 30.52537,
        zoom = 13,
    }
    
    tracker = Tracker:new({
        gps = GPS:new(),
        zoom = math.clamp(state.zoom or 13, 10, 19), -- старий стан міг лишитись із 20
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