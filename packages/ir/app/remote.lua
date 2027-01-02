-- @name    IR Remote
-- @desc    Infrared remotes: TV buttons on the screen, 2000 ready ones from Flipper-IRDB, learning from a real remote
-- @author  nilka
-- @version 1.2
-- @icon    icon.png
-- @requires screen ext
-- @permission pins "Drive the IR transmitter and receiver"
-- @permission files "Keep the remote database on the SD card"
-- @permission net "Download the remote database"
-- @config  tx pin "Transmitter" need=out default="" help="IR LED pin. Empty: the built-in LED, if the board has one"
-- @config  rx pin "Receiver" need=in default="" help="Output of an IR receiver such as VS1838B. Needed only to learn"
-- @config  repeats number "Send repeats" default=1 min=1 max=10 help="How many times a code is transmitted per press"
--
-- Пульт — файл .ir (формат Flipper Zero) у даних застосунку. Одразу відкривається останній: кнопки малює pad.lua, що є що у файлі — каже
-- roles.lua, решта — меню (menus.lua), воно ж головний екран: «Назад» з пульта — туди, з нього — вихід. Без PSRAM пам'яті ледь вистачає, тож модулі живуть, лише поки потрібні: на час меню — без екрана пульта. Дотик: тап по кнопці, утримання — повтор, змах убік — сторінка, кільце — гучність або канали.
-- Клавіатура: клавіші підписані на екрані. Кнопки Лілки: хрестовина, A — OK, C / D — гучність, Select — курсор по решті, Start — меню.

nilka.need_gui()
nilka.fps = 25
nilka.fullscreen = true
nilka.capture_back = true
nilka.spin_gestures = false

collectgarbage("incremental", 115, 200) -- прибирати часто: типово купа росте вдвічі, а без PSRAM стільки немає

state = state or {}

local app = {DIR = fs.data_dir() .. "/remotes"}
local pad, input              -- екран і ввід: {функція(стан контролера), ...}; nil — ще не потрібні або відкрито меню
local name, roles             -- відкритий пульт: назва файлу і {роль = кнопка}
local kb                      -- є клавіатура
local dirty = true
local queue = {}              -- що передати: {роль, held}
local hot, hot_until          -- роль, що світиться
local message, message_until
local sent                    -- останній код, рядком

local REPEAT = {volup = true, voldn = true, chup = true, chdn = true, up = true, down = true, left = true, right = true, rew = true, ff = true}
local ELSE = {play = "pause", pause = "play", back = "exit", exit = "back", home = "menu", menu = "home", list = "guide", guide = "list"}

function app.redraw() dirty = true end
function app.fail(text) ui.notify(text, 4000, "error") end

