-- Сервіс meshtastic: єдиний, хто говорить з радіо. Переписка — у файлах (store.lua), стан — рядком service.set_status:
-- "СТАН chg=N rx=N tx=N mhz=F slot=N air=% rssi=N error=текст"; chg росте з кожною зміною в чатах чи вузлах.
local P = require("proto")
local Store = require("store")
local Node = require("node")
local SX1262 = require("sx1262")

local KEYS = {"name", "short", "region", "preset", "slot", "hops", "power", "channel", "key", "channel2", "key2", "channel3", "key3"}
local PINS = {"cs", "busy", "rst", "sck", "miso", "mosi", "tcxo"}

return function()
  local store = Store.open(fs.data_dir())
  local me, priv = store:identity()
  if not me then
    repeat me = string.unpack("<i4", crypto.random(4)) until me & 0x7FFFFFF0 ~= 0 and me ~= P.BROADCAST
    priv = crypto.random(32)
    store:set_identity(me, priv)
  end
  math.randomseed(string.unpack("<i4", crypto.random(4)))

  local node, radio, state, err, sign, mhz, slot
  local base, retry_at = 0, 0 -- base — зміни попередніх node

  local function failed(s, e)
    if radio then radio:close() end
    if node then
      base = base + node.changes
      if node.dirty then store:set_nodes(node.nodes) end
      -- недоговорене чесно позначити: сервіс цих повідомлень уже не пам'ятає
      for _i, p in ipairs(node.queue) do node:state(p.msg, "fail") end
      for _i, p in pairs(node.pending) do if p.want_ack then node:state(p.msg, "fail") end end
      base = base + 1
    end
    node, radio, state, err = nil, nil, s, e
    retry_at = sys.millis() + 3000
  end

  local function channels()
    local out = {}
    for i, k in ipairs({"", "2", "3"}) do
      local name, key = config["channel" .. k] or "", config["key" .. k] or ""
      if i == 1 or name ~= "" then
        local ch, e = P.channel(name, key, config.preset)
        if not ch then return nil, e .. ": " .. (name ~= "" and name or config.preset) end
        out[#out + 1] = ch
      else
        break
      end
    end
    return out
  end

  local function open()
    failed("start")
    local chans, e = channels()
    if not chans then return failed("error", e) end
    mhz, slot = P.frequency(config.region, config.preset, chans[1].name, math.tointeger(config.slot) or 0)
    local region, preset = P.REGIONS[config.region], P.PRESETS[config.preset]
    local r = SX1262.new()
    if not ext.pin(r.cs) then return failed("error", "unknown pin " .. r.cs) end
    if not ext.ready(r.cs) then return failed("no_link") end
    local ok, why = r:begin({mhz = mhz, bw = preset[1], sf = preset[2], cr = preset[3], sync = 0x2B, preamble = 16,
      power = math.min(config.power, region[3])})
    if ok then ok, why = r:receive() end
    if not ok then
      r:close()
      if nilka.permission("pins") ~= "granted" then return failed("no_perm") end
      return failed(tostring(why):find("^no chip") and "no_chip" or "error", why)
    end
    local tail = string.format("%04x", me & 0xFFFF)
    radio = r
    node = Node.new({radio = r, store = store, me = me, priv = priv, channels = chans, hops = math.tointeger(config.hops) or 3,
      duty = region[4], long = config.name ~= "" and config.name or "nilka " .. tail,
      short = config.short ~= "" and config.short or tail,
      notify = function(_chat, from, text)
        if config.notify then ui.notify(from .. ": " .. text, 5000) end
      end})
    state, err = "on", nil
  end

  local function configure()
    ui._reload_config()
    local v, r = {}, SX1262.new()
    for _i, k in ipairs(KEYS) do v[#v + 1] = tostring(config[k]) end
    for _i, k in ipairs(PINS) do v[#v + 1] = tostring(r[k]) end
    v = table.concat(v, "\n")
    if v ~= sign then
      sign = v
      open()
    end
  end

  local function status()
    local t = {state, "chg=" .. base + (node and node.changes or 0), string.format("me=%08x", me)}
    if node then
      t[#t + 1] = string.format("rx=%d tx=%d mhz=%.3f slot=%d air=%.1f", node.rx, node.tx, mhz, slot, node:airtime() / 36000)
      if node.rssi then t[#t + 1] = string.format("rssi=%.0f snr=%.1f", node.rssi, node.snr) end
    end
    if err then t[#t + 1] = "error=" .. err end
    return table.concat(t, " ")
  end

  local ticks, last = 0, nil
  while not service.stopping() do
    if ticks % 40 == 0 then
      configure()
      collectgarbage()
    end
    if not node and sys.millis() - retry_at >= 0 then open() end
    if node and ticks % 8 == 0 then
      for _i, o in ipairs(store:take()) do
        if o.chat == "forget" then -- забути вузол: наступне знайомство — з новим ключем
          node.nodes[store.id(o.text)], node.secrets[store.id(o.text)] = nil, nil
          node.dirty = true
          node:changed()
        else
          node:say(o.chat, o.text)
        end
      end
    end
    ticks = ticks + 1
    if node then
      local ok, e = node:poll()
      if not ok then
        local r = SX1262.new()
        if ext.ready(r.cs) then failed("error", e) else failed("no_link") end
      end
    end
    local s = status()
    if s ~= last then
      last = s
      service.set_status(s)
    end
    sys.sleep(50)
  end
  failed("off")
end
