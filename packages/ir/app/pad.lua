-- Екран пульта: де яка кнопка, малювання й влучання. Круглий екран — кільця навколо OK і сторінки, прямокутний — хрестовина й
-- плитки з підписаними клавішами. Кнопка — {role =, форма, label | symbol, hint =}; "@..." — дії самого застосунку.

local W, H = display.width, display.height
local ROUND = display.round
local K = ROUND and W / 360 or 1
local CX, CY = W // 2, H // 2
-- KEY — синюватий: у 8-бітному кольорі (плата без PSRAM) темно-сірий стає оливковим
local BG, KEY, OFF, FG, DIM, HOT = 0x0A0C12, 0x242C58, 0x14171E, 0xF2F4F6, 0x8A929C, 0xFF5A2C
local TINT = {red = 0xE23438, green = 0x2BA84A, yellow = 0xE8B800, blue = 0x2F6FE4, power = 0xE23438}
local SYM = {power = "power", mute = "mute", up = "up", down = "down", left = "left", right = "right", play = "play", pause = "pause",
             stop = "stop", rew = "prev", ff = "next", home = "home", ["@menu"] = "bars"}

local P = {page = 1}

function P.build(kb, keys)
  local name = ROUND and "layout_round" or "layout_rect"
  P.pages = require(name)(kb, keys)
  package.loaded[name] = nil
end

function P.turn(n) P.page = (P.page - 1 + n) % #P.pages + 1 end

function P.hit(x, y)
  for _i, b in ipairs(P.pages[P.page]) do
    if b.half then
      local dx, dy = x - (b.cx or CX), y - (b.cy or CY)
      local d = math.sqrt(dx * dx + dy * dy)
      local a = (math.deg(math.atan(dy, dx)) - b.a + 540) % 360 - 180
      if d <= b.r + 3 and d > b.r - b.width - 3 and math.abs(a) <= b.half + 2 then return b end
    elseif b.circle then
      if (x - b.x) ^ 2 + (y - b.y) ^ 2 <= (b.r + 3) ^ 2 then return b end
    elseif x >= b.x - 2 and x < b.x + b.w + 2 and y >= b.y - 2 and y < b.y + b.h + 2 then
      return b
    end
  end
end

local function text(s, x, y, color, size) -- серединою на (x, y)
  local _w, h = display.text_size(s, size)
  display.text(s, x // 1, (y - h / 2) // 1, color, size, "center")
end

-- view: has(role) -> bool, hot — роль, що світиться, focus — кнопка під курсором, channel — енкодер гортає канали
function P.draw(view)
  display.clear(BG)
  for _i, b in ipairs(P.pages[P.page]) do
    local on = b.role:sub(1, 1) == "@" or view.has(b.role)
    local hot = view.hot == b.role
    local fill = hot and HOT or not on and OFF or TINT[b.role] or KEY
    if b.role == "power" and not hot then fill = on and KEY or OFF end
    local fg = not on and 0x4A5058 or b.half and b.role == "power" and not hot and TINT.power or FG
    local label = b.label
    local sym = SYM[b.role]
    if b.role == "@enc" then
      label = view.channel and _("Chan") or nil
      sym = "volume"
      if not hot then fg = HOT end
    end
    if sym and not label then label = display.symbol(sym) end
    local big = b.half and b.width >= 40 or b.circle and b.r >= 24 or (b.h or 0) >= 40
    local size = big and (SYM[b.role] or #(b.label or "xx") <= 2) and 28 or big and b.circle and 20 or 14
    if b.role == "@enc" and view.channel then size = 14 end
    if b.half then
      local x, y = b.cx or CX, b.cy or CY
      display.arc(x, y, b.r, (b.a - b.half) % 360, (b.a + b.half) % 360, fill, b.width)
      local m, a = b.r - b.width / 2, math.rad(b.a)
      if label then text(label, x + math.cos(a) * m, y + math.sin(a) * m, fg, size) end
    elseif b.circle then
      display.fill_circle(b.x, b.y, b.r, fill)
      if label then text(label, b.x, b.y, fg, size) end
    else
      display.fill_rect(b.x, b.y, b.w, b.h, fill, 6)
      if b.hint then
        local hw = math.max(16, display.text_size(b.hint, 14) + 6)
        text(b.hint, b.x + hw / 2 + 1, b.y + b.h / 2, hot and FG or on and HOT or 0x4A5058, 14)
        display.text(label, b.x + hw + 2, b.y + (b.h - 18) // 2, fg, 14)
      elseif label then
        text(label, b.x + b.w / 2, b.y + b.h / 2, fg, size)
      end
    end
    if view.focus == b then
      if b.w then display.rect(b.x, b.y, b.w, b.h, FG, 6) else display.circle(b.x or b.cx or CX, b.y or b.cy or CY, b.r, FG) end
    end
  end
  if ROUND then
    if P.page > 1 then text(view.name, CX, 30 * K, DIM, 14) end
    for i = 1, #P.pages do
      if P.page > 1 then display.fill_circle(CX + (i - 2) * 14, H - 16, 3, i == P.page and HOT or 0x4A5058) end
    end
  else
    display.text(view.name, 6, 0, FG, 14)
    if view.sent then display.text(view.sent, W - 18, 0, DIM, 14, "right") end
    display.fill_circle(W - 9, 8, 4, view.hot and HOT or KEY) -- «світлодіод»
  end
  if view.message then
    local tw = display.text_size(view.message, 14)
    local w, y = math.min(W - 8, tw + 28), CY - 16
    display.fill_rect(CX - w // 2, y, w, 32, 0x000000, 16)
    display.rect(CX - w // 2, y, w, 32, HOT, 16)
    text(view.message, CX, CY, FG, 14)
  end
end

return P
