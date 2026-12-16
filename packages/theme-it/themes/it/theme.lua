-- Тема nilka «Воно» (за мотивами роману Стівена Кінга): криваво-червоне на чорному, перенесення — жовте, як очі у
-- зливостоку; шпалери — дощ і кулька (drain.lua)
return {
  name = {en = "It", uk = "Воно"},
  base = "dark",
  colors = {
    primary = 0xC8141E, secondary = 0xF2B21D,
    text = 0xF1EAE2, text_dim = 0xA3978F,
    surface = 0x1A1314, surface2 = 0x33262A,
    move = 0xF2B21D, move_text = 0x1A0A0B, -- пункт меню під час перенесення
  },
  highlight = true, -- вибраний пункт меню — на червоній підкладці
  wallpaper = {script = "drain.lua"},
  screensaver = {file = "drain.lua", minutes = 5},
  -- Власні сигнали: розладнана музична скринька, «надули / здули кульку», «луснула»
  sounds = {
    notify = {rtttl = "box:d=16,o=6,b=170:e,b,g,8a#,e7", wave = "triangle"},
    error = {rtttl = "below:d=8,o=4,b=130:c,f#,c,2b3", wave = "saw"},
    charge = {rtttl = "inflate:d=32,o=5,b=180:c,d#,f#,a,c6,d#6,8f#6", wave = "sine"},
    discharge = {rtttl = "deflate:d=32,o=6,b=180:f#,d#,c,a5,f#5,d#5,8c5", wave = "sine"},
    battery_low = {rtttl = "drip:d=16,o=7,b=120:c,8p,f#6,8p,c", wave = "sine"},
    screenshot = {rtttl = "pop:d=32,o=7,b=300:c,c5,g4", wave = "square"},
    connect = {rtttl = "carousel:d=16,o=6,b=180:c,e,g,d#,f#,8a#", wave = "triangle"},
    disconnect = {rtttl = "leaving:d=16,o=6,b=150:a#,f#,d#,8a5", wave = "triangle"},
  },
}
