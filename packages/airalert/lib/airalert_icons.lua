-- Ракета й літак для віджета і екрана тривоги: многокутник будь-якого розміру зі згладженими краями.
-- icons.draw("missile" | "plane", x, y, size, color) — у квадраті size x size, носом праворуч угору.
local M = {}

-- Праві половини, носом угору; одиниця — 1/20 довжини, (0, 0) — середина. Ліва — дзеркало
local HALF = {
  missile = {{0, -10}, {1.6, -8}, {2.4, -5}, {2.4, 3}, {5.4, 7}, {5.4, 10}, {2.4, 8.4}, {1.4, 10}},
  plane = {{0, -10}, {1.3, -8.6}, {1.7, -6}, {1.7, -2.8}, {9.5, 2.6}, {9.5, 5}, {1.7, 2.4}, {1.3, 6.6}, {4, 8.8}, {4, 10.4}, {0, 9.2}},
}
local SUB = 4 -- підрядків на піксель

local function outline(name, x, y, size)
  local h = HALF[name]
  local pts = {}
  for i = 1, #h do pts[#pts + 1] = {h[i][1], h[i][2]} end
  for i = #h, 1, -1 do pts[#pts + 1] = {-h[i][1], h[i][2]} end
  local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
  for _, p in ipairs(pts) do -- поворот на 45 градусів за годинниковою
    p[1], p[2] = p[1] - p[2], p[1] + p[2]
    x0, x1 = math.min(x0, p[1]), math.max(x1, p[1])
    y0, y1 = math.min(y0, p[2]), math.max(y1, p[2])
  end
  local k = size / math.max(x1 - x0, y1 - y0) -- рівно в квадрат
  for _, p in ipairs(pts) do
    p[1], p[2] = x + size / 2 + (p[1] - (x0 + x1) / 2) * k, y + size / 2 + (p[2] - (y0 + y1) / 2) * k
  end
  return pts
end

function M.draw(name, x, y, size, color)
  local pts = outline(name, x, y, size)
  for py = y, y + size - 1 do
    local cover = {} -- частка пікселя, 0..SUB
    for s = 0, SUB - 1 do
      local sy = py + (s + 0.5) / SUB
      local xs = {}
      local a = pts[#pts]
      for _, b in ipairs(pts) do
        if (a[2] <= sy) ~= (b[2] <= sy) then
          xs[#xs + 1] = a[1] + (sy - a[2]) * (b[1] - a[1]) / (b[2] - a[2])
        end
        a = b
      end
      table.sort(xs)
      for i = 1, #xs - 1, 2 do
        local l, r = math.max(xs[i], x), math.min(xs[i + 1], x + size)
        for px = math.floor(l), math.ceil(r) - 1 do
          local part = math.min(r, px + 1) - math.max(l, px)
          if part > 0 then cover[px - x] = (cover[px - x] or 0) + part end
        end
      end
    end
    local i = 0
    while i < size do -- однакове покриття підряд — один прямокутник
      local o = math.floor((cover[i] or 0) * 255 / SUB + 0.5)
      local n = 1
      while i + n < size and math.floor((cover[i + n] or 0) * 255 / SUB + 0.5) == o do n = n + 1 end
      if o >= 255 then
        display.fill_rect(x + i, py, n, 1, color)
      elseif o > 8 then
        display.fill_rect(x + i, py, n, 1, color, 0, o)
      end
      i = i + n
    end
  end
end

return M
