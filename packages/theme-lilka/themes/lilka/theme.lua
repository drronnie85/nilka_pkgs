-- Тема nilka «Лілка»: кольори й шрифти меню оригінальної прошивки; шпалери — два трикутники (triangles.lua).
-- Шрифти — X11 misc-fixed (public domain) зі складу U8g2: 7x13, 10x20, 6x13 x2, 10x20 x2 (tools/mkfont.py у RoundKnob)
return {
  name = { en = "Lilka", uk = "Лілка" },
  base = "dark",
  highlight = true,
  colors = {
    primary = 0xFF6921, secondary = 0xFFE000,
    text = 0xFFFFFF, text_dim = 0xC0C0C0,
    surface = 0x191970, surface2 = 0x10104A,
    move = 0xFFE000, move_text = 0x000000, -- пункт меню під час перенесення
  },
  wallpaper = { script = "triangles.lua" },
  fonts = { [14] = "font14.fnt", [20] = "font20.fnt", [28] = "font28.fnt", [48] = "font48.fnt" },
}
