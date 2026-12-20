-- @name    Remotes
-- @desc    433 MHz OOK remotes: record a signal, save it, replay and manage your keys (CC1101)
-- @author  nilka
-- @version 1.1
-- @icon    icon.png
-- @requires ext
-- @config  freq select "Frequency" default=433.92 options=433.92,315,434.42,868.35,915 unit=MHz help="Carrier of the remote"
-- @config  repeats number "Send repeats" default=5 min=1 max=20 help="How many times a key is transmitted per press"
-- @config  cs pin "CC1101 CS" need=out help="Chip select. Hydra RF on the S3 cap module: EXT 12"
-- @config  gdo0 pin "CC1101 data (GDO0)" need=out help="Raw pulses in and out. Hydra RF: EXT 6"
-- @config  sck pin "SPI SCK" need=out help="Hydra RF: EXT 3"
-- @config  miso pin "SPI MISO" need=in help="Hydra RF: EXT 5"
-- @config  mosi pin "SPI MOSI" need=out help="Hydra RF: EXT 4"
--
-- Запис і відтворення пультів 433 МГц через кеп Hydra RF (CC1101) на модулі розширення. Сирі імпульси — драйвер
-- cc1101 (/usr/lib). Головний екран — пульт: папки й ключі, тап по ключу одразу його передає. Запис, папки, порядок,
-- перейменування й видалення — окремий екран «Керування».

nilka.need_gui() -- графічний: з оболонки — помилка

local CC1101 = require("cc1101")
local DATA = fs.data_dir()
local DIR = DATA .. "/keys"
local TREE = DATA .. "/tree.lua"
local MAX_EDGES = 118 -- стільки тривалостей модуль відтворює одним кадром — довше не збережемо

-- Радіо ----------------------------------------------------------------------------------------------------

-- Радіо з налаштувань (порожнє поле — типовий пін Hydra RF у драйвері)
local function new_radio()
  return CC1101.new{
    sck = config.sck, miso = config.miso, mosi = config.mosi, cs = config.cs, gdo0 = config.gdo0,
    mhz = tonumber(config.freq) or 433.92,
  }
end

-- Одне радіо на весь сеанс; відкривається при першій потребі (скидає й перевіряє чип)
local rf, rf_ok
local function radio()
  if rf_ok then return rf end
  if not ext.available then ui.notify(_("No extension module"), 4000, "error") return end
  if not ext.ready() then ui.notify(_("Module not connected"), 4000, "error") return end
  rf = new_radio()
  local ok, err = rf:begin()
  if not ok then
    ui.notify(err or _("CC1101 not found"), 5000, "error")
    rf = nil
    return
  end
  rf_ok = true
  return rf
end

local function close_radio()
  if rf then rf:close() end
  rf, rf_ok = nil, false
end

-- Ключі -----------------------------------------------------------------------------------------------------
-- Кожен ключ — файл DIR/<id>.lua: return {name, first, mhz, durs={...}, created}

-- Читає файл-таблицю без жодного коду (порожнє середовище)
local function read_table(path)
  local f = io.open(path)
  if not f then return end
  local s = f:read("a")
  f:close()
  local chunk = load(s, "data", "t", {})
  if not chunk then return end
  local ok, t = pcall(chunk)
  if ok and type(t) == "table" then return t end
end

local function load_key(id)
  local t = read_table(DIR .. "/" .. id .. ".lua")
  if t and type(t.durs) == "table" then
    t.id = id
    t.name = tostring(t.name or id)
    t.mhz = tonumber(t.mhz) or 433.92
    return t
  end
end

local function save_key(k)
  fs.mkdir(DIR)
  local f, e = io.open(DIR .. "/" .. k.id .. ".lua", "w")
  if not f then return nil, e end
  f:write("return {\n")
  f:write(string.format("  name = %q,\n", k.name))
  f:write(string.format("  first = %d, mhz = %s, created = %d,\n", k.first or 0, tostring(k.mhz), k.created or 0))
  f:write("  durs = {" .. table.concat(k.durs, ",") .. "},\n")
  f:write("}\n")
  f:close()
  return true
end

local function new_id()
  local base = os.time() > 1600000000 and os.date("%Y%m%d-%H%M%S") or "key"
  local id, n = base, 1
  while fs.exists(DIR .. "/" .. id .. ".lua") do
    n = n + 1
    id = base .. "-" .. n
  end
  return id
end

