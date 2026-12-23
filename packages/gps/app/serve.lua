-- Сервіс gps: єдиний, хто читає порт приймача. Стан для всіх — рядком service.set_status (розбір — /usr/lib/gps.lua).
-- Налаштування — config (@config у gps.lua), зміни підхоплює сам.
local Parser = require("parser")

local BAUDS = {9600, 115200, 38400, 57600, 19200, 4800}
local KEYS = {"rx", "tx", "baud", "proto"}
local FRESH_MS = 5000
local ROLLOVER = 1024 * 7 * 24 * 60 -- хв: старі приймачі помиляються рівно на 1024 тижні — це не підміна

-- Підміна сигналу (спуфінг) майже завжди видає себе часом: супутники — точний годинник, а він розходиться з нашим (NTP).
-- true | false; nil — невідомо (годинник не виставлено, приймач ще не сказав дати)
local function spoofed(p)
  if not p.stamp or not time.now() then return nil end
  local d = math.abs(p.stamp - os.time() // 60) % ROLLOVER
  return math.min(d, ROLLOVER - d) > 5
end

return function()
  local p, port, src, baud, state, err
  local opened_at, heard, tries, asked = 0, 0, 0, 0
  local try = 1 -- номер у BAUDS
  local good0, bytes = 0, 0 -- від відкриття: розібрано до нього, байтів після
  local sign, seen, published_at = nil, nil, 0
  local fake = false -- остання точка — підміна: лишається й тоді, коли сигнал зник

  local function close()
    if port then ext.uart_end(port) end
    port = nil
  end

  local function failed(s, e)
    close()
    state, err = s, e
  end

  local function open()
    close()
    local now = sys.millis()
    opened_at, heard, tries, asked, bytes, good0 = now, now, 0, now, 0, p.good
    p.buf, err = "", nil
    baud = math.tointeger(tonumber(config.baud)) or BAUDS[try]
    if config.rx == "" then return failed("no_pin") end
    local rx = ext.pin(config.rx)
    if not rx then return failed("error", "unknown pin " .. config.rx) end
    src = rx:find("^EXT") and "module" or "board"
    if not ext.ready(rx) then return failed("no_link") end
    local p1, why = ext.uart_begin(rx, config.tx, baud)
    if not p1 then
      if nilka.permission("pins") ~= "granted" then return failed("no_perm") end -- дозволять — за секунду відкриє
      local e = ext.error()
      return failed("error", e and e ~= "" and e or why or "?")
    end
    port = p1
    state = "no_data"
  end

  local function read()
    if not ext.ready(config.rx) then error("no link", 0) end
    local n = ext.uart_available(port)
    return n > 0 and ext.uart_read(port, math.min(n, 512)) or ""
  end

  local function pump()
    local now = sys.millis()
    if not port then
      if now - opened_at >= 1000 then open() end
      if not port then return end
    end
    for _i = 1, 8 do
      local ok, data = pcall(read)
      if not ok then -- зник модуль / порт закрив інший скрипт: за секунду — знову
        if not ext.ready(config.rx) then return failed("no_link") end
        return failed("error", tostring(data))
      end
      if data == "" then break end
      heard, bytes = now, bytes + #data
      p:feed(data)
    end
    local talks = p.good > good0
    if now - heard > FRESH_MS then
      state = "no_data"
      return open() -- порт міг забрати інший скрипт, модуль — перезапуститись
    elseif talks then
      state = p.at and now - p.at <= FRESH_MS and "fix" or "no_fix"
      if state == "fix" then
        fake = spoofed(p) or false
        if fake then state = "spoof" end
      end
    elseif bytes > 0 and now - opened_at > 2500 then
      state = "garbage"
      if config.baud == "auto" then -- байти є, а повідомлень немає: інша швидкість
        try = try % #BAUDS + 1
        open()
        state = "garbage"
        return
      end
    end
    -- Протокол: попросити приймач (u-blox), якщо шле не той. Тричі — далі, мабуть, не u-blox або не підключено TX
    local can = config.tx ~= ""
    if talks and can and config.proto ~= "auto" and p.proto ~= config.proto and tries < 3 and now - asked > 3000 then
      tries, asked = tries + 1, now
      for _i, m in ipairs(Parser.setup(config.proto)) do
        ext.uart_write(port, m)
      end
    end
  end

  local function status()
    local t = {state}
    local function put(k, v, fmt)
      if v then t[#t + 1] = k .. "=" .. (fmt and string.format(fmt, v) or tostring(v)) end
    end
    put("lat_e7", p.lat_e7) put("lon_e7", p.lon_e7) put("at", p.at)
    put("sats", p.sats) put("view", p.view) put("snr", p.snr)
    put("acc", p.acc, "%.1f") put("hdop", p.hdop, "%.2f")
    put("alt", p.alt, "%.1f") put("speed", p.speed, "%.1f") put("course", p.course, "%.1f")
    local u = p.utc
    if (state == "fix" or state == "spoof") and u.year and u.hour then
      put("utc", string.format("%04d-%02d-%02dT%02d:%02d:%02d", u.year, u.month, u.day, u.hour, u.min, u.sec))
    end
    if fake then put("fake", 1) end
    put("proto", p.proto) put("baud", baud) put("source", src)
    put("good", p.good) put("bad", p.bad)
    put("error", err) -- останнім: текст із пробілами
    return table.concat(t, " ")
  end

  local function configure()
    ui._reload_config()
    local v = {}
    for i, k in ipairs(KEYS) do v[i] = tostring(config[k]) end
    v = table.concat(v, " ")
    if v == sign then return end
    sign, try, p, fake = v, 1, Parser.new(), false
    open()
  end

  local ticks = 0
  while not service.stopping() do
    if ticks % 20 == 0 then -- раз на 2 с
      configure()
      collectgarbage() -- сервіс живе тижнями, а дрібне сміття Lua лежить у внутрішній RAM
    end
    ticks = ticks + 1
    pump()
    local now = sys.millis()
    if now - published_at >= 200 and (p.at ~= seen or now - published_at >= 1000) then
      seen, published_at = p.at, now
      service.set_status(status())
    end
    sys.sleep(100)
  end
  close()
end
