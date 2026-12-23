-- @name Air alert
-- @desc Air raid alerts in Ukraine: voice messages for the chosen region (siren.pp.ua)
-- @author nilka
-- @version 1.3
-- @icon bell
-- @requires wifi
-- @permission net "Ask siren.pp.ua about alerts"
-- @config region select "Region" from=regions.lua
-- @config volume number "Volume" default=80 min=0 max=100 step=5 unit=%
-- @config quiet_from number "Quiet from" default=0 min=0 max=23 unit=h help="In quiet hours only a red alert sounds. Equal hours: off"
-- @config quiet_to number "Quiet to" default=0 min=0 max=23 unit=h
--
-- Один скрипт — і застосунок (без аргументів), і сервіс (--service [BASE]; BASE — інший сервер, для перевірки).
-- Сервіс раз на 10 с питає siren.pp.ua, грає sounds/{red,yellow,off}.mp3 і показує тривогу на весь екран (alert.lua).
-- Його стан — рядок service.set_status "LEVEL | регіон | райони | від | станом на" (LEVEL: red yellow clear; wait —
-- відповіді ще не було; setup — регіон не вибрано; denied — немає дозволу на мережу) — з нього читають застосунок і віджет. Немає зв'язку — лишається
-- останній відомий стан, а «станом на» — час останньої відповіді (інакше порожнє).
--
-- Рівень на сервері: червоний — ракети або масовані дрони, жовтий — дрони. Самого типу цілі siren.pp.ua не дає.

local core = require("core")
local BASE = "https://siren.pp.ua/api/v3"
local PERIOD = 10 -- с; сервер дозволяє 50 запитів на хвилину з однієї адреси
local RETRY = 3 -- с; після невдалого запиту — скоріше
local DIR = fs.path(arg[0]):match("^(.*)/[^/]*$")
local SERVICE = "airalert"
local STALE = 60000 -- мс без відповіді, після яких застосунок показує «станом на»

local LEVEL_TEXT = {red = _("Red alert"), yellow = _("Yellow alert"), clear = _("No alert"), wait = "...",
  setup = _("Choose a region"), denied = _("Network not allowed")}
local NOTIFY = {red = _("Red air alert"), yellow = _("Yellow air alert")}

-- Екран тривоги — окремий скрипт (повноекранне полотно на 5 с), щоб сервіс ніколи не чекав на нього
local function show_alert(level, name)
  if ui.launch and nilka.screen then
    screensaver.wake(7) -- екран спав — потім знову згасне
    ui.launch(DIR .. "/alert.lua", level, name)
  else
    ui.notify(NOTIFY[level] .. ": " .. name, 10000, "silent")
  end
end

-- Звук. Гучність тривоги — своя: на час повідомлення ставиться загальна, потім повертається --------------------------
local voice, saved, loud
local function silence()
  if voice then audio.stop(voice) end
  if saved and audio.volume() == loud then audio.volume(saved) end -- під час звуку не крутили — повернути
  voice, saved = nil, nil
end

local function play(name, volume)
  silence()
  if volume <= 0 or not audio.available then return end
  saved, loud = audio.volume(), volume
  audio.volume(volume)
  local err
  voice, err = audio.stream(DIR .. "/sounds/" .. name .. ".mp3", 100)
  if not voice then
    print("sound:", err)
    silence()
  end
end

local function sound_tick()
  if voice and not audio.playing(voice) then silence() end
end

-- Сервіс --------------------------------------------------------------------------------------------------------------
local function pause(ms) -- sleep, що прокидається на зупинку й стежить за кінцем звуку
  local till = sys.millis() + ms
  while not service.stopping() and sys.millis() - till < 0 do
    sound_tick()
    sys.sleep(200)
  end
  sound_tick()
end

local function fetch(url) -- -> тіло | nil, помилка
  local job = http.request{url = url}
  local till = sys.millis() + 20000
  while not job:done() do
    if service.stopping() or sys.millis() - till > 0 then
      job:cancel()
      return nil, "timeout"
    end
    pause(100)
  end
  local r = job:result()
  if not r then return nil, "no result" end
  if r.code ~= 200 then return nil, r.error or ("HTTP " .. tostring(r.code)) end
  return r.response
end

