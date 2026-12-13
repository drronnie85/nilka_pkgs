-- @name    Tracker
-- @desc    OSM map with GPS module coordinates (NMEA over UART); tiles are cached
-- @author  Андрій Ситников (drronnie85)
-- @version 1.3
-- @icon    gps
-- @config  baud select "GPS baud rate" default=9600 options=4800,9600,19200,38400,57600,115200 help="UART speed of the GPS module (BN-220: 9600)"
-- @config  source select "GPS port" default=auto options=auto,serial,ext help="auto: board UART if there is one, otherwise the extension module"
-- @config  ext_rx number "Module RX pin" default=20 min=0 max=48 help="Extension module pin wired to the GPS TX (C3 SuperMini: 20)"
-- @config  ext_tx number "Module TX pin" default=21 min=0 max=48 help="Extension module pin wired to the GPS RX (C3 SuperMini: 21)"
-- @config  tiles text "Tile server" default=https://a.tile.openstreetmap.org/%s.png help="Tile URL; %s is z/x/y"
--[[
    Керування:
        Стрілки - переміщення
        C, D    - маштабування
        B       - вихід
        Start   - перейти на координати з GPS (при наявності)
    Стан (координати, масштаб) — state, тайли — fs.data_dir()/tiles (/home/appdata/home/apps/tracker/...)
--]]

lilka.show_fps = true
lilka.show_ram = true
nilka.fullscreen = true -- без статусбару (до першого display.*: розміри екрана читає modules/tracker)

-- Імена модулів — як файли (LittleFS розрізняє регістр)
GPS = require("gps") -- пакет gps (залежність), він — на пакеті uart
Tracker = require("modules.tracker")

tracker = nil

function lilka.init()
    state = state or {
        latitude = 50.44953,
        longitude = 30.52537,
        zoom = 13,
    }
    
    tracker = Tracker:new({
        gps = GPS:new{
            baud = tonumber(config and config.baud) or 9600, -- у Keira config немає
            source = config and config.source or "auto",
            rx = config and tonumber(config.ext_rx), tx = config and tonumber(config.ext_tx),
        },
        zoom = state.zoom,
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