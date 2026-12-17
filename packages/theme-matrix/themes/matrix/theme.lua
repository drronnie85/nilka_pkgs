-- Тема nilka «Матриця»: зелене на чорному, перенесення — біле, як перший знак стовпця; шпалери — цифровий дощ (rain.lua)
return {
  name = {en = "Matrix", uk = "Матриця"},
  base = "dark",
  highlight = true, -- вибраний пункт меню — на зеленій підкладці
  colors = {
    primary = 0x00C846, secondary = 0xB8FFCB,
    text = 0xC9FBD5, text_dim = 0x5FA873,
    surface = 0x07140B, surface2 = 0x123020,
    move = 0xD8FFE2, move_text = 0x04120A, -- пункт меню під час перенесення
  },
  wallpaper = {script = "rain.lua"},
  screensaver = {file = "rain.lua", minutes = 2},
  -- Власні сигнали: старий термінал і телефонна лінія
  sounds = {
    notify = {rtttl = "prompt:d=32,o=7,b=180:c,p,c,p,16g", wave = "square"},
    error = {rtttl = "denied:d=16,o=4,b=140:a#,p,a#,8e", wave = "square"},
    charge = {rtttl = "load:d=32,o=5,b=200:c,g,c6,g6,8c7", wave = "triangle"},
    discharge = {rtttl = "unload:d=32,o=7,b=200:c,g6,c6,g5,8c5", wave = "triangle"},
    battery_low = {rtttl = "trace:d=16,o=6,b=120:e,8p,e,8p,d#", wave = "square"},
    screenshot = {rtttl = "glitch:d=32,o=7,b=320:e,c5,a6,d5,g", wave = "square"},
    connect = {rtttl = "dial:d=16,o=6,b=200:f,a#,d,g#,8c7", wave = "sine"},
    disconnect = {rtttl = "hangup:d=8,o=5,b=200:g#,p,g#,p,g#", wave = "sine"},
  },
}
