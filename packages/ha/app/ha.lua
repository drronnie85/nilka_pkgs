-- @name    Home Assistant
-- @desc    Control your Home Assistant: lights, climate, covers, media, scenes
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires screen wifi
-- @permission net "Connect to your Home Assistant"
-- Переклади — lang/uk.lua (ключ — англійський текст, у коді _("...")).

-- Пульт Home Assistant: головний екран — вибране й кімнати, далі пристрої кімнати. Дотик — увімкнути / вимкнути або відкрити,
-- довгий дотик (Tab, Start) — подробиці й вибране. api.lua — зв'язок, things.lua — види пристроїв і шаблони, details.lua — один пристрій.

nilka.need_gui()

local api, things = require("api"), require("things")
state = state or {}
state.favorites = state.favorites or {}

local app = {}
local REFRESH = 5000 -- мс між запитами стану, поки екран відкритий
local PAGE = sys.has("psram") and 100 or 20 -- рядок меню — ~400 байтів

function app.fail(text) ui.notify(text or _("Something went wrong"), 4000, "error") end

local function index(id)
  for i, f in ipairs(state.favorites) do
    if f == id then return i end
  end
end
function app.is_favorite(id) return index(id) ~= nil end
function app.favorite(id)
  local i = index(id)
  if i then table.remove(state.favorites, i) else table.insert(state.favorites, id) end
end

-- ---------------------------------------------------------------- вхід

local function sign_in()
  local url = ui.input(_("Home Assistant address"), api.url or "homeassistant.local", "plain")
  url = url and api.address(url)
  if not url then return end
  local user = state.user or ""
  while true do
    user = ui.input(_("User name"), user, "plain")
    if not user or user == "" then return end
    local pass = ui.input(_("Password"), "", "password")
    if not pass then return end
    ui.notify(_("Connecting…"), 3000, "silent")
    local ok, err = api.login(url, user, pass, function() return ui.input(_("Code from the authenticator app"), "", "plain") end)
    if ok then
      state.user = user
      ui.notify(_("Signed in"), 1500, "silent")
      return true
    end
    if err then ui.alert(_("Could not sign in"), err) end
  end
end

local function account()
  local m = ui.Menu(_("Account"))
  m:add("home", api.url)
  m:add("power", _("Sign out"), function()
    if not ui.ask(_("Sign out?"), _("Favorites will stay."), false) then return end
    api.logout()
    return true
  end)
  m:show()
end

-- ---------------------------------------------------------------- списки
-- Екрани не лежать один на одному: меню закривається, а тоді відкривається наступне, — без PSRAM двом разом тісно.

-- Меню з пристроями: put(рядок відповіді) додає пункт, show() -> що далі: id пристрою (подробиці) | те, що поставили в next | nil — «Назад»; at — пункт, на якому стояли
local function devices(title)
  local m, ids, states, by_id = ui.Menu(title), {}, {}, {}
  local l = {menu = m}
  local poll, soon -- запит у фоні; коли оновити
  local last = sys.millis()

  local function tap(_m, i) -- один на всі рядки
    local id = ids[i]
    local kind, domain = things.kind(id)
    if not kind.tap then
      l.next, l.at = id, i
      return true
    end
    local ok, err = api.call(domain .. "." .. kind.tap, {entity_id = id})
    if not ok then return app.fail(err) end
    if kind.tap == "toggle" then -- одразу, а справжній стан — з наступним оновленням
      states[i] = states[i] == "on" and "off" or "on"
      m:set_value(i, things.value(id, states[i]))
    else
      ui.notify(_("Done"), 1000, "silent")
    end
    soon = sys.millis() + 1000
  end

  function l.put(line)
    local id, s, extra, name = line:match("^([%w_]+%.[%w_]+)\t([^\t]*)\t([^\t]*)\t(.*)$")
    if not id then return end
    local i = m:add(things.kind(id).icon, name, things.value(id, s, extra), tap)
    ids[i], states[i], by_id[id] = id, s, i
  end

  m.interval = 300
  m.on_tick = function()
    if poll then
      local text = poll()
      if text == nil then return end
      poll, last = nil, sys.millis()
      if soon then return end -- щойно щось змінили: відповідь старша за дію
      for id, s, extra in (text or ""):gmatch("([%w_]+%.[%w_]+)\t([^\t]*)\t([^\t\n]*)\t[^\n]*") do
        local i = by_id[id]
        if i then
          states[i] = s
          m:set_value(i, things.value(id, s, extra))
        end
      end
    elseif next(by_id) and sys.millis() >= (soon or last + REFRESH) then
      soon = nil
      local list = {}
      for _i, id in pairs(ids) do list[#list + 1] = id end
      poll = api.start(things.rows(list))
    end
  end
  m.on_menu = function(_m, i)
    if not ids[i] then return end
    l.next, l.at = ids[i], i
    m:close()
  end

  function l.show(sel)
    if sel then m:select(math.min(sel, m:count())) end
    m:show()
    return l.next
  end
  return l
end

local function details(id)
  collectgarbage()
  require("details")(app, id)
  package.loaded.details = nil
  collectgarbage()
end

local function room(area, name)
  local from, sel = 1, nil
  while true do
    local l = devices(name)
    local text, err = api.render(things.room(area, from, from + PAGE - 1))
    if not text then return app.fail(err) end
    local all = tonumber(text:match("^#(%d+)")) or 0
    for line in text:gmatch("[^\n]+") do l.put(line) end
    text = nil
    if from + PAGE <= all then
      l.menu:add("right", _("More…"), tostring(all - from - PAGE + 1), function() l.next = 1 return true end)
    end
    if all == 0 then l.menu:add("list", _("Nothing here")) end
    local to = l.show(sel)
    sel = l.at
    l = nil
    collectgarbage()
    if to == 1 then
      from, sel = from + PAGE, nil
    elseif to then
      details(to)
    elseif from > 1 then -- «Назад» з другої сторінки — на першу
      from, sel = from - PAGE, nil
    else
      return
    end
  end
end

-- Головний екран. -> пункт, на якому стояли | nil — вихід
local function home(sel)
  local l = devices("Home Assistant")
  local m = l.menu
  local text, err = api.render(things.home(state.favorites))
  if not text then
    m:add("warning", err)
    m:add("refresh", _("Try again"), function() l.next = {} return true end)
  else
    for line in text:gmatch("[^\n]+") do
      local id, on, name = line:match("^@\t([^\t]*)\t%d+\t(%d+)\t(.*)$")
      if id then
        if name == "" then name = _("No room") end
        m:add("home", name, on ~= "0" and _("Lights: %s", on) or "", function(_m, i)
          l.next, l.at = {room = id, name = name}, i
          return true
        end)
      else
        l.put(line)
      end
    end
    if #state.favorites == 0 then m:add("ok", _("No favorites yet"), function()
      ui.alert(_("Favorites"), _("Open a room, hold a device (Tab on a keyboard) and add it to favorites. It will be here."))
    end) end
  end
  text = nil
  m:separator()
  m:add("settings", _("Account"), function(_m, i) l.next, l.at = {account = true}, i return true end)
  local to = l.show(sel)
  sel = l.at or 1
  l, m = nil, nil
  collectgarbage()
  if not to then return end
  if type(to) == "string" then
    details(to)
  elseif to.room then
    room(to.room, to.name)
  elseif to.account then
    account()
  end
  return sel
end

local sel
while true do
  if not api.refresh and not sign_in() then return end
  sel = home(sel)
  if not sel then return end
  collectgarbage()
end
