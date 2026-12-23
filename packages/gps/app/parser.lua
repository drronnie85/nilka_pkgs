-- Розбір потоку приймача: NMEA 0183 і UBX (u-blox) упереміш. Без заліза: байти -> поля (перелік — /usr/lib/gps.lua).
local P = {}
P.__index = P

function P.new()
  return setmetatable({buf = "", good = 0, bad = 0, utc = {}, views = {}, snrs = {}}, P)
end

local function int(s) return math.tointeger(tonumber(s)) end

-- "5026.97180", "N", 2 -> 504495300 (1e-7 градуса): цілими, без втрат float
local function coord(v, dir, digits)
  local d, m, f = v:match("^(" .. ("%d"):rep(digits) .. ")(%d%d)%.?(%d*)$")
  if not d then return nil end
  f = (f .. "00000"):sub(1, 5)
  local e7 = int(d) * 10000000 + ((int(m) * 100000 + int(f)) * 5 + 1) // 3
  if dir == "S" or dir == "W" then e7 = -e7 end
  return e7
end

local function clock(self, v)
  local h, m, s = v:match("^(%d%d)(%d%d)(%d%d)")
  if h then
    local u = self.utc
    u.hour, u.min, u.sec = int(h), int(m), int(s)
  end
end

local function place(self, lat, lon)
  if not lat or not lon then return false end
  self.lat_e7, self.lon_e7, self.at = lat, lon, sys.millis()
  return true
end

local NMEA = {}
-- $xxGGA,час,lat,N,lon,E,якість,супутників,hdop,висота,M,...
function NMEA.GGA(p, f)
  clock(p, f[2])
  p.sats = int(f[8]) or 0
  p.hdop = tonumber(f[9])
  p.acc = nil
  if (int(f[7]) or 0) > 0 and place(p, coord(f[3], f[4], 2), coord(f[5], f[6], 3)) then
    p.alt = tonumber(f[10]) or p.alt
    p.acc = p.hdop and p.hdop * 2.5
  end
end
-- Дата й година з одного повідомлення -> p.stamp: хвилини від 1970 (UTC). Окремі поля utc опівночі на мить розходяться
local function stamp(p)
  local u = p.utc
  if not (u.year and u.month and u.day and u.hour and u.min) then return end
  local y, m = u.month <= 2 and u.year - 1 or u.year, (u.month + 9) % 12
  local days = 365 * y + y // 4 - y // 100 + y // 400 + (153 * m + 2) // 5 + u.day - 1 - 719468
  p.stamp = (days * 24 + u.hour) * 60 + u.min
end

-- $xxRMC,час,A|V,lat,N,lon,E,вузли,курс,ддммрр,...
function NMEA.RMC(p, f)
  clock(p, f[2])
  local d, m, y = f[10]:match("^(%d%d)(%d%d)(%d%d)$")
  if d then p.utc.day, p.utc.month, p.utc.year = int(d), int(m), 2000 + int(y) end
  if d and f[2] ~= "" then stamp(p) end
  if f[3] == "A" and place(p, coord(f[4], f[5], 2), coord(f[6], f[7], 3)) then
    p.speed = (tonumber(f[8]) or 0) * 1.852
    p.course = tonumber(f[9]) -- стоїмо — курсу немає
  else
    p.speed, p.course = nil, nil
  end
end
-- $xxGSV,частин,номер,видно,{супутник,кут,азимут,сигнал}... — окремо для кожної системи (GP GL GA GB)
function NMEA.GSV(p, f)
  local sys_id = f[1]:sub(1, 2)
  p.views[sys_id] = int(f[4]) or 0
  if f[3] == "1" then p.snrs[sys_id] = 0 end
  for i = 8, #f, 4 do p.snrs[sys_id] = math.max(p.snrs[sys_id] or 0, int(f[i]) or 0) end
  local n, best = 0, 0
  for _i, v in pairs(p.views) do n = n + v end
  for _i, v in pairs(p.snrs) do best = math.max(best, v) end
  p.view, p.snr = n, best > 0 and best or nil
end

