-- Дотик: тап — кнопка, утримання — повтор, змах убік — сторінка
return function(app, pad, REPEAT)
  local touched, next_repeat
  return function(s)
    local t, now = s.touch, sys.millis()
    if t.just_pressed then
      touched, next_repeat = pad.hit(t.x, t.y), now + 450
    elseif t.pressed and touched then
      if pad.hit(t.x, t.y) ~= touched then
        touched = nil -- палець поїхав: це змах
      elseif REPEAT[touched.role] and now >= next_repeat then
        app.press(touched.role, true)
        next_repeat = now + 120
      end
    end
    if s.gesture == "tap" then
      local b = pad.hit(t.x, t.y)
      if b then app.press(b.role) end
    elseif s.swipe == "left" or s.swipe == "right" then
      pad.turn(s.swipe == "left" and 1 or -1)
      app.redraw()
    end
  end
end
