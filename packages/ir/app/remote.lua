-- @name    IR Remote
-- @desc    Infrared remotes: ready TV remotes, .ir files, learning from a real remote
-- @author  nilka
-- @version 1.0
-- @icon    icon.png
-- @requires ext
-- @permission pins "Drive the IR transmitter and receiver"
-- @config  tx pin "Transmitter" need=out default="" help="IR LED pin. Empty: the built-in LED, if the board has one"
-- @config  rx pin "Receiver" need=in default="" help="Output of an IR receiver such as VS1838B. Needed only to learn"
-- @config  repeats number "Send repeats" default=1 min=1 max=10 help="How many times a code is transmitted per press"
--
-- Пульт — файл .ir (формат Flipper Zero) у даних застосунку: тап по кнопці одразу її передає, довгий тап — дії. Протоколи,
-- файли й піни — бібліотека ir (/usr/lib/ir.lua).

nilka.need_gui()

local DIR = fs.data_dir() .. "/remotes"
local READY = "/usr/apps/ir/remotes"

local function fail(text) ui.notify(text, 4000, "error") end

local function names_in(dir)
  local out = {}
  for _i, e in ipairs(fs.list(dir) or {}) do
    local n = not e.dir and e.name:match("^(.+)%.ir$")
    if n then out[#out + 1] = n end
  end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end

local function path_of(name) return DIR .. "/" .. name .. ".ir" end

-- Вільна назва файлу пульта: "TV", "TV 2"...
local function free_name(name)
  name = name:gsub('[/\\:*?"<>|]', " "):match("^%s*(.-)%s*$")
  if name == "" then name = _("Remote") end
  local try, n = name, 1
  while fs.exists(path_of(try)) do
    n = n + 1
    try = name .. " " .. n
  end
  return try
end

-- Передача -------------------------------------------------------------------------------------------------

-- Бібліотека й піни — з першою потребою: список пультів показується й без них
local dev
local function device()
  dev = dev or require("ir").open()
  return dev
end

local function send(b)
  local ok, err = device():send(b, tonumber(config.repeats))
  if not ok then fail(_(err or "Send failed")) end
end

local function settings()
  if ui.config() then dev = nil end
end

local function save(r)
  local ok, err = require("ir_file").save(path_of(r.name), r)
  if not ok then fail(_("Could not save") .. ": " .. tostring(err)) end
  return ok
end

-- Дія з edit.lua: код живе в пам'яті, доки вона триває
local function edit(name, ...)
  collectgarbage()
  local r = require("edit"){fail = fail, send = send, save = save, settings = settings, device = device, free_name = free_name}[name](...)
  package.loaded.edit = nil
  collectgarbage()
  return r
end

-- Пульт ----------------------------------------------------------------------------------------------------

local function open_remote(name)
  local r, err = require("ir_file").load(path_of(name))
  if not r then return fail(_(err)) end
  r.name = name
  local m = ui.Menu(name)
  local build
  local function change(fn)
    return function()
      if fn() ~= false then build() end
    end
  end
  function build()
    local sel = m:selected()
    m:clear()
    for _i, b in ipairs(r) do
      local i = m:add("play", b.name, function() send(b) end)
      m:get(i).button = b
    end
    m:separator()
    m:add("refresh", _("Learn a button"), change(function() edit("add_button", r, edit("listen", _("New button"))) end))
    m:add("plus", _("Enter a code"), change(function() edit("add_button", r, edit("manual")) end))
    m:add("edit", _("Rename remote"), function()
      local to = ui.input(_("Name"), r.name)
      if to and to ~= "" and to ~= r.name then
        to = free_name(to)
        if os.rename(path_of(r.name), path_of(to)) then return true end
        fail(_("Could not save"))
      end
    end)
    m:add("trash", _("Delete remote"), function()
      if ui.ask(_("Delete this remote?"), r.name, false) then
        os.remove(path_of(r.name))
        return true
      end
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
end

-- Меню закриваються до того, як діяти: пульт відкривається просто над списком
local function add_remote()
  local how = ui.menu(_("Add a remote"), {_("Ready for a TV"), _("From an .ir file"), _("Empty")})
  if how == 1 then
    local list = names_in(READY)
    local i = ui.menu(_("Ready for a TV"), list)
    return i and edit("import", READY .. "/" .. list[i] .. ".ir", list[i])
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

fs.mkdir(DIR)
local main = ui.Menu(_("IR Remote"))
main.on_show = function(m)
  local sel = m:selected()
  m:clear()
  local list = names_in(DIR)
  for _i, name in ipairs(list) do
    m:add("folder", name, function() open_remote(name) end)
  end
  if #list > 0 then m:separator() end
  m:add("plus", _("Add a remote"), function()
    local name = add_remote()
    if name then open_remote(name) end
  end)
  m:add("settings", _("Settings"), settings)
  if sel then m:select(math.min(sel, m:count())) end
end
main.on_show(main)
main:show()
