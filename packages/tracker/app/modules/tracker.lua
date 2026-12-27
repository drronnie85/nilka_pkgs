-- Мапа OSM. Де ми — у цілих пікселях найдрібнішого масштабу (MAX): float тут 32-бітний, і градусів на такий зсув не стало б
local MAX, SIZE = 19, 256
local WORLD = SIZE << MAX -- ширина світу
local W, H = display.width, display.height
local CX, CY = W // 2, H // 2
local ROUND = display.round -- круглий екран: написи по дузі
local FONT = H < 200 and 14 or 20
local LINE = FONT + 4
local DIR = fs.cache_dir() .. "/tiles/%s.png"
local URL = config and config.tiles ~= "" and config.tiles or "https://a.tile.openstreetmap.org/%s.png"
local PAN = 80 -- px/с кнопками
local AHEAD = 60 -- px навколо екрана, які завантажуємо заразом
local WHITE, BLACK, RED, GREEN, YELLOW, GRAY = 0xFFFFFF, 0, 0xFF0000, 0x00FF00, 0xFFFF00, 0xA0A0A0

local T = {}
T.__index = T

local function to_px(lat, lon)
    local half, y = WORLD // 2, math.log(math.tan(math.pi / 4 + math.rad(lat) / 2)) / math.pi
    return half + math.floor(lon / 180 * half), half - math.floor(y * half)
end

local function to_deg(x, y)
    local half = WORLD // 2
    return math.deg(2 * math.atan(math.exp((half - y) / half * math.pi)) - math.pi / 2), (x - half) / half * 180
end

function T:new(state)
    if not state.x then state.x, state.y = to_px(50.44953, 30.52537) end
    state.zoom = state.zoom or 13
    local o = setmetatable({at = state, missing = {}, zoom_at = -10, ask_at = 0}, T)
    o:find_gps()
    return o
end

-- Бібліотека gps потрібна, лише коли сервіс працює
function T:find_gps()
    local i = not self.gps and service.info("gps")
    if i and (i.running or i.denied) then self.gps = require("gps") end
    return self.gps
end

function T:move(dx, dy) -- px екрана
    local a, k = self.at, MAX - self.at.zoom
    a.x = (a.x + (dx << k)) % WORLD
    a.y = math.max(0, math.min(WORLD - 1, a.y + (dy << k)))
end

function T:go_gps()
    local gps = self:find_gps()
    local g = gps and gps.read()
    if g and g.lat then
        self.at.x, self.at.y = to_px(g.lat, g.lon)
    else
        ui.notify("GPS: " .. (gps and gps.text() or _("Service is off")))
    end
end

function T:update(dt)
    local s, a = controller.get_state(), self.at
    if s.b.just_pressed then util.exit() end
    if s.start.just_pressed or s.activate then
        self:go_gps()
        self.finger = nil
        return
    end
    local z = (s.c.just_pressed and 1 or 0) - (s.d.just_pressed and 1 or 0) + (s.rotate or 0)
    if z ~= 0 then
        a.zoom, self.zoom_at = math.max(0, math.min(MAX, a.zoom + z)), util.time()
    end
    local step = math.max(1, math.floor(PAN * math.min(dt, 0.25)))
    local function on(k) return (s[k].pressed or s[k].just_pressed) and step or 0 end
    self:move(on("right") - on("left"), on("down") - on("up"))
    -- Палець веде карту 1:1
    local t, was = s.touch, self.finger
    self.finger = t and t.pressed and z == 0 and {x = t.x, y = t.y} or nil
    if self.finger and was then self:move(was.x - t.x, was.y - t.y) end

    local left, err = http.downloading()
    self.left, self.err = left, err or self.err
    -- Чого бракує, довантажує система: як — справа плати (http.download)
    if self.missing[1] and not self.loading and util.time() > self.ask_at and (self.left == 0 or self.asked ~= self.missing) then
        self.asked, self.ask_at = self.missing, util.time() + 0.5
        local ok, err = http.download{url = URL, image = DIR, names = self:tiles(AHEAD), title = _("Tracker")}
        self.err = not ok and err ~= "busy" and err or nil
    end
end

