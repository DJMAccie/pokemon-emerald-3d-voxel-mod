-- Emerald 3D: one line to our meeting place in the cloud: look up the name, connect, become a WebSocket, stay alive, dial again. GPL-3.0.
-- It runs in its own thread (Thread.lua), so looking up a name may take as long as it wants. No love here.
local Ws = require("src.world.Ws")
local Steady = require("src.world.Steady")

local Line = {}
Line.__index = Line

Line.NEXT = 0.3          -- seconds before the next way in is tried beside the first one (IPv4 beside IPv6, plain beside secure)
Line.DIAL = 8            -- seconds that one way in may take
Line.PING, Line.PONG = 10, 5            -- seconds of silence before we ask; seconds that the answer may take
Line.SOON = 2.5          -- the same silence during a game (something was sent or came in the last minute): a dead line is seen after 7.5 s
Line.PROBE = 3           -- the same after the app came back from the background
Line.WAIT = { 0, 0.5, 1, 2, 4, 8 }      -- seconds before dialing again
Line.GRACE = 20          -- seconds that a break stays a secret; after that the client of the engine does its own "resume"
Line.LOOK = 1            -- seconds between two looks at our own address (Wi-Fi -> mobile)

-- opts: ends = { { host =, port =, path =, tls = }, ... }, socket =, now =, random = function(n) -> 0..n-1, tls = love.system or nil, sha1 = function or nil
function Line.new(opts)
  local self = setmetatable({}, Line)
  for k, v in pairs(opts) do self[k] = v end
  self.state, self.fails, self.events, self.cache, self.out = "off", 0, {}, {}, ""
  self.steady = Steady.new(self.now)
  return self
end

