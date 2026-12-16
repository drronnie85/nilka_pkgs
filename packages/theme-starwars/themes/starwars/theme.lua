-- Тема nilka Star Wars: жовте на чорному, перенесення — червоне; шпалери — політ крізь зорі (stars.lua)
return {
  name = "Star Wars",
  base = "dark",
  highlight = true, -- вибраний пункт меню — на жовтій підкладці
  colors = {
    primary = 0xFFD91A, secondary = 0xE5372B,
    text = 0xF4F1E4, text_dim = 0xA39F8C,
    surface = 0x16171C, surface2 = 0x2B2D36,
    move = 0xE5372B, move_text = 0xFFFFFF, -- пункт меню під час перенесення
  },
  wallpaper = {script = "stars.lua"},
  screensaver = {file = "stars.lua", minutes = 5},
  -- Власні сигнали: «балакучий дроїд», «бластер», «увімкнули / вимкнули меч»
  sounds = {
    notify = {rtttl = "droid:d=32,o=7,b=200:c,g,e,a#,16p,f,d#", wave = "sine"},
    error = {rtttl = "grumble:d=16,o=5,b=160:g#,d,f,8b4", wave = "sine"},
    charge = {rtttl = "ignite:d=32,o=4,b=220:c,e,g#,c5,e5,8g#5", wave = "saw"},
    discharge = {rtttl = "retract:d=32,o=5,b=220:g#,e,c,g#4,e4,8c4", wave = "saw"},
    battery_low = {rtttl = "worried:d=16,o=6,b=140:d#7,a#,8p,d#7,8a", wave = "sine"},
    screenshot = {rtttl = "blaster:d=32,o=7,b=280:a,e,b6,f#6,c#6,g#5", wave = "square"},
    connect = {rtttl = "hello:d=32,o=6,b=180:d,a,16d7,f#7", wave = "sine"},
    disconnect = {rtttl = "bye:d=32,o=7,b=180:f#,d,16a6,d6", wave = "sine"},
  },
}