-- Назви "z/x/y" тайлів, видимих (і до m px за краєм), від центру; fn(назва, x, y) — замість списку. Карта замкнена по довготі
function T:tiles(m, fn)
    local k = MAX - self.at.zoom
    local x, y, n = self.at.x >> k, self.at.y >> k, 1 << self.at.zoom
    local list = {}
    for ty = math.max(0, (y - CY - m) // SIZE), math.min(n - 1, (y + CY + m - 1) // SIZE) do
        for tx = (x - CX - m) // SIZE, (x + CX + m - 1) // SIZE do
            local px, py = tx * SIZE - x, ty * SIZE - y
            list[#list + 1] = {string.format("%d/%d/%d", self.at.zoom, tx % n, ty), px + CX, py + CY, math.abs(px + 128) + math.abs(py + 128)}
        end
    end
    table.sort(list, function(a, b) return a[4] < b[4] end)
    for i, t in ipairs(list) do list[i] = fn and fn(t[1], t[2], t[3]) or t[1] end
    return list
end

local function label(s, x, y, color)
    local w = display.text_size(s, FONT)
    display.fill_rect(x - w // 2 - 6, y - LINE // 2, w + 12, LINE, BLACK, 6, 150)
    display.text(s, x, y - FONT // 2 - 1, color, FONT, "center")
end

-- Рядок угорі чи внизу екрана
local function edge(s, top, color)
    if not ROUND then return label(s, CX, top and LINE // 2 or H - LINE // 2, color) end
    local r, a = CX - 13, top and 270 or 90
    local half = math.deg(display.text_size(s, FONT) / r) / 2 + 1
    display.arc(CX, CY, r + LINE / 2, a - half, a + half, BLACK, LINE, 150, true)
    display.text_arc(s, CX, CY, r, a, color, FONT)
end

local function cross(x, y, color)
    local r = FONT // 2
    display.line(x - r, y, x + r, y, color)
    display.line(x, y - r, x, y + r, color)
end

function T:draw()
    local a, gps, note, bright = self.at, self.gps, nil, false
    if gps then
        local lat, lon = gps.position()
        note, bright = lat and string.format("%.5f  %.5f  %d", lat, lon, gps.read().sats or 0) or "GPS: " .. gps.text(), lat
    end
    local zooming = util.time() - self.zoom_at < 5
    local sign = string.format("%d %d %d %d %s %s %s", a.x, a.y, a.zoom, self.left or 0, note, self.err, zooming)
    if sign == self.drawn and not self.loading then return end -- на екрані лишається попередній кадр
    self.drawn, self.loading, self.missing = sign, false, {}

    display.clear(BLACK)
    self:tiles(0, function(name, x, y)
        local ok, why = display.image_file(DIR:format(name), x, y)
        if why == "loading" then self.loading = true end
        if why == "damaged" then
            fs.remove(DIR:format(name))
            self.ask_at = util.time() + 10
        end
        if why == "damaged" or why == "missing" then self.missing[#self.missing + 1] = name end
    end)

    local g = gps and gps.read()
    if g and g.lat then -- на дрібному масштабі світ повторюється: позначка — на найближчій копії
        local x, y = to_px(g.lat, g.lon)
        local k = MAX - a.zoom
        cross(CX + (((x - a.x + WORLD // 2) % WORLD - WORLD // 2) >> k), CY + ((y - a.y) >> k), BLACK)
    end
    cross(CX, CY, RED)
    edge(string.format("%.5f  %.5f", to_deg(a.x, a.y)), true, WHITE)
    if note then edge(note, false, bright and YELLOW or GRAY) end
    if #self.missing > 0 then
        label("DL " .. #self.missing .. (self.err and "  " .. _(self.err) or ""), CX, H - (ROUND and 50 or note and LINE * 3 // 2 or LINE // 2), YELLOW)
    end
    if zooming then
        local x = W - (ROUND and 30 or 16)
        if a.zoom < MAX then label(tostring(a.zoom + 1), x, CY - LINE - 4, WHITE) end
        label(tostring(a.zoom), x, CY, GREEN)
        if a.zoom > 0 then label(tostring(a.zoom - 1), x, CY + LINE + 4, WHITE) end
    end
end

return T
