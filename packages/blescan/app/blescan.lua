-- @name    BLE Scanner
-- @desc    Bluetooth LE devices around you, and trackers (AirTag, SmartTag, Tile...) that stay with you
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires screen ble
-- @permission ble "Find devices and trackers nearby"
-- @config  alert_min number "Tracker alert after" default=10 min=1 max=120 unit=min help="A tracker away from its owner that stays near you this long is reported"
-- @config  min_rssi number "Hide weaker than" default=-95 min=-110 max=-40 unit=dBm
--
-- BLE-сканер: усі пристрої, що рекламуються поруч (найсильніші — вгорі), і детектор трекерів. Трекер, відокремлений
-- від власника (AirTag у режимі «загублений», SmartTag, Tile, Chipolo, мітки Google Find Hub), що лишається поруч
-- довше за alert_min, — тривога. Трекери міняють адресу (від 15 хв до доби): новий того самого типу, що з'явився,
-- коли старий зник, продовжує його час. Тап по пристрою — подробиці й «Шукати» (сила сигналу: тепліше/холодніше).

nilka.need_gui()

local Adv = require("modules.adv")

local SEEN_S = 60       -- показувати озваних за стільки секунд
local GONE_MS = 20000   -- трекер зник, якщо мовчить стільки
local HANDOVER_MS = 90000 -- новий того ж типу за цей час після зникнення старого — той самий (зміна адреси)
local MAX_ROWS = 60

local alert_ms = (tonumber(config.alert_min) or 10) * 60000
local min_rssi = tonumber(config.min_rssi) or -95

local devs = {}    -- addr -> останній запис ble.adverts + розібране
local tracks = {}  -- addr -> {kind, since, last, alerted} (трекери далеко від власника)
local clock = 0    -- мс, наш годинник (age з ble — відносний)

