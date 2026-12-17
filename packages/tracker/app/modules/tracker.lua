--[[
    Tracker
    Автор: Андрій Ситников (drronnie85)
--]]

TILE_WIDTH,     TILE_HEIGHT    = 256,              256
-- Кеш тайлів OSM — у папці кешу застосунку (nilka: /home/nilka/appdata/usr/apps/tracker/cache/tiles);
-- у Keira (нема fs.cache_dir) — /home/tracker/tiles від кореня SD
TILES_DIR = (fs and fs.cache_dir) and (fs.cache_dir() .. "/tiles") or "/home/tracker/tiles"
TILE_URL = (config and config.tiles ~= "" and config.tiles) or "https://a.tile.openstreetmap.org/%s.png"
SCREEN_WIDTH,   SCREEN_HEIGHT  = display.width,    display.height
CENTER_X,       CENTER_Y       = SCREEN_WIDTH / 2, SCREEN_HEIGHT / 2
FONT_WIDTH,     FONT_HEIGHT    = 10,               20
FONT_OFFSSET_X, FONT_OFFSSET_Y = 0,                -4
FONT_MARGIN_X,  FONT_MARGIN_Y  = 6,                2

BLACK = display.color565(0, 0, 0)
WHITE = display.color565(255, 255, 255)
RED = display.color565(255, 0, 0)
GREEN = display.color565(0, 255, 0)
YELLOW = display.color565(255, 255, 0)
GRAY = display.color565(160, 160, 160)

ROUND = display.round           -- круглий екран (Knob): написи по дузі
TEXT_SIZE = 20
TEXT_ARC_R = SCREEN_WIDTH / 2 - 13 -- радіус середини напису по дузі: під самим краєм
BACK_OPA = 150                     -- підкладка під написами: напівпрозора
BACK_RADIUS = 7
RETRY_AFTER = 10                -- с: повторити невдале завантаження тайлу

Tracker = {
    gps = nil,
    latitude = nil,
    longitude = nil,

    zoom = nil,
    zoomChangedAt = nil,
    zoomMin = 0, -- увесь світ — один тайл
    zoomMax = 19, -- тайли OSM є до 19

    latDegPerPx = nil,
    lonDegPerPx = nil,
    positionBase = nil,
    positionGPS = { 
        tileX = nil,
        tileY = nil,
        offsetX = nil,
        offsetY = nil
    },
    positionManual = { 
        tileX = nil,
        tileY = nil,
        offsetX = nil,
        offsetY = nil
    },
    tiles = {},
    needed = {},   -- тайли поточного вигляду (ключ -> true)
    missing = {},  -- ключ -> true: файлу немає, чекає завантаження
    loaded = 0,    -- лічильник змін у tiles (для drawSign)
    failed = {},   -- ключ -> час невдалого завантаження
    lastTouch = nil,
}

-- Конвертація градусів у радіани
local function toRadians(degrees)
    return degrees * math.pi / 180
end

function latLonToTile(lat, lon, zoom)
    -- Обчислення X та Y координат тайлу
    local lat_rad = toRadians(lat)
    local n = 2 ^ zoom
    local tileX = math.floor((lon + 180) / 360 * n)
    local tileY = math.floor((1 - math.log(math.tan(lat_rad) + 1 / math.cos(lat_rad)) / math.pi) / 2 * n)

    -- Глобальні піксельні координати
    local pixelX = ((lon + 180) / 360 * n * TILE_WIDTH)
    local pixelY = ((1 - math.log(math.tan(lat_rad) + 1 / math.cos(lat_rad)) / math.pi) / 2 * n * TILE_HEIGHT)
    
    -- Обчислення зміщення в межах тайла
    local offsetX = math.floor(pixelX % TILE_WIDTH)
    local offsetY = math.floor(pixelY % TILE_HEIGHT)

    return { 
        tileX = tileX,
        tileY = tileY,
        offsetX = offsetX,
        offsetY = offsetY
    }
end

-- Ключ тайла "z/x/y": карта замкнена по довготі (x — по колу), за полюсами тайлів немає (nil)
local function tileKey(zoom, x, y)
    local n = math.floor(2 ^ zoom)
    if y < 0 or y >= n then return nil end
    return string.format("%d/%d/%d", zoom, x % n, y)
end

