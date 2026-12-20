-- Розбір BLE-реклами (AD-структури) і що це за пристрій. Чиста функція — без API nilka, тестується на ПК.
--   adv.parse(adv, rsp) -> {name, flags, tx, company, mfg, uuids = {u16...}, sdata = {[u16] = bytes}}
--   adv.classify(p) -> {label, icon, tracker (тип трекера або nil), away (трекер відокремлений від власника)}
local M = {}

local function u16(s, i)
  return s:byte(i) | (s:byte(i + 1) << 8)
end

-- Друковане: керівні байти — «?»
local function clean(s)
  return (s:gsub("[%z\1-\31\127]", "?"))
end

local function walk(s, p)
  local i = 1
  while i < #s do
    local len = s:byte(i)
    if len == 0 or i + len > #s then break end
    local t, d = s:byte(i + 1), s:sub(i + 2, i + len)
    if t == 0x09 or (t == 0x08 and not p.name) then
      p.name = clean(d)
    elseif t == 0x01 and #d >= 1 then
      p.flags = d:byte(1)
    elseif (t == 0x02 or t == 0x03) then
      for j = 1, #d - 1, 2 do p.uuids[#p.uuids + 1] = u16(d, j) end
    elseif t == 0x16 and #d >= 2 then
      local u = u16(d, 1)
      p.sdata[u] = d:sub(3)
      p.uuids[#p.uuids + 1] = u
    elseif t == 0xFF and #d >= 2 then
      p.company = u16(d, 1)
      p.mfg = d:sub(3)
    elseif t == 0x0A and #d >= 1 then
      local v = d:byte(1)
      p.tx = v >= 128 and v - 256 or v
    end
    i = i + len + 1
  end
end

function M.parse(a, r)
  local p = {uuids = {}, sdata = {}}
  walk(a or "", p)
  walk(r or "", p)
  return p
end

function M.has_uuid(p, u)
  for _, x in ipairs(p.uuids) do
    if x == u then return true end
  end
  return false
end

M.COMPANIES = {
  [0x004C] = "Apple", [0x0006] = "Microsoft", [0x0075] = "Samsung", [0x00E0] = "Google", [0x0087] = "Garmin",
  [0x0157] = "Huami (Amazfit)", [0x038F] = "Xiaomi", [0x027D] = "Huawei", [0x0171] = "Amazon", [0x009E] = "Bose",
  [0x012D] = "Sony", [0x0059] = "Nordic", [0x02E5] = "Espressif", [0x01DA] = "Logitech", [0x0499] = "Ruuvi",
  [0x000F] = "Broadcom", [0x000A] = "Qualcomm", [0x0131] = "Cypress", [0x0002] = "Intel", [0x00D2] = "Dialog",
  [0x0310] = "SGL Italia", [0x0822] = "adidas", [0x05A7] = "Sonos", [0x0101] = "Fugoo", [0x0224] = "Tile",
}

-- Apple: перший байт даних виробника — тип повідомлення
local APPLE = {
  [0x02] = {"iBeacon", "gps"}, [0x05] = {"Apple AirDrop", "call"}, [0x07] = {"AirPods / Beats", "audio"},
  [0x09] = {"Apple AirPlay", "video"}, [0x0A] = {"Apple AirPlay", "video"}, [0x0C] = {"Apple Handoff", "call"},
  [0x0F] = {"Apple device", "call"}, [0x10] = {"Apple device", "call"}, [0x16] = {"Apple device", "call"},
}

-- Find My: у стані «далеко від власника» реклама довга (ключ 22 байти); тип — біти 4-5 байта стану
local FINDMY = {[0] = "Apple device (Find My)", [1] = "AirTag", [2] = "Find My accessory", [3] = "AirPods (Find My)"}

function M.classify(p)
  local c, m = p.company, p.mfg or ""
  if c == 0x004C and m:byte(1) == 0x12 then
    local away = (m:byte(2) or 0) >= 0x19
    local kind = FINDMY[((m:byte(3) or 0) >> 4) & 3]
    return {label = kind, icon = "gps", tracker = kind, away = away}
  end
  if p.sdata[0xFD5A] or p.sdata[0xFD59] then
    return {label = "Galaxy SmartTag", icon = "gps", tracker = "Galaxy SmartTag", away = true}
  end
  if M.has_uuid(p, 0xFEED) or M.has_uuid(p, 0xFEEC) or c == 0x0224 then
    return {label = "Tile", icon = "gps", tracker = "Tile", away = true}
  end
  if M.has_uuid(p, 0xFE33) then
    return {label = "Chipolo", icon = "gps", tracker = "Chipolo", away = true}
  end
  local eddy = p.sdata[0xFEAA]
  if eddy then
    local f = eddy:byte(1)
    if f == 0x40 or f == 0x41 then
      return {label = "Google Find Hub tag", icon = "gps", tracker = "Google Find Hub tag", away = true}
    end
    return {label = "Eddystone beacon", icon = "gps"}
  end
  if c == 0x004C then
    local a = APPLE[m:byte(1) or 0]
    if a then return {label = a[1], icon = a[2]} end
    return {label = "Apple device", icon = "call"}
  end
  if p.sdata[0xFE2C] or M.has_uuid(p, 0xFE2C) then return {label = "Fast Pair device", icon = "audio"} end
  if p.sdata[0xFE95] then return {label = "Xiaomi device", icon = "bluetooth"} end
  if c == 0x0006 then return {label = "Windows device", icon = "bluetooth"} end
  if M.has_uuid(p, 0x1812) then return {label = "HID (keyboard / mouse)", icon = "keyboard"} end
  local who = c and M.COMPANIES[c]
  return {label = who, icon = "bluetooth"}
end

return M
