-- Клавіатура: клавіша (за місцем) -> роль; ; . , / — стрілки на клавіатурі Cardputer
local KEYS = {
  up = "up", down = "down", left = "left", right = "right", [";"] = "up", ["."] = "down", [","] = "left", ["/"] = "right",
  enter = "ok", space = "play", backspace = "back", ["="] = "volup", ["-"] = "voldn", ["]"] = "chup", ["["] = "chdn",
  p = "power", m = "mute", h = "home", s = "source", i = "info", e = "menu", r = "red", g = "green", y = "yellow", b = "blue",
  u = "guide", t = "text", l = "list", c = "cc", x = "exit", k = "rec", o = "stop", a = "rew", d = "ff", n = "netflix", v = "youtube",
  tab = "@menu", f1 = "@menu",
}

return function(app)
  return function()
    while true do
      local e = keyboard.read()
      if not e then return end
      if e.down then
        local role = e.key == "esc" and "@menu" or KEYS[e.key] or e.key:match("^%d$")
        if role then app.press(role, e["repeat"]) end
        if role == "@menu" then return end
      end
    end
  end
end