function degreesPerPixel(lat, zoom)
    -- Кількість тайлів
    local n = 2 ^ zoom
    -- Довгота на піксель
    local deg_lon_per_pixel = 360 / (n * TILE_WIDTH)
    -- Широта на піксель
    local lat_rad = toRadians(lat)
    local deg_lat_per_pixel = 360 / (n * TILE_HEIGHT) * math.cos(lat_rad)

    return deg_lon_per_pixel, deg_lat_per_pixel
end

function draw_text(text, x, y, color, background)
    if (color == nil) then
        color = WHITE
    end
    if (background == nil) then
        background = BLACK
    end

    local textWidth, textHeight = display.text_size(text, TEXT_SIZE)
    local left, top = x - textWidth / 2, y - textHeight / 2
    display.fill_rect(left - FONT_MARGIN_X, top - FONT_MARGIN_Y, textWidth + FONT_MARGIN_X * 2, textHeight + FONT_MARGIN_Y * 2, background, BACK_RADIUS, BACK_OPA)
    display.text(text, x, top, color, TEXT_SIZE, "center")
end

-- Напис по дузі біля краю круглого екрана: angle — кут середини (градуси, 0 — праворуч, за годинниковою;
-- -90 — угорі, 90 — унизу). Читається зліва направо; підкладка — напівпрозора дуга з круглими кінцями,
-- по центру на тому самому радіусі, що й рядок.
function draw_text_arc(text, angle, color, background, r)
    color = color or WHITE
    background = background or BLACK
    r = r or TEXT_ARC_R
    local width = display.text_size(text, TEXT_SIZE)
    local span = math.deg(width / r)
    local a0, a1 = angle - span / 2, angle + span / 2
    if a0 < 0 then a0, a1 = a0 + 360, a1 + 360 end -- LVGL: кути 0..360
    local thick = FONT_HEIGHT + FONT_MARGIN_Y * 2
    display.arc(CENTER_X, CENTER_Y, r + thick / 2, a0 - 1, a1 + 1, background, thick, BACK_OPA, true)
    display.text_arc(text, CENTER_X, CENTER_Y, r, angle, color, TEXT_SIZE)
end