-- Опис кадру: кількість фронтів і тривалість
local function summary(k)
  local us = 0
  for _i, v in ipairs(k.durs) do us = us + v end
  return string.format("%d · %d ms", #k.durs, math.floor(us / 1000 + 0.5))
end

-- Дерево: папки й порядок -----------------------------------------------------------------------------------
-- tree.lua: return { {folder = "Гараж", items = { {key = "id"}, ... }}, {key = "id"}, ... }
-- У пам'яті вузол папки — {folder = name, items = {...}}, вузол ключа — {key = id, k = <ключ>}.

local root = { folder = "", items = {} }

local function walk(folder, fn)
  for _i, e in ipairs(folder.items) do
    fn(e, folder)
    if e.folder then walk(e, fn) end
  end
end

local function load_tree()
  local seen = {}
  local function build(list)
    local out = {}
    for _i, e in ipairs(type(list) == "table" and list or {}) do
      if type(e) == "table" then
        if type(e.folder) == "string" then
          out[#out + 1] = { folder = e.folder, items = build(e.items) }
        elseif type(e.key) == "string" and not seen[e.key] then
          local k = load_key(e.key)
          if k then
            seen[e.key] = true
            out[#out + 1] = { key = e.key, k = k }
          end
        end
      end
    end
    return out
  end
  root = { folder = "", items = build(read_table(TREE)) }
  -- ключі, яких нема в дереві (записані старою версією, покладені вручну) — у корінь, новіші вище
  local extra = {}
  for _i, e in ipairs(fs.list(DIR) or {}) do
    local id = not e.dir and e.name:match("^(.+)%.lua$")
    if id and not seen[id] then
      local k = load_key(id)
      if k then extra[#extra + 1] = { key = id, k = k } end
    end
  end
  table.sort(extra, function(a, b) return (a.k.created or 0) > (b.k.created or 0) end)
  for _i, e in ipairs(extra) do root.items[#root.items + 1] = e end
end

local function save_tree()
  local out = { "return {\n" }
  local function dump(list, ind)
    for _i, e in ipairs(list) do
      if e.folder then
        out[#out + 1] = string.format("%s{ folder = %q, items = {\n", ind, e.folder)
        dump(e.items, ind .. "  ")
        out[#out + 1] = ind .. "} },\n"
      else
        out[#out + 1] = string.format("%s{ key = %q },\n", ind, e.key)
      end
    end
  end
  dump(root.items, "  ")
  out[#out + 1] = "}\n"
  fs.mkdir(DATA)
  local f = io.open(TREE, "w")
  if not f then
    ui.notify(_("Could not save"), 4000, "error")
    return
  end
  f:write(table.concat(out))
  f:close()
end

local function count_keys(folder)
  local n = 0
  walk(folder, function(e) if e.key then n = n + 1 end end)
  return n
end

local function index_of(folder, e)
  for i, x in ipairs(folder.items) do if x == e then return i end end
end

local function next_name()
  local used = {}
  walk(root, function(e) if e.key then used[e.k.name] = true end end)
  local n = 1
  while used[_("Key %d", n)] do n = n + 1 end
  return _("Key %d", n)
end

-- Сигнал ----------------------------------------------------------------------------------------------------

-- Кадр схожий на пульт, а не на шум: майже всі тривалості — біля кількох типових значень
local function looks_real(d)
  if #d < 16 then return false end
  local bins = {}
  for _i, v in ipairs(d) do
    local b = v // 50
    bins[b] = (bins[b] or 0) + 1
  end
  local counts = {}
  for _b, c in pairs(bins) do counts[#counts + 1] = c end
  table.sort(counts, function(a, b) return a > b end)
  local top = 0
  for i = 1, math.min(4, #counts) do top = top + counts[i] end
  return top / #d > 0.8
end

-- Пульт шле код кілька разів поспіль, розділяючи синхропаузою (найдовша тривалість). Виділяємо один період:
-- від однієї синхропаузи до наступної (дані + власна синхропауза) — його й повторюватимемо при передачі.
-- Рівень кожної тривалості: first xor парність індексу. -> {один період}, рівень першої тривалості періоду.
local function extract_period(durs, first)
  local n = #durs
  if n < 24 then return durs, first end
  local mx = 0
  for _i, v in ipairs(durs) do if v > mx then mx = v end end
  local syncs = {} -- довгі паузи — межі повторів
  for i = 1, n do if durs[i] >= mx * 0.6 then syncs[#syncs + 1] = i end end
  if #syncs < 2 then return durs, first end
  -- найчастіша відстань між сусідніми синхро — довжина періоду
  local gaps = {}
  for j = 2, #syncs do
    local g = syncs[j] - syncs[j - 1]
    gaps[g] = (gaps[g] or 0) + 1
  end
  local period, best = nil, 0
  for g, c in pairs(gaps) do if c > best then period, best = g, c end end
  if not period or period < 16 or period > MAX_EDGES then return durs, first end
  for j = 2, #syncs do
    local a = syncs[j - 1]
    if syncs[j] - a == period then
      local seg = {}
      for i = a + 1, syncs[j] do seg[#seg + 1] = durs[i] end
      return seg, first ~ (a & 1) -- рівень durs[a+1]
    end
  end
  return durs, first
end

local function send_key(k)
  local r = radio()
  if not r then return end
  if math.abs((r.mhz or 0) - k.mhz) > 0.001 and not r:set_frequency(k.mhz) then
    ui.notify(r:error() or _("Send failed"), 4000, "error")
    return
  end
  -- період уже закінчується своєю синхропаузою, тож повтори — впритул (gap 0)
  local ok = r:send(k.durs, { first_high = k.first == 1, count = tonumber(config.repeats) or 5, gap = 0 })
  if ok then
    ui.notify(_("Sent: %s", k.name), 1500, "silent")
  else
    ui.notify(r:error() or _("Send failed"), 4000, "error")
  end
end

-- Записати сигнал -> ключ (ще не збережений) або nil
local function capture()
  local r = radio()
  if not r then return end
  if not r:receive() then
    ui.notify(r:error() or _("Receive failed"), 4000, "error")
    return
  end
  local caught
  local m = ui.Menu(_("Recording"))
  m:add("refresh", _("Press the remote..."), "")
  m.interval = 50
  m.on_tick = function(m)
    if caught then return end
    -- великий gap — щоб у кадр потрапило кілька повторів (між ними — синхропауза, коротша за цей поріг)
    local d, first = r:capture{ timeout = 800, gap = 20000, min = 100, max = 384 }
    if d and #d >= 24 then
      local seg, fl = extract_period(d, first or 0)
      if looks_real(seg) and #seg <= MAX_EDGES then
        caught = { durs = seg, first = fl, mhz = r.mhz, created = os.time() }
        m:close()
      end
    end
  end
  m:show()
  r:idle()
  return caught
end

-- Запис у папку: прийняти, перевірити, зберегти під назвою
local function record(folder)
  local k = capture()
  while k do
    local again
    local m = ui.Menu(_("Signal"))
    m:add("ok", _("Captured"), summary(k))
    m:add("play", _("Test"), function() send_key(k) end)
    m:add("save", _("Save"), function()
      local name = ui.input(_("Name"), next_name(), false)
      if name and name ~= "" then
        k.name, k.id = name, new_id()
        if save_key(k) then
          folder.items[#folder.items + 1] = { key = k.id, k = k }
          save_tree()
          ui.notify(_("Saved"))
          return true
        end
        ui.notify(_("Could not save"), 4000, "error")
      end
    end)
    m:add("refresh", _("Record again"), function()
      again = true
      return true
    end)
    m:show()
    k = again and capture() or nil
  end
end

-- Керування -------------------------------------------------------------------------------------------------

-- Вибрати папку-призначення для e (не саму e і не вкладені в неї). -> папка або nil
local function pick_folder(e)
  local list, names = { root }, { "/ " .. _("Remotes") }
  local function add(folder, depth)
    for _i, x in ipairs(folder.items) do
      if x.folder and x ~= e then
        list[#list + 1] = x
        names[#names + 1] = string.rep("  ", depth + 1) .. x.folder
        add(x, depth + 1)
      end
    end
  end
  add(root, 0)
  local i = ui.menu(_("Move to"), names)
  return i and list[i]
end

-- Дії з ключем у керуванні
local function key_actions(e, folder)
  local k = e.k
  local m = ui.Menu(k.name)
  m:add("play", _("Test"), function() send_key(k) end)
  m:add("edit", _("Rename"), function(m)
    local name = ui.input(_("Name"), k.name, false)
    if name and name ~= "" and name ~= k.name then
      k.name = name
      save_key(k)
      m:close() -- заголовок застарів
    end
  end)
  m:add("folder", _("Move to folder"), function()
    local to = pick_folder(e)
    if to and to ~= folder then
      table.remove(folder.items, index_of(folder, e))
      to.items[#to.items + 1] = e
      save_tree()
      return true
    end
  end)
  m:add("trash", _("Delete"), function()
    if ui.ask(_("Delete this key?"), k.name, false) then
      os.remove(DIR .. "/" .. k.id .. ".lua")
      table.remove(folder.items, index_of(folder, e))
      save_tree()
      return true
    end
  end)
  m:separator()
  m:add("ok", summary(k))
  m:add("charge", string.format("%.2f MHz", k.mhz))
  if (k.created or 0) > 1600000000 then m:add("bell", os.date("%Y-%m-%d %H:%M", k.created)) end
  m:show()
end

-- Екран керування папкою: запис сюди, нова папка, вміст (тап — дії, довгий тап — перенести вище/нижче)
local function manage(folder, parent)
  local m = ui.Menu(folder == root and _("Manage") or folder.folder)
  local function build()
    local sel = m:selected()
    m:clear()
    m:add("refresh", _("Record here"), function()
      record(folder)
      build()
    end)
    m:add("plus", _("New folder"), function()
      local name = ui.input(_("Folder name"), "", false)
      if name and name ~= "" then
        folder.items[#folder.items + 1] = { folder = name, items = {} }
        save_tree()
        build()
      end
    end)
    if #folder.items > 0 then
      m:separator(_("Hold to reorder"))
      for _i, e in ipairs(folder.items) do
        local i
        if e.folder then
          i = m:add("folder", e.folder, tostring(count_keys(e)), function()
            manage(e, folder)
            build()
          end)
        else
          i = m:add("file", e.k.name, summary(e.k), function()
            key_actions(e, folder)
            build()
          end)
        end
        m:get(i).entry = e
      end
    end
    m:separator()
    if folder == root then
      m:add("settings", _("Radio settings"), function()
        ui.config()
        close_radio() -- піни / частота могли змінитись — наступна передача відкриє заново
      end)
    else
      m:add("edit", _("Rename folder"), function()
        local name = ui.input(_("Folder name"), folder.folder, false)
        if name and name ~= "" and name ~= folder.folder then
          folder.folder = name
          save_tree()
          m:close() -- заголовок застарів
        end
      end)
      m:add("folder", _("Move to folder"), function()
        local to = pick_folder(folder)
        if to and to ~= parent then
          table.remove(parent.items, index_of(parent, folder))
          to.items[#to.items + 1] = folder
          save_tree()
          return true
        end
      end)
      m:add("trash", _("Delete folder"), function()
        local n = count_keys(folder)
        local text = n > 0 and _("%d keys will move up a level", n) or folder.folder
        if ui.ask(_("Delete this folder?"), text, false) then
          local at = index_of(parent, folder)
          table.remove(parent.items, at)
          for j, x in ipairs(folder.items) do table.insert(parent.items, at + j - 1, x) end
          save_tree()
          return true
        end
      end)
    end
    if sel then m:select(math.min(sel, m:count())) end
  end
  m.on_menu = function(m, i)
    local it = m:get(i)
    if it and it.entry then m:move(i) end
  end
  m.on_move_end = function(m)
    local order = {}
    for i = 1, m:count() do
      local it = m:get(i)
      if it.entry then order[#order + 1] = it.entry end
    end
    folder.items = order
    save_tree()
    build()
  end
  build()
  m:show()
end

-- Пульт: тап по ключу — передати, по папці — відкрити ------------------------------------------------------

local function remote(folder)
  local m = ui.Menu(folder == root and _("Remotes") or folder.folder)
  local function build()
    local sel = m:selected()
    m:clear()
    for _i, e in ipairs(folder.items) do
      if e.folder then
        m:add("folder", e.folder, tostring(count_keys(e)), function() remote(e) end)
      else
        m:add("play", e.k.name, function() send_key(e.k) end)
      end
    end
    if #folder.items == 0 then
      m:add("shuffle", folder == root and _("No keys yet") or _("Empty folder"), "", function()
        if folder == root then manage(root) end
      end)
    end
    if folder == root then
      m:separator()
      m:add("edit", _("Manage"), function() manage(root) end)
    end
    if sel then m:select(math.min(sel, m:count())) end
  end
  m.on_show = build -- повернулись із керування / папки — дерево могло змінитись
  build()
  m:show()
end

fs.mkdir(DIR)
load_tree()
remote(root)
close_radio()