local function dur(ms)
  local m = ms // 60000
  if m < 1 then return _("<1 min") end
  if m < 60 then return string.format(_("%d min"), m) end
  return string.format(_("%d h %d min"), m // 60, m % 60)
end

local function hex(s)
  return (s:gsub(".", function(c) return string.format("%02X", c:byte()) end))
end

local function title(d)
  local c = d.class
  if c.label then
    local l = _(c.label)
    if d.p.name and d.p.name ~= "" then return l .. " · " .. d.p.name end
    return l
  end
  if d.p.name and d.p.name ~= "" then return d.p.name end
  return d.addr
end

-- Трекер: продовжити час — свій, або того самого типу, що щойно зник (нова адреса)
local function track(d)
  local t = tracks[d.addr]
  if not t then
    t = {kind = d.class.tracker, since = clock - d.since}
    for addr, o in pairs(tracks) do
      local quiet = clock - o.last
      if o.kind == t.kind and addr ~= d.addr and quiet > GONE_MS / 2 and quiet < HANDOVER_MS and not o.taken then
        t.since = math.min(t.since, o.since)
        t.alerted = o.alerted
        o.taken = true
        break
      end
    end
    tracks[d.addr] = t
  end
  t.last = clock - d.age
  return t
end

local function refresh()
  ble.observe(5) -- поки застосунок відкритий; закрили — пошук спиниться сам
  for _i, a in ipairs(ble.adverts(SEEN_S)) do
    local d = devs[a.addr]
    if not d or d.adv ~= a.adv or d.rsp ~= a.rsp then
      local p = Adv.parse(a.adv, a.rsp)
      a.p, a.class = p, Adv.classify(p)
    else
      a.p, a.class = d.p, d.class
    end
    devs[a.addr] = a
    a.heard = clock - a.age
  end
  for addr, d in pairs(devs) do
    d.age = clock - d.heard -- і тих, кого вже нема в ble.adverts
    if d.age > SEEN_S * 1000 then devs[addr] = nil end
  end
  for addr, d in pairs(devs) do
    if d.class.tracker and d.class.away then d.track = track(d) end
  end
  for addr, t in pairs(tracks) do
    if clock - t.last > HANDOVER_MS then tracks[addr] = nil end
  end
end

local function list()
  local alerts, trackers, others = {}, {}, {}
  for _i, d in pairs(devs) do
    local live = d.age < GONE_MS
    if d.track and live and clock - d.track.since >= alert_ms then
      alerts[#alerts + 1] = d
      if not d.track.alerted then
        d.track.alerted = true
        ui.notify(string.format(_("%s is following you (%s)"), _(d.class.label), dur(clock - d.track.since)), 6000, "error")
      end
    elseif d.class.tracker and live then
      trackers[#trackers + 1] = d
    elseif d.rssi >= min_rssi then
      others[#others + 1] = d
    end
  end
  local by_rssi = function(a, b) return a.rssi > b.rssi end
  table.sort(alerts, by_rssi)
  table.sort(trackers, by_rssi)
  table.sort(others, by_rssi)
  return alerts, trackers, others
end

-- Пошук: сила сигналу великим, тепліше / холодніше
local function find(addr)
  local m = ui.Menu(_("Find"))
  local avg
  -- шкала — повзунок меню (лише показує: правка нічого не міняє)
  local r_sig = m:slider("bluetooth", _("Signal"), {min = -100, max = -30, value = -100, unit = " dBm"}, function() end)
  local r_hint = m:add(nil, "", "")
  m.interval = 500
  m.on_tick = function(m)
    clock = sys.millis()
    refresh()
    local d = devs[addr]
    if not d or d.age > 10000 then
      m:set_value(r_sig, -100)
      m:set(r_hint, {text = _("No signal: the address may have changed")})
      return
    end
    local prev = avg
    avg = avg and (avg * 0.6 + d.rssi * 0.4) or d.rssi
    m:set_value(r_sig, math.max(-100, math.min(-30, math.floor(avg + 0.5))))
    local hint = ""
    if avg > -50 then hint = _("Very close")
    elseif prev and avg - prev > 1.5 then hint = _("Warmer")
    elseif prev and prev - avg > 1.5 then hint = _("Colder") end
    m:set(r_hint, {text = hint})
  end
  m.on_show = m.on_tick
  m:show()
end

local function details(addr)
  local d = devs[addr]
  if not d then return end
  local m = ui.Menu(title(d))
  local p = d.p
  m:add(d.class.icon, _("Type"), d.class.label and _(d.class.label) or _("unknown"))
  if p.name and p.name ~= "" then m:add(nil, _("Name"), p.name) end
  if d.track then
    m:add("warning", _("Near you"), dur(clock - d.track.since))
  elseif d.class.tracker then
    m:add(nil, _("Tracker"), _("with its owner"))
  end
  local r_rssi = m:add(nil, _("Signal"), d.rssi .. " dBm")
  m:add(nil, _("Address"), d.addr .. (d.random and " (" .. _("random") .. ")" or ""))
  if p.company then
    m:add(nil, _("Maker"), (Adv.COMPANIES[p.company] or "?") .. string.format(" 0x%04X", p.company))
  end
  if #p.uuids > 0 then
    local u = {}
    for i, x in ipairs(p.uuids) do
      if i > 6 then break end
      u[#u + 1] = string.format("%04X", x)
    end
    m:add(nil, _("Services"), table.concat(u, " "))
  end
  local r_seen = m:add(nil, _("Seen for"), dur(d.since))
  m:add("gps", _("Find"), function() find(addr) end)
  m:add("list", _("Raw data"), function()
    ui.view_text(d.addr, _("Advert") .. ":\n" .. hex(d.adv) .. "\n\n" .. _("Response") .. ":\n" ..
      (d.rsp ~= "" and hex(d.rsp) or "-") .. "\n\n" .. _("Packets") .. ": " .. d.count)
  end)
  m.on_tick = function(m)
    clock = sys.millis()
    refresh()
    local n = devs[addr]
    if n then
      m:set_value(r_rssi, n.rssi .. " dBm")
      m:set_value(r_seen, dur(n.since))
    end
  end
  m:show()
end

-- ---------------------------------------------------------------- BLE вимкнено

local function off_screen()
  local m = ui.Menu(_("BLE Scanner"))
  if ble.enabled() then
    m:add("warning", _("Bluetooth LE starts after a restart"))
    m:add("refresh", _("Restart now"), function() ui.require_admin(sys.reboot) end)
  else
    m:add("warning", _("Bluetooth LE is off"))
    m:add("power", _("Turn on"), function()
      if ui.ask(_("Turn on Bluetooth LE?"), _("The device restarts. Bluetooth LE takes about 30 KB of RAM."), true) then
        ui.require_admin(function()
          ble.set_enabled(true)
          sys.reboot()
        end)
      end
    end)
  end
  m:show()
end

if not ble.running() then
  off_screen()
  return
end

-- ---------------------------------------------------------------- головне

local m = ui.Menu(_("BLE Scanner"))
m.interval = 1000

local function row(i, icon, text, value, fn)
  if i <= m:count() then
    m:set(i, {icon = icon, text = text, value = value, fn = fn})
  else
    m:add(icon, text, value, fn)
  end
end

local function open(addr)
  return function() details(addr) end
end

m.on_tick = function(m)
  clock = sys.millis()
  refresh()
  local alerts, trackers, others = list()
  local total = #alerts + #trackers + #others
  local i = 1
  local head = string.format(_("%d devices"), total)
  if #alerts > 0 then head = head .. " · " .. string.format(_("%d following"), #alerts) end
  row(i, "refresh", ble.observing() and _("Scanning") or _("Starting..."), head)
  for _i, d in ipairs(alerts) do
    if i > MAX_ROWS then break end
    i = i + 1
    row(i, "warning", title(d), dur(clock - d.track.since), open(d.addr))
  end
  for _i, d in ipairs(trackers) do
    if i > MAX_ROWS then break end
    i = i + 1
    row(i, "gps", title(d), d.rssi .. " dBm", open(d.addr))
  end
  for _i, d in ipairs(others) do
    if i > MAX_ROWS then break end
    i = i + 1
    row(i, d.class.icon, title(d), d.rssi .. " dBm", open(d.addr))
  end
  while m:count() > i do m:remove(m:count()) end
end
m.on_show = m.on_tick

ble.clear()
m:show()
ble.observe(0)
