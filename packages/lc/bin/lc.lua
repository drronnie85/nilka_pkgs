-- @name    Lua Commander
-- @desc    Two-panel file manager for the console (telnet / USB-COM), like mc
-- @author  nilka
-- @version 1.9
-- @icon    directory
-- @permission files "Show, copy and delete files"
-- @permission shell "Run commands"

-- Запуск з консолі: `lc [DIR [DIR2]]` (вбудована /rom/bin — у PATH); обидві панелі — поточна папка (або DIR, DIR2).
-- Клавіші: ↑↓ PgUp PgDn Home End — рух, Enter — увійти / переглянути, Backspace — вгору, Tab — інша панель,
-- Space / Insert — позначити, F3/3 — перегляд, F5/5 — копіювати, F6/6 — перемістити, Shift+F6/^ — перейменувати на місці,
-- F7/7 — нова папка, F8/8/Delete — видалити, ^R — оновити, = — інша панель тут же, F10/0/q — вихід.

if not term.available then
    ui.alert("Lua Commander", _("Runs from the console: telnet or USB-COM, just type lc"))
    return
end

-- ------------------------------------------------------------ буферизований вивід
-- Кожен term.* — окремий запис у з'єднання (через telnet — окремий пакет, кадр ішов секундами).
-- Тут усе збирається в буфер і йде одним записом перед очікуванням клавіші.

