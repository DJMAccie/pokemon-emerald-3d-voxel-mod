-- Emerald 3D: puts the relay behind TCP sockets (luasocket). One JSON object per line, in both directions. Two doors: the normal
-- one for the own network, and one for a friend far away, where the first line must be the key of his code. GPL-3.0.
local socket = require("socket")
local Json = require("src.link.Json")
local Limits = require("src.relay.Limits")

local Server = {}
Server.__index = Server

local READ, OUT_MAX = 262144, 4194304                          -- bytes per step and connection; bytes that may wait to be sent
local PER_ADDRESS, KEY_SECONDS, KEYLESS = 12, 10, 8            -- connections of one address; time for the key; how many may be without
local DOOR_FIRST, DOOR_TRIES, WRONG_KEYS, WRONG_SECONDS = 7894, 16, 10, 60
local WINDOWS = package.config:sub(1, 1) == "\\"

local function listen(bind, port, tries)
  local err
  for p = port, port + tries - 1 do
    local sock = (socket.tcp4 or socket.tcp)()
    if not WINDOWS then sock:setoption("reuseaddr", true) end  -- on Windows this would let two apps take the same port
    local ok
    ok, err = sock:bind(bind, p)
    if ok then ok, err = sock:listen(16) end
    if ok then
      sock:settimeout(0)
      local _, real = sock:getsockname()
      return sock, tonumber(real) or p
    end
    sock:close()
  end
  return nil, err or "no free port"
end

-- opts: relay, port, tries, bind, perAddress
function Server.open(opts)
  local sock, port = listen(opts.bind or "*", opts.port or 7878, opts.tries or 16)
  if not sock then return nil, port end
  local self = setmetatable({ relay = opts.relay, sock = sock, port = port, bind = opts.bind or "*", perAddress = opts.perAddress or PER_ADDRESS, links = {}, wrong = {} }, Server)
  self.maxLinks = math.min(opts.relay.maxPlayers * 2 + 8, (socket._SETSIZE or 64) - 4)          -- Windows can wait for 64 sockets
  opts.relay.out = function(conn, line) self:queue(conn.t, line) end
  opts.relay.cut = function(conn, why) self:finish(conn.t, why) end
  return self
end

