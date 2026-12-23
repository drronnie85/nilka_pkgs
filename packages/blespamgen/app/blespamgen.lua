-- @name    BLE Spam Gen
-- @desc    Test transmitter for the spam detector: pairing-popup adverts with a rotating MAC, Bruce FW catalog
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires screen ble
-- @permission ble "Send test adverts"
-- @config  rate number "Packets per second" default=8 min=2 max=10 help="Нова адреса за пакет"
--
-- Генератор BLE-спаму — ТІЛЬКИ щоб перевіряти детектор. Відбитки — каталог Bruce FW (Apple-навушники/Beats, NearbyAction,
-- Fast Pair, Samsung Watch/Buds, Swift Pair, iBeacon), крутить MAC на кожен пакет — саме це ловить детектор. Реклама
-- несполучна (NONCONN): на справжні телефони спливайок не дає. Потрібна друга nilka з детектором поруч.
-- Тап по категорії — усі/вимк; довгий тап — зайти й вибрати конкретні пристрої.

nilka.need_gui()

local Spam = require("ble.spam")

local CATS = Spam.CAT_ORDER
local sel = {}                 -- cat -> "all" | {[idx]=true} | nil(вимк)
for _i, c in ipairs(CATS) do sel[c] = "all" end
local rate = math.max(2, math.min(10, math.floor(tonumber(config.rate) or 8)))
local running = false

local function isOn(c, di)
  local s = sel[c]
  if s == "all" then return true end
  return type(s) == "table" and s[di] or false
end

local function catState(c)
  local s = sel[c]
  if s == "all" then return _("all") end
  if type(s) == "table" then
    local n = 0
    for _k in pairs(s) do n = n + 1 end
    return n > 0 and tostring(n) or _("off")
  end
  return _("off")
end

local function start()
  local p = Spam.payloads(sel)
  if #p == 0 then ui.notify(_("Nothing selected"), 2000, "error"); return false end
  ble.advertise(p, 1 / rate)
  running = true
  return true
end
local function stop()
  ble.advertise({})
  running = false
end
local function apply()
  if running then start() end -- перезапустити передачу з новим вибором/частотою
end

-- Пікер пристроїв категорії: «Усі» + список; «Усі/конкретні»
local function pickDevices(c, label)
  local devs = Spam.devices(c)
  local sub = ui.Menu(label)
  sub:add("ok", _("All devices"), (sel[c] == "all") and _("on") or _("off"), function(mm, i)
    if sel[c] == "all" then sel[c] = nil else sel[c] = "all" end
    mm:set_value(i, (sel[c] == "all") and _("on") or _("off"))
    for di = 1, #devs do mm:set_value(2 + di, isOn(c, di) and _("on") or _("off")) end
  end)
  sub:separator()
  for di, name in ipairs(devs) do
    sub:add("bluetooth", name, isOn(c, di) and _("on") or _("off"), function(mm, i)
      local t = {}
      if sel[c] == "all" then
        for k = 1, #devs do t[k] = true end -- розгорнути «усі» у явний список, тоді зняти цей
      elseif type(sel[c]) == "table" then
        for k, v in pairs(sel[c]) do t[k] = v end
      end
      t[di] = not t[di] or nil
      local n = 0
      for _k in pairs(t) do n = n + 1 end
      sel[c] = (n == #devs and "all") or (n > 0 and t) or nil
      mm:set_value(i, isOn(c, di) and _("on") or _("off"))
      mm:set_value(1, (sel[c] == "all") and _("on") or _("off"))
    end)
  end
  sub:show()
  apply()
end

local m = ui.Menu(_("BLE Spam Gen"))

if not ble.running() then
  m:add("warning", _("Bluetooth LE is off"))
  m:add("power", _("Turn on"), function()
    if ui.ask(_("Turn on Bluetooth LE?"), _("The device restarts. Bluetooth LE takes about 30 KB of RAM."), true) then
      ui.require_admin(function() ble.set_enabled(true); sys.reboot() end)
    end
  end)
  m:show()
  return
end

local r_state = m:add("bluetooth", _("Transmit"), _("off"), function(mm, i)
  if running then stop() else start() end
end)
m:slider("bars", _("Rate"), {min = 2, max = 10, step = 1, value = rate, unit = "/s"}, function(mm, i, v)
  rate = v
  apply()
end)
m:separator(_("Categories"))

local rowCat, labelOf = {}, {}
for _i, c in ipairs(CATS) do
  local label = _(Spam.BRAND[c])
  labelOf[c] = label
  local ri = m:add("bluetooth", label, catState(c), function(mm, i)
    if sel[c] == nil then sel[c] = "all" else sel[c] = nil end -- тап — усі/вимк
    mm:set_value(i, catState(c))
    apply()
  end)
  rowCat[ri] = c
end
m:separator()
m:add("warning", _("Long-press a category to pick devices"))

m.on_menu = function(mm, i) -- довгий тап по категорії — пікер пристроїв
  local c = rowCat[i]
  if c then
    pickDevices(c, labelOf[c])
    mm:set_value(i, catState(c))
  end
end

m.on_tick = function(mm)
  mm:set_value(r_state, ble.advertising() and _("ON") or _("off"))
end
m.interval = 1000
m.on_show = m.on_tick

m:show()
stop() -- вийшли — припинити передачу
