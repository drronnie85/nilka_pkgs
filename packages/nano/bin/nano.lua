-- @name    nano
-- @desc    Text editor for the console
-- @author  nilka
-- @version 1.0
-- @permission files "Open and save other files"

-- Пакет nano (bin/ -> /usr/bin). Потрібен termui з /rom/lua. Файл до 512 КБ.
-- ^S зберегти, ^X вийти, ^K вирізати рядок (кілька поспіль — разом), ^U вставити, ^F/^W пошук, ^G рядок,
-- ^A/^E — початок/кінець рядка, ^D/Del — видалити символ.
local tu = require("termui")
local prog = "nano"
if not arg[1] or arg[1] == "-h" or arg[1] == "--help" then
    print("usage: " .. prog .. " FILE   (^S save, ^X exit, ^K cut, ^U paste, ^F find, ^G go to line)")
    os.exit(arg[1] and 0 or 2)
end
if term.stdin() ~= "tty" then
    io.stderr:write(prog, ": needs a terminal\n")
    os.exit(1)
end

local name = arg[1]
local path = fs.path(name)
local lines, trailingNl = {""}, true
-- лише читання: віртуальні (/proc, /dev) і вбудовані (/rom) — показати можна, зберегти ні
local readonly = path:match("^/proc/") or path:match("^/dev/") or path:match("^/rom/")
if fs.exists(path) then
    if fs.is_dir(path) then
        io.stderr:write(prog, ": ", name, ": is a directory\n")
        os.exit(1)
    end
    if fs.size(path) > 512 * 1024 then
        io.stderr:write(prog, ": ", name, ": too big\n")
        os.exit(1)
    end
    local f = io.open(path, "rb")
    if not f then
        io.stderr:write(prog, ": ", name, ": can't open\n")
        os.exit(1)
    end
    local d = f:read("a")
    f:close()
    lines, trailingNl = tu.lines(d)
    trailingNl = d == "" or trailingNl
    if #lines == 0 then lines = {""} end
end

local row, col = 1, 1 -- col — байт (позиція курсора перед ним)
local top, off = 0, 0
local cols, rows = term.size()
local modified, msg, cut, search, lastCut = false, "", {}, "", false

local function save()
    if readonly then
        msg = "Read-only: " .. name
        return false
    end
    local f = io.open(path, "wb")
    if not f then
        msg = "Can't write " .. name
        return false
    end
    f:write(table.concat(lines, "\n"))
    if trailingNl then f:write("\n") end
    f:close()
    modified = false
    msg = "Saved " .. #lines .. " lines"
    return true
end

