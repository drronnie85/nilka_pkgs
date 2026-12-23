-- @name    Recorder
-- @desc    Voice recorder: WAV notes from the built-in microphone
-- @author  nilka
-- @version 1.1
-- @icon    icon.png
-- @requires screen mic
-- @permission mic "Record your voice"
-- @permission files "Keep notes in ~/recordings"
-- @config  silence number "Stop after silence" default=0 min=0 max=30 step=1 unit=s help="0 — never; the recording stops by itself when it is quiet for this long"
-- @config  max number "Longest recording" default=60 min=0 max=240 step=10 unit=min help="0 — no limit"

-- Диктофон. Один екран — три стани: чекає (велика кнопка), запис, програвання. Список записів — меню поверх.
-- Керування: тап по кнопках; Лілка: A — головна дія, ← — друга, Select / → — список; B / змах згори — назад.

nilka.need_gui() -- графічний: з оболонки — помилка
nilka.fps = 20
nilka.capture_back = true

local DIR = fs.path(os.getenv("HOME") .. "/recordings")
local W, H = display.width, display.height
local CX = W // 2
local ROUND = display.round
local C = ui.colors()
local RED, GREY, BG = 0xE23438, 0x3A4048, 0x0C0E12
local FG, DIM = 0xF2F4F6, 0x98A0AA

-- Розкладка: круглий — усе по осі, прямокутний — нижче й тісніше
local L = ROUND and {title = 52, time = 84, wave = 168, wave_h = 64, wave_w = 260, main = 262, r = 40, side = 88}
                or  {title = 4, time = 26, wave = 106, wave_h = 52, wave_w = W - 24, main = H - 42, r = 32, side = 84}

local mode = "idle"      -- idle | rec | play
local rec, voice         -- mic.record / голос audio
local path, length       -- файл, що грає, і його довжина
local paused = false
local bars = {}          -- 0..1 — рівень кожної смужки хвилі
local BAR = 5            -- крок смужки, px
local MAX_BARS = L.wave_w // BAR
local message, message_until
local count = 0

local function say(text, sec)
  message, message_until = text, sys.millis() + (sec or 3) * 1000
end

