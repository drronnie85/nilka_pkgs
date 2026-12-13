--[[
    uart — послідовний порт для Lua-застосунків nilka.
    Джерело: "serial" — UART плати (Лілка), "ext" — UART модуля розширення (Knob без власних пінів),
    "auto" (за замовчуванням) — плата, якщо є, інакше модуль.

    local uart = require("uart")
    local port, err = uart.open{baud = 9600, source = "auto", port = 0, rx = 20, tx = 21}
    port.kind                 -- "serial" | "ext"
    port:available() -> n     -- байтів у буфері (модуль ще не підключено — 0)
    port:read([n]) -> рядок   -- без n — усе, що є
    port:write(s) -> n
    port:ready() -> bool      -- порт відкрито (для ext — модуль на зв'язку)
    port:close()
--]]

local M = { VERSION = "1.0" }

local function hasSerial()
    return serial ~= nil and serial.supported ~= false
end

local function hasExt()
    return ext ~= nil and ext.uart_begin ~= nil
end

local Serial = {}
Serial.__index = Serial

function Serial:available() return serial.available() end
function Serial:read(n)
    n = n or serial.available()
    if n <= 0 then return "" end
    return serial.read(n) or ""
end
function Serial:write(s) return serial.write(s) end
function Serial:ready() return true end
function Serial:close() serial["end"]() end

-- Модуль може підключитися пізніше за старт застосунку: begin повторюється, поки не вдасться
local Ext = {}
Ext.__index = Ext

function Ext:ready()
    if self.started then
        if ext.ready and not ext.ready() then self.started = false end -- модуль перезапустився
        return self.started
    end
    if ext.ready and not ext.ready() then return false end
    self.started = ext.uart_begin(self.port, self.rx, self.tx, self.baud) and true or false
    return self.started
end
function Ext:available()
    if not self:ready() then return 0 end
    return ext.uart_available(self.port) or 0
end
function Ext:read(n)
    if not self:ready() then return "" end
    return ext.uart_read(self.port, n) or ""
end
function Ext:write(s)
    if not self:ready() then return 0 end
    return ext.uart_write(self.port, s) or 0
end
function Ext:close()
    if self.started then ext.uart_end(self.port) end
    self.started = false
end

-- Доступні джерела: {"serial", "ext"}
function M.sources()
    local t = {}
    if hasSerial() then t[#t + 1] = "serial" end
    if hasExt() then t[#t + 1] = "ext" end
    return t
end

function M.open(opts)
    opts = opts or {}
    local baud = tonumber(opts.baud) or 9600
    local source = opts.source or "auto"
    if source == "auto" then
        source = hasSerial() and "serial" or hasExt() and "ext" or nil
        if not source then return nil, "no UART on this device (no board UART and no extension module)" end
    end
    if source == "serial" then
        if not hasSerial() then return nil, "this board has no UART" end
        serial.begin(baud)
        return setmetatable({ kind = "serial", baud = baud }, Serial)
    elseif source == "ext" then
        if not hasExt() then return nil, "no extension module support" end
        local p = setmetatable({
            kind = "ext", baud = baud,
            port = tonumber(opts.port) or 0, rx = tonumber(opts.rx) or 20, tx = tonumber(opts.tx) or 21,
        }, Ext)
        p:ready()
        return p
    end
    return nil, "unknown UART source: " .. tostring(source)
end

return M
