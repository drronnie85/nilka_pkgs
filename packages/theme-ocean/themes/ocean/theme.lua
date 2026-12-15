-- Тема nilka «Океан»: темна, бірюзові акценти, шпалери — хвилі в глибині
return {
  name = {en = "Ocean", uk = "Океан"},
  base = "dark",
  colors = {
    primary = 0x20B2AA, secondary = 0xFFB347,
    text = 0xE6F4F8, text_dim = 0x8FB0BC,
    surface = 0x0E2430, surface2 = 0x16384A,
  },
  wallpaper = {file = "wallpaper.jpg", fit = "fill"},
  -- м'якші звуки: трикутна хвиля, нижче регістр («краплі»)
  sounds = {
    notify = {rtttl = "drop:d=16,o=5,b=180:g6,d6,8g5", wave = "triangle"},
    error = {rtttl = "deep:d=8,o=4,b=160:e5,16p,c5", wave = "triangle"},
    connect = {rtttl = "up:d=16,o=5,b=200:c6,g6", wave = "triangle"},
    disconnect = {rtttl = "down:d=16,o=5,b=200:g6,c6", wave = "triangle"},
  },
}