local function clock(s)
  s = math.max(0, math.floor(s))
  if s >= 3600 then return string.format("%d:%02d:%02d", s // 3600, s // 60 % 60, s % 60) end
  return string.format("%02d:%02d", s // 60, s % 60)
end

-- Гучність у висоту: -48 дБ і тихіше — крапка, -5 — на всю
local function height(db)
  return math.max(0, math.min(1, (db + 48) / 43))
end

-- Файли ------------------------------------------------------------------------------------------------------
local function seconds_of(p) -- WAV диктофона: 44 байти заголовка, 32000 Б/с
  return math.max(0, (fs.size(p) or 0) - 44) / (mic.rate * 2)
end

local function recordings() -- найновіші першими (імена — за датою)
  local out = {}
  for _i, e in ipairs(fs.list(DIR) or {}) do
    if not e.dir and e.name:lower():match("%.wav$") then out[#out + 1] = e.name end
  end
  table.sort(out, function(a, b) return a > b end)
  count = #out
  return out
end

local function new_path()
  fs.mkdir(DIR)
  if os.time() > 1600000000 then
    local base = DIR .. "/" .. os.date("%Y-%m-%d %H-%M-%S")
    if not fs.exists(base .. ".wav") then return base .. ".wav" end
  end
  local n = 1 -- годинник ще не йде (немає мережі)
  while fs.exists(string.format("%s/note-%03d.wav", DIR, n)) do n = n + 1 end
  return string.format("%s/note-%03d.wav", DIR, n)
end

-- Запис ------------------------------------------------------------------------------------------------------
local function start_rec()
  local p = new_path()
  local r, err = mic.record(p, {silence = config.silence, max = config.max * 60})
  if not r then return say(_(err)) end
  rec, path, bars, paused, mode = r, p, {}, false, "rec"
  message = nil
  screensaver.inhibit(true)
end

local function end_rec()
  rec:stop()
  local st, err = rec:state()
  rec = nil
  mode = "idle"
  screensaver.inhibit(false)
  if st == "error" then say(_(err), 4) else say(_("Saved")) end
  recordings()
end

-- Програвання ------------------------------------------------------------------------------------------------
-- Хвиля файлу: для кожної смужки — найгучніше з кількох уривків її ділянки
local function waveform(p)
  local out = {}
  local f = io.open(p, "rb")
  if not f then return out end
  local total = math.max(0, (fs.size(p) or 0) - 44) // 2
  local span = total / MAX_BARS
  for i = 0, MAX_BARS - 1 do
    local top = 0
    for k = 0, 2 do
      f:seek("set", 44 + math.floor(i * span + k * span / 3) * 2)
      local s = f:read(128) or ""
      for j = 1, #s - 1, 8 do
        local v = string.unpack("<i2", s, j)
        if v < 0 then v = -v end
        if v > top then top = v end
      end
    end
    out[i + 1] = height(top > 0 and 20 * math.log(top / 32768, 10) or -96)
  end
  f:close()
  return out
end

local function stop_play()
  if voice then audio.stop(voice) end
  voice = nil
  mode, paused = "idle", false
end

local function play(p)
  stop_play()
  local v, err = audio.stream(p)
  if not v then return say(_("Cannot play this file")) end
  voice, path, length, mode = v, p, seconds_of(p), "play"
  message = nil
  bars = waveform(p)
end

-- Список -----------------------------------------------------------------------------------------------------
local function title_of(name) return (name:gsub("%.[wW][aA][vV]$", "")) end

local function item_menu(name) -- -> "play" | "changed" | nil
  local p, result = DIR .. "/" .. name, nil
  local m = ui.Menu(title_of(name))
  m:add("play", _("Play"), clock(seconds_of(p)), function() result = "play" return true end)
  m:add("edit", _("Rename"), function()
    local t = ui.input(_("Rename"), title_of(name))
    t = t and t:gsub('[/\\:*?"<>|]', "-"):gsub("^%s+", ""):gsub("[%s.]+$", "")
    if not t or t == "" or t == title_of(name) then return end
    local to = DIR .. "/" .. t .. ".wav"
    if fs.exists(to) then
      ui.alert(_("Rename"), _("This name is taken"))
      return
    end
    fs.rename(p, to)
    result = "changed"
    return true
  end)
  m:add("trash", _("Delete"), function()
    if ui.ask(_("Delete the recording?"), title_of(name), false) then
      fs.remove(p)
      result = "changed"
      return true
    end
  end)
  m:show()
  return result
end

local function list()
  local m = ui.Menu(_("Recordings"))
  local chosen
  local function fill()
    m:clear()
    local names = recordings()
    for _i, name in ipairs(names) do
      m:add(nil, title_of(name), function(m)
        local r = item_menu(name)
        if r == "play" then
          chosen = DIR .. "/" .. name
          return true
        elseif r == "changed" then
          fill()
        end
      end)
    end
    if #names == 0 then m:add(nil, _("No recordings yet")) end
    m:separator()
    m:add("settings", _("Settings"), function() ui.config() end)
  end
  fill()
  m:show()
  controller.get_state() -- натиснуте в меню — не нам
  if chosen then play(chosen) end
end

-- Дії --------------------------------------------------------------------------------------------------------
local function main_action()
  if mode == "idle" then
    start_rec()
  elseif mode == "rec" then
    end_rec()
  else
    paused = not paused
    audio.pause(voice, paused)
  end
end

local function side_action()
  if mode == "rec" then
    paused = not paused
    rec:pause(paused)
  elseif mode == "play" then
    stop_play()
  elseif mode == "idle" then
    list()
  end
end

-- Кнопки: головна посередині, друга — праворуч (запис: пауза; програвання: стоп; чекає: список)
local function hit(x, y, cx, r) return (x - cx) ^ 2 + (y - L.main) ^ 2 <= (r + 12) ^ 2 end

function nilka.init()
  fs.mkdir(DIR)
  recordings()
end

function nilka.update()
  if rec then
    local st = rec:state()
    if st == "recording" then
      local rms = rec:level(50)
      bars[#bars + 1] = height(rms)
      if #bars > MAX_BARS then table.remove(bars, 1) end
    elseif st ~= "paused" then -- скінчилось само: тиша, межа, помилка
      end_rec()
    end
  elseif voice and not audio.playing(voice) then
    stop_play()
  end
  if message and sys.millis() - message_until > 0 then message = nil end

  local s = controller.get_state()
  if s.back then
    if mode == "rec" then
      end_rec()
    elseif mode == "play" then
      stop_play()
    else
      os.exit()
    end
  elseif s.gesture == "tap" then
    if hit(s.touch.x, s.touch.y, CX + L.side, 26) then
      side_action()
    elseif mode == "rec" or hit(s.touch.x, s.touch.y, CX, L.r) then
      if hit(s.touch.x, s.touch.y, CX, L.r) then main_action() end
    end
  elseif s.a.just_pressed then
    main_action()
  elseif mode == "idle" then
    if s.right.just_pressed or s.select.just_pressed or s.start.just_pressed or s.menu then
      list()
    elseif s.home then
      os.exit()
    end
  elseif s.left.just_pressed or s.right.just_pressed then
    side_action()
  end
  if s.rotate ~= 0 and mode == "play" and feedback then -- енкодер — гучність
    feedback.set_volume(math.max(0, math.min(100, feedback.volume() + s.rotate * 5)))
    say(feedback.volume() .. "%", 1)
  end
end

-- Малювання --------------------------------------------------------------------------------------------------
local function pause_sign(x, y, r, color)
  display.fill_rect(x - r, y - r, r * 2 // 3, r * 2, color, 2)
  display.fill_rect(x + r - r * 2 // 3, y - r, r * 2 // 3, r * 2, color, 2)
end

local function sign(name, x, y, color, size)
  local t = display.symbol(name)
  local w, h = display.text_size(t, size)
  display.text(t, x - w // 2, y - h // 2, color, size)
end

local function draw_wave(progress)
  local x0, mid = CX - L.wave_w // 2, L.wave
  for i = 1, MAX_BARS do
    local v = bars[i]
    local h = v and math.max(3, math.floor(v * L.wave_h)) or 3
    local color = GREY
    if v and mode == "rec" then color = paused and DIM or RED end
    if v and mode == "play" and (i - 1) / MAX_BARS <= progress then color = C.primary end
    display.fill_rect(x0 + (i - 1) * BAR, mid - h // 2, 3, h, color, 1)
  end
end

function nilka.draw()
  display.clear(BG)
  local head, time, progress = _("Recorder"), nil, 0
  if mode == "rec" then
    time = rec:seconds()
    head = paused and _("paused") or title_of(path:match("[^/]+$"))
  elseif mode == "play" then
    local at = math.min(audio.position(voice) or 0, length)
    time, progress = at, length > 0 and at / length or 0
    head = title_of(path:match("[^/]+$"))
  end
  if message then head = message end
  local size = 20
  if display.text_size(head, size) > (ROUND and 220 or W - 16) then size = 14 end
  display.text(head, CX, L.title, message and FG or DIM, size, "center")

  if mode == "idle" then
    display.text(_("Recordings: %d", count), CX, L.wave - 14, DIM, 20, "center")
  else
    display.text(clock(time), CX, L.time, FG, 48, "center")
    draw_wave(progress)
    if mode == "play" then
      display.text(clock(length), CX + L.wave_w // 2 - (ROUND and 4 or 0), L.wave + L.wave_h // 2 + 4, DIM, 14, "right")
    end
  end

  -- головна кнопка
  local y, r = L.main, L.r
  if mode == "play" then
    display.fill_circle(CX, y, r, C.primary)
    if paused then sign("play", CX + 3, y, 0xFFFFFF, 28) else pause_sign(CX, y, r // 3, 0xFFFFFF) end
  else
    display.circle(CX, y, r, FG)
    display.circle(CX, y, r - 1, FG)
    if mode == "rec" then
      local q = r // 2 - 2
      display.fill_rect(CX - q, y - q, q * 2, q * 2, RED, 5)
      if not paused and sys.millis() // 500 % 2 == 0 then -- блимає, поки йде запис
        display.fill_circle(CX - L.side, y, 7, RED)
      end
    else
      display.fill_circle(CX, y, r - 6, RED)
    end
  end
  -- друга кнопка
  local sx = CX + L.side
  display.fill_circle(sx, y, 26, GREY)
  if mode == "idle" then
    sign("list", sx, y, FG, 20)
  elseif mode == "rec" then
    if paused then display.fill_circle(sx, y, 10, RED) else pause_sign(sx, y, 9, FG) end
  else
    display.fill_rect(sx - 9, y - 9, 18, 18, FG, 3)
  end
end
