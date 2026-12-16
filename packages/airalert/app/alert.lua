-- @name Air alert screen
-- Повітряна тривога на весь екран на 5 с: alert.lua red|yellow [регіон]. Запускає сервіс (ui.launch). Тап / кнопка — закрити.
nilka.fullscreen = true

local level, region = arg[1] or "red", arg[2] or ""
local W, H = display.width, display.height
local cx = W // 2
local round = W == H
local bg = level == "red" and 0xD01018 or 0xFFC800
local fg = level == "red" and 0xFFFFFF or 0x181000

local icons = dofile("/usr/lib/airalert_icons.lua")
local size = round and 84 or 64
local y = round and 44 or 8

display.clear(bg)
icons.draw(level == "red" and "missile" or "plane", cx - size // 2, y, size, fg)
y = y + size + (round and 6 or 2)
for _i, s in ipairs{"Повітряна", "тривога"} do -- завжди українською, як і назви областей
  local w = display.text_size(s, 48)
  display.text(s, cx - w // 2, y, fg, 48)
  y = y + 52
end
local fs_ = 28
local w = display.text_size(region, fs_)
if w > W - (round and 70 or 10) then
  fs_ = 20
  w = display.text_size(region, fs_)
end
display.text(region, cx - w // 2, y + 8, fg, fs_)
display.render()

local till = sys.millis() + 5000
controller.get_state()
while sys.millis() - till < 0 do
  local s = controller.get_state()
  if s.activate or s.back then break end
  sys.sleep(50)
end