local function serve(base)
  local region, st, last, seen, failed
  local heard = false -- про цю тривогу вже було чути (тоді чути й відбій)

  local function status(level, r)
    local detail, since, stale = "", "", ""
    if r and last and last.level > core.CLEAR then
      if not last.whole and r.total > 0 then detail = #last.areas .. "/" .. r.total end
      if last.since then since = os.date("%H:%M", last.since) end
    end
    if r and seen and sys.millis() - seen.ms > STALE then stale = seen.at end
    service.set_status(table.concat({level, r and r.name or "", detail, since, stale}, " | "))
  end

  local function event(e)
    local now = time.now()
    local quiet = core.quiet(now and now.hour, config.quiet_from, config.quiet_to)
    print(e, region.name)
    if e == "red" or e == "yellow" then
      local sound = e == "red" or not quiet
      if sound then
        heard = true
        play(e, config.volume)
        if e == "red" and vibro.available then vibro.play("alert") end
      end
      show_alert(e, region.name)
    elseif e == "down" then
      ui.notify(NOTIFY.yellow .. ": " .. region.name, 6000, "silent")
    elseif e == "clear" then
      if heard then play("off", config.volume) end
      heard = false
      ui.notify(_("Air alert is over") .. ": " .. region.name, 8000, "silent")
    end
  end

  while not service.stopping() do
    ui._reload_config()
    if not region or region.id ~= config.region then
      region = core.region(config.region or "")
      st, last, seen, failed, heard = core.new(), nil, nil, false, false
      silence()
      if region then status("wait", region) end
    end
    if not region then
      status("setup")
    elseif nilka.permission("net") ~= "granted" then
      if not failed then fetch(base .. "/" .. region.path) end -- система раз скаже користувачеві, де дозволити
      failed = true
      status("denied", region)
    else
      local body, err = fetch(base .. "/" .. region.path)
      if service.stopping() then break end
      local res = body and core.parse(body, region)
      if res then
        seen = {ms = sys.millis(), at = os.date("%H:%M")}
      elseif not failed then
        print("no data:", err or "unexpected answer") -- лише в журнал, раз на кожну втрату
      end
      failed = not res
      local e = core.step(st, res and res.level)
      -- Перша відповідь «немає» ще не відбій: до підтвердження показуємо попередню тривогу
      if res and (res.level > core.CLEAR or st.level == core.CLEAR) then last = res end
      if e then event(e) end
      status(st.level and core.NAMES[st.level] or "wait", region)
    end
    collectgarbage() -- сервіс живе тижнями: сміття запиту (внутрішня RAM) — одразу, а не коли купа подвоїться
    pause((failed and RETRY or PERIOD) * 1000)
  end
  silence()
end

if arg[1] == "--service" then
  serve(arg[2] or BASE)
  return
end

-- Застосунок ----------------------------------------------------------------------------------------------------------
nilka.need_gui()

local function save(key, v)
  local ok, err = sys.set_app_config(nil, key, tostring(v))
  if not ok then ui.notify(err or _("Can't write"), 2500, "error") end
  ui._reload_config()
end

local function read_status() -- -> LEVEL, регіон, райони, від, станом на
  local i = service.info(SERVICE)
  if not i or not i.running then return "stopped" end
  return i.status:match("^(%l+) | (.-) | (.-) | (.-) | (.*)$")
end

-- Область, потім «уся область» або район
local function pick_region()
  local m = ui.Menu(_("Region"))
  local function choose(id)
    save("region", id)
    m:close()
    return true
  end
  for _i, s in ipairs(require("regions")) do
    local mine = s[1] == config.region
    for _j, d in ipairs(s[3]) do mine = mine or d[1] == config.region end
    local idx = m:add(mine and "ok" or nil, s[2], function()
      if #s[3] == 0 then return choose(s[1]) end
      local sub = ui.Menu(s[2])
      sub:add(config.region == s[1] and "ok" or nil, _("Whole region"), function() return choose(s[1]) end)
      sub:separator()
      for _j, d in ipairs(s[3]) do
        sub:add(config.region == d[1] and "ok" or nil, d[2], function() return choose(d[1]) end)
      end
      sub:show()
    end)
    if mine then m:select(idx) end
  end
  m:show()
end

local function sounds_menu()
  local m = ui.Menu(_("Test"))
  local function item(icon, text, name)
    m:add(icon, text, function()
      if config.volume <= 0 then ui.notify(_("Volume is 0"), 2000, "silent") end
      play(name, config.volume)
      if name ~= "off" then show_alert(name, LEVEL_TEXT[name]) end
    end)
  end
  item("warning", LEVEL_TEXT.red, "red")
  item("warning", LEVEL_TEXT.yellow, "yellow")
  item("ok", _("All clear"), "off")
  m.interval = 300
  m.on_tick = sound_tick
  m:show()
  silence()
