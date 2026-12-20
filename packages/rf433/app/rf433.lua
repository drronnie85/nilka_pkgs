-- @name    Remotes
-- @desc    433 MHz OOK remotes: record a signal, save it, replay and manage your keys (CC1101)
-- @author  nilka
-- @version 1.0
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
-- cc1101 (/usr/lib). Keys = збережені сигнали; у кожного своя частота й сирий кадр.

nilka.need_gui() -- графічний: з оболонки — помилка

local CC1101 = require("cc1101")
local DIR = fs.data_dir() .. "/keys"
local MAX_EDGES = 118 -- стільки тривалостей модуль відтворює одним кадром — довше не збережемо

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

-- Збереження ------------------------------------------------------------------------------------------------
-- Кожен ключ — файл DIR/<id>.lua: return {name, first, mhz, durs={...}, created}

local function key_files()
  local out = {}
  for _i, e in ipairs(fs.list(DIR) or {}) do
    if not e.dir then
      local id = e.name:match("^(.+)%.lua$")
      if id then out[#out + 1] = id end
    end
  end
  return out
end

local function load_key(id)
  local f = io.open(DIR .. "/" .. id .. ".lua")
  if not f then return end
  local s = f:read("a")
  f:close()
  local chunk = load(s, "key", "t", {}) -- порожнє середовище: лише таблиця, жодного коду
  if not chunk then return end
  local ok, t = pcall(chunk)
  if ok and type(t) == "table" and type(t.durs) == "table" then
    t.id = id
    return t
  end
end

local function list_keys()
  local out = {}
  for _i, id in ipairs(key_files()) do
    local k = load_key(id)
    if k then out[#out + 1] = k end
  end
  table.sort(out, function(a, b) return (a.created or 0) > (b.created or 0) end)
  return out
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

local function next_name()
  local used = {}
  for _i, id in ipairs(key_files()) do
    local k = load_key(id)
    if k then used[k.name] = true end
  end
  local n = 1
  while used[_("Key %d", n)] do n = n + 1 end
  return _("Key %d", n)
end

-- Опис кадру: кількість фронтів і тривалість
local function summary(k)
  local us = 0
  for _i, v in ipairs(k.durs) do us = us + v end
  return string.format("%d · %d ms", #k.durs, math.floor(us / 1000 + 0.5))
end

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

-- Відтворення й запис --------------------------------------------------------------------------------------

local function send_key(k)
  local r = radio()
  if not r then return end
  if math.abs((r.mhz or 0) - k.mhz) > 0.001 and not r:set_frequency(k.mhz) then
    ui.notify(r:error() or _("Send failed"), 4000, "error")
    return
  end
  -- період уже закінчується своєю синхропаузою, тож повтори — впритул (gap 0)
  local ok = r:send(k.durs, { first_high = k.first == 1, count = tonumber(config.repeats) or 5, gap = 0 })
  ui.notify(ok and _("Sent") or (r:error() or _("Send failed")), 2500, ok and "info" or "error")
end

local review -- вперед

local function record()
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
  if caught then review(caught) end
end

review = function(k)
  local m = ui.Menu(_("Signal"))
  m:add("ok", _("Captured"), summary(k))
  m:add("play", _("Test"), function() send_key(k) end)
  m:add("save", _("Save"), function()
    local name = ui.input(_("Name"), next_name(), false)
    if name and name ~= "" then
      k.name, k.id = name, new_id()
      if save_key(k) then
        ui.notify(_("Saved"))
        return true
      end
      ui.notify(_("Could not save"), 4000, "error")
    end
  end)
  m:add("refresh", _("Record again"), function()
    m:close()
    record()
  end)
  m:show()
end

local function key_menu(k, changed)
  local m = ui.Menu(k.name)
  m:add("play", _("Send"), function() send_key(k) end)
  m:add("settings", _("Rename"), function()
    local name = ui.input(_("Name"), k.name, false)
    if name and name ~= "" and name ~= k.name then
      k.name = name
      save_key(k)
      changed()
      return true -- назва в заголовку зміниться при наступному відкритті
    end
  end)
  m:add("trash", _("Delete"), function()
    if ui.ask(_("Delete this key?"), k.name, false) then
      os.remove(DIR .. "/" .. k.id .. ".lua")
      changed()
      return true
    end
  end)
  m:separator()
  m:add("ok", summary(k))
  m:add("charge", string.format("%.2f MHz", k.mhz))
  if (k.created or 0) > 1600000000 then m:add("bell", os.date("%Y-%m-%d %H:%M", k.created)) end
  m:show()
end

-- Головне меню ---------------------------------------------------------------------------------------------

local function main()
  fs.mkdir(DIR)
  local m = ui.Menu(_("Remotes"))
  local build
  build = function(m)
    local sel = m:selected()
    m:clear()
    m:add("refresh", _("Record"), function()
      record()
      build(m)
    end)
    local keys = list_keys()
    if #keys == 0 then
      m:add("shuffle", _("No keys yet"), "")
    else
      m:separator()
      for _i, k in ipairs(keys) do
        m:add("shuffle", k.name, summary(k), function()
          key_menu(k, function() build(m) end)
          build(m)
        end)
      end
    end
    m:separator()
    m:add("settings", _("Settings"), function() ui.config() end)
    if sel then m:select(math.min(sel, 1)) end
  end
  build(m)
  m:show()
  close_radio()
end

main()
