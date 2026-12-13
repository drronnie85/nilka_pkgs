--[[
    GPS — GPS-модуль (NMEA 0183) через бібліотеку uart.
    Автор: Андрій Ситников (drronnie85). Протестовано на модулі BN-220.

    local GPS = require("gps")
    local gps = GPS:new{baud = 9600, source = "auto", port = 0, rx = 20, tx = 21}  -- параметри — як uart.open
    -- у циклі: gps:update()
    gps.enabled          -- порт є (false — UART немає ніде; gps.error — чому)
    gps.latitude, gps.longitude   -- градуси (nil — немає фіксу)
    gps.sats, gps.system ("P" GPS, "N" змішано, "L" ГЛОНАСС...), gps.fixAt (util.time() / sys.millis()/1000)
    gps.speed (км/год), gps.course (°) — з RMC, якщо модуль їх шле
--]]

local uart = require("uart")

local GPS = {
    VERSION = "1.0",
    system = "N",
    latitude = nil,
    longitude = nil,
    fixAt = nil,
    sats = 0,
}
GPS.__index = GPS

local function now()
    if util and util.time then return util.time() end
    return sys.millis() / 1000
end

-- "5026.12345", "N" -> градуси; dd — цифр на градуси (2 широта, 3 довгота)
local function coord(v, dir, dd)
    local d, m = v:match("^(" .. string.rep("%d", dd) .. ")(%d%d%.%d+)$")
    if not d then return nil end
    local x = tonumber(d) + tonumber(m) / 60
    if dir == "S" or dir == "W" then x = -x end
    return x
end

function GPS:new(opts)
    opts = opts or {}
    local o = setmetatable({ buffer = "" }, self)
    local port, err = uart.open(opts)
    o.port = port
    o.enabled = port ~= nil
    o.error = err
    return o
end

function GPS:sentence(line)
    local talker, kind, body = line:match("^%$G(%u)(%u%u%u),(.*)%*%x%x$")
    if not talker then return end
    local f = {}
    for v in (body .. ","):gmatch("([^,]*),") do f[#f + 1] = v end
    if kind == "GGA" then
        -- 1 час, 2-3 широта, 4-5 довгота, 6 якість, 7 супутники
        self.system = talker
        self.latitude = coord(f[2] or "", f[3], 2)
        self.longitude = coord(f[4] or "", f[5], 3)
        self.sats = tonumber(f[7]) or 0
        if (tonumber(f[6]) or 0) == 0 then self.latitude, self.longitude = nil, nil end
        if self.latitude and self.longitude then self.fixAt = now() end
    elseif kind == "RMC" then
        -- 2 статус A/V, 7 швидкість (вузли), 8 курс
        if f[2] == "A" then
            self.speed = (tonumber(f[7]) or 0) * 1.852
            self.course = tonumber(f[8])
        end
    end
end

function GPS:update()
    if not self.enabled then return end
    local n = self.port:available()
    if n <= 0 then return end
    self.buffer = self.buffer .. self.port:read(n)
    while true do
        local line, rest = self.buffer:match("^[^%$]*(%$[^\r\n]*)\r?\n(.*)$")
        if not line then break end
        self.buffer = rest
        self:sentence(line)
    end
    if #self.buffer > 1024 then self.buffer = self.buffer:sub(-256) end -- сміття без кінця рядка
end

function GPS:close()
    if self.port then self.port:close() end
    self.enabled = false
end

return GPS
