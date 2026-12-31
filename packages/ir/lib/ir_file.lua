-- Файли .ir (Flipper Zero) для ir.lua. Сирий сигнал — до 2 КБ тексту, у файлі їх буває 40, тож у пам'ять не читаємо: кнопка має
-- file і raw (де у файлі рядок data), сам сигнал дає M.data

local M = {}

local function le(s) -- "04 00 00 00" -> 4
  local v, i = 0, 0
  for h in s:gmatch("%x+") do
    if i < 4 then v = v | tonumber(h, 16) << i * 8 end
    i = i + 1
  end
  return v
end

local function hex(v) return string.format("%02X %02X %02X %02X", v & 255, v >> 8 & 255, v >> 16 & 255, v >> 24 & 255) end

-- Імпульси сирої кнопки рядком: "9024 4512 ..." | nil — кнопка не сира або файл змінився
function M.data(b)
  if b.data or not b.raw then return b.data end
  local f = io.open(b.file, "rb")
  if not f then return end
  f:seek("set", b.raw)
  local v = (f:read("l") or ""):match("^%s*data:%s*(.-)%s*$")
  f:close()
  return v
end

function M.load(path)
  local f, err = io.open(path, "rb")
  if not f then return nil, err end
  local out, cur = {}, nil
  local head = f:read("L") or ""
  local at = #head
  if not head:match("^%s*Filetype: IR") then
    f:close()
    return nil, "not an .ir file"
  end
  for line in f:lines("L") do
    local start = at
    at = at + #line
    local k, v = line:match("^%s*([%w_]+):%s*(.-)%s*$")
    if k == "name" then
      cur = {name = v}
      out[#out + 1] = cur
    elseif k and cur then
      if k == "protocol" then cur.protocol = v
      elseif k == "address" or k == "command" then cur[k] = le(v)
      elseif k == "frequency" then cur.frequency = tonumber(v)
      elseif k == "duty_cycle" then cur.duty = tonumber(v)
      elseif k == "data" then cur.raw, cur.file = start, path end
    end
  end
  f:close()
  return out
end

function M.save(path, list)
  local f, err = io.open(path .. ".part", "wb")
  if not f then return nil, err end
  local ok = f:write("Filetype: IR signals file\nVersion: 1\n")
  local places = {}
  for _i, b in ipairs(list) do
    ok = ok and f:write("#\nname: ", b.name, "\n")
    if b.data or b.raw then
      local data = M.data(b)
      ok = ok and data and f:write(string.format("type: raw\nfrequency: %d\nduty_cycle: %f\n", b.frequency or 38000, b.duty or 0.33))
      places[_i] = ok and f:seek()
      ok = ok and f:write("data: ", data, "\n")
    else
      ok = ok and f:write(string.format("type: parsed\nprotocol: %s\naddress: %s\ncommand: %s\n", b.protocol, hex(b.address), hex(b.command)))
    end
  end
  ok = f:close() and ok
  if not ok then
    os.remove(path .. ".part")
    return nil, "write failed"
  end
  os.remove(path)
  ok, err = os.rename(path .. ".part", path)
  if not ok then return nil, err end
  for i, at in pairs(places) do list[i].file, list[i].raw, list[i].data = path, at, nil end
  return true
end

return M
