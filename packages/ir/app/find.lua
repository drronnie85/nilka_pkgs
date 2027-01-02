-- Готовий пульт: база Flipper-IRDB одним архівом на картці (ВИД/МАРКА/ПУЛЬТ.ir) і телевізори з пакета. З архіву дістаємо лише вибрану
-- марку. У марки телевізора пультів багато — перевіряємо на ньому самому: по одному коду з кожної групи однакових, а тоді беремо
-- найповніший пульт.

local ir_file = require("ir_file")
local DB, READY = "/sd/irdb.zip", "/usr/apps/ir/remotes"
local URL = "https://raw.githubusercontent.com/drronnie85/nilka_pkgs/main/extra/irdb.zip" -- 1,6 МБ; збирає tools/irdb.py
local TV = "TVs"
local PAGE = sys.has("psram") and 200 or 30 -- рядок меню — ~400 байтів

local function by_name(a, b) return a:lower() < b:lower() end

-- Меню довгого списку: спершу проміжок за абеткою ("Acer — Bush"), потім назва. -> номер | nil
local function pick(title, names)
  if #names <= PAGE then return ui.menu(title, names) end
  while true do
    local pages = {}
    for from = 1, #names, PAGE do
      pages[#pages + 1] = names[from] .. " — " .. names[math.min(from + PAGE - 1, #names)]
    end
    local p = ui.menu(title, pages)
    if not p then return end
    pages = table.move(names, (p - 1) * PAGE + 1, math.min(p * PAGE, #names), 1, {})
    local i = ui.menu(title, pages)
    if i then return (p - 1) * PAGE + i end
  end
end

-- Назви в теці архіву: dirs — теки, інакше пульти без ".ir"
local function names_in(where, dirs)
  local list, err = fs.zip_list(DB, where)
  if not list then return nil, err end
  local out = {}
  for _i, e in ipairs(list) do
    local n = dirs and e.dir and e.name or not dirs and not e.dir and e.name:match("^(.+)%.ir$")
    if n then out[#out + 1] = n end
  end
  table.sort(out, by_name)
  return out
end

local function download(app)
  if not ui.ask(_("Download the remote database?"), _("Flipper-IRDB: 2000 remotes, 1.6 MB, to the SD card. The internet is needed."), true) then return end
  sys.sleep(1200) -- де пам'яті мало, система закриває програму на час завантаження — але не одразу після дотику
  local ok, err = http.download{url = URL, file = DB, title = _("Remote database")}
  if not ok then return app.fail(_(err)) end
  local m = ui.Menu(_("Remote database"))
  m:add("download", _("Downloading…"), "1.6 MB")
  m.interval = 300
  m.on_tick = function() -- готовий файл стає на місце, коли питаємо
    local left, e = http.downloading()
    if e then app.fail(_(e)) end
    if left == 0 then m:close() end
  end
  m:show()
  return fs.exists(DB)
end

local function find(app, tmp) -- tmp — куди розпаковувати. -> шлях, назва | nil
  local kind = TV
  local base = fs.exists(DB)
  if base then
    local kinds, err = names_in("", true)
    if not kinds then return app.fail(_("The remote database is damaged") .. ": " .. tostring(err)) end
    table.sort(kinds, function(a, b) return a == TV and b ~= TV or b ~= TV and by_name(a, b) end)
    local shown = {}
    for i, k in ipairs(kinds) do shown[i] = _((k:gsub("_", " "))) end
    local i = ui.menu(_("What to control?"), shown)
    if not i then return end
    kind = kinds[i]
  end

  local names, ready = base and names_in(kind, true) or {}, {}
  if kind == TV then
    local have = {}
    for _i, n in ipairs(names) do have[n:lower()] = true end
    for _i, n in ipairs(app.names_in(READY)) do
      if not have[n:lower()] then
        ready[n] = READY .. "/" .. n .. ".ir"
        names[#names + 1] = n
      end
    end
    table.sort(names, by_name)
  end
  local more = not base and sys.has("sd") and fs.is_dir("/sd")
  if more then names[#names + 1] = _("Download more…") end
  local i = pick(_("Brand"), names)
  if not i then return end
  if more and i == #names then return download(app) and find(app, tmp) end
  local brand = names[i]
  if ready[brand] then return ready[brand], brand end
  local title = brand:gsub("_", " ")
  local where = kind .. "/" .. brand
  local files = names_in(where)
  if not files or #files == 0 then return app.fail(_("No remotes here")) end
  names = nil

  local function extract(n) -- один пульт
    local ok, err = fs.unzip(DB, where .. "/" .. n .. ".ir", tmp)
    if not ok then return app.fail(err) end
    return tmp .. "/" .. where .. "/" .. n .. ".ir"
  end
  if #files == 1 then return extract(files[1]), title end
  i = kind == TV and ui.menu(title, {_("Find by testing"), _("Choose the model")}) or 2
  if not i then return end
  if i == 2 then
    local shown = {}
    for k, n in ipairs(files) do shown[k] = (n:gsub("_", " ")) end
    i = pick(title, shown)
    if not i then return end
    return extract(files[i]), shown[i]
  end

  -- Група — пульти, чия гучність (або звук, живлення) має той самий протокол і адресу
  ui.notify(_("Reading %d remotes…", #files), 15000, "silent")
  collectgarbage()
  local ok, err = fs.unzip(DB, where, tmp)
  if not ok then return app.fail(err) end
  local function path(n) return tmp .. "/" .. where .. "/" .. n .. ".ir" end
  local roles_of = require("roles")
  local groups, by_key = {}, {}
  for k, n in ipairs(files) do
    if k % 5 == 0 then ui.notify(_("Reading %d / %d…", k, #files), 3000, "silent") end
    local list = ir_file.load(path(n))
    local roles = list and roles_of(list) or {}
    local role = roles.volup and "volup" or roles.mute and "mute" or roles.power and "power"
    if role then
      local b, score = roles[role], 0
      for _r in pairs(roles) do score = score + 1 end
      local key = b.protocol and b.protocol .. b.address or n
      local g = by_key[key]
      if not g then
        g = {count = 0, score = -1}
        by_key[key], groups[#groups + 1] = g, g
      end
      g.count = g.count + 1
      if score > g.score then g.score, g.file, g.role = score, n, role end
    end
    list = nil
    collectgarbage()
  end
  table.sort(groups, function(a, b) return a.count > b.count end)
  files, by_key = nil, nil -- далі потрібна пам'ять на передавач
  collectgarbage()
  if not ui.ask(_("Turn the TV on"), _("Point the device at it: the volume should change. Start?")) then return end
  for k, g in ipairs(groups) do
    local b = roles_of(ir_file.load(path(g.file)))[g.role]
    collectgarbage()
    app.send(b)
    while true do
      i = ui.menu(_("Did the TV react? %d/%d", k, #groups), {_("Yes"), _("No, try the next one"), _("Send again")})
      if not i then return end
      if i == 1 then return path(g.file), title end
      if i == 2 then break end
      app.send(b)
    end
  end
  app.fail(_("No code fits. Try choosing the model"))
end

return find
