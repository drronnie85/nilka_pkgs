-- @name GPS
-- @icon /usr/apps/gps/icon.png
-- @desc GPS: green — accurate fix, yellow — rough fix, red — likely spoofed, blue — looking for satellites, grey — no data; hidden when the gps service is off
-- @type applet
-- @config count bool "Satellites" default=false help="Number of satellites next to the icon"
local gps = dofile("/usr/lib/gps.lua") -- require("gps") знайшов би цей самий файл
nilka.fps = 2

local GREEN, YELLOW, RED, BLUE, GREY = 0x40D060, 0xFFC800, 0xFF3030, 0x3C8CFF, 0x8A8F96
local ROUGH = 10 -- м: точність гірша — жовтий

-- Віджет видно, поки сервіс gps увімкнений (або ще працює): вимкнули — хост ховає віджет
local function service_on()
  local i = service.info(gps.SERVICE)
  return i and (i.enabled or i.running) or false
end
local phase = 0

-- Супутник 17 x 17: згладжені маски (рядки по 17 цифр, 0..f — непрозорість): корпус з панелями, дві хвилі до землі
local MASKS = {
  "0007fe30000000000 007ffd33000000000 07ffd3de400000000 7ffd3dff700000000 4ed3dff7000000000 033dfff5094000000 003ef75ebfe400000 0004700bfff900000 0000009fffb007400 0000004efbe57fe30 00000004905fffd33 00000000007ffd3de 0000000007ffd3dff 0000000004ed3dff7 000000000033dff70 000000000003ef700 00000000000047000",
  "00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00270000000000000 002f5000000000000 0006f700000000000 00002200000000000 00000000000000000 00000000000000000",
  "00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 00000000000000000 43000000000000000 99000000000000000 4e200000000000000 0bc20000000000000 01be9300000000000 00049400000000000",
}
local parts = {} -- маска -> {x, y, непрозорість, ...}
for i, m in ipairs(MASKS) do
  local t, y = {}, 0
  for row in m:gmatch("%x+") do
    for x = 1, #row do
      local a = tonumber(row:sub(x, x), 16)
      if a > 0 then
        t[#t + 1], t[#t + 2], t[#t + 3] = x - 1, y, a * 17
      end
    end
    y = y + 1
  end
  parts[i] = t
end

local function satellite(x, y, color, waves)
  for i = 1, 1 + waves do
    local t = parts[i]
    for k = 1, #t, 3 do display.fill_rect(x + t[k], y + t[k + 1], 1, 1, color, 0, t[k + 2]) end
  end
end

local shown -- що намальовано: полотно лишається між кадрами, тож без змін не малюємо

function nilka.draw()
  local on = service_on()
  local g = on and gps.read() or {state = "off"}
  local s = g.state
  -- fix: точно — зелений, грубо — жовтий; підміна — червоний; шукає супутники — синій (хвилі біжать); решта (порт мовчить, модуль
  -- не на зв'язку, пін не вибрано, помилка, сервіс ще не стартував) — сірий: даних немає
  local c, waves = GREY, 0
  if s == "fix" then
    c, waves = (g.acc and g.acc <= ROUGH) and GREEN or YELLOW, 2
  elseif s == "spoof" then
    c, waves = RED, 2
  elseif s == "no_fix" then
    phase = (phase + 1) % 3
    c, waves = BLUE, phase
  end
  local sign = table.concat({on and s or "", c, waves, config.count and g.sats or ""}, " ")
  if sign == shown then return end
  shown = sign
  display.clear()
  if not on then return end -- нічого не намалювали — хост ховає віджет
  satellite(0, 0, c, waves)
  if config.count and (s == "fix" or s == "spoof" or s == "no_fix") then display.text(tostring(g.sats or 0), 20, 0, c, 14) end
end
