-- @name    Storm drain
-- @desc    Live wallpaper: night rain, a red balloon and eyes in the storm drain
-- @author  nilka
-- @icon    image
-- @requires screen
-- Живі шпалери теми «Воно»: у темряві повільно летить угору червона кулька. Інколи починається дощ, унизу проступає
-- зливостік, у ньому розплющуються очі — озираються, кліпають, заплющуються, і все знову зникає.

nilka.need_gui() -- графічний: з оболонки — помилка

nilka.fps = 25

local W, H = display.width, display.height
local BG, RAIN = 0x07090C, 0x2C3842
local STONE, EDGE, HOLE = 0x1C2024, 0x30363C, 0x000000
local RED, LIGHT, GLOSS, STRING = 0x9E0E16, 0xC8202A, 0xF0A0A0, 0x77706C
local EYE, PUPIL = 0xF2B21D, 0x1A0E00

local rnd, sin, floor = math.random, math.sin, math.floor

-- Дощ: краплі з різною швидкістю, легкий нахил
local drops = {}
for i = 1, 36 do
  local far = rnd()
  drops[i] = {x = rnd(0, W + 20), y = rnd(0, H), v = 260 + 240 * far, len = 7 + 8 * far}
end

-- Зливостік унизу: на круглому екрані — вище й вужче, щоб влізти в коло
local dw = display.round and 170 or 150
local dh = 30
local dx, dy = (W - dw) // 2, H - (display.round and 66 or 38)

-- Кулька: кола, що меншають донизу, — форма краплі
local R = display.round and 34 or 28
local shape = {}
for i = 0, 5 do shape[i + 1] = {R * i * 0.17, R * (1 - 0.018 * i * i - 0.04 * i)} end

local balloon = {x = W * 0.3, y = H * 0.45, phase = 0}
local time = 0

-- Сценка зі зливостоком: scene — секунди від початку (nil — лише кулька), pause — скільки до наступної
local RAIN_AT, DRAIN_AT, EYES_AT, EYES_OFF, FADE_AT, SCENE_END = 0, 2, 6.5, 13, 14.5, 18
local scene, pause = nil, 12
local eyes = 0 -- 0..1 — наскільки розплющені

local function clamp01(v) return v < 0 and 0 or v > 1 and 1 or v end

-- Колір, що проступає з темряви: a = 0 — тло, 1 — сам колір
local function fade(c, a)
  local function ch(sh)
    local f, t = (BG >> sh) & 255, (c >> sh) & 255
    return floor(f + (t - f) * a + 0.5) << sh
  end
  return ch(16) | ch(8) | ch(0)
end

-- Видимість того, що з'являється в момент at (сек) і зникає наприкінці сценки
local function shown(at)
  if not scene then return 0 end
  return math.min(clamp01((scene - at) / 2.5), clamp01((SCENE_END - scene) / (SCENE_END - FADE_AT)))
end

function nilka.update(dt)
  time = time + dt
  balloon.y = balloon.y - 16 * dt
  if balloon.y < -R * 2 - 90 then -- полетіла — згодом випливе інша, з іншого боку
    balloon.y = H + R + 40
    balloon.x = W * (rnd() < 0.5 and 0.28 or 0.72)
    balloon.phase = rnd() * 6
  end
  if not scene then
    pause = pause - dt
    if pause <= 0 then scene = 0 end
    return
  end
  scene = scene + dt
  if scene >= SCENE_END then
    scene, pause, eyes = nil, 25 + rnd() * 35, 0
    return
  end
  for _, d in ipairs(drops) do
    d.y = d.y + d.v * dt
    d.x = d.x - d.v * dt * 0.12
    if d.y > H then
      d.y = -d.len - rnd(0, 40)
      d.x = rnd(0, W + 40)
    end
  end
  local t = scene - EYES_AT
  local goal = (t > 0 and scene < EYES_OFF) and 1 or 0
  if (t > 2.2 and t < 2.35) or (t > 4.6 and t < 4.75) then goal = 0 end -- кліпнули
  local step = dt * (t < 1 and 1.5 or 8) -- розплющуються повільно
  eyes = goal > eyes and math.min(goal, eyes + step) or math.max(goal, eyes - step)
end

local function draw_rain()
  local a = shown(RAIN_AT)
  if a <= 0 then return end
  local c = fade(RAIN, a)
  for _, d in ipairs(drops) do display.line(d.x, d.y, d.x - d.len * 0.12, d.y + d.len, c) end
end

local function draw_drain()
  local a = shown(DRAIN_AT)
  if a <= 0 then return end
  display.fill_rect(dx, dy, dw, dh, fade(STONE, a), 6)
  display.rect(dx, dy, dw, dh, fade(EDGE, a), 6)
  display.fill_rect(dx + 12, dy + 7, dw - 24, dh - 12, fade(HOLE, a), 4)
  local h = floor(5 * eyes + 0.5)
  if h > 0 then
    local cy = dy + 7 + (dh - 12) // 2
    local t = scene - EYES_AT
    local look = t < 2.3 and 0 or t < 3.5 and -3 or t < 4.7 and 3 or 0 -- прямо, ліворуч, праворуч, на тебе
    for side = -1, 1, 2 do
      local x = W // 2 + side * 15
      display.fill_rect(x - 6, cy - h, 12, h * 2, EYE, 5)
      if h > 2 then display.fill_rect(x - 1 + look, cy - h + 1, 2, h * 2 - 2, PUPIL) end
    end
  end
end

local function draw_balloon()
  local x = balloon.x + sin(time * 0.7 + balloon.phase) * 9
  local y = balloon.y
  -- Мотузка — хвилею, відстає від кульки
  local px, py = x, y + R * 1.5
  for i = 1, 6 do
    local qx = x + sin(time * 1.6 - i * 0.7) * i * 1.3
    local qy = y + R * 1.5 + i * 13
    display.line(px, py, qx, qy, STRING)
    px, py = qx, qy
  end
  for _, c in ipairs(shape) do display.fill_circle(x, y + c[1], c[2], RED) end
  display.fill_rect(x - 4, y + R * 1.42, 8, 5, RED, 2) -- вузлик
  display.fill_circle(x - R * 0.14, y - R * 0.12, R * 0.72, LIGHT)
  display.fill_circle(x - R * 0.36, y - R * 0.4, R * 0.15, GLOSS)
end

function nilka.draw()
  display.clear(BG)
  draw_rain()
  draw_drain()
  draw_balloon()
end