function app.names_in(dir)
  local out = {}
  for _i, e in ipairs(fs.list(dir) or {}) do
    local n = not e.dir and e.name:match("^(.+)%.ir$")
    if n then out[#out + 1] = n end
  end
  table.sort(out, function(a, b) return a:lower() < b:lower() end)
  return out
end

function app.path_of(n) return app.DIR .. "/" .. n .. ".ir" end

local dev
function app.device()
  if not dev then
    collectgarbage()
    dev = require("ir").open()
    collectgarbage() -- після розбору модулів — сміття на кілька КБ
  end
  return dev
end

function app.send(b, held)
  local ok, err = app.device():send(b, tonumber(config.repeats), held)
  if not ok then app.fail(_(err or "Send failed")) end
  return ok
end

function app.settings()
  if ui.config() then dev = nil end
end

local function forget(module)
  package.loaded[module] = nil
  collectgarbage()
end

-- Усе, що довантажили передача й дії меню: перед меню, вибором пульта й новим екраном пам'ять потрібніша
function app.tidy()
  dev = nil
  for _i, m in ipairs{"ir", "ir_file", "ir_bits", "ir_distance", "ir_decode", "roles", "find", "edit"} do package.loaded[m] = nil end
  collectgarbage()
end

local function say(text) message, message_until, dirty = text, sys.millis() + 1500, true end

local function button(role) return roles[role] or roles[ELSE[role]] end

-- Файл пульта -> ролі; кнопки без ролі тут не потрібні (вони — в меню «Усі кнопки»)
local function open(n)
  name = nil
  if not n or not fs.exists(app.path_of(n)) then return end
  local list, err = require("ir_file").load(app.path_of(n))
  forget("ir_file")
  if not list then return app.fail(_(err)) end
  collectgarbage()
  name, roles, state.remote, sent = n, require("roles")(list), n, nil
  forget("roles")
  say(n)
end

local function layout()
  pad, input = nil, nil
  collectgarbage()
  local caps = controller.caps()
  kb = keyboard.connected() and true or false
  pad = require("pad")
  package.loaded.pad = nil
  pad.build(kb, caps.keys and not kb)
  input = {}
  for _i, m in ipairs{kb and "keys" or "", caps.touch and "touch" or "", caps.keys and not kb and "buttons" or ""} do
    if m ~= "" then
      input[#input + 1] = require("input_" .. m)(app, pad, REPEAT)
      forget("input_" .. m)
    end
  end
  dirty = true
end

local function menu()
  pad, input, roles, queue, hot = nil, nil, nil, {}, nil
  if display.release then display.release() end -- кадр: меню накриє його цілком
  app.tidy()
  local n = require("menus")(app, name)
  package.loaded.menus = nil
  sys.sleep(150) -- екран меню віддає свої ~11 КБ, лише коли його вже не видно
  app.tidy()
  open(n)
  if not name then os.exit() end
  layout()
  while kb and keyboard.read() do end -- клавіша, що закрила меню, — не для пульта
end

-- Натиснули: held — утримання, автоповтор
function app.press(role, held)
  if not pad then return end
  if role == "@menu" then
    if not held then menu() end
  elseif role == "@enc" then
    if not held then state.channel = not state.channel end
    dirty = true
  elseif not button(role) then
    if not held then say(_("Not on this remote")) end
  elseif not held or REPEAT[role] and #queue == 0 then
    if #queue < 6 then queue[#queue + 1] = {role, held} end
    hot, hot_until, dirty = role, sys.millis() + 180, true -- спершу видно, тоді передається
  end
end

local function transmit()
  local q = table.remove(queue, 1)
  if not q then return end
  local b = button(q[1])
  if app.send(b, q[2]) then sent = b.protocol and b.name .. " " .. b.protocol or b.name end
  collectgarbage()
  hot, hot_until, dirty = q[1], sys.millis() + 180, true
end

function nilka.init()
  fs.mkdir(app.DIR)
  open(state.remote)
  if not name then open(app.names_in(app.DIR)[1]) end
  if name then layout() end
end

function nilka.update()
  if not name then return menu() end -- перший запуск: одразу «Додати пульт»
  transmit()
  if (keyboard.connected() and true or false) ~= kb then layout() end
  local now = sys.millis()
  if hot and now > hot_until then hot, dirty = nil, true end
  if message and now > message_until then message, dirty = nil, true end
  local s = controller.get_state()
  if s.home and not s.c.pressed and not s.c.just_pressed then os.exit() end -- C на Лілці — теж «додому»
  if s.back then -- назад: курсор -> пульт -> меню з усіма пультами -> вихід
    if not pad.focus then return menu() end
    pad.focus, pad.page, dirty = nil, 1, true
    return
  end
  for _i, f in ipairs(input) do
    f(s)
    if not pad or not input then return end
  end
  if s.rotate ~= 0 then
    local up = s.rotate > 0
    for _i = 1, math.min(3, math.abs(s.rotate)) do
      app.press(state.channel and (up and "chup" or "chdn") or up and "volup" or "voldn")
    end
  end
end

local drawn = 0
function nilka.draw()
  local now = sys.millis()
  if not pad or not dirty and now - drawn < 1000 then return end
  dirty, drawn = false, now
  pad.draw{has = button, hot = hot, name = name, sent = sent, message = message, channel = state.channel, focus = pad.focus}
end
