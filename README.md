# nilka_pkgs

Репозиторій пакетів для [nilka](https://github.com/drronnie85) — Lua-застосунки й команди оболонки.

На пристрої (telnet / USB-консоль):

```
pkg update            # завантажити індекс
pkg search            # що є ([i] встановлено, [u] є оновлення)
pkg install asteroids # з залежностями, перевірка sha256
pkg upgrade           # оновити все встановлене
pkg remove NAME       # дані застосунку лишаються; pkg purge NAME — разом з ними
pkg autoremove        # бібліотеки, від яких більше ніхто не залежить
```

Цей репозиторій — джерело за замовчуванням. Інші додаються через `pkg source add URL` (список —
`/etc/pkg/sources.list`, один базовий URL на рядок).

## Пакети

| Пакет | Що це |
|---|---|
| `airalert` | Повітряна тривога: голосові повідомлення для вибраної області чи району (дані — siren.pp.ua), сервіс і віджет |
| `asteroids` | Asteroids — аркада (з KeiraOS, автор Andrii "and3rson" Dunai) |
| `cat` | Кіт-барабанщик |
| `climate` | Кондиціонери Home Assistant через MQTT (міст у HA — `ha_automation.yaml` у пакеті) |
| `craters` | Карта OSM: тап — вибух, кратер лишається назавжди |
| `lc` | Lua Commander — двопанельний файловий менеджер для консолі, як mc (команда `lc`; F4 — `nano`) |
| `nano` | Текстовий редактор для консолі (команда `nano`) |
| `theme-it` | Тема «Воно» за мотивами Стівена Кінга: червона кулька, а інколи — дощ і очі у зливостоку |
| `theme-lilka` | Тема «Лілка»: синій і жовтий трикутники, піксельний шрифт — як на оригінальній Лілці |
| `theme-starwars` | Тема Star Wars: жовте на чорному, живе зоряне небо, звуки дроїда (Settings → Екран → Тема) |
| `tracker` | Мапа OSM з координатами GPS-модуля (NMEA через UART) |

## Структура

```
packages/NAME/install.lua   опис пакета (name, version, title, desc, author, main, desktop, depends, ...)
packages/NAME/app/...       -> /home/apps/NAME (застосунок)
packages/NAME/bin/...       -> /home/bin (команди оболонки, у PATH)
packages/NAME/lib/...       -> /home/lib (спільні Lua-бібліотеки, у package.path; require з будь-якого скрипта)
pkgs/NAME-VERSION.zip       зібрані пакети
index.lua                   індекс: return { packages = { {name, version, title, desc, author, depends, file, size, sha256}, ... } }
```

Залежності — `depends = { "NAME>=1.0" }` в `install.lua`: `pkg install` ставить увесь ланцюжок залежностей,
`pkg remove` не дає видалити те, від чого залежать інші (`-f` — примусово). Бібліотеки — папка `lib/` пакета (-> `/home/lib`).

Формат `install.lua` і хуки (install/upgrade/remove) — `docs/lua-api.md` у nilka, розділ «pkg — пакети».

## Додати або оновити пакет

1. Покласти файли в `packages/NAME/` (збільшити `version` в `install.lua` при зміні).
2. `python tools/build.py` — перезбирає `pkgs/*.zip` і `index.lua` (архіви відтворювані: незмінний пакет — той самий sha256).
3. Закомітити разом `packages/`, `pkgs/` і `index.lua`.
