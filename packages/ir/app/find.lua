-- Готовий пульт для телевізора: бренди — теки бази Flipper-IRDB на картці й пульти з пакета. У бренді багато файлів — перевіряємо
-- на самому телевізорі: по одному коду з кожної групи однакових, а тоді беремо з неї найповніший пульт.

local ir_file = require("ir_file")
local IRDB, READY = "/sd/irdb/TVs", "/usr/apps/ir/remotes"

return function(app) -- -> шлях, назва | nil
  local brands, order = {}, {}
  local function put(name, b)
    local k = name:lower()
    if not brands[k] then
      b.name, brands[k] = name, b
      order[#order + 1] = b
    end
  end
  for _i, e in ipairs(fs.list(IRDB) or {}) do
    if e.dir and e.name:sub(1, 1) ~= "." then put(e.name, {dir = IRDB .. "/" .. e.name}) end
  end
  for _i, n in ipairs(app.names_in(READY)) do put(n, {file = READY .. "/" .. n .. ".ir"}) end
  table.sort(order, function(a, b) return a.name:lower() < b.name:lower() end)

  local names = {}
  for i, b in ipairs(order) do names[i] = b.name end
  local i = ui.menu(_("TV brand"), names)
  if not i then return end
  local brand = order[i]
  if brand.file then return brand.file, brand.name end
  local files = app.names_in(brand.dir)
  if #files == 0 then return app.fail(_("No remotes here")) end
  local function path(n) return brand.dir .. "/" .. n .. ".ir" end
  if #files == 1 then return path(files[1]), brand.name end
  i = ui.menu(brand.name, {_("Find by testing"), _("Choose the model")}) -- моделі — окремо: меню на 40 рядків — це 17 КБ
  if not i then return end
  if i == 2 then
    for k, n in ipairs(files) do names[k] = (n:gsub("_", " ")) end
    for k = #files + 1, #names do names[k] = nil end
    i = ui.menu(brand.name, names)
    if not i then return end
    return path(files[i]), names[i]
  end
  brands, order, names = nil, nil, nil

  -- Група — пульти, чия гучність (або звук, живлення) має той самий протокол і адресу
  ui.notify(_("Reading %d remotes…", #files), 2000, "silent")
  local roles_of = require("roles")
  local groups, by_key = {}, {}
  for _i, n in ipairs(files) do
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
      if i == 1 then return path(g.file), brand.name end
      if i == 2 then break end
      app.send(b)
    end
  end
  app.fail(_("No code fits. Try choosing the model"))
end
