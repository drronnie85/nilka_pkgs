-- @name    Motion sensor
-- @desc    Motion sensor test: a ball rolls where you tilt the device; acceleration, rotation, steps
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires screen imu

-- Кулька котиться туди, куди нахилено (край — 45°); праворуч (на круглому — знизу) числа. A, дотик — обнулити пік і кроки; B — вихід.
nilka.need_gui()
nilka.fps = 20
if screensaver then screensaver.inhibit(true) end -- дивляться, не торкаючись

local W, H, ROUND = display.width, display.height, display.round
local BG, FG, DIM, RING = 0x0C0E12, 0xF2F4F6, 0x98A0AA, 0x3A4048
local RED, GREEN, BLUE = 0xE23438, 0x40D060, 0x3C8CFF
local FONT = H < 200 and 14 or 20
local LINE = FONT + 3
local R = ROUND and 78 or math.min(H // 2 - 6, W // 4 - 4) -- поле кульки
local BX, BY = ROUND and W // 2 or R + 6, ROUND and R + 30 or H // 2
local X, Y = ROUND and W // 2 - 88 or 2 * R + 18, ROUND and BY + R + 8 or (H - LINE * 6) // 2 -- числа

local m, err
local peak, x, y = 1, 0, 0

local function restart()
  if m then m:close() end
  m, err = imu.open() -- і кроки від нуля
  peak = 1
end

nilka.init = restart

function nilka.update()
  local s = controller.get_state()
  if s.b.just_pressed or s.back then os.exit() end
  if s.a.just_pressed or s.gesture == "tap" then restart() end
end

local function row(i, name, value, color)
  local top = Y + (i - 1) * LINE
  display.text(name, X, top, color or DIM, FONT)
  display.text(value, ROUND and W // 2 + 88 or W - 6, top, FG, FONT, "right")
end

function nilka.draw()
  display.clear(BG)
  local ax, ay, az, gx, gy, gz
  if m then ax, ay, az, gx, gy, gz = m:read() end
  if not ax then
    display.text(_("No motion sensor"), W // 2, H // 2 - LINE, FG, FONT, "center")
    if err then display.text(err, W // 2, H // 2, DIM, 14, "center") end
    return
  end
  local tx, ty = m:tilt()
  local g = math.sqrt(ax * ax + ay * ay + az * az)
  if g > peak then peak = g end

  display.circle(BX, BY, R, RING)
  display.circle(BX, BY, R // 2, RING)
  display.line(BX - R, BY, BX + R, BY, RING)
  display.line(BX, BY - R, BX, BY + R, RING)
  x, y = x + (tx - x) * 0.4, y + (ty - y) * 0.4 -- плавніше
  local k, len = R / 45, math.sqrt(x * x + y * y)
  if len > 45 then k = R / len end
  display.fill_circle(math.floor(BX + x * k), math.floor(BY + y * k), 8, len < 2 and GREEN or RED)

  row(1, _("Tilt"), string.format("%d° %d°", math.floor(tx + 0.5), math.floor(ty + 0.5)))
  row(2, "X", string.format("%.2f g  %d°/s", ax, math.floor(gx)), RED)
  row(3, "Y", string.format("%.2f g  %d°/s", ay, math.floor(gy)), GREEN)
  row(4, "Z", string.format("%.2f g  %d°/s", az, math.floor(gz)), BLUE)
  row(5, _("Peak"), string.format("%.1f g", peak))
  row(6, _("Steps"), tostring(m:steps()))
end
