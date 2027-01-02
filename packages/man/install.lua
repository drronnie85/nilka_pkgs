-- Пакет nilka: довідка командного рядка. man/ -> /usr/share/man; сама команда man — у прошивці.
-- Сторінки не правити тут: їх кладе tools/manpkg.py з репозиторію nilka (docs/man, docs/shell, docs/lua).
return {
    name = "man",
    version = "1.11",
    title = { en = "Manual", uk = "Довідка man" },
    desc = { en = "Manual pages for the command line and Lua: man ls, man 3 wifi",
             uk = "Довідка з команд і Lua для командного рядка: man ls, man 3 wifi" },
    author = "nilka",
}
