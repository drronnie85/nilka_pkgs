-- @name Meshtastic
-- @desc Meshtastic messenger over LoRa: channels and direct messages, no internet needed
-- @author nilka
-- @version 1.0
-- @icon icon.png
-- @requires ext
-- @permission pins "Talk over the LoRa radio"
-- @config region select "Region" default=UA_433 options=UA_433,EU_433,UA_868,EU_868 help="Must be the same on all nodes: it sets the frequency"
-- @config preset select "Radio mode" default=LongFast options=LongFast,LongSlow,LongMod,LongTurbo,MediumFast,MediumSlow,ShortFast,ShortSlow,ShortTurbo help="Must be the same on all nodes"
-- @config name text "My name" maxlen=24 help="How others see you. Empty: made from the node number"
-- @config short text "Short name" maxlen=4 help="Up to 4 letters"
-- @config channel text "Channel 1" maxlen=11 help="Main channel. Empty: the default one, named after the radio mode"
-- @config key password "Key 1" default="AQ==" maxlen=44 help="As in the Meshtastic app (base64). AQ== is the public key everyone has"
-- @config channel2 text "Channel 2" maxlen=11 help="Empty: no channel"
-- @config key2 password "Key 2" default="AQ==" maxlen=44
-- @config channel3 text "Channel 3" maxlen=11 help="Empty: no channel"
-- @config key3 password "Key 3" default="AQ==" maxlen=44
-- @config notify bool "Notifications" default=true
-- @config hops number "Hops" default=3 min=0 max=7 help="How many nodes may pass a message on"
-- @config power number "Power" default=10 min=0 max=22 unit=dBm help="Not above the limit of the region"
-- @config slot number "Frequency slot" default=0 min=0 max=100 help="0: chosen by the name of the main channel, as other nodes do"
--
-- Один скрипт — і застосунок, і сервіс (--service). Радіо тримає сервіс; застосунок читає файли переписки й кладе доручення.
if arg[1] == "--service" then
  return require("serve")() -- саме return: код екрана нижче сервіс тоді в пам'яті не тримає
end

nilka.need_gui()
local P = require("proto")
local Store = require("store")
local SERVICE = "meshtastic"
local store = Store.open(fs.data_dir())

local STATE = {on = "Connected", start = "Starting", no_link = "Module offline", no_chip = "Radio not found",
  no_perm = "Pins not allowed", error = "Error", off = "Service is off"}
local MARK = {["in"] = "down", wait = "refresh", sent = "up", mesh = "wifi", ok = "ok", fail = "warning"}
local MEANING = {["in"] = "Received", wait = "Waiting", sent = "Sent", mesh = "Passed on by a neighbour", ok = "Delivered",
  fail = "Not delivered"}

local function status()
  local i = service.info(SERVICE)
  if not i or not i.running then return {state = "off", chg = "-"} end
  local s = i.status or ""
  local g = {state = s:match("^[%l_]+") or "start", error = s:match(" error=(.*)$")}
  for k, v in s:gsub(" error=.*$", ""):gmatch("(%w+)=(%S+)") do g[k] = v end
  return g
end

local function allow()
  if nilka.request("pins") then return true end
  ui.notify(_("Pins not allowed") .. "\n" .. _("Settings / Apps / Permissions"), 5000, "error")
  return false
end

local function power(on)
  if on and not allow() then return end
  local ok, res, err = ui.require_admin(on and service.enable or service.disable, SERVICE, true)
  if ok and not res then ui.notify(err or "?", 3000, "error") end
end

local function clock(t)
  if t == 0 then return "" end
  return os.date(os.date("%x", t) == os.date("%x") and "%H:%M" or "%d.%m", t)
end

local nodes = {}
local function name_of(id)
  local n = nodes[id]
  return n and n.long or string.format("!%08x", id)
end

local function channel_name(i)
  local n = config[i == 1 and "channel" or "channel" .. i]
  return n ~= "" and n or i == 1 and config.preset or nil
end

