-- Сторінки пульта для прямокутного екрана (форми — див. pad.lua): хрестовина й плитки з підписаними клавішами. Потрібне лише раз —
-- на старті. kb — є клавіатура (підписати клавіші, цифри — на ній), keys — кнопки замість дотику

local W, H = display.width, display.height

local function sector(role, a, half, r, width, label)
  return {role = role, a = a, half = half, r = r, width = width, label = label}
end
local function circle(role, x, y, r, label) return {role = role, x = x // 1, y = y // 1, r = r // 1, label = label, circle = true} end
local function rect(role, x, y, w, h, label, hint)
  return {role = role, x = x // 1, y = y // 1, w = w // 1, h = h // 1, label = label, hint = hint}
end

local ARROWS = {{"right", 0}, {"down", 90}, {"left", 180}, {"up", 270}}

return function(kb, keys)
  local top = 18
  local r = math.min((H - top - 28) // 2, W // 5)
  local cx, cy = r + 4, top + r + (H - top - 28 - 2 * r) // 2
  local nav = {circle("ok", cx, cy, r * 2 // 5, "OK")}
  for _i, a in ipairs(ARROWS) do
    local s = sector(a[1], a[2], 42, r, r * 3 // 5 - 3)
    s.cx, s.cy = cx, cy
    nav[#nav + 1] = s
  end
  for i, c in ipairs{{"red", "R"}, {"green", "G"}, {"yellow", "Y"}, {"blue", "B"}} do
    nav[#nav + 1] = circle(c[1], 4 + r * (2 * i - 1) / 4, H - 12, 9, kb and c[2])
  end
  local x0 = 2 * r + 12
  local cw, ch = (W - x0) // 2, (H - top) // 6
  for i, c in ipairs{
    {"power", _("Power"), "P"}, {"mute", _("Mute"), "M"},
    {"voldn", _("Vol"), "-", "D"}, {"volup", _("Vol"), "+", "C"},
    {"chdn", _("Chan"), "["}, {"chup", _("Chan"), "]"},
    {"back", _("Back"), display.symbol("left")}, {"home", _("Home"), "H"},
    {"source", _("Input"), "S"}, {"info", _("Info"), "I"},
    {"menu", _("Menu"), "E"}, {"@menu", _("All"), "Tab", "St"},
  } do
    nav[#nav + 1] = rect(c[1], x0 + (i - 1) % 2 * cw, top + (i - 1) // 2 * ch, cw - 3, ch - 3, c[2], kb and c[3] or keys and c[4])
    if not kb and not (keys and c[4]) and (i > 2 and i < 7) then nav[#nav].label = (i % 2 == 1 and "- " or "+ ") .. c[2] end
  end
  if kb then return {nav} end
  local more = {}
  local dw, dh = W // 2 // 3, (H - top) // 4
  for i, d in ipairs{"1", "2", "3", "4", "5", "6", "7", "8", "9", "list", "0", "exit"} do
    more[i] = rect(d, (i - 1) % 3 * dw + 2, top + (i - 1) // 3 * dh, dw - 3, dh - 3, d == "list" and _("List") or d == "exit" and _("Exit") or d)
  end
  for i, m in ipairs{{"rew"}, {"ff"}, {"play"}, {"pause"}, {"stop"}, {"guide", _("Guide")}, {"text", _("Text")}, {"cc", _("Subt.")}} do
    more[#more + 1] = rect(m[1], W // 2 + 4 + (i - 1) % 2 * (W // 4), top + (i - 1) // 2 * dh, W // 4 - 5, dh - 3, m[2])
  end
  return {nav, more}
end