-- Один рядок "$...*XX" -> bool (контрольна сума збіглась)
function P:line(s)
  local body, sum = s:match("^%$(.-)%*(%x%x)%s*$")
  if not body then return false end
  local fn = NMEA[body:sub(3, 5)]
  if not fn and self.proto == "nmea" then return true end -- GLL, GSA, VTG...: нового не несуть
  local x = 0
  for _i, v in ipairs({body:byte(1, -1)}) do x = x ~ v end
  if x ~= tonumber(sum, 16) then return false end
  local f = {}
  for v in (body .. ","):gmatch("([^,]*),") do f[#f + 1] = v end
  for i = #f + 1, fn == NMEA.GSV and 0 or 12 do f[i] = "" end
  if fn then fn(self, f) end
  self.proto = "nmea"
  return true
end

local UBX = {}
-- NAV-PVT: усе рішення одним повідомленням
UBX["\x01\x07"] = function(p, d)
  if #d < 84 then return end
  local year, month, day, hour, min, sec, valid = string.unpack("<I2BBBBBB", d, 5)
  if valid & 1 ~= 0 then p.utc.year, p.utc.month, p.utc.day = year, month, day end
  if valid & 2 ~= 0 then p.utc.hour, p.utc.min, p.utc.sec = hour, min, sec end
  if valid & 3 == 3 then stamp(p) end
  local fix, flags, _f2, sats, lon, lat, _h, msl, hacc = string.unpack("<BBBBi4i4i4i4i4", d, 21)
  p.sats, p.hdop = sats, nil
  if (fix >= 2 and fix <= 4) and flags & 1 ~= 0 then
    place(p, lat, lon)
    p.alt = fix ~= 2 and msl / 1000 or p.alt
    p.acc = hacc >= 0 and hacc / 1000 or nil
    local speed, course = string.unpack("<i4i4", d, 61)
    p.speed = speed * 0.0036
    p.course = speed > 300 and course / 100000 or nil -- повільніше 0.3 м/с напрямок випадковий
    p.hdop = string.unpack("<I2", d, 77) / 100 -- це PDOP: HDOP у PVT немає
  else
    p.acc, p.speed, p.course = nil, nil, nil
  end
end
-- NAV-SAT: супутники (чути — сигнал > 0)
UBX["\x01\x35"] = function(p, d)
  local n, best = 0, 0
  for i = 1, math.min(d:byte(6) or 0, (#d - 8) // 12) do
    local snr = d:byte(8 + (i - 1) * 12 + 3)
    if snr > 0 then n = n + 1 end
    best = math.max(best, snr)
  end
  p.view, p.snr = n, best > 0 and best or nil
end

local function fletcher(s)
  local a, b = 0, 0
  for i = 1, #s do
    a = (a + s:byte(i)) & 255
    b = (b + a) & 255
  end
  return string.char(a, b)
end

-- Повідомлення UBX: клас+номер (2 байти), вміст
function P.ubx(id, data)
  local body = id .. string.pack("<I2", #data) .. data
  return "\xB5\x62" .. body .. fletcher(body)
end

function P:feed(data)
  self.buf = self.buf .. data
  while true do
    local b = self.buf
    local i = b:find("[$\xB5]")
    if not i then
      self.buf = ""
      return
    end
    if i > 1 then b = b:sub(i) end
    self.buf = b
    if b:byte() == 0xB5 then
      if #b < 6 then
        if #b >= 2 and b:byte(2) ~= 0x62 then self.buf = b:sub(2) goto next end
        return
      end
      local len = string.unpack("<I2", b, 5)
      if b:byte(2) ~= 0x62 or len > 1024 then self.buf = b:sub(2) goto next end
      if #b < len + 8 then return end
      if fletcher(b:sub(3, len + 6)) == b:sub(len + 7, len + 8) then
        local fn = UBX[b:sub(3, 4)]
        if fn then
          fn(self, b:sub(7, len + 6))
          self.proto = "ubx"
        end
        self.good = self.good + 1
        self.buf = b:sub(len + 9)
      else
        self.bad = self.bad + 1
        self.buf = b:sub(3)
      end
    else
      local e = b:find("[\r\n$\xB5]", 2)
      if not e then
        if #b > 120 then self.bad, self.buf = self.bad + 1, b:sub(2) goto next end -- рядок NMEA — до 82 символів
        return
      end
      if self:line(b:sub(1, e - 1)) then self.good = self.good + 1 else self.bad = self.bad + 1 end
      self.buf = b:sub(e)
    end
    ::next::
  end
end

-- Команди приймачу u-blox: що надсилати. Лише до вимкнення живлення (у його пам'ять не пишемо).
-- CFG-MSG: клас, номер, раз на скільки рішень (0 — ні) — для порту, яким прийшла команда
function P.setup(proto)
  local function msg(class, id, rate) return P.ubx("\x06\x01", string.char(class, id, rate)) end
  local nmea, out = proto == "nmea", {}
  out[#out + 1] = msg(0x01, 0x07, nmea and 0 or 1) -- NAV-PVT
  out[#out + 1] = msg(0x01, 0x35, nmea and 0 or 2) -- NAV-SAT
  for id = 0, 5 do -- GGA GLL GSA GSV RMC VTG
    local want = nmea and (id == 0 or id == 3 or id == 4)
    if not nmea or want then out[#out + 1] = msg(0xF0, id, want and 1 or 0) end
  end
  return out
end

return P