local function draw()
    local text = rows - 2
    if row - 1 < top then top = row - 1 end
    if row - 1 >= top + text then top = row - text end
    local dc = tu.col(lines[row], col)
    if dc < off then off = dc end
    if dc >= off + cols - 1 then off = dc - cols + 2 end
    local pos = string.format("%d:%d ", row, dc + 1)
    local title = tu.clip(" " .. prog .. ": " .. name .. (readonly and "  [read-only]" or "") .. (modified and "  [modified]" or ""), 0, cols - #pos - 1)
    local s = {"\27[?25l\27[H\27[7m", title, string.rep(" ", math.max(1, cols - tu.col(title, #title + 1) - #pos)), pos, "\27[0m\r\n"}
    for r = 1, text do
        local l = lines[top + r]
        if l then s[#s + 1] = tu.clip(l, off, cols) end
        s[#s + 1] = "\27[K\r\n"
    end
    if msg ~= "" then
        s[#s + 1] = "\27[7m" .. tu.clip(msg, 0, cols - 1) .. "\27[0m\27[K"
    else
        s[#s + 1] = tu.clip("^S save  ^X exit  ^K cut  ^U paste  ^F find  ^G go to line", 0, cols - 1) .. "\27[K"
    end
    s[#s + 1] = string.format("\27[%d;%dH\27[?25h", row - top + 1, dc - off + 1)
    term.write(table.concat(s))
    msg = ""
end

local function vertical(d)
    local want = tu.col(lines[row], col)
    row = math.max(1, math.min(#lines, row + d))
    local l = lines[row]
    col = 1
    while col <= #l and tu.col(l, tu.next(l, col)) <= want do col = tu.next(l, col) end
end

term.alt_screen(true)
while true do
    draw()
    local k = term.getkey()
    local wasCut = lastCut
    lastCut = false
    if k == nil or k == "ctrl+x" or k == "ctrl+c" then
        if modified and k ~= nil then
            term.write(string.format("\27[%d;1H\27[7mSave changes? (y/n)\27[0m\27[K", rows))
            local ans = term.getkey()
            if ans == "y" or ans == "Y" then
                if save() then break end
            elseif ans == "n" or ans == "N" or ans == nil then
                break
            end -- інша клавіша — назад до редагування
        else
            break
        end
    else
        local l = lines[row]
        if k == "ctrl+s" then save()
        elseif k == "up" then vertical(-1)
        elseif k == "down" then vertical(1)
        elseif k == "pgup" then vertical(-(rows - 3))
        elseif k == "pgdn" then vertical(rows - 3)
        elseif k == "left" then
            if col > 1 then col = tu.prev(l, col)
            elseif row > 1 then row = row - 1; col = #lines[row] + 1 end
        elseif k == "right" then
            if col <= #l then col = tu.next(l, col)
            elseif row < #lines then row = row + 1; col = 1 end
        elseif k == "home" or k == "ctrl+a" then col = 1
        elseif k == "end" or k == "ctrl+e" then col = #l + 1
        elseif k == "enter" then
            table.insert(lines, row + 1, l:sub(col))
            lines[row] = l:sub(1, col - 1)
            row, col, modified = row + 1, 1, true
        elseif k == "backspace" then
            if col > 1 then
                local p = tu.prev(l, col)
                lines[row] = l:sub(1, p - 1) .. l:sub(col)
                col = p
            elseif row > 1 then
                col = #lines[row - 1] + 1
                lines[row - 1] = lines[row - 1] .. l
                table.remove(lines, row)
                row = row - 1
            end
            modified = true
        elseif k == "delete" or k == "ctrl+d" then
            if col <= #l then
                lines[row] = l:sub(1, col - 1) .. l:sub(tu.next(l, col))
            elseif row < #lines then
                lines[row] = l .. lines[row + 1]
                table.remove(lines, row + 1)
            end
            modified = true
        elseif k == "ctrl+k" then
            if not wasCut then cut = {} end
            cut[#cut + 1] = l
            if #lines > 1 then table.remove(lines, row) else lines[1] = "" end
            if row > #lines then row = #lines end
            col, lastCut, modified = 1, true, true
        elseif k == "ctrl+u" then
            for i = #cut, 1, -1 do table.insert(lines, row, cut[i]) end
            row = math.min(#lines, row + #cut)
            col = 1
            modified = modified or #cut > 0
        elseif k == "ctrl+f" or k == "ctrl+w" then
            local q = tu.prompt(rows, "Search:")
            if q and q ~= "" then search = q end
            if q and search ~= "" then
                local found = false
                for n = 0, #lines do
                    local r = (row - 1 + n) % #lines + 1
                    local p = lines[r]:find(search, n == 0 and col + 1 or 1, true)
                    if p then
                        row, col, found = r, p, true
                        break
                    end
                end
                if not found then msg = "Not found: " .. search end
            end
        elseif k == "ctrl+g" then
            local q = tonumber(tu.prompt(rows, "Line:") or "")
            if q and q > 0 then row, col = math.min(#lines, math.floor(q)), 1 end
        elseif k == "tab" or tu.char(k) then
            local ch = k == "tab" and "\t" or k
            lines[row] = l:sub(1, col - 1) .. ch .. l:sub(col)
            col = col + #ch
            modified = true
        end
        if col > #lines[row] + 1 then col = #lines[row] + 1 end
    end
end
term.write("\27[?25h")
term.alt_screen(false)
