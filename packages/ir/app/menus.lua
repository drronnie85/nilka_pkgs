-- Меню поверх пульта: вибір пульта, додавання, усі кнопки списком (зміна, запис). Окремо від remote.lua — у пам'яті лише поки відкрите.

local app

-- Вільна назва файлу пульта: "TV", "TV 2"...
local function free_name(name)
  name = name:gsub('[/\\:*?"<>|]', " "):match("^%s*(.-)%s*$")
  if name == "" then name = _("Remote") end
  local try, n = name, 1
  while fs.exists(app.path_of(try)) do
    n = n + 1
    try = name .. " " .. n
  end
  return try
end

local function save(r)
  local ok, err = require("ir_file").save(app.path_of(r.name), r)
  if not ok then app.fail(_("Could not save") .. ": " .. tostring(err)) end
  return ok
end

-- Дія з модуля, потрібного зрідка: код живе в пам'яті, доки вона триває
local function once(module, ...)
  collectgarbage()
  local r, r2 = require(module)(app, ...)
  package.loaded[module] = nil
  collectgarbage()
  return r, r2
end

local function edit(action, ...) return once("edit", action, ...) end

-- -> нова назва | nil
local function rename(name)
  local to = ui.input(_("Name"), name)
  if not to or to == "" or to == name then return end
  to = free_name(to)
  if os.rename(app.path_of(name), app.path_of(to)) then return to end
  app.fail(_("Could not save"))
end

local function delete(name) return ui.ask(_("Delete this remote?"), name, false) and os.remove(app.path_of(name)) end

-- Усі кнопки пульта. -> його назва тепер; nil — видалено
local function buttons(name)
  local r, err = require("ir_file").load(app.path_of(name))
  if not r then return app.fail(_(err)) end
  r.name = name
  local m = ui.Menu(r.name)
  local gone, build
  local function change(fn)
    return function()
      if fn() ~= false then build() end
    end
  end
  function build()
    local sel = m:selected()
    m:clear()
    for _i, b in ipairs(r) do
      local i = m:add("play", b.name, function() app.send(b) end)
      m:get(i).button = b
    end
    m:separator()
    m:add("refresh", _("Learn a button"), change(function() edit("add_button", r, edit("listen", _("New button"))) end))
    m:add("plus", _("Enter a code"), change(function() edit("add_button", r, edit("manual")) end))
    m:add("edit", _("Rename remote"), function()
      local to = rename(r.name)
      if not to then return end
      for _i, b in ipairs(r) do if b.raw then b.file = app.path_of(to) end end
      r.name = to
      return true
    end)
    m:add("trash", _("Delete remote"), function()
      gone = delete(r.name)
      return gone
    end)
    if sel then m:select(math.min(sel, m:count())) end
  end
  m.on_menu = function(m, i)
    local it = m:get(i)
    if it and it.button then
      if edit("button_actions", r, it.button) then
        m:move(i)
      else
        build()
      end
    end
  end
  m.on_move_end = function(m)
    local n = 0
    for i = 1, m:count() do
      local b = m:get(i).button
      if b then
        n = n + 1
        r[n] = b
      end
    end
    save(r)
    build()
  end
  build()
  m:show()
  return not gone and r.name or nil
end

-- -> назва нового пульта | nil
local function add()
  local how = ui.menu(_("Add a remote"), {_("Ready-made"), _("From an .ir file"), _("Empty")})
  if how == 1 then
    local tmp = fs.cache_dir() .. "/irdb"
    local path, name = once("find", tmp)
    path = path and edit("import", path, name)
    fs.remove_all(tmp)
    return path
  elseif how == 2 then
    local p = ui.pick_file(_("From an .ir file"), nil, {"ir"})
    return p and edit("import", p, p:match("([^/]+)%.%w+$"))
  elseif how == 3 then
    local name = ui.input(_("Name"), "")
    if not name or name == "" then return end
    name = free_name(name)
    return save{name = name} and name
  end
end

-- Зайві пульти: вибрати й видалити, одразу кілька
local function delete_some()
  while true do
    local names = app.names_in(app.DIR)
    local i = #names > 0 and ui.menu(_("Delete remotes"), names)
    if not i then return end
    delete(names[i])
  end
end

-- Головне меню; open — відкритий пульт або nil. -> назва пульта, який показати | nil — вихід («Назад»)
local function main(open)
  local m, after, chosen = ui.Menu(_("IR Remote")), nil, nil
  local first = true
  m.on_show = function(m)
    local sel = m:selected()
    if open and not fs.exists(app.path_of(open)) then open = app.names_in(app.DIR)[1] end
    m:clear()
    if open then
      m:add("list", _("All buttons"), function() open = buttons(open) or app.names_in(app.DIR)[1] end)
      m:separator()
    end
    for _i, name in ipairs(app.names_in(app.DIR)) do
      local i = m:add(name == open and "ok" or "folder", name, function()
        chosen = name
        return true
      end)
      m:get(i).remote = name
      if first and name == open then sel = i end
    end
    first = false
    m:add("plus", _("Add a remote"), function()
      after = add -- далі — коли меню вже закрите: пам'яті треба багато (вибір піна — теж)
      return true
    end)
    if open then m:add("trash", _("Delete remotes"), delete_some) end
    m:add("settings", _("Settings"), function()
      after = app.settings
      return true
    end)
    if sel then m:select(math.min(sel, m:count())) end
  end
  m.on_menu = function(m, i) -- меню пункту: лише цей пульт
    local name = m:get(i) and m:get(i).remote
    if not name then return end
    local what = ui.menu(name, {_("Rename"), _("Delete")})
    if what == 1 then
      local to = rename(name)
      if to and name == open then open = to end
    elseif what == 2 then
      delete(name)
    end
    m:on_show()
  end
  m.on_show(m)
  m:show()
  if not after then return chosen end
  m = nil
  app.tidy()
  local name = after()
  app.tidy()
  if name then return name end
  return main(open)
end

return function(a, open)
  app = a
  app.save, app.free_name = save, free_name
  return main(open)
end