local function tell(self, ...) self.events[#self.events + 1] = { ... } end

-- ------- the two kinds of pipe: plain (LuaSocket) and secure (what Android has, or gen1tls beside the app)

local function plain(self, way)
  local sock = way.v6 and self.socket.tcp6() or self.socket.tcp4()
  sock:settimeout(0)
  local pipe = { sock = sock }
  local ok, err = sock:connect(way.ip, way.port)
  if not ok and err ~= "timeout" and not tostring(err):find("in progress", 1, true) then sock:close() return nil, err end
  function pipe.ready()
    local _, w = self.socket.select(nil, { sock }, 0)
    if not w or #w == 0 then return false end
    local good, why = sock:connect(way.ip, way.port)
    if good or tostring(why):find("already connected", 1, true) then
      sock:setoption("tcp-nodelay", true)
      return true
    end
    if tostring(why):find("in progress", 1, true) or why == "timeout" then return false end
    return nil, why
  end
  function pipe.send(data)
    local n, why, last = sock:send(data)
    if n then return n end
    return why == "timeout" and (last or 0) or nil, why
  end
  function pipe.read()
    local data, why, part = sock:receive(16384)
    data = data or part
    if data and #data > 0 then return data end
    if why ~= "timeout" then return nil, why end
    return ""
  end
  function pipe.close() pcall(sock.close, sock) end
  return pipe
end

local function secure(self, way)
  local t = self.tls
  local id = t.tlsOpen(way.host, way.port)
  if not id or id < 0 then return nil, "no tls" end
  local pipe = {}
  function pipe.ready()
    local s = t.tlsStatus(id)
    if s == 1 then return true elseif s == 0 then return false end
    return nil, t.tlsError(id) or "closed"
  end
  function pipe.send(data) local n = t.tlsSend(id, data) return n >= 0 and n or nil, "closed" end
  function pipe.read()
    local data = t.tlsReceive(id, 16384)
    if data and #data > 0 then return data end
    if t.tlsStatus(id) ~= 1 then return nil, t.tlsError(id) or "closed" end
    return ""
  end
  function pipe.close() t.tlsClose(id) end
  return pipe
end

-- ------- ways in

-- Every address of every end, IPv6 and IPv4 in turn. This is the step that may block: only the thread waits.
function Line:ways()
  local out, found = {}, {}
  for _, e in ipairs(self.ends) do
    if e.tls then
      if self.tls then out[#out + 1] = { host = e.host, port = e.port, path = e.path, tls = true } end
    else
      local list = found[e.host]
      if list == nil then
        list = (self.lookup or self.socket.dns.getaddrinfo)(e.host)
        if type(list) == "table" and #list > 0 then self.cache[e.host] = list else list = self.cache[e.host] or false end
        found[e.host] = list
      end
      local four, six = {}, {}
      for _, a in ipairs(list or {}) do table.insert(a.family == "inet6" and six or four, a.addr) end
      for i = 1, math.min(2, math.max(#four, #six)) do
        for k, ip in ipairs({ six[i] or false, four[i] or false }) do
          if ip then out[#out + 1] = { host = e.host, port = e.port, path = e.path, ip = ip, v6 = k == 1 } end
        end
      end
    end
  end
  for i, w in ipairs(out) do                                   -- the way that worked last time goes first
    w.id = (w.tls and "s" or "p") .. (w.ip or w.host) .. ":" .. w.port
    if w.id == self.best then table.insert(out, 1, table.remove(out, i)) break end
  end
  return out
end

-- Our own address on the road to the internet; no packet is sent. nil = there is no road.
function Line:own()
  if self.ownAddress then return self.ownAddress() end
  for _, t in ipairs({ { "udp4", "192.0.2.1" }, { "udp6", "2001:db8::1" } }) do
    local u = self.socket[t[1]] and self.socket[t[1]]()
    if u then
      local ok = pcall(function() assert(u:setpeername(t[2], 9)) end)
      local ip = ok and u:getsockname() or nil
      u:close()
      if ip and ip ~= "0.0.0.0" and ip ~= "::" then return ip end
    end
  end
end

function Line:dial()
  self.state, self.dialAt, self.tries, self.why = "dialing", self.now(), {}, nil
  tell(self, "dialing")
  self.left = self:ways()
  self.nextAt = self.now()
  if #self.left == 0 then self:failed(self:own() and "dns" or "offline") end
end

function Line:failed(why)
  self:drop()
  self.fails = self.fails + 1
  local wait = Line.WAIT[math.min(self.fails + 1, #Line.WAIT)]
  if why == "full" or why == "old" or why == "closed" then wait = 60 end      -- asking again quickly does not help and costs our free share
  self.state, self.at, self.why = "waiting", self.now() + wait * (1 + self.random(300) / 1000), why
  tell(self, "fail", why, self.fails, self.detail)
end

function Line:drop()
  for _, t in ipairs(self.tries or {}) do if t.pipe ~= self.pipe then t.pipe.close() end end
  if self.pipe then self.pipe.close() end
  self.tries, self.pipe, self.out = {}, nil, ""
end

-- What an answer that is not a WebSocket means. Our cloud says who it is with x-e3d; Cloudflare itself has cf-ray; a hotel has neither.
function Line.meaning(a, body)
  if a.head["x-e3d"] then
    return a.status == 426 and "old" or a.status == 503 and "full" or "closed"
  elseif a.head["cf-ray"] or (a.head.server or ""):lower() == "cloudflare" then
    return (a.status == 429 or (body or ""):find("1027", 1, true)) and "full" or "closed"
  end
  return "portal"
end

local RANK = { portal = 1, full = 2, old = 3, closed = 4, proxy = 5, slow = 6 }

local function try(self, t)
  local now = self.now()
  if now - t.at > Line.DIAL then return "slow" end
  if not t.asked then
    local ok, why = t.pipe.ready()
    if ok == nil then t.detail = why return "slow" end
    if not ok then return end
    local raw = {}
    for i = 1, 16 do raw[i] = string.char(self.random(256)) end
    t.key, t.asked, t.buf, t.out = Ws.base64(table.concat(raw)), true, "", ""
    t.out = Ws.hello(t.way.host, t.way.port, self.place or t.way.path, t.key, self.extra)
  end
  if #t.out > 0 then
    local n = t.pipe.send(t.out)
    if not n then return "proxy" end
    t.out = t.out:sub(n + 1)
  end
  local data, why = t.pipe.read()
  if data then t.buf = t.buf .. data end
  local a = Ws.answer(t.buf)
  if a and a.ok then
    local want = self.sha1 and Ws.base64(self.sha1(t.key .. "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"))
    if want and want ~= a.head["sec-websocket-accept"] then return "proxy" end
    return "open", a.rest
  elseif a then
    if not data or now - (t.seen or now) > 0.5 then return Line.meaning(a, a.rest) end
    t.seen = t.seen or now                                     -- half a second for the rest of the page
  elseif not data then
    t.detail = why
    return #t.buf > 0 and "portal" or "proxy"                  -- connected, asked, and hung up: something between us does not like WebSockets
  end
end

function Line:dialing()
  local now = self.now()
  if #self.left > 0 and now >= self.nextAt then
    local way = table.remove(self.left, 1)
    local pipe, why = (way.tls and secure or plain)(self, way)
    if pipe then self.tries[#self.tries + 1] = { way = way, pipe = pipe, at = now } else self.detail = why end
    self.nextAt = now + (pipe and Line.NEXT or 0)
  end
  for i = #self.tries, 1, -1 do
    local t = self.tries[i]
    local what, rest = try(self, t)
    if what == "open" then
      self.pipe, self.best, self.reader = t.pipe, t.way.id, Ws.reader()
      self:drop2(t)
      self.state, self.heard, self.asked, self.openAt, self.me, self.lookAt = "open", now, now + Line.PONG, now, self:own(), now
      self.greeted, self.way = false, t.way.id
      self.out = Ws.frame(2, self.steady:hello(self.hello), self.random)
      if #rest > 0 then self:hear(rest) end
      return
    elseif what then
      t.pipe.close()
      table.remove(self.tries, i)
      self.detail = t.detail or self.detail
      if not self.why or RANK[what] < RANK[self.why] then self.why = what end
      self.nextAt = now
    end
  end
  if #self.tries == 0 and #self.left == 0 then self:failed(self:own() and (self.why or "slow") or "offline") end
end

function Line:drop2(keep)
  for _, t in ipairs(self.tries) do if t ~= keep then t.pipe.close() end end
  self.tries = {}
end

-- ------- an open line

function Line:hear(bytes)
  self.heard, self.asked = self.now(), nil
  local list, why = self.reader:feed(bytes)
  if not list then return self:lost(why) end
  for _, f in ipairs(list) do
    if f.op == 1 or f.op == 2 then
      if not self.greeted then self:greet(f.data) else
        local text, bad = self.steady:unpack(f.data)
        if bad then return self:lost("bad frame") end
        if text then self.busyAt = self.now() tell(self, "data", text) end
      end
    elseif f.op == 9 then self.out = self.out .. Ws.frame(10, f.data, self.random)
    elseif f.op == 8 then
      local a, b = f.data:byte(1, 2)
      self.code = b and a * 256 + b or nil
      return self:lost("bye", self.code)
    end
  end
end

-- The cloud says how far it got. It knows us: send the rest again, nobody noticed. It does not: the client has to say hello again.
function Line:greet(text)
  local known, again = self.steady:back(text)
  if known == nil then return self:lost("bad frame") end
  self.greeted = true
  if known then
    for _, m in ipairs(again) do self.out = self.out .. Ws.frame(2, m, self.random) end
    tell(self, "back", self.now() - (self.weakAt or self.now()))
  else
    if self.weakAt then tell(self, "lost", "forgotten") end
    tell(self, "open", self.way, self.now() - self.dialAt)
  end
  self.weakAt = nil
end

-- A break. For GRACE seconds only we know it.
function Line:lost(why, code)
  self:drop()
  local long = self.now() - self.openAt > 10
  self.fails = long and 0 or self.fails + 1
  self.state, self.at = "waiting", self.now() + Line.WAIT[math.min(self.fails + 1, #Line.WAIT)] * (1 + self.random(300) / 1000)
  if self.steady.id ~= "" and not self.weakAt then
    self.weakAt = self.now()
    tell(self, "weak", why, code)
  end
end

function Line:forget(why)
  self.steady = Steady.new(self.now)
  if self.weakAt then self.weakAt = nil tell(self, "lost", why) end
end

-- text = one or more lines of JSON, "\n" between them. Together in one message: the cloud counts messages.
function Line:send(text)
  if self.steady.id == "" then return false end
  self.busyAt = self.now()
  local data, fits = self.steady:pack(text)
  if self.state == "open" and self.greeted then self.out = self.out .. Ws.frame(2, data, self.random) end
  if not fits then self:forget("too much") end
  return true
end

function Line:open()
  local now = self.now()
  if #self.out > 0 then
    local n, why = self.pipe.send(self.out)
    if not n then return self:lost(why) end
    if n > 0 then self.out = self.out:sub(n + 1) end
  end
  for _ = 1, 64 do
    local data, why = self.pipe.read()
    if not data then return self:lost(why) end
    if data == "" then break end
    self:hear(data)
    if self.state ~= "open" then return end
  end
  if self.asked and now > self.asked then return self:lost("silent") end
  if not self.asked and now - self.heard > (now - (self.busyAt or 0) < 60 and Line.SOON or Line.PING) then
    self.asked = now + Line.PONG
    self.out = self.out .. Ws.frame(9, "e3d", self.random)
  end
  local word = self.greeted and self.steady:due()
  if word then self.out = self.out .. Ws.frame(2, word, self.random) end
  if now - self.lookAt > Line.LOOK then
    self.lookAt = now
    local me = self:own()
    if me and self.me and me ~= self.me then return self:lost("moved") end
    self.me = me or self.me
  end
end

-- The app came back from the background, or the player pressed the button: do not wait any longer.
function Line:wake()
  if self.state == "open" then
    self.asked = self.now() + Line.PROBE
    self.out = self.out .. Ws.frame(9, "e3d", self.random)
  elseif self.state == "waiting" then
    self.at, self.fails = 0, 0
  end
end

-- place: the path behind the name ("/play", "/play?room=BCDFGH")
function Line:start(place) if self.state == "off" then self.place, self.fails = place, 0 self:dial() end end

function Line:stop()
  if self.state == "open" then
    local bye = self.out .. Ws.frame(8, "\3\232", self.random)
    local stop = self.now() + 0.5
    while #bye > 0 and self.now() < stop do
      local n = self.pipe.send(bye)
      if not n then break end
      bye = bye:sub(n + 1)
      if #bye > 0 then self.socket.sleep(0.01) end
    end
  end
  self:drop()
  self.state, self.weakAt, self.steady = "off", nil, Steady.new(self.now)
end

-- One round. wait = seconds that it may sleep when nothing happens. Returns the list of what happened.
function Line:step(wait)
  if self.weakAt and self.now() - self.weakAt > Line.GRACE then self:forget(self.why or "slow") end
  if self.state == "waiting" and self.now() >= self.at then self:dial()
  elseif self.state == "dialing" then self:dialing()
  elseif self.state == "open" then self:open() end
  local events = self.events
  self.events = {}
  if #events == 0 and (wait or 0) > 0 then
    if self.pipe and self.pipe.sock then self.socket.select({ self.pipe.sock }, #self.out > 0 and { self.pipe.sock } or nil, wait)
    else self.socket.sleep(wait) end
  end
  return events
end

return Line