-- link = one socket: { sock, ip, conn = its place in the relay, buffer, out = lines to send, size, sent }
function Server:queue(link, line)
  if not link or link.ending then return end
  link.out[#link.out + 1] = line
  link.size = link.size + #line + 1
  if link.size > OUT_MAX then link.broken = true end           -- he reads nothing; the next step hangs up
end

-- Hang up after the last lines are sent, so he can read why.
function Server:finish(link)
  if link and not link.ending then link.ending = socket.gettime() + 2 end
end

function Server:remove(i)
  local link = self.links[i]
  table.remove(self.links, i)
  link.sock:close()
  if link.conn then self.relay:closed(link.conn) end
end

function Server:accept(listener, atDoor)
  for _ = 1, 16 do
    local sock, err = listener:accept()
    if not sock then
      if err ~= "timeout" and not atDoor then self.deaf = err end
      return
    end
    local ip, same, keyless = sock:getpeername() or "?", 0, 0
    for _, link in ipairs(self.links) do
      if link.ip == ip then same = same + 1 end
      if link.keyBefore then keyless = keyless + 1 end
    end
    if same >= self.perAddress or #self.links >= self.maxLinks or atDoor and (keyless >= KEYLESS or self:doorShut()) then
      sock:close()
    else
      sock:settimeout(0)
      sock:setoption("tcp-nodelay", true)
      sock:setoption("keepalive", true)
      local link = { sock = sock, ip = ip, buffer = {}, held = 0, out = {}, size = 0, sent = 0 }
      self.links[#self.links + 1] = link
      if atDoor then link.keyBefore = socket.gettime() + KEY_SECONDS else self:welcome(link) end
    end
  end
end

function Server:welcome(link)
  link.conn = self.relay:open({ ip = link.ip })
  link.conn.t = link
end

-- ------- the door for friends far away

function Server:door(key)
  self:doorClose()
  local sock, port = listen(self.bind, DOOR_FIRST, DOOR_TRIES)
  if not sock then return nil, port end
  self.doorSock, self.key = sock, key
  return port
end

function Server:doorClose()                                    -- who is inside stays
  if self.doorSock then self.doorSock:close() end
  self.doorSock, self.key = nil, nil
end

function Server:doorShut() return self.wrong.till ~= nil and socket.gettime() < self.wrong.till end

function Server:tryKey(link, text)
  local msg = Json.decode(text)
  if self.key and not self:doorShut() and type(msg) == "table" and msg.type == "e3d_key" and msg.key == self.key then
    link.keyBefore = nil
    return self:welcome(link)
  end
  link.broken = true
  local now, wrong = socket.gettime(), self.wrong
  if now - (wrong.since or 0) > WRONG_SECONDS then wrong = { since = now, n = 0 } self.wrong = wrong end
  wrong.n = wrong.n + 1
  if wrong.n >= WRONG_KEYS then wrong.till, wrong.since = now + WRONG_SECONDS, nil end
end

-- ------- reading and writing

function Server:line(link, text)
  text = text:gsub("\r$", "")
  if text == "" or link.broken or link.ending then return end
  if link.keyBefore then self:tryKey(link, text) else self.relay:line(link.conn, text) end
end

function Server:read(link)
  local got = 0
  while got < READ and not link.broken do
    local data, err, part = link.sock:receive(16384)
    data = data or part or ""
    got = got + #data
    local from = 1
    while not link.broken do
      local stop = data:find("\n", from, true)
      local piece = data:sub(from, (stop or 0) - 1)
      link.held = link.held + #piece
      if link.held > (link.keyBefore and 200 or Limits.LINE) then link.broken = true break end
      link.buffer[#link.buffer + 1] = piece
      if not stop then break end
      local text = table.concat(link.buffer)
      link.buffer, link.held, from = {}, 0, stop + 1
      self:line(link, text)
    end
    if err == "timeout" then return end
    if err then link.broken = true return end
  end
end

function Server:write(link)
  if not link.text and #link.out > 0 then
    link.text, link.sent, link.out = table.concat(link.out, "\n") .. "\n", 0, {}
  end
  if not link.text then return end
  local last, err, part = link.sock:send(link.text, link.sent + 1)
  last = last or part or link.sent
  link.size, link.sent = link.size - (last - link.sent), last
  if err and err ~= "timeout" then link.broken = true end
  if link.sent >= #link.text then link.text = nil end
end

-- Waits at most maxWait seconds for something to happen, and does it. Calls the relay's clock too.
-- Returns true, or nil and why when nobody can connect any more: a phone takes our socket away while it sleeps. Then call listen().
function Server:step(maxWait)
  local reads, writes, of = { self.sock, self.doorSock }, {}, {}
  for _, link in ipairs(self.links) do
    of[link.sock] = link
    reads[#reads + 1] = link.sock
    if link.text or #link.out > 0 then writes[#writes + 1] = link.sock end
  end
  local ready = socket.select(reads, writes, maxWait or 0)
  for _, sock in ipairs(ready or {}) do
    if sock == self.sock then self:accept(sock) elseif sock == self.doorSock then self:accept(sock, true) elseif of[sock] then self:read(of[sock]) end
  end
  self.relay:tick()
  self:flush()
  return not self.deaf or nil, self.deaf
end

function Server:listen()                                       -- listens again, on the same port when it is free
  self.sock:close()
  local sock, port = listen(self.bind, self.port, 16)
  if not sock then return nil, port end
  self.sock, self.port, self.deaf = sock, port, nil
  return port
end

-- Sends what waits and throws out the links that are done.
function Server:flush()
  local now = socket.gettime()
  for i = #self.links, 1, -1 do
    local link = self.links[i]
    if not link.broken then self:write(link) end
    if link.ending and not link.text and not link.quiet then   -- all is sent; wait for him to hang up, a close now could lose it
      link.quiet = true
      link.sock:shutdown("send")
    end
    if link.broken or link.ending and now > link.ending or link.keyBefore and now > link.keyBefore then self:remove(i) end
  end
end

function Server:close()
  self:doorClose()
  self.sock:close()
  self.relay:stop()
  local till = socket.gettime() + 0.3
  repeat
    self:flush()
    if #self.links > 0 then socket.sleep(0.01) end
    for _, link in ipairs(self.links) do self:read(link) end
  until #self.links == 0 or socket.gettime() > till
  for i = #self.links, 1, -1 do self:remove(i) end
end

return Server
