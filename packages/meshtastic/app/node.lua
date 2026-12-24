-- Вузол Meshtastic: приймає, підтверджує, повторює, знайомиться. Радіо (sx1262) і сховище (store) — ззовні, тож логіку
-- можна ганяти на ПК. Чужі пакети не ретранслює (як роль CLIENT_MUTE).
local P = require("proto")
local N = {}
N.__index = N

local TRIES = 3                       -- разів передати особисте, доки немає підтвердження
local SEEN = 64                       -- пам'ятаємо стільки останніх пакетів (повтори від сусідів)
local INFO_MS = 3 * 60 * 60 * 1000    -- розповідати про себе всім
local INFO_REPLY_MS = 60 * 1000       -- одному вузлу — не частіше
local KEY_WAIT_MS = 60 * 1000         -- скільки чекати на ключ співрозмовника
local HOUR = 60 * 60 * 1000

-- o: radio, store, me, priv, long, short, channels, hops, duty (%), notify(chat, від, текст)
function N.new(o)
  local self = setmetatable(o, N)
  self.pub = crypto.x25519(self.priv)
  self.nodes = self.store:nodes()
  self.secrets, self.seen, self.seen_list = {}, {}, {}
  self.queue, self.pending, self.told = {}, {}, {}
  self.air = {}
  self.rx, self.tx, self.changes, self.count = 0, 0, 0, 0
  self.info_at = sys.millis() + 5000
  return self
end

local function now_s() return time.now() and os.time() or 0 end
local function new_id()
  local id
  repeat id = string.unpack("<i4", crypto.random(4)) until id ~= 0
  return id
end

function N:changed() self.changes = self.changes + 1 end

function N:secret(id)
  local n = self.nodes[id]
  if not self.secrets[id] and n and n.key then self.secrets[id] = P.shared(self.priv, n.key) end
  return self.secrets[id]
end

