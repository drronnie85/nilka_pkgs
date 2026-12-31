-- Кнопки (Лілка): хрестовина, A — OK, C / D — гучність, Start — меню. Select — курсор по плитках першої сторінки, ще раз — друга
-- сторінка, ще раз — знову хрестовина
return function(app, pad)
  local function select_mode()
    if not pad.focus then
      pad.focus = pad.pages[1][10]
    elseif pad.page < #pad.pages then
      pad.turn(1)
      pad.focus = pad.pages[pad.page][1]
    else
      pad.page, pad.focus = 1, nil
    end
    app.redraw()
  end

  local function move_focus(dx, dy) -- найближча кнопка в той бік
    local list = pad.pages[pad.page]
    local function center(b) return b.w and b.x + b.w / 2 or b.x or b.cx, b.h and b.y + b.h / 2 or b.y or b.cy end
    local x, y = center(pad.focus)
    local best, dist
    for _i, b in ipairs(list) do
      if not b.half then
        local bx, by = center(b)
        local along, across = (bx - x) * dx + (by - y) * dy, math.abs((bx - x) * dy) + math.abs((by - y) * dx)
        local d = along + across * 3
        if along > 2 and (not dist or d < dist) then best, dist = b, d end
      end
    end
    if best then
      pad.focus = best
      app.redraw()
    end
  end

  local held_since = {}
  return function(s)
    local now = sys.millis()
    local function hit(name) -- 1 — натиснули, 2 — автоповтор
      if s[name].just_pressed then
        held_since[name] = now + 450
        return 1
      elseif s[name].pressed and held_since[name] and now >= held_since[name] then
        held_since[name] = now + 120
        return 2
      end
    end
    for _i, d in ipairs{{"up", 0, -1}, {"down", 0, 1}, {"left", -1, 0}, {"right", 1, 0}} do
      local h = hit(d[1])
      if h and pad.focus then
        move_focus(d[2], d[3])
      elseif h then
        app.press(d[1], h == 2)
      end
    end
    local a, c, d = hit("a"), hit("c"), hit("d")
    if a then app.press(pad.focus and pad.focus.role or "ok", a == 2) end
    if c then app.press("volup", c == 2) end
    if d then app.press("voldn", d == 2) end
    if s.select.just_pressed then select_mode() end
    if s.menu then return app.press("@menu") end -- Start
  end
end