local raw = term
local buf = {}
local function out(s) buf[#buf + 1] = s end
local function flush()
    if #buf > 0 then
        raw.write(table.concat(buf))
        buf = {}
    end
end

local SGR = { black = 0, red = 1, green = 2, yellow = 3, blue = 4, magenta = 5, cyan = 6, white = 7 }
local function sgr(c, bg)
    if c == nil or c == "default" then return bg and "49" or "39" end
    local bright = c:match("^bright_(.+)")
    local n = SGR[bright or c] or 7
    return tostring((bright and (bg and 100 or 90) or (bg and 40 or 30)) + n)
end
local STYLES = { bold = 1, dim = 2, italic = 3, underline = 4, blink = 5, reverse = 7, reset = 0 }

-- Розмір вікна і розкладка; telnet повідомляє про зміну (term.getkey -> "resize") — перераховується
local COLS, ROWS, LIST_ROWS, PW
local function layout()
    COLS, ROWS = raw.size()
    if COLS < 30 or ROWS < 10 then COLS, ROWS = math.max(COLS, 30), math.max(ROWS, 10) end
    LIST_ROWS = ROWS - 5 -- рамка зверху, підсумок, рамка знизу, статус, клавіші
    PW = math.floor(COLS / 2)
end

local term = setmetatable({
    write = function(...)
        for _i, s in ipairs({ ... }) do out(tostring(s)) end
    end,
    move = function(c, r) out(string.format("\27[%d;%dH", r, c)) end,
    color = function(fg, bg) out("\27[" .. sgr(fg, false) .. (bg and (";" .. sgr(bg, true)) or "") .. "m") end,
    style = function(...)
        for _i, s in ipairs({ ... }) do out("\27[" .. (STYLES[s] or 0) .. "m") end
    end,
    reset = function() out("\27[0m") end,
    clear = function() out("\27[0m\27[2J\27[H") end,
    clear_line = function() out("\27[K") end,
    cursor = function(show) out(show and "\27[?25h" or "\27[?25l") end,
    getkey = function(t)
        flush()
        local k = raw.getkey(t)
        if k == "resize" then -- новий розмір: екран заново (той, хто чекав клавішу, перемалює своє)
            layout()
            out("\27[0m\27[2J")
        end
        return k
    end,
    alt_screen = function(on)
        flush()
        raw.alt_screen(on)
    end,
}, { __index = raw })

local function print(s)
    out((s or "") .. "\n")
end

layout()

-- ------------------------------------------------------------ рядки (UTF-8)

local function ulen(s)
    return utf8.len(s) or #s
end

-- Невалідний UTF-8 (бінарні файли, дивні імена) -> '.' замість поганих байтів: інакше utf8.offset кидає помилку
local function clean(s)
    if utf8.len(s) then return s end
    local out, i, n = {}, 1, #s
    while i <= n do
        local c = s:byte(i)
        local len = c < 0x80 and 1 or (c >= 0xC2 and c < 0xE0) and 2 or (c >= 0xE0 and c < 0xF0) and 3
            or (c >= 0xF0 and c < 0xF5) and 4 or 0
        local seq = len > 0 and s:sub(i, i + len - 1)
        if seq and #seq == len and utf8.len(seq) then
            out[#out + 1] = seq
            i = i + len
        else
            out[#out + 1] = "."
            i = i + 1
        end
    end
    return table.concat(out)
end

-- Обрізати / доповнити пробілами до w символів
local function fit(s, w)
    s = clean(s)
    local n = ulen(s)
    if n > w then
        if w <= 1 then return string.sub(s, 1, w) end
        local cut = utf8.offset(s, w) -- початок w-го символу
        return string.sub(s, 1, (cut or w) - 1) .. "~"
    end
    return s .. string.rep(" ", w - n)
end

-- Обрізати зліва (довгі шляхи): "...кінець"
local function fitLeft(s, w)
    s = clean(s)
    local n = ulen(s)
    if n <= w then return s end
    local start = utf8.offset(s, n - w + 2) or 1
    return "…" .. string.sub(s, start)
end

local function human(n)
    if n < 1024 then return tostring(n) end
    if n < 1024 * 1024 then return string.format("%.1fK", n / 1024) end
    if n < 1024 * 1024 * 1024 then return string.format("%.1fM", n / 1048576) end
    return string.format("%.1fG", n / 1073741824)
end

local function join(dir, name)
    if dir == "/" then return "/" .. name end
    return dir .. "/" .. name
end

local function parent(p)
    local up = p:match("^(.*)/[^/]*$")
    if not up or up == "" then return "/" end
    return up
end

local function base(p)
    return p:match("([^/]+)$") or p
end

-- ------------------------------------------------------------ панелі

local function listDir(path)
    local items = {}
    if path == "/" then
        local l = fs.list("/")
        if l and #l > 0 then
            items = l
        else
            for _i, r in ipairs({ "home", "sd", "flash", "etc", "tmp", "var", "rom", "proc" }) do
                if fs.exists("/" .. r) then items[#items + 1] = { name = r, dir = true, size = 0 } end
            end
        end
    else
        local l, err = fs.list(path)
        if not l then return nil, err end
        items = l
    end
    table.sort(items, function(a, b)
        if a.dir ~= b.dir then return a.dir end
        return a.name:lower() < b.name:lower()
    end)
    if path ~= "/" then table.insert(items, 1, { name = "..", dir = true, size = 0, up = true }) end
    return items
end

local function newPanel(path)
    return { path = path, items = {}, cur = 1, top = 1, marked = {} }
end

-- Обидві панелі — поточна папка оболонки (або папки з аргументів: lc DIR [DIR2]; одна DIR — обидві там)
local function startDir(a, def)
    local p = a and fs.path(a) or def
    return fs.is_dir(p) and p or def
end
local here = startDir(arg[1], fs.cwd())
local panels = { newPanel(here), newPanel(startDir(arg[2], here)) }
local active = 1
local status, statusErr = "", false

local function refused(err) return err and err:lower():find("permission denied", 1, true) end

local function reload(p, keepName)
    local items, err = listDir(p.path)
    if not items then
        status, statusErr = refused(err) and _("No permission: %s", p.path) or err or _("can't open %s", p.path), true
        p.path = parent(p.path)
        items = listDir(p.path) or {}
    end
    p.items = items
    p.marked = {}
    p.cur = 1
    if keepName then
        for i, it in ipairs(items) do
            if it.name == keepName then p.cur = i break end
        end
    end
    p.top = 1
end

local function current(p)
    return p.items[p.cur]
end

-- Позначені, а якщо нема — під курсором (крім "..")
local function selection(p)
    local sel = {}
    for i, it in ipairs(p.items) do
        if p.marked[it.name] then sel[#sel + 1] = it end
    end
    if #sel == 0 then
        local it = current(p)
        if it and not it.up then sel[1] = it end
    end
    return sel
end

-- ------------------------------------------------------------ малювання


local function drawPanel(i)
    local p = panels[i]
    local x = (i - 1) * PW + 1
    local w = (i == 2) and (COLS - PW) or PW
    local inner = w - 2
    local isActive = i == active
    -- прокрутка
    if p.cur < p.top then p.top = p.cur end
    if p.cur >= p.top + LIST_ROWS then p.top = p.cur - LIST_ROWS + 1 end

    term.color("bright_white", "blue")
    -- верхня рамка зі шляхом
    local title = " " .. fitLeft(p.path, inner - 4) .. " "
    local left = math.floor((inner - ulen(title)) / 2)
    term.move(x, 1)
    term.write("┌" .. string.rep("─", left))
    if isActive then term.color("black", "cyan") end
    term.write(title)
    term.color("bright_white", "blue")
    term.write(string.rep("─", inner - left - ulen(title)) .. "┐")

    local sizeW = 7
    local nameW = inner - sizeW - 1
    for r = 1, LIST_ROWS do
        local idx = p.top + r - 1
        local it = p.items[idx]
        term.move(x, r + 1)
        term.color("bright_white", "blue")
        term.write("│")
        if it then
            local name = it.dir and (it.up and ".." or "/" .. it.name) or it.name
            local size = it.up and "UP--DIR" or (it.dir and "DIR" or human(it.size))
            local line = fit(name, nameW) .. " " .. string.rep(" ", sizeW - #size) .. size
            if isActive and idx == p.cur then
                term.color(p.marked[it.name] and "bright_yellow" or "black", "cyan")
            elseif p.marked[it.name] then
                term.color("bright_yellow", "blue")
            elseif it.dir then
                term.color("bright_white", "blue")
                term.style("bold")
            elseif it.name:match("%.lua$") or it.name:match("%.sh$") then
                term.color("bright_green", "blue")
            else
                term.color("bright_cyan", "blue")
            end
            term.write(line)
            term.reset()
        else
            term.color("bright_white", "blue")
            term.write(string.rep(" ", inner))
        end
        term.color("bright_white", "blue")
        term.write("│")
    end

    -- підсумок: позначені або поточний файл
    local info
    local n, total = 0, 0
    for _i, it in ipairs(p.items) do
        if p.marked[it.name] then n = n + 1 total = total + (it.dir and 0 or it.size) end
    end
    if n > 0 then
        info = _(" marked %d: %s ", n, human(total))
    else
        local it = current(p)
        info = it and (" " .. (it.up and ".." or it.name) .. (it.dir and "" or ("  " .. human(it.size))) .. " ") or ""
    end
    term.move(x, LIST_ROWS + 2)
    term.color("bright_white", "blue")
    term.write("├" .. fit(info, inner) .. "┤")
    term.move(x, LIST_ROWS + 3)
    term.write("└" .. string.rep("─", inner) .. "┘")
    term.reset()
end

local KEYS = { { "1", _("Help") }, { "3", _("View") }, { "4", _("Edit") }, { "5", _("Copy") }, { "6", _("Move") },
               { "7", _("Mkdir") }, { "8", _("Delete") }, { "0", _("Quit") } }

local function drawBar()
    term.move(1, ROWS)
    local used = 0
    local slot = math.floor(COLS / #KEYS)
    for _i, k in ipairs(KEYS) do
        term.color("bright_white", "default")
        term.write(k[1])
        term.color("black", "cyan")
        local txt = fit(k[2], slot - #k[1])
        term.write(txt)
        used = used + slot
    end
    term.reset()
    if used < COLS then term.write(string.rep(" ", COLS - used)) end
end

local function drawStatus()
    term.move(1, ROWS - 1)
    if statusErr then term.color("bright_red") end
    term.write(fit(status, COLS - 1))
    term.reset()
end

local function draw()
    drawPanel(1)
    drawPanel(2)
    drawStatus()
    drawBar()
end

-- ------------------------------------------------------------ діалоги в рядку статусу

-- Рядок з початковим значенням: Enter — текст, Esc — nil; ← → Home End Delete — правка будь-де
local function input(prompt, value)
    local left, right = value or "", "" -- до курсора і після
    local function chop(s) -- s без останнього символу, сам символ
        local n = ulen(s)
        if n == 0 then return s, "" end
        local at = utf8.offset(s, n) or #s
        return s:sub(1, at - 1), s:sub(at)
    end
    local function behead(s) -- перший символ, решта
        if s == "" then return "", "" end
        local at = utf8.offset(s, 2) or #s + 1
        return s:sub(1, at - 1), s:sub(at)
    end
    term.cursor(true)
    while true do
        local width = math.max(8, COLS - ulen(prompt) - 2)
        local seen = left -- довге — видно місце біля курсора
        local over = ulen(seen) - (width - 1)
        if over > 0 then seen = seen:sub(utf8.offset(seen, over + 1)) end
        local tail = right
        local room = width - ulen(seen)
        if ulen(tail) > room then tail = tail:sub(1, utf8.offset(tail, room + 1) - 1) end
        term.move(1, ROWS - 1)
        term.color("black", "bright_white")
        term.write(prompt)
        term.reset()
        term.write(" " .. seen .. tail)
        term.clear_line()
        term.move(ulen(prompt) + 2 + ulen(seen), ROWS - 1)
        local k = term.getkey()
        if k == "enter" then
            term.cursor(false)
            return left .. right
        elseif k == "esc" or k == "ctrl+c" or k == nil then
            term.cursor(false)
            return nil
        elseif k == "left" then
            local c
            left, c = chop(left)
            right = c .. right
        elseif k == "right" then
            local c
            c, right = behead(right)
            left = left .. c
        elseif k == "home" or k == "ctrl+a" then left, right = "", left .. right
        elseif k == "end" or k == "ctrl+e" then left, right = left .. right, ""
        elseif k == "backspace" then left = chop(left)
        elseif k == "delete" then
            local _c
            _c, right = behead(right)
        elseif k == "ctrl+u" then left, right = "", ""
        elseif ulen(k) == 1 then
            left = left .. k
        end
    end
end

-- Питання: лише відповідь літерою (і в українській розкладці: н = y, т = n, ф = a), решта клавіш — чекаємо далі.
-- Esc — "n"; all — чи є відповідь "a" (усі)
local ANSWERS = { y = "y", ["н"] = "y", ["Н"] = "y", n = "n", ["т"] = "n", ["Т"] = "n", a = "a", ["ф"] = "a", ["Ф"] = "a",
    esc = "n", ["ctrl+c"] = "n" }
local function answer(question, all)
    term.move(1, ROWS - 1)
    term.color("black", "bright_yellow")
    term.write(question)
    term.reset()
    term.clear_line()
    while true do
        local k = term.getkey()
        if k == nil then return "n" end
        local a = ANSWERS[k] or ANSWERS[k:lower()]
        if a and (a ~= "a" or all) then return a end
    end
end

local function confirm(question)
    return answer(question .. " (y/n)") == "y"
end

local function say(text, err)
    status, statusErr = text, err or false
    drawStatus()
    flush() -- одразу видно (прогрес копіювання)
end

-- ------------------------------------------------------------ операції

local function copyFile(src, dst)
    local fi, e1 = io.open(src, "rb")
    if not fi then return false, e1 or _("can't open %s", src) end
    local fo, e2 = io.open(dst, "wb")
    if not fo then
        fi:close()
        return false, e2 or _("can't create %s", dst)
    end
    while true do
        local chunk = fi:read(16384)
        if not chunk then break end
        local ok, e3 = fo:write(chunk)
        if not ok then
            fi:close() fo:close()
            return false, e3 or _("write error")
        end
    end
    fi:close()
    fo:close()
    return true
end

local function copyTree(src, dst)
    if fs.is_dir(src) then
        if dst == src or dst:sub(1, #src + 1) == src .. "/" then
            return false, _("can't copy a folder into itself")
        end
        if not fs.is_dir(dst) and not fs.mkdir(dst) then return false, _("can't create %s", dst) end
        for _i, e in ipairs(fs.list(src) or {}) do
            local ok, err = copyTree(join(src, e.name), join(dst, e.name))
            if not ok then return false, err end
        end
        return true
    end
    say(_("Copying %s ...", base(src)))
    return copyFile(src, dst)
end

local function removeTree(p)
    if fs.is_dir(p) then
        for _i, e in ipairs(fs.list(p) or {}) do
            local ok, err = removeTree(join(p, e.name))
            if not ok then return false, err end
        end
    end
    if not fs.remove(p) then return false, _("can't delete %s", p) end
    return true
end

-- Куди класти: існуюча папка — всередину, інакше (один елемент) — під цим ім'ям
local function target(dest, it, count)
    if fs.is_dir(dest) then return join(dest, it.name) end
    if count == 1 then return dest end
    return nil
end

local function transfer(move)
    local p, other = panels[active], panels[3 - active]
    local sel = selection(p)
    if #sel == 0 then
        say(_("Nothing selected (cursor on «..»)"), true)
        return
    end
    local what = #sel == 1 and sel[1].name or _("%d items", #sel)
    local dest = input(move and _("Move %s to:", what) or _("Copy %s to:", what),
        (move and #sel == 1 and other.path == p.path) and sel[1].name or other.path)
    if not dest or dest == "" then
        say("")
        return
    end
    if dest:sub(1, 1) ~= "/" then dest = join(p.path, dest) end
    local all = false
    local done = 0
    for _i, it in ipairs(sel) do
        local src = join(p.path, it.name)
        local dst = target(dest, it, #sel)
        if not dst then
            say(_("No folder %s", dest), true)
            break
        end
        if dst ~= src then
            if fs.exists(dst) and not all then
                local k = answer(_("%s already exists. Replace? (y/n/a — all)", base(dst)), true)
                if k == "a" then
                    all = true
                elseif k ~= "y" then
                    goto continue
                end
            end
            if fs.exists(dst) and fs.is_dir(dst) ~= fs.is_dir(src) then removeTree(dst) end
            local ok, err
            if move then
                ok = fs.rename(src, dst)
                if not ok then -- інший том: копія + видалення
                    ok, err = copyTree(src, dst)
                    if ok then ok, err = removeTree(src) end
                end
            else
                ok, err = copyTree(src, dst)
            end
            if not ok then
                say(err or _("error"), true)
                reload(panels[1]) reload(panels[2])
                return
            end
            done = done + 1
        end
        ::continue::
    end
    say(move and _("Moved: %d", done) or _("Copied: %d", done))
    local keep = current(p) and current(p).name
    reload(p, keep)
    if other.path ~= p.path then reload(other, current(other) and current(other).name) end
end

-- Нове ім'я пункту під курсором, у тій самій папці
local function rename()
    local p, o = panels[active], panels[3 - active]
    local it = current(p)
    if not it or it.up then
        say(_("Nothing selected (cursor on «..»)"), true)
        return
    end
    local name = input(_("Rename %s to:", it.name), it.name)
    if not name or name == "" or name == it.name then say("") return end
    if name:find("/", 1, true) or name == "." or name == ".." then
        say(_("Invalid name: %s", name), true)
        return
    end
    local dst = join(p.path, name)
    -- FAT не розрізняє регістр: «a» -> «A» — той самий файл, а не зайняте ім'я
    if fs.exists(dst) and name:lower() ~= it.name:lower() then
        say(_("%s already exists", name), true)
        return
    end
    if not fs.rename(join(p.path, it.name), dst) then
        say(_("Can't rename %s", it.name), true)
        return
    end
    p.marked[it.name] = nil
    say(_("Renamed: %s", name))
    reload(p, name)
    if o.path == p.path then reload(o, current(o) and current(o).name) end
end

local function mkdir()
    local p = panels[active]
    local name = input(_("New folder:"), "")
    if not name or name == "" then say("") return end
    local path = name:sub(1, 1) == "/" and name or join(p.path, name)
    if fs.mkdir(path) then
        say(_("Created %s", path))
        reload(p, base(path))
    else
        say(_("Can't create %s", path), true)
    end
end

local function delete()
    local p = panels[active]
    local sel = selection(p)
    if #sel == 0 then
        say(_("Nothing selected (cursor on «..»)"), true)
        return
    end
    local what = #sel == 1 and (sel[1].dir and _("folder %s", sel[1].name) or _("file %s", sel[1].name)) or _("%d items", #sel)
    if not confirm(_("Delete %s?", what)) then
        say("")
        return
    end
    local n = 0
    for _i, it in ipairs(sel) do
        local ok, err = removeTree(join(p.path, it.name))
        if not ok then
            say(err, true)
            break
        end
        n = n + 1
    end
    if not statusErr then say(_("Deleted: %d", n)) end
    local cur = p.cur
    reload(p)
    p.cur = math.min(cur, #p.items)
    local o = panels[3 - active]
    if o.path == p.path then reload(o) end
end

-- Перегляд файлу: ↑↓ PgUp PgDn Home End, q / Esc / F3 — назад
local function view(path)
    local f, err = io.open(path, "rb")
    if not f then
        say(refused(err) and _("No permission: %s", path) or _("Can't open %s", path), true)
        return
    end
    local data = f:read(256 * 1024) or ""
    f:close()
    local lines = {}
    for l in (data .. "\n"):gmatch("(.-)\r?\n") do
        lines[#lines + 1] = l:gsub("[%z\1-\8\11-\31\127]", "."):gsub("\t", "    ")
        if #lines >= 20000 then break end
    end
    if lines[#lines] == "" then lines[#lines] = nil end
    local top, page = 1, ROWS - 1
    while true do
        page = ROWS - 1
        term.move(1, 1)
        term.color("black", "cyan")
        local last = math.min(#lines, top + page - 1)
        term.write(fit(" " .. path .. string.format("   %d-%d/%d", top, last, #lines), COLS))
        term.reset()
        for r = 1, page do
            term.move(1, r + 1)
            term.write(fit(lines[top + r - 1] or "", COLS))
        end
        local k = term.getkey()
        if k == "q" or k == "esc" or k == "f3" or k == "3" or k == "f10" or k == nil then break
        elseif k == "down" or k == "enter" then top = top + 1
        elseif k == "up" then top = top - 1
        elseif k == "pgdn" or k == " " then top = top + page
        elseif k == "pgup" then top = top - page
        elseif k == "home" then top = 1
        elseif k == "end" then top = #lines - page + 1
        end
        top = math.max(1, math.min(top, math.max(1, #lines - page + 1)))
    end
    term.clear()
end

-- Редактор: $EDITOR або nano (пакетна чи вбудована команда), якщо є в PATH. Дочірня програма бере термінал
-- (os.execute без захоплення), потім lc повертає свій екран.
local function shq(s)
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function edit(path)
    local ed = os.getenv("EDITOR")
    if not ed or ed == "" then ed = "nano" end
    if not os.execute("which " .. shq(ed) .. " > /dev/null 2>&1") then
        say(ed == "nano" and _("Editor nano is not installed: pkg install nano") or _("Editor %s is not installed", ed), true)
        return false
    end
    term.reset()
    term.cursor(true)
    flush()
    term.alt_screen(false)
    os.execute(ed .. " " .. shq(path))
    term.alt_screen(true)
    term.cursor(false)
    term.clear()
    return true
end

local function help()
    term.clear()
    term.move(1, 1)
    term.color("bright_cyan")
    print(_("Lua Commander — keys") .. "\n")
    term.reset()
    local help = {
        { "↑ ↓ PgUp PgDn Home End", _("move") },
        { "Enter", _("enter a folder / view a file") },
        { "Backspace", _("parent folder") },
        { "Tab", _("other panel") },
        { "Space, Insert", _("mark (several — for copy / move / delete)") },
        { "+ / -", _("mark all / unmark") },
        { "^A", _("mark all (again — unmark)") },
        { "F3, 3", _("view file") },
        { "F4, 4", _("edit file ($EDITOR or nano)") },
        { "F5, 5", _("copy to the other panel (path can be changed)") },
        { "F6, 6", _("move / rename") },
        { "Shift+F6, ^", _("rename in place") },
        { "F7, 7", _("new folder") },
        { "F8, 8, Delete", _("delete (with confirmation)") },
        { "=", _("other panel — same folder") },
        { "^R", _("refresh") },
        { "F10, 0, q", _("quit") },
    }
    for _i, h in ipairs(help) do
        print("  " .. h[1] .. string.rep(" ", 25 - ulen(h[1])) .. h[2])
    end
    print("\n" .. _("Any key — back"))
    term.getkey()
    term.clear()
end

-- ------------------------------------------------------------ головний цикл

term.alt_screen(true)
term.cursor(false)
term.clear()
reload(panels[1])
reload(panels[2])
status = _("F1/1 — help")

while true do
    draw()
    local k = term.getkey()
    local p = panels[active]
    if k == nil or k == "f10" or k == "0" or k == "q" then
        break
    end
    if status ~= "" and not (k == "up" or k == "down") then status, statusErr = "", false end
    if k == "up" then p.cur = math.max(1, p.cur - 1)
    elseif k == "down" then p.cur = math.min(#p.items, p.cur + 1)
    elseif k == "pgup" then p.cur = math.max(1, p.cur - LIST_ROWS)
    elseif k == "pgdn" then p.cur = math.min(#p.items, p.cur + LIST_ROWS)
    elseif k == "home" then p.cur = 1
    elseif k == "end" then p.cur = #p.items
    elseif k == "tab" or k == "left" or k == "right" then
        if k == "tab" or (k == "left") == (active == 2) then active = 3 - active end
    elseif k == "enter" then
        local it = current(p)
        if it then
            if it.up then
                local was = base(p.path)
                p.path = parent(p.path)
                reload(p, was)
            elseif it.dir then
                p.path = join(p.path, it.name)
                reload(p)
            else
                view(join(p.path, it.name))
            end
        end
    elseif k == "backspace" then
        if p.path ~= "/" then
            local was = base(p.path)
            p.path = parent(p.path)
            reload(p, was)
        end
    elseif k == " " or k == "insert" then
        local it = current(p)
        if it and not it.up then p.marked[it.name] = not p.marked[it.name] or nil end
        p.cur = math.min(#p.items, p.cur + 1)
    elseif k == "+" then
        for _i, it in ipairs(p.items) do
            if not it.up then p.marked[it.name] = true end
        end
    elseif k == "-" then
        p.marked = {}
    elseif k == "ctrl+a" then -- усе; уже позначено все — зняти
        local all = true
        for _i, it in ipairs(p.items) do
            if not it.up and not p.marked[it.name] then
                p.marked[it.name] = true
                all = false
            end
        end
        if all then p.marked = {} end
    elseif k == "f1" or k == "1" then help()
    elseif k == "f3" or k == "3" then
        local it = current(p)
        if it and not it.dir then view(join(p.path, it.name)) end
    elseif k == "f4" or k == "4" then
        local it = current(p)
        if it and not it.dir and not it.up then
            if edit(join(p.path, it.name)) then
                reload(p, it.name)
                reload(panels[3 - active], current(panels[3 - active]) and current(panels[3 - active]).name)
            end
        end
    elseif k == "f5" or k == "5" then transfer(false)
    elseif k == "f6" or k == "6" then transfer(true)
    elseif k == "shift+f6" or k == "^" then rename()
    elseif k == "f7" or k == "7" then mkdir()
    elseif k == "f8" or k == "8" or k == "delete" then delete()
    elseif k == "=" then
        local o = panels[3 - active]
        o.path = p.path
        reload(o)
    elseif k == "f2" or k == "f9" then
        say(_("Key %s is not used", k))
    elseif k == "ctrl+r" then
        reload(p, current(p) and current(p).name)
        reload(panels[3 - active], current(panels[3 - active]) and current(panels[3 - active]).name)
    elseif ulen(k) > 1 and status == "" then
        say(_("Unknown key: %s (digits replace F-keys)", k))
    end
end

term.reset()
term.cursor(true)
flush()
term.alt_screen(false)
