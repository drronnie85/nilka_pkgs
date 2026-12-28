-- Файли .ir (Flipper Zero) для ir.lua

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

function M.load(path)
  local f, err = io.open(path)
  if not f then return nil, err end
  local out, cur = {}, nil
  local head = f:read("l") or ""
  if not head:match("^%s*Filetype: IR") then
    f:close()
    return nil, "not an .ir file"
  end
  for line in f:lines() do
    local k, v = line:match("^%s*([%w_]+):%s*(.-)%s*$")
    if k == "name" then
      cur = {name = v}
      out[#out + 1] = cur
    elseif k and cur then
      if k == "protocol" then cur.protocol = v
      elseif k == "address" or k == "command" then cur[k] = le(v)
      elseif k == "frequency" then cur.frequency = tonumber(v)
      elseif k == "duty_cycle" then cur.duty = tonumber(v)
      elseif k == "data" then cur.data = v end
    end
  end
  f:close()
  return out
end

function M.save(path, list)
  local f, err = io.open(path .. ".part", "w")
  if not f then return nil, err end
  local ok = f:write("Filetype: IR signals file\nVersion: 1\n")
  for _i, b in ipairs(list) do
    ok = ok and f:write("#\nname: ", b.name, "\n")
    if b.data then
      ok = ok and f:write(string.format("type: raw\nfrequency: %d\nduty_cycle: %f\ndata: ", b.frequency or 38000, b.duty or 0.33), b.data, "\n")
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
  return os.rename(path .. ".part", path)
end

return M