-- true — уже бачили
function N:repeated(from, id)
  local k = string.pack("<i4i4", from, id)
  if self.seen[k] then return true end
  self.seen[k] = true
  self.seen_list[#self.seen_list + 1] = k
  if #self.seen_list > SEEN then self.seen[table.remove(self.seen_list, 1)] = nil end
  return false
end

-- ------------------------------------------------------------- передача
-- p: to, data, канал (номер) або secret; msg — {chat, id} у переписці. Випадкова пауза — щоб не говорити хором
function N:enqueue(p, delay)
  p.id = p.id or new_id()
  p.from, p.hops = self.me, p.hops or self.hops
  p.at = sys.millis() + (delay or 0) + math.random(0, 300)
  self.queue[#self.queue + 1] = p
  return p.id
end

function N:hello(to, ask, ch)
  local user = P.pack_user({id = self.me, long = self.long, short = self.short, key = self.pub})
  self:enqueue({to = to, channel = ch or 1, data = {port = P.NODEINFO, payload = user, want_response = ask}})
end

function N:tell(id, ch, ask) -- відрекомендуватись одному вузлу, не надокучаючи
  local now = sys.millis()
  if self.told[id] and now - self.told[id] < INFO_REPLY_MS then return end
  self.told[id] = now
  self:hello(id, ask, ch)
end

function N:ack(p, ch)
  -- назад — тим самим шляхом і ще два стрибки про запас
  local used = p.start >= p.hops and p.start - p.hops or self.hops
  self:enqueue({to = p.from, channel = ch or 1, hops = p.start == 0 and 0 or math.min(self.hops, used + 2),
    data = {port = P.ROUTING, payload = P.pack_error(0), request_id = p.id}})
end

function N:state(m, state)
  if not m or m.state == state or m.state == "ok" or m.state == "mesh" and state == "sent" then return end
  m.state = state
  self.store:set_state(m.chat, m.id, state)
  self:changed()
end

-- Написати в чат: "c1" — канал, "%08x" — вузол
function N:say(chat, text)
  local ch = math.tointeger(tonumber(chat:match("^c(%d)$")))
  if ch and not self.channels[ch] then return end
  local to = ch and P.BROADCAST or self.store.id(chat)
  for _i, part in ipairs(P.split(P.clean(text), 200)) do
    self.count = self.count + 1
    local m = {id = new_id(), chat = chat, state = "wait", n = self.count}
    self.store:add(chat, {id = m.id, time = now_s(), from = self.me, state = "wait", text = part})
    self:enqueue({to = to, id = m.id, channel = ch, msg = m, want_ack = not ch, tries = ch and 1 or TRIES,
      data = {port = P.TEXT, payload = part}})
  end
  self:changed()
end

-- Скільки мс говорили за останню годину
function N:airtime()
  local now, sum = sys.millis(), 0
  while self.air[1] and now - self.air[1][1] > HOUR do table.remove(self.air, 1) end
  for _i, a in ipairs(self.air) do sum = sum + a[2] end
  return sum
end

-- Чи не випередить p попереднє повідомлення того ж чату: порядок у чаті важливий, а особисте ще й чекає підтвердження
function N:early(p)
  if not p.msg then return false end
  for _i, q in ipairs(self.queue) do
    if q.msg and q.msg.chat == p.msg.chat and q.msg.n < p.msg.n then return true end
  end
  for _i, q in pairs(self.pending) do
    if q.want_ack and q.msg.chat == p.msg.chat and q.msg.n < p.msg.n then return true end
  end
  return false
end

function N:transmit()
  local now, k = sys.millis(), nil
  for i, p in ipairs(self.queue) do
    if now - p.at >= 0 and not self:early(p) then
      k = i
      break
    end
  end
  if not k then return true end
  local p = table.remove(self.queue, k)
  local secret
  if p.msg and not p.channel then
    secret = self:secret(p.to)
    if not secret then -- ключа ще немає: просимо й чекаємо
      p.born = p.born or now
      if now - p.born > KEY_WAIT_MS then
        self:state(p.msg, "fail")
      else
        self:tell(p.to, 1, true)
        p.at = now + 2000
        self.queue[#self.queue + 1] = p
      end
      return true
    end
  end
  local raw = P.encode(p, self.channels[p.channel or 1], secret)
  if not raw then
    self:state(p.msg, "fail")
    return true
  end
  local ms = self.radio:airtime(#raw)
  if self:airtime() + ms > HOUR // 100 * self.duty then -- ліміт ефіру: пізніше
    p.at = now + 60000
    self.queue[#self.queue + 1] = p
    return true
  end
  if self.radio:busy_air() then
    p.at = now + 200 + math.random(0, 1000)
    self.queue[#self.queue + 1] = p
    return true
  end
  local ok, e = self.radio:send(raw)
  if not ok then
    p.at = now + 1000
    self.queue[#self.queue + 1] = p
    return nil, e
  end
  self.air[#self.air + 1] = {now, ms}
  self.tx = self.tx + 1
  self:repeated(self.me, p.id)
  if p.msg then
    self:state(p.msg, "sent")
    p.tries = p.tries - 1
    p.deadline = sys.millis() + 2 * ms + 6500 -- як у прошивці: обидва пакети, ретрансляція і час на роздуми
    self.pending[p.id] = p
  end
  return true
end

function N:expire()
  local now = sys.millis()
  for id, p in pairs(self.pending) do
    if now - p.deadline > 0 then
      self.pending[id] = nil
      if p.want_ack and p.tries > 0 then
        p.at = now + math.random(0, 1000)
        self.queue[#self.queue + 1] = p
      elseif p.want_ack then
        self:state(p.msg, "fail")
      end
    end
  end
end

-- ------------------------------------------------------------- прийом
function N:heard(id)
  local n = self.nodes[id]
  if not n then
    n = {short = string.format("%04x", id & 0xFFFF), long = string.format("!%08x", id), seen = 0}
    local count, oldest = 0, nil
    for k, v in pairs(self.nodes) do
      count = count + 1
      if not oldest or v.seen < self.nodes[oldest].seen then oldest = k end
    end
    if count >= self.store.NODES then self.nodes[oldest], self.secrets[oldest] = nil, nil end
    self.nodes[id] = n
    self.dirty = true
    self:changed()
  end
  local t = now_s()
  if t - n.seen > 600 then self.dirty = true end -- час на диск — не частіше
  n.seen = t
  return n
end

function N:receive(raw, rssi, snr)
  local p = P.header(raw)
  if not p then return end
  self.rx = self.rx + 1
  self.rssi, self.snr = rssi, snr
  if p.from == self.me then -- наш пакет ретранслював сусід
    local w = self.pending[p.id]
    if w then self:state(w.msg, "mesh") end
    return
  end
  local mine = p.to == self.me
  if not mine and p.to ~= P.BROADCAST then return end
  local d, ch = P.decode(p, self.channels, mine and p.hash == 0 and self:secret(p.from))
  if not d then
    -- Особисте, а ключа немає: просимо його. Побаченим пакет не вважаємо й відмови не шлемо — відправник тоді повторить сам
    if mine and p.hash == 0 then self:tell(p.from, 1, true) end
    return
  end
  if self:repeated(p.from, p.id) then
    if mine and p.want_ack then self:ack(p, ch) end -- наше підтвердження не дійшло
    return
  end
  local n = self:heard(p.from)
  if d.port == P.TEXT then
    local text = P.clean(d.payload)
    if text == "" then return end
    local chat = mine and string.format("%08x", p.from) or "c" .. ch
    self.store:add(chat, {id = p.id, time = now_s(), from = p.from, state = "in", text = text})
    self:changed()
    if self.notify then self.notify(chat, n.long, text) end
  elseif d.port == P.NODEINFO then
    self:meet(p.from, n, P.unpack_user(d.payload))
    if d.want_response then self:tell(p.from, ch, false) end
  elseif d.port == P.ROUTING and mine and d.request_id then
    self:answered(d.request_id, P.unpack_error(d.payload))
  end
  if mine and p.want_ack then self:ack(p, ch) end
end

function N:meet(id, n, u)
  if not u then return end
  local long, short = P.clean(u.long), P.clean(u.short)
  if long ~= "" and long ~= n.long or short ~= "" and short ~= n.short then
    n.long, n.short = long ~= "" and long or n.long, short ~= "" and short or n.short
    self.dirty = true
  end
  if u.key and not n.key then
    n.key = u.key
    self.dirty = true
    for _i, p in ipairs(self.queue) do -- на нього могли чекати
      if p.to == id and p.msg then p.at = sys.millis() + 300 end
    end
  elseif u.key and u.key ~= n.key and not n.alien then -- хтось назвався чужим номером, або вузол скинули: вирішить людина
    n.alien = true
    print(string.format("node !%08x has a new key; forget the node to accept it", id))
  end
  if self.dirty then self:changed() end
end

function N:answered(id, code)
  local p = self.pending[id]
  if not p or not p.want_ack or not code then return end
  self.pending[id] = nil
  if code == 0 then return self:state(p.msg, "ok") end
  if (code == P.UNKNOWN_KEY or code == P.NO_CHANNEL or code == P.PKI_FAILED) and p.tries > 0 then -- не знає нашого ключа
    self:tell(p.to, 1, true)
    p.at = sys.millis() + 5000
    self.queue[#self.queue + 1] = p
    return
  end
  self:state(p.msg, "fail")
end

-- Один крок; nil, err — радіо зникло
function N:poll()
  for _i = 1, 4 do
    local raw, rssi, snr = self.radio:poll()
    if not raw then
      if rssi then return nil, rssi end
      break
    end
    self:receive(raw, rssi, snr)
  end
  local now = sys.millis()
  if now - self.info_at >= 0 then
    self.info_at = now + INFO_MS
    self:hello(P.BROADCAST, not self.greeted) -- перший раз — нехай і вони назвуться
    self.greeted = true
  end
  self:expire()
  local ok, e = self:transmit()
  if not ok then return nil, e or "radio" end
  if self.dirty then
    self.dirty = false
    self.store:set_nodes(self.nodes)
  end
  return true
end

return N
