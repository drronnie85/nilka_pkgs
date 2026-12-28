-- @name    Tracker
-- @desc    OSM map with GPS coordinates; tap, A or Start goes to them (connection: GPS app); tiles are cached
-- @author  Андрій Ситников (drronnie85)
-- @version 3.1
-- @icon    gps
-- @config  tiles text "Tile server" default=https://a.tile.openstreetmap.org/%s.png help="Tile URL; %s is z/x/y"
-- @requires screen wifi
-- @permission net "Download the map"
-- @permission gps "Show where you are on the map"
nilka.need_gui() -- графічний: з оболонки — помилка
-- Стрілки, палець — рух; C / D, енкодер, + / - — масштаб; Start, A, дотик — на координати GPS; B, Esc, ривок кільцем ліворуч — вихід.
-- Де ми — state; тайли — fs.cache_dir()/tiles
nilka.fullscreen = true -- без статусбару (до першого display.*: розміри екрана читає modules/tracker)
if screensaver then screensaver.inhibit(true) end -- на карту дивляться, не торкаючись: екран не гасити
state = state or {}

local tracker

function nilka.init()
    tracker = require("modules.tracker"):new(state)
end

function nilka.update(dt)
    tracker:update(dt)
end

function nilka.draw()
    tracker:draw()
end