end

local function quiet_menu()
  local m = ui.Menu(_("Quiet hours"))
  local function hour(key, text)
    local i
    i = m:add("bell", text, string.format("%02d:00", config[key]), function()
      local v = ui.pick_number(text, config[key], {min = 0, max = 23, step = 1, unit = _("h")})
      if v then
        save(key, math.floor(v))
        m:set_value(i, string.format("%02d:00", config[key]))
      end
    end)
  end
  hour("quiet_from", _("From"))
  hour("quiet_to", _("To"))
  m:add("list", _("About quiet hours"), function()
    ui.view_text(_("Quiet hours"), _("In quiet hours only a red alert sounds. Equal hours: off"))
  end)
  m:show()
end

local ABOUT = _("Data: siren.pp.ua (Ukraine Alarm). Red: missiles or a mass drone attack. Yellow: drones. The server does not tell the exact type.\n\nFor a whole region the alert starts with its first district and ends with the last one.\n\nNot an official warning system: the data may be late. Do not rely on it alone.")

-- Сервіс працює у фоні й сам не питає: питаємо тут. Йому діє лише збережена відповідь («Запам'ятати»)
local function allow()
  if nilka.request("net") then return true end
  if nilka.permission("net") == "denied" then
    ui.notify(_("Network not allowed") .. "\n" .. _("Settings / Apps / Permissions"), 5000, "error")
  end
  return false
end

-- Тут дозволили, а сервіс досі без дозволу — відповідь не зберегли; удруге за цей запуск система не спитає
local lost_at, hinted
local function check_saved()
  if read_status() ~= "denied" or nilka.permission("net") ~= "granted" then
    lost_at = nil
    return
  end
  lost_at = lost_at or sys.millis()
  if not hinted and sys.millis() - lost_at > 6000 then
    hinted = true
    ui.notify(_("The service needs a saved answer: open the app again and tick Remember"), 7000, "error")
  end
end

local m = ui.Menu(_("Air alert"))
local i_state, i_region, i_quiet, i_run
local dirty

local function refresh()
  local level, name, areas, since, stale = read_status()
  local r = core.region(config.region or "")
  if level ~= "stopped" and r and name ~= r.name then level, areas, since, stale = "wait", "", "", "" end -- сервіс ще не перечитав
  local text = level == "stopped" and _("Service is off") or LEVEL_TEXT[level or "wait"]
  local value = since and since ~= "" and (_("since %s", since)) or ""
  if areas and areas ~= "" then value = areas .. " " .. value end
  if stale and stale ~= "" then value = _("as of %s", stale) end
  m:set(i_state, {icon = (level == "red" or level == "yellow" or level == "denied") and "warning" or level == "clear" and "ok" or "refresh",
    text = text, value = value})
  m:set_value(i_region, r and r.name or "-")
  m:set_value(i_quiet, config.quiet_from == config.quiet_to and _("off")
    or string.format("%d-%d", config.quiet_from, config.quiet_to))
  m:set_value(i_run, level == "stopped" and _("off") or _("on"))
end

i_state = m:add("refresh", "...", "", function()
  if read_status() == "denied" then
    allow()
  else
    ui.view_text(_("Air alert"), ABOUT)
  end
end)
i_region = m:add("gps", _("Region"), "-", function()
  if read_status() ~= "stopped" then allow() end
  pick_region()
end)
m:slider("volume", _("Volume"), {min = 0, max = 100, step = 5, value = config.volume, unit = "%"},
  function(_m, _i, v) dirty = v end)
m:add("play", _("Test"), sounds_menu)
i_quiet = m:add("bell", _("Quiet hours"), "", quiet_menu)
i_run = m:add("power", _("Service"), "", function()
  local on = read_status() ~= "stopped"
  if not on and not allow() then return end
  local ok, res, err = ui.require_admin(on and service.disable or service.enable, SERVICE, true)
  if ok and not res then ui.notify(err or "?", 3000, "error") end
  refresh()
end)
m:add("list", _("About"), function() ui.view_text(_("Air alert"), ABOUT) end)

local function flush()
  if dirty then save("volume", dirty) end
  dirty = nil
end
m.on_show = refresh
m.on_tick = function()
  flush()
  refresh()
  check_saved()
end
refresh()
if not core.region(config.region or "") then
  if read_status() ~= "stopped" then allow() end
  pick_region()
end
m:show()
flush()
