-- @name    Lilka triangles
-- @desc    Live wallpaper: two gently swaying triangles
-- @author  nilka
-- @icon    image
-- @requires screen
-- Живі шпалери теми «Лілка».

nilka.need_gui() -- графічний: з оболонки — помилка

nilka.fps = 15

local BLUE, YELLOW = 0x0000FF, 0xFFFF00
local W = display.width
local ROUND = display.round
-- Катети трикутників і відступ прямого кута від кута екрана: на круглому кута не видно, тож трикутник зсунуто всередину
-- (сам кут зрізає край кола)
local SIZE = ROUND and 92 or 56
local SWAY = ROUND and 20 or 16
local OFF = ROUND and 38 or 0

-- Прямокутний трикутник у верхньому куті: across — уздовж верху, down — уздовж боку
local function corner(right, across, down, color)
    for y = 0, math.floor(down) - 1 do
        local len = math.floor(across * (1 - y / down) + 0.5)
        if len > 0 then
            display.fill_rect(right and W - OFF - len or OFF, OFF + y, len, 1, color)
        end
    end
end

local t = 0

function nilka.update(dt)
    t = t + dt
end

function nilka.draw()
    local a = math.sin(t) * SWAY
    display.clear(0x000000)
    corner(false, SIZE - a, SIZE + a, BLUE)
    corner(true, SIZE + a, SIZE - a, YELLOW)
end