-- ------------------------------------------------------------- один чат
local function open_chat(chat, title)
  local group = chat:find("^c") ~= nil
  local m = ui.Menu(title)
  local chg

  local function write()
    local text = ui.input(title)
    if not text or text:match("^%s*$") then return end
    if not store:post(chat, text) then return ui.notify(_("Cannot save the message"), 4000, "error") end
    if status().state ~= "on" then ui.notify(_("Will be sent when the radio is on"), 4000) end
  end

  local function show(x)
    local who = x.state == "in" and name_of(x.from) or _("Me")
    ui.view_text(who, x.text .. "\n\n" .. _(MEANING[x.state] or x.state) .. (x.time > 0 and ", " .. os.date("%d.%m.%Y %H:%M", x.time) or ""))
  end

  local function fill()
    nodes = store:nodes()
    local list = store:messages(chat)
    m:clear()
    m:add("edit", _("Write"), write)
    if #list == 0 then m:separator(_("No messages yet")) else m:separator() end
    for i = #list, math.max(1, #list - 49), -1 do -- нові — вгорі, поруч з «Написати»
      local x = list[i]
      local text = x.text:gsub("%s+", " ")
      if group and x.state == "in" then text = (nodes[x.from] and nodes[x.from].short or "?") .. ": " .. text end
      m:add(MARK[x.state], text, clock(x.time), function() show(x) end)
    end
    if #list > 0 then store:mark_read(chat, list[#list].id) end
  end

  local function refresh()
    local c = status().chg
    if c == chg then return end
    chg = c
    local at = m:selected()
    fill()
    if at and at > 1 then m:select(math.min(at, m:count())) end
  end
  m.interval = 500
  m.on_show = refresh
  m.on_tick = refresh
  m:show()
end

-- ------------------------------------------------------------- список чатів
local m = ui.Menu("Meshtastic")
local chg, shown = nil, nil
local i_state

local function details()
  local g = status()
  if g.state == "off" then return power(true) end
  if g.state == "no_perm" then return allow() end
  local t = {_(STATE[g.state] or g.state)}
  if g.error then t[#t + 1] = g.error end
  if g.me then t[#t + 1] = _("My number") .. ": !" .. g.me end
  if g.mhz then
    t[#t + 1] = string.format("%s, %s: %s %s, %s %s", config.region, config.preset, g.mhz, _("MHz"), _("slot"), g.slot)
    t[#t + 1] = _("Packets: %s received, %s sent", g.rx, g.tx)
    t[#t + 1] = _("Air time in the last hour: %s %%", g.air)
  end
  if g.rssi then t[#t + 1] = _("Last signal: %s dBm, SNR %s dB", g.rssi, g.snr) end
  ui.view_text("Meshtastic", table.concat(t, "\n"))
end

local function node_menu(id)
  local chat = string.format("%08x", id)
  local n = ui.Menu(name_of(id))
  n:add("envelope", _("Clear chat"), function()
    if ui.ask(name_of(id), _("Delete all messages of this chat?"), false) then store:forget(chat) end
    return true
  end)
  n:add("trash", _("Forget node"), function()
    if ui.ask(name_of(id), _("Its key will be accepted anew. Do this only if the node was reset"), false) then store:post("forget", chat) end
    return true
  end)
  n:show()
end

local function rebuild()
  nodes = store:nodes()
  local marks = store:read_marks()
  local ids = {}
  local at = m:selected()
  m:clear()
  i_state = m:add(nil, "", "", details)
  local function row(icon, chat, title, id)
    local list = store:messages(chat)
    local n = Store.unread(list, marks[chat])
    ids[m:add(n > 0 and "bell" or icon, title, n > 0 and tostring(n) or #list > 0 and clock(list[#list].time) or "",
      function() open_chat(chat, title) end)] = id
  end
  m:separator(_("Channels"))
  for i = 1, 3 do
    local n = channel_name(i)
    if not n then break end
    row("wifi", "c" .. i, n)
  end
  local order = {}
  for id in pairs(nodes) do order[#order + 1] = id end
  table.sort(order, function(a, b)
    if nodes[a].seen ~= nodes[b].seen then return nodes[a].seen > nodes[b].seen end
    return a < b
  end)
  m:separator(#order > 0 and _("Nodes") or _("No nodes heard yet"))
  for _i, id in ipairs(order) do row("envelope", string.format("%08x", id), nodes[id].long, id) end
  m:separator()
  m:add("settings", _("Settings"), function() ui.config() end)
  m:add("power", _("Turn off"), function() power(false) end)
  m.on_menu = function(_m, i) if ids[i] then node_menu(ids[i]) end end
  if at and at <= m:count() then m:select(at) end
end

local function refresh(force)
  local g = status()
  if force or g.chg ~= chg then
    chg, shown = g.chg, nil
    rebuild()
  end
  local s = g.state .. (g.error or "") .. (g.mhz or "")
  if s ~= shown then
    shown = s
    m:set(i_state, {icon = g.state == "on" and "ok" or g.state == "start" and "refresh" or "warning",
      text = g.state == "off" and _("Turn on") or _(STATE[g.state] or g.state), value = g.mhz or ""})
  end
end

m.interval = 1000
m.on_show = function() refresh(true) end
m.on_tick = function() refresh() end
refresh(true)
if status().state == "off" and not store:identity()
    and ui.ask("Meshtastic", _("Turn on the radio? Region: %s. It must match the other nodes", config.region)) then
  power(true)
end
m:show()