function Tracker:new(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self
    return o
end

function Tracker:update(delta)
    if self.gps ~= nil then
        local fix = self.gps.read()
        if fix.lat ~= nil then -- остання відома точка лишається на карті й без сигналу
            self.positionGPS = latLonToTile(fix.lat, fix.lon, self.zoom)
        end
    end

    -- нові тайли: по одному за кадр, щоб між завантаженнями карта малювалась
    self:downloadNext()
    self:loadNext()

    if self.latitude ~= nil and self.longitude ~= nil then
        local keyboard = controller.get_state()

        -- Start, A або дотик: перейти на координати GPS, якщо вони є
        local go = keyboard.start.just_pressed or keyboard.activate
        if go and self.gps ~= nil and self.gps.read().lat == nil then
            ui.notify("GPS: " .. self.gps.text())
            go = false
        end
        if go and self.gps ~= nil then
            local fix = self.gps.read()
            self.latitude, self.longitude = fix.lat, fix.lon
            self.positionBase = nil
            self.lastTouch = nil
        else
            -- корегуємо zoom (d+, c-)
            local dir_zoom = 0
            if keyboard.c.just_pressed then
                dir_zoom = 1
            elseif keyboard.d.just_pressed then
                dir_zoom = -1
            elseif keyboard.rotate and keyboard.rotate ~= 0 then
                -- енкодер (Knob): за годинниковою — ближче
                dir_zoom = keyboard.rotate
            end
            if dir_zoom ~= 0 then
                self.zoomChangedAt = util.time()
                self.zoom = self.zoom + dir_zoom
                self.zoom = math.clamp(self.zoom, self.zoomMin, self.zoomMax)
                self.positionBase = nil
            end

            -- переміщення по карті (стрілки)
            local dir_lon = 0
            if keyboard.left.pressed then
                dir_lon = -1
            elseif keyboard.right.pressed then
                dir_lon = 1
            end

            local dir_lat = 0
            if keyboard.up.pressed then
                dir_lat = 1
            elseif keyboard.down.pressed then
                dir_lat = -1
            end

            if dir_lat ~= 0 and self.latDegPerPx ~= null then
                self.latitude = self.latitude + dir_lat * self.latDegPerPx * 20 * delta
                self.positionBase = nil
            end
            if dir_lon ~= 0 and self.lonDegPerPx ~= null then
                self.longitude = self.longitude + dir_lon * self.latDegPerPx * 20 * delta
                self.positionBase = nil
            end

            -- тач (Knob): карта їде за пальцем 1:1
            local touch = keyboard.touch
            if touch and touch.pressed and dir_zoom == 0 then
                if self.lastTouch ~= nil then
                    local dx, dy = touch.x - self.lastTouch.x, touch.y - self.lastTouch.y
                    if dx ~= 0 or dy ~= 0 then
                        local lonPerPx = 360 / (2 ^ self.zoom * TILE_WIDTH)
                        local latPerPx = lonPerPx * math.cos(toRadians(self.latitude))
                        self.longitude = self.longitude - dx * lonPerPx
                        self.latitude = math.clamp(self.latitude + dy * latPerPx, -85, 85)
                        self.positionBase = nil
                    end
                end
                self.lastTouch = { x = touch.x, y = touch.y }
            else
                self.lastTouch = nil
            end
        end

        if self.positionBase == nil then
            self.longitude = (self.longitude + 180) % 360 - 180
            self.latitude = math.clamp(self.latitude, -85, 85)
            self.positionManual = latLonToTile(self.latitude, self.longitude, self.zoom)
            self.latDegPerPx, self.lonDegPerPx = degreesPerPixel(self.latitude, self.zoom)
            self:calculateTiles()
        end
    end
end

function Tracker:calculateTiles()
    local firstTileX, firstTileY = self.positionManual.tileX, self.positionManual.tileY

    -- визначення X першого тайла і його позиції
    local firstTilePosX = CENTER_X - self.positionManual.offsetX
    while firstTilePosX > 0 do
        firstTilePosX = firstTilePosX - TILE_WIDTH
        firstTileX = firstTileX - 1
    end

    -- визначення Y першого тайла і його позиції
    local firstTilePosY = CENTER_Y - self.positionManual.offsetY
    while firstTilePosY > 0 do
        firstTilePosY = firstTilePosY - TILE_HEIGHT
        firstTileY = firstTileY - 1
    end
    self.positionBase = {
        tileX = firstTileX,
        tileY = firstTileY,
        offsetX = firstTilePosX,
        offsetY = firstTilePosY
    }

    -- визначення кількості тайлів по X
    local tilesX = 0
    while firstTilePosX < SCREEN_WIDTH do
        firstTilePosX = firstTilePosX + TILE_WIDTH
        tilesX = tilesX + 1
    end
    self.positionBase.tilesX = tilesX

    -- визначення кількості тайлів по Y
    local tilesY = 0
    while firstTilePosY < SCREEN_HEIGHT do
        firstTilePosY = firstTilePosY + TILE_HEIGHT
        tilesY = tilesY + 1
    end
    self.positionBase.tilesY = tilesY

    -- формування переліку потірбних тайлів
    local tiles = {}
    for x = 0, tilesX - 1 do
        for y = 0, tilesY - 1 do
            local key = tileKey(self.zoom, firstTileX + x, firstTileY + y)
            if key then tiles[key] = 1 end
        end
    end

    -- видалення зайвих тайлів
    for key, value in pairs(self.tiles) do
        if tiles[key] == nil then
            resources.delete(self.tiles[key])
            self.tiles[key] = nil
        end
    end
    
    self.needed = tiles -- самі тайли — loadNext
end

-- Тайл із картки: по одному за кадр, від центру (декодування — ~0.4 с), тож карта з'являється одразу й не завмирає
-- на всі тайли разом. Чого на картці немає — у чергу на завантаження (downloadNext)
function Tracker:loadNext()
    local best, bestDist = nil, nil
    for key in pairs(self.needed) do
        if self.tiles[key] == nil and not self.missing[key] then
            local dist = self:tileDistance(key)
            if bestDist == nil or dist < bestDist then
                best, bestDist = key, dist
            end
        end
    end
    if best == nil then
        return
    end
    local success, tile = pcall(resources.load_image, string.format("%s/%s.png", TILES_DIR, best), BLACK)
    if success then
        self.tiles[best] = tile
        self.loaded = self.loaded + 1
    else
        self.missing[best] = true
    end
end

-- Скільки тайлів поточного вигляду ще чекає завантаження
function Tracker:pendingCount()
    local n = 0
    for key in pairs(self.missing) do
        if self.needed[key] then
            n = n + 1
        end
    end
    return n
end

-- Відстань (px, у квадраті) від центру тайла до центру екрана
function Tracker:tileDistance(key)
    local _i, _, x, y = string.find(key, "%d+/(%d+)/(%d+)")
    local p = self.positionManual
    if x == nil or p.tileX == nil then
        return 0
    end
    local n = math.floor(2 ^ self.zoom)
    local tx = (tonumber(x) - p.tileX + n // 2) % n - n // 2 -- найближча копія: карта по колу
    local dx = tx * TILE_WIDTH + TILE_WIDTH / 2 - p.offsetX
    local dy = (tonumber(y) - p.tileY) * TILE_HEIGHT + TILE_HEIGHT / 2 - p.offsetY
    return dx * dx + dy * dy
end

-- Тайл завантажено (або ні): підхопити файл
function Tracker:tileDownloaded(key, response)
    console.print("Result:", response.code, response.error or "")
    local path = string.format("%s/%s.png", TILES_DIR, key)
    local success, tile = pcall(resources.load_image, path, BLACK)
    if success then
        self.missing[key] = nil
        self.failed[key] = nil
        if self.needed[key] then
            self.tiles[key] = tile
            self.loaded = self.loaded + 1
        else
            resources.delete(tile) -- поки вантажився, карту зсунули
        end
    else
        self.failed[key] = util.time()
    end
end

-- Завантаження тайлів з сервера: у фоні (http.request) по одному — карта тим часом малюється і рухається;
-- з'єднання прошивка тримає відкритим, тож наступний тайл іде без нового TLS-рукостискання.
-- Keira (без http.request) — синхронно (кадр завмирає на час запиту).
function Tracker:downloadNext()
    if self.job ~= nil then
        if not self.job:done() then
            return
        end
        local key, response = self.jobKey, self.job:result()
        self.job, self.jobKey = nil, nil
        self:tileDownloaded(key, response)
    end

    -- найближчий до центру екрана тайл, що чекає
    local now = util.time()
    local best, bestDist = nil, nil
    for key in pairs(self.missing) do
        if not self.needed[key] then
            self.missing[key] = nil -- уже не потрібен (зсунули карту / змінили масштаб)
        elseif self.failed[key] == nil or now - self.failed[key] > RETRY_AFTER then
            local dist = self:tileDistance(key)
            if bestDist == nil or dist < bestDist then
                best, bestDist = key, dist
            end
        end
    end
    if best == nil then
        return
    end
    local path = string.format("%s/%s.png", TILES_DIR, best)
    local request = {
        url = string.format(TILE_URL, best),
        file = path -- папки http створює сам
    }
    console.print("Downloading " .. request.url .. " to " .. path .. "...")
    if http.request ~= nil then
        self.job, self.jobKey = http.request(request), best
    else
        self:tileDownloaded(best, http.execute(request))
    end
end

-- Усе, від чого залежить кадр
function Tracker:drawSign(gpsText)
    local g = self.positionGPS
    local zoomShown = self.zoomChangedAt ~= nil and util.time() - self.zoomChangedAt < 5
    return table.concat({tostring(self.latitude), tostring(self.longitude), self.zoom, self.loaded, self:pendingCount(),
        g.tileX or "", g.tileY or "", g.offsetX or "", g.offsetY or "", tostring(zoomShown), gpsText}, " ")
end

function Tracker:draw()
    -- знизу — GPS: координати й супутники (жовтим), а без свіжих даних — чому їх немає (сірим)
    local lat, lon = self.gps.position()
    local gpsText = lat and string.format("%.5f  %.5f  %d", lat, lon, self.gps.read().sats or 0) or "GPS: " .. self.gps.text()
    local gpsColor = lat and YELLOW or GRAY
    local sign = self:drawSign(gpsText)
    if sign == self.drawn then -- нічого не змінилось: на екрані лишається попередній кадр
        return
    end
    self.drawn = sign

    display.fill_screen(BLACK)
    if self.positionBase ~= nil then
        -- малюємо тайли
        local firstTileX, firstTileY = self.positionBase.tileX, self.positionBase.tileY
        for x = 0, self.positionBase.tilesX - 1 do
            for y = 0, self.positionBase.tilesY - 1 do
                local tileX, tileY = self.positionBase.tileX + x, self.positionBase.tileY + y
                local offsetX, offsetY = self.positionBase.offsetX + x * TILE_WIDTH, self.positionBase.offsetY + y * TILE_HEIGHT
                local key = tileKey(self.zoom, tileX, tileY)
                if key and self.tiles[key] ~= nil then
                    display.draw_image(self.tiles[key], offsetX, offsetY)
                end

                -- курсори — і там, де тайл ще вантажиться
                if self.positionGPS.tileX and tileX % math.floor(2 ^ self.zoom) == self.positionGPS.tileX and tileY == self.positionGPS.tileY then
                    -- на дрібному масштабі світ повторюється: позначка — на копії, ближчій до центру
                    local gx = offsetX + self.positionGPS.offsetX
                    if not self.positionGPS.x or math.abs(gx - CENTER_X) < math.abs(self.positionGPS.x - CENTER_X) then
                        self.positionGPS.x = gx
                    end
                    self.positionGPS.y = offsetY + self.positionGPS.offsetY
                end
                if tileX == self.positionManual.tileX and tileY == self.positionManual.tileY then
                    self.positionManual.x = offsetX + self.positionManual.offsetX
                    self.positionManual.y = offsetY + self.positionManual.offsetY
                end
            end
        end

        -- малюємо курсори
        local x, y = self.positionGPS.x, self.positionGPS.y
        if x ~= nil and y ~= nil then
            display.draw_line(x - FONT_HEIGHT / 2, y, x + FONT_HEIGHT / 2, y, BLACK)
            display.draw_line(x, y - FONT_HEIGHT / 2, x, y + FONT_HEIGHT / 2, BLACK)
        end
        x, y = self.positionManual.x, self.positionManual.y
        if x ~= nil and y ~= nil then
            display.draw_line(x - FONT_HEIGHT / 2, y, x + FONT_HEIGHT / 2, y, RED)
            display.draw_line(x, y - FONT_HEIGHT / 2, x, y + FONT_HEIGHT / 2, RED)
        end
    end

    -- малюємо координати
    local coords = string.format("%.5f  %.5f", self.latitude, self.longitude)
    if ROUND then
        draw_text_arc(coords, -90, WHITE)
    else
        draw_text(coords, SCREEN_WIDTH / 2, FONT_HEIGHT / 2, WHITE)
    end
    if ROUND then
        draw_text_arc(gpsText, 90, gpsColor)
    else
        draw_text(gpsText, SCREEN_WIDTH / 2, SCREEN_HEIGHT - FONT_HEIGHT / 2, gpsColor)
    end

    -- скільки тайлів ще завантажується
    local pending = self:pendingCount()
    if pending > 0 then
        draw_text(string.format("DL %d", pending), CENTER_X, ROUND and SCREEN_HEIGHT - 50 or SCREEN_HEIGHT - FONT_HEIGHT * 2, YELLOW)
    end

    -- малюємо zoom
    if self.zoomChangedAt ~= nil and util.time() - self.zoomChangedAt < 5 then
        -- на круглому — далі від краю і без підписів кнопок (масштаб — енкодером)
        local zx = ROUND and SCREEN_WIDTH - 30 or SCREEN_WIDTH - 16
        local _i, textHeight = display.text_size("0", TEXT_SIZE)
        local step = textHeight + FONT_MARGIN_Y * 2 + 4 -- підкладки не перекриваються
        if self.zoomMax > self.zoom then
            if not ROUND then
                draw_text("C", zx, SCREEN_HEIGHT / 2 - step * 2, WHITE)
            end
            draw_text(string.format("%d", self.zoom + 1), zx, SCREEN_HEIGHT / 2 - step, WHITE)
        end
        if self.zoomMin < self.zoom then
            draw_text(string.format("%d", self.zoom - 1), zx, SCREEN_HEIGHT / 2 + step, WHITE)
            if not ROUND then
                draw_text("D", zx, SCREEN_HEIGHT / 2 + step * 2, WHITE)
            end
        end
        draw_text(string.format("%d", self.zoom), zx, SCREEN_HEIGHT / 2, GREEN)
    end
end

return Tracker