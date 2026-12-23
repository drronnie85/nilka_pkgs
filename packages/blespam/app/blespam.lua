-- @name    BLE Spam Detector
-- @desc    Warns when someone floods pairing popups nearby (Sour Apple, Fast Pair, Swift Pair, Samsung)
-- @author  nilka
-- @version 2.0
-- @icon    icon.png
-- @requires screen ble
-- @permission ble "Listen for pairing spam"
-- @config  distinct number "Alarm after N addresses" default=5 min=2 max=30 help="Spam rotates its MAC: this many different addresses with one pairing fingerprint in a few seconds = spam"
--
-- Детектор BLE-спаму. Спам сполучення крутить MAC-адресу на кожен пакет, тож багато різних адрес з тим самим відбитком
-- (Apple-спливайка, AirPods, Fast Pair, Swift Pair, Samsung, iBeacon) за кілька секунд — тривога. Для перевірки є
-- генератор (застосунок «BLE Spam Gen») — ганяти його на другому пристрої.

nilka.need_gui()

local Adv = require("ble.adv")
local Spam = require("ble.spam")

local WINDOW_S = 8
local THRESH = math.max(2, math.floor(tonumber(config.distinct) or 5))

local alarmed = {} -- бренд -> вже сповістили

local function scan()
  ble.observe(5)
  local by = {} -- бренд -> {addrs = set, packets, rssi}
  for _i, a in ipairs(ble.adverts(WINDOW_S)) do
    local k = Spam.match(Adv.parse(a.adv, a.rsp))
    if k then
      local g = by[k]
      if not g then g = {addrs = {}, n = 0, packets = 0, rssi = -127}; by[k] = g end
      if not g.addrs[a.addr] then g.addrs[a.addr] = true; g.n = g.n + 1 end
      g.packets = g.packets + a.count
      g.rssi = math.max(g.rssi, a.rssi)
    end
  end
  return by
end

local m = ui.Menu(_("Spam Detector"))
m.interval = 1000

local function set_row(i, icon, text, value)
  if i <= m:count() then m:set(i, {icon = icon, text = text, value = value})
  else m:add(icon, text, value) end
end

m.on_tick = function(m)
  local by = scan()
  -- активні (≥ порога) першими, за кількістю адрес
  local hot, seen = {}, {}
  for k, g in pairs(by) do
    seen[#seen + 1] = {k = k, g = g}
    if g.n >= THRESH then hot[#hot + 1] = {k = k, g = g} end
  end
  table.sort(hot, function(a, b) return a.g.n > b.g.n end)
  table.sort(seen, function(a, b) return a.g.n > b.g.n end)

  for k in pairs(alarmed) do if not (by[k] and by[k].n >= THRESH) then alarmed[k] = nil end end

  local i = 1
  if #hot > 0 then
    local names = {}
    for _i, h in ipairs(hot) do
      names[#names + 1] = _(Spam.BRAND[h.k])
      if not alarmed[h.k] then
        alarmed[h.k] = true
        ui.notify(string.format(_("BLE spam: %s (%d addresses)"), _(Spam.BRAND[h.k]), h.g.n), 5000, "error")
      end
    end
    set_row(i, "warning", _("SPAM DETECTED"), table.concat(names, ", "))
  else
    set_row(i, "ok", _("No spam"), ble.observing() and _("watching") or _("..."))
  end

  for _i, s in ipairs(seen) do
    i = i + 1
    local alarm = s.g.n >= THRESH
    set_row(i, alarm and "warning" or "bluetooth", _(Spam.BRAND[s.k]),
      string.format(_("%d addr · %d/s"), s.g.n, math.floor(s.g.packets / WINDOW_S)))
  end
  while m:count() > i do m:remove(m:count()) end
end
m.on_show = m.on_tick

if not ble.running() then
  m:clear()
  m:add("warning", _("Bluetooth LE is off"))
  m:add("power", _("Turn on"), function()
    if ui.ask(_("Turn on Bluetooth LE?"), _("The device restarts. Bluetooth LE takes about 30 KB of RAM."), true) then
      ui.require_admin(function() ble.set_enabled(true); sys.reboot() end)
    end
  end)
  m.on_tick = nil
  m.on_show = nil
  m:show()
  return
end

ble.clear()
m:show()
ble.observe(0)
