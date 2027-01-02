# nilka_pkgs

Каталог застосунків для [nilka](https://github.com/drronnie85/nilka) — операційної системи для Knob, Лілки й інших пристроїв на ESP32-S3.

## Встановити

**На пристрої:** Параметри → Застосунки → «Доступні». Цей каталог уже вказано, додавати нічого не треба.

**У командному рядку** (від root або через `sudo`):

```
pkg update               # оновити список
pkg search               # що є: [i] — встановлено, [u] — є новіша версія
pkg install asteroids    # поставити разом з усім потрібним
pkg upgrade              # оновити все
pkg remove asteroids     # видалити; дані лишаться. Разом з даними — pkg purge
```

Свій каталог — `pkg source add URL`.

## Пакети

| Пакет | Що це |
|---|---|
| `airalert` | Повітряна тривога: екран на 5 с і голосові повідомлення для вибраної області чи району (дані — siren.pp.ua), сервіс і віджет (ракета / літак) |
| `asteroids` | Asteroids — аркада (з KeiraOS, автор Andrii "and3rson" Dunai) |
| `cat` | Кіт-барабанщик |
| `climate` | Кондиціонери Home Assistant через MQTT (міст у HA — `ha_automation.yaml` у пакеті) |
| `craters` | Карта OSM: тап — вибух, кратер лишається назавжди |
| `gps` | GPS-приймач (NMEA, UBX): бібліотека `require("gps")`, віджет статусбару, сервіс (необов'язковий) |
| `ha` | Пульт для Home Assistant: кімнати, світло, вимикачі, клімат, штори, плеєри, сцени, вибране. Вхід — ваш логін HA |
| `ir` | «ІЧ-пульт»: 2000 готових пультів (база Flipper-IRDB одним файлом на картку), файли `.ir`, запис із пульта (треба приймач); бібліотека `ir` для своїх скриптів |
| `lc` | Lua Commander — двопанельний файловий менеджер для консолі, як mc (команда `lc`; F4 — `nano`) |
| `man` | Довідка для командного рядка: сторінка на кожну команду (`man ls`), Lua (`man 3 wifi`), пошук (`man -k wifi`) |
| `meshtastic` | Месенджер Meshtastic через LoRa (потребує `sx1262`): канали, особисті повідомлення з підтвердженням, кирилиця; сервіс і застосунок |
| `motion` | Датчик руху: кулька котиться за нахилом, прискорення, обертання, пік, кроки (де є `imu` — Cardputer Adv) |
| `nano` | Текстовий редактор для консолі (команда `nano`) |
| `recorder` | Диктофон: запис з вбудованого мікрофона у WAV, хвиля, список записів (лише де є мікрофон — Knob, Cardputer Adv) |
| `sx1262` | Бібліотека радіо LoRa SX1262, `require("sx1262")`: вбудоване (T-Deck) або на модулі розширення |
| `theme-it` | Тема «Воно» за мотивами Стівена Кінга: червона кулька, а інколи — дощ і очі у зливостоку |
| `theme-lilka` | Тема «Лілка»: синій і жовтий трикутники, піксельний шрифт — як на оригінальній Лілці |
| `theme-matrix` | Тема «Матриця»: зелене на чорному, цифровий дощ, сигнали старого термінала |
| `theme-starwars` | Тема Star Wars: жовте на чорному, живе зоряне небо, звуки дроїда (Параметри → Вигляд → Тема) |
| `tracker` | Мапа OSM з координатами GPS (потребує `gps`) |

## Додати свій застосунок

Як написати — [перший застосунок](https://github.com/drronnie85/nilka/blob/main/docs/lua/first-app.md), як зробити з нього пакет —
[Пакети](https://github.com/drronnie85/nilka/blob/main/docs/lua/packages.md).

### Структура

```
packages/NAME/install.lua   опис пакета (name, version, title, desc, author, main, desktop, depends, ...)
packages/NAME/app/...       -> /usr/apps/NAME (застосунок)
packages/NAME/bin/...       -> /usr/bin (команди оболонки, у PATH)
packages/NAME/lib/...       -> /usr/lib (спільні Lua-бібліотеки, у package.path; require з будь-якого скрипта)
packages/NAME/man/МОВА/      -> /usr/share/man (довідка команд пакета: man/uk/КОМАНДА.md, man/en/КОМАНДА.md)
packages/NAME/themes/ID/    -> /usr/share/themes/ID (тема інтерфейсу: theme.lua і файли; в install.lua — kind = "theme")
packages/NAME/statusbar/... -> /usr/share/statusbar (віджети статусбару)
packages/NAME/widgets/...   -> /usr/share/widgets (віджети робочого столу)
packages/NAME/keyboards/... -> /usr/share/keyboards (розкладки клавіатури; в install.lua — kind = "keyboard")
pkgs/NAME-VERSION.zip       зібрані пакети
index.lua                   індекс: return { packages = { {name, version, title, desc, author, depends, permissions, root, file, size, sha256}, ... } }
```

Залежності — `depends = { "NAME>=1.0" }` в `install.lua`: `pkg install` ставить увесь ланцюжок залежностей,
`pkg remove` не дає видалити те, від чого залежать інші (`-f` — примусово). Бібліотеки — папка `lib/` пакета (-> `/usr/lib`).

Формат `install.lua` і хуки (install/upgrade/remove), що пакету можна й не можна — [Пакети](https://github.com/drronnie85/nilka/blob/main/docs/lua/packages.md); теми й розкладки — [Теми](https://github.com/drronnie85/nilka/blob/main/docs/lua/themes.md).

### Додати або оновити пакет

1. Покласти файли в `packages/NAME/` (збільшити `version` в `install.lua` при зміні).
2. `python tools/build.py` — перезбирає `pkgs/*.zip` і `index.lua` (архіви відтворювані: незмінний пакет — той самий sha256).
   Дозволи (`@permission` усіх скриптів) і `root` потрапляють в індекс самі.
   Сторінки пакета `man` кладе `python tools/manpkg.py` з репозиторію nilka (поруч) — не правити їх тут.
3. Закомітити разом `packages/`, `pkgs/` і `index.lua`.

## gps — API

Порт приймача бібліотека читає сама, поки її кличуть. Увімкнено сервіс `gps` (віджет статусбару, кілька програм водночас) — бере
дані в нього. Програмі байдуже: досить `-- @permission gps "навіщо"`. Вантажити до першого кадру; `gps.close()` — віддати порт.
Вони лише читають; підключення налаштовується в застосунку «GPS».

```lua
-- install.lua: depends = { "gps>=1.13" }
local gps = require("gps")

local lat, lon = gps.position()        -- nil — свіжих (до 5 с) координат немає
if not lat then print(gps.text()) end  -- чому: «Немає сигналу», «Модуль не на зв'язку»...
local g = gps.read()                   -- усе разом
print(g.state, g.sats, g.view, g.acc, g.speed)
```

| | |
|---|---|
| `gps.read()` | таблиця (є завжди); чого не відомо — `nil` |
| `gps.position([max_age])` | `lat, lon` або `nil`; `max_age` — секунди, типово 5 |
| `gps.fixed()`, `gps.text([state])` | чи є сигнал; стан підписом мовою системи |
| `gps.distance(a, b)` | метри й напрямок між `{lat_e7, lon_e7}` (або результатами `read()`) |

Поля `read()`: `state`, `lat`, `lon` (float 32 біти, ~0.4 м), `lat_e7`, `lon_e7` (цілі, 1e-7 градуса), `age` (с), `alt` (м),
`speed` (км/год), `course` (градуси), `acc` (точність, м: UBX — від приймача, NMEA — оцінка за HDOP), `hdop` (з UBX — PDOP), `sats`
(у рішенні), `view` (чути), `snr` (найсильніший, дБ), `utc` (`{year, month, day, hour, min, sec}`), `proto`, `baud`, `source`, `good`,
`bad`, `error`.
`state`: `fix`, `no_fix`, `no_data` (порт мовчить), `garbage` (не та швидкість), `no_link` (модуль), `no_pin` (RX не вибрано), `error`,
`off` (сервіс вимкнено).

Налаштування: піни RX і TX (плати чи модуля — з переліку), швидкість (авто — підбирає), протокол (авто / NMEA / UBX). Щоб
перемкнути приймач u-blox на UBX, його RX має бути з'єднаний з нашим TX.

Віджет (праворуч, перед Ext): зелений — точність до 10 м, жовтий — гірша, синій з рухомими хвилями — шукає супутники, червоний — помилка;
немає приймача — віджет схований.
