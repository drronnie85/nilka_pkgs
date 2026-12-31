-- Сторінки пульта для круглого екрана (форми — див. pad.lua): кільця навколо OK, цифри, медіа. Потрібне лише раз — на старті

local W, H = display.width, display.height
local K, CX, CY = W / 360, W // 2, H // 2

local function sector(role, a, half, r, width, label)
  return {role = role, a = a, half = half, r = r * K // 1, width = width * K // 1, label = label}
end
local function circle(role, x, y, r, label) return {role = role, x = x // 1, y = y // 1, r = r // 1, label = label, circle = true} end
local function rect(role, x, y, w, h, label, hint)
  return {role = role, x = x // 1, y = y // 1, w = w // 1, h = h // 1, label = label, hint = hint}
end

local ARROWS = {{"right", 0}, {"down", 90}, {"left", 180}, {"up", 270}}

return function()
  local nav = {circle("ok", CX, CY, 46 * K, "OK")}
  for _i, a in ipairs(ARROWS) do nav[#nav + 1] = sector(a[1], a[2], 43, 110, 58) end
  for i, s in ipairs{{"menu", _("Menu")}, {"@menu"}, {"@enc"}, {"mute"}, {"back", _("Back")}, {"home"}, {"power"}, {"source", _("Input")}} do
    nav[#nav + 1] = sector(s[1], (i - 1) * 45, 21, 178, 62, s[2])
  end
  local num = {}
  for i, d in ipairs{"1", "2", "3", "4", "5", "6", "7", "8", "9", "list", "0", "exit"} do
    local label = d == "list" and _("List") or d == "exit" and _("Exit") or d
    num[i] = rect(d, CX + ((i - 1) % 3 * 74 - 107) * K, CY + ((i - 1) // 3 * 62 - 128) * K, 66 * K, 54 * K, label)
  end
  local media = {}
  for i, c in ipairs{"red", "green", "yellow", "blue"} do media[i] = circle(c, CX + (i * 54 - 135) * K, CY - 108 * K, 22 * K) end
  for i, m in ipairs{{"rew"}, {"play"}, {"pause"}, {"stop"}, {"ff"}} do
    media[#media + 1] = circle(m[1], CX + (i * 60 - 180) * K, CY - 42 * K, 26 * K)
  end
  for i, m in ipairs{{"info", _("Info")}, {"guide", _("Guide")}, {"text", _("Text")}, {"cc", _("Subt.")}, {"netflix", "Netflix"}, {"youtube", "YouTube"}} do
    media[#media + 1] = rect(m[1], CX + ((i - 1) % 3 * 92 - 134) * K, CY + ((i - 1) // 3 * 52 + 6) * K, 84 * K, 44 * K, m[2])
  end
  return {nav, num, media}
end

