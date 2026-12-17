-- @name    Digital rain
-- @desc    Live wallpaper: columns of glowing signs run down the screen
-- @author  nilka
-- @icon    image
-- @requires screen
-- Живі шпалери теми «Матриця». Кадр не стирається: знаки стоять на місці й лише тьмяніють позаду «голови» стовпця, тож на
-- кожен крок перемальовується кілька клітинок, а не весь екран. Знаки — штрихи на сітці 6 x 8 (у шрифтах їх немає).

nilka.need_gui() -- графічний: з оболонки — помилка

nilka.fps = 20

-- Знак — ламані: "x1y1x2y2..." (координати 0..6 і 0..8), через пробіл
local SIGNS = {
  "0060 3018 6036", "0262 6048 3034", "0161 3137 3767", "0060 6038", "0363 3008", "0161 4008 6168",
  "0060 0363 3018", "0262 4028", "1065 0468", "0060 6058 5808", "3008 3368", "0161 1116 1666 6164",
  "3038 0262 3608 3668", "0060 3038 0868", "0262 2008 6048 4818", "0858 5001", "0060 6048 4808 2345",
  "1018 5058 0343", "3038 0161 0666", "0204 2224 6208", "0060 0060 3034 3408 0666", "3032 0262 0264 6238",
  "2028 2368", "0161 1117 1757 5751", "3038 0068 6008", "2101 0106 0626 4161 6166 6646",
}

local W, H = display.width, display.height
local CW, CH = 15, 20          -- клітинка
local SX, SY = 1.5, 1.75       -- масштаб знака
local COLS, ROWS = math.ceil(W / CW), math.ceil(H / CH) + 1
local OX = (W - COLS * CW) // 2 + 3
-- Яскравість за відстанню від голови: крок, на якому клітинка міняє колір
local FADE = {{1, 0x28C055}, {3, 0x0E9A3A}, {6, 0x066E28}, {10, 0x03451A}, {15, 0x01240E}}

local lines = {}               -- знак -> {x1, y1, x2, y2, ...}
for i, s in ipairs(SIGNS) do
  local t = {}
  for a, b, c, d in s:gmatch("(%d)(%d)(%d)(%d)") do
    t[#t + 1] = {tonumber(a) * SX, tonumber(b) * SY, tonumber(c) * SX, tonumber(d) * SY}
  end
  lines[i] = t
end

local columns = {}

local function cell(col, row, color, sign)
  if row < 0 or row >= ROWS then return end
  local x, y = OX + col * CW, row * CH + 2
  display.fill_rect(x - 1, y - 1, CW - 2, CH - 2, 0x000000)
  if not color then return end
  local line = display.line
  for _i, l in ipairs(lines[sign]) do
    line(x + l[1], y + l[2], x + l[3], y + l[4], color)
    line(x + l[1] + 1, y + l[2], x + l[3] + 1, y + l[4], color) -- удвічі товще
  end
end

local function restart(c, first)
  c.head = first and math.random(-ROWS, ROWS) or -math.random(1, 8)
  c.speed = 5 + math.random() * 11   -- клітинок за секунду
  c.len = math.random(8, 22)
  c.part = 0
end

function nilka.init()
  display.clear(0x000000)
  for i = 0, COLS - 1 do
    local c = {signs = {}}
    for r = 0, ROWS - 1 do c.signs[r] = math.random(#SIGNS) end
    restart(c, true)
    columns[i] = c
  end
end

local function step(i, c)
  c.head = c.head + 1
  local h = c.head
  for _i, f in ipairs(FADE) do
    if f[1] < c.len then cell(i, h - f[1], f[2], c.signs[h - f[1]]) end
  end
  cell(i, h - c.len)                          -- хвіст гасне
  if h >= 0 and h < ROWS then
    c.signs[h] = math.random(#SIGNS)
    cell(i, h, 0xB4F0C4, c.signs[h])          -- голова — майже біла
  end
  if h - c.len > ROWS then restart(c) end
end

local todo = 0
function nilka.update(dt)
  todo = math.min(dt, 0.2)
end

function nilka.draw()
  for i = 0, COLS - 1 do
    local c = columns[i]
    c.part = c.part + c.speed * todo
    while c.part >= 1 do
      c.part = c.part - 1
      step(i, c)
    end
    -- зрідка знак посеред хвоста міняється
    if math.random(60) == 1 then
      local back = math.random(3, 5)
      local r = c.head - back
      if r >= 0 and r < ROWS and back < c.len then
        c.signs[r] = math.random(#SIGNS)
        cell(i, r, 0x0E9A3A, c.signs[r])
      end
    end
  end
end
