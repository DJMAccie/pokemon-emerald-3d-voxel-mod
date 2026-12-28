-- Emerald 3D: the line to the cloud as the engine's client wants it (the same words as src/link/Net.lua). Main thread; never waits. GPL-3.0.
-- Client.configure{ connect = Link.connect }. The thread dials again by itself the moment a line is lost, so the client finds it open when it asks.
local Json = require("src.link.Json")

local Link = {}
Link.__index = Link
Link.GIVE_UP = 25            -- seconds that one try of the client may take
Link.ALONE = 20              -- seconds that a line stays without a client; the client's longest pause is 15
Link.FINAL = { portal = true, full = true, closed = true, old = true }       -- trying again at once does not help
Link.FRAME = 64 * 1024       -- bytes of JSON that one frame reads: 64 KB is about a millisecond

local T = { state = "off", sides = {} }  -- the thread and what we know of it; sides = others that use the same line (random swap, how a trade ended)
Link.T = T
local function now() return love.timer.getTime() end

-- ends: see Line.lua. transport (tests): { push = function(order), pop = function() -> event }
function Link.setup(opts)
  T.ends, T.extra, T.transport, T.asleep = opts.ends, opts.extra, opts.transport, opts.asleep
end

local function begin()
  if T.push then return end
  if T.transport then T.push, T.pop = T.transport.push, T.transport.pop return end
  local up, down = love.thread.newChannel(), love.thread.newChannel()
  T.thread = love.thread.newThread("src/world/Thread.lua")
  T.thread:start(up, down, T.ends, T.extra, T.asleep)
  T.push = function(order) up:push(order) end
  T.pop = function() return down:pop() end
end

-- What happened since the last frame. Called by Link:update and by World.update, also when no client is there.
function Link.pump()
  if not T.push then return end
  if now() - (T.beat or 0) > 2 then T.beat = now() T.push({ "beat" }) end
  local e = T.pop()
  while e do
    local what = e[1]
    if what == "data" then
      if T.link then T.link:hear(e[2]) else for line in e[2]:gmatch("[^\n]+") do Link.aside(line) end end
    elseif what == "open" then
      T.state, T.why, T.took, T.weak = "open", nil, e[3], nil
    elseif what == "weak" then T.weak = now()                  -- only for a small sign on the screen; the client does not hear about it
    elseif what == "back" then T.weak, T.state, T.breaks, T.longest = nil, "open", (T.breaks or 0) + 1, math.max(T.longest or 0, e[2])
    elseif what == "dialing" then if not T.weak then T.state = "dialing" end
    elseif what == "fail" then
      T.why, T.fails, T.detail = e[2], e[3], e[4]
      if not T.weak then T.state = "waiting" end
      if not T.weak and (Link.FINAL[e[2]] or e[3] >= 3) then for side in pairs(T.sides) do side.why = Link.text(e[2]) end end
      if T.link and not T.weak and (Link.FINAL[e[2]] or e[3] >= 3) then T.link.over, T.link.error, T.link = true, Link.text(e[2]), nil end
    elseif what == "lost" then
      T.state, T.lost, T.weak = e[2] == "asleep" and "off" or "waiting", e[2], nil
      if T.link then T.link.over, T.link = true, nil end
      for side in pairs(T.sides) do side.lost = true end          -- the meeting place started again: what was asked is not known there any more
    end
    e = T.pop()
  end
  if T.thread and T.thread:getError() then
    T.state, T.why, T.detail, T.push, T.thread = "off", "broken", T.thread:getError(), nil, nil
    if T.link then T.link.over, T.link.error, T.link = true, Link.TEXT.broken, nil end
  end
  if T.link or next(T.sides) then T.alone = nil
    if T.state == "open" then for side in pairs(T.sides) do if #side.out > 0 then T.push({ "send", table.concat(side.out, "\n") }) side.out = {} end end end
  elseif T.state ~= "off" and T.push then                      -- nobody uses the line any more: hang up
    T.alone = T.alone or now()
    if now() - T.alone > Link.ALONE then T.alone, T.state = nil, "off" T.push({ "stop" }) end
  end
end

function Link.connect()
  if not T.ends or #T.ends == 0 then return nil, "The world is not open yet." end
  begin()
  if T.link then T.link:close(true) end
  if T.state ~= "off" and T.place ~= Link.place then T.push({ "stop" }) T.state = "off" end      -- another place: another line
  T.place = Link.place
  if T.state == "off" then T.push({ "start", Link.place }) T.state = "dialing" elseif T.state == "waiting" then T.push({ "wake" }) end
  T.link = setmetatable({ inbox = {}, raw = {}, rawAt = 1, last = 0, out = {}, paired = false, closed = false, connecting = true, at = now(), mode = "onlineLobby" }, Link)
  return T.link
end

-- Another user of the line, with or without a player in the world: { send, poll, open, close }. It dials when that is needed.
local Side = {}
Side.__index = Side
function Link.side()
  if not T.ends or #T.ends == 0 then return nil, "The world is not open yet." end
  begin()
  if T.state == "off" then T.place = "/play" T.push({ "start", "/play" }) T.state = "dialing" elseif T.state == "waiting" then T.push({ "wake" }) end
  local side = setmetatable({ out = {}, inbox = {} }, Side)
  T.sides[side] = true
  return side
end
function Side:send(msg) self.out[#self.out + 1] = Json.encode(msg) return true end
function Side:poll() Link.pump() local list = self.inbox self.inbox = {} return list end
function Side:open() return not self.why and not self.lost end
function Side:close() if #self.out > 0 and T.state == "open" then T.push({ "send", table.concat(self.out, "\n") }) end T.sides[self] = nil end
-- our own messages never reach the engine's client
function Link.aside(line)
  if not line:find('"e3d_', 1, true) then return end
  local msg = Json.decode(line, 256 * 1024)
  if type(msg) ~= "table" or not (tostring(msg.type):sub(1, 9) == "e3d_swap_" or msg.type == "e3d_outcome") then return end
  for side in pairs(T.sides) do side.inbox[#side.inbox + 1] = msg end
  return true
end

function Link:hear(text) self.last = self.last + 1 self.raw[self.last] = text end

function Link:read(line)
  if Link.aside(line) then return end
  local msg = Json.decode(line, 256 * 1024)
  if type(msg) ~= "table" then return end
  if msg.type == "ping" then self:send({ type = "pong", t = msg.t })
  elseif msg.type ~= "pong" then
    if Link.filter then msg = Link.filter(msg) end
    if msg then self.inbox[#self.inbox + 1] = msg end
  end
end

function Link:update()
  Link.pump()
  if self.connecting and T.link == self and T.state == "open" then self.connecting, self.paired = false, true end
  if #self.out > 0 and not self.connecting and not self.closed then
    T.push({ "send", table.concat(self.out, "\n") })
    self.out = {}
  end
  local budget = self.over and math.huge or Link.FRAME         -- the last words before a goodbye are read at once
  while self.raw[self.rawAt] and budget > 0 do
    local text, from = self.raw[self.rawAt], self.from or 1
    local stop = text:find("\n", from, true)
    local line = text:sub(from, (stop or #text + 1) - 1)
    if #line > 0 then self:read(line) end
    budget = budget - #line
    self.from = stop and stop + 1 or nil
    if not stop then self.raw[self.rawAt], self.rawAt = nil, self.rawAt + 1 end
  end
  if self.over then self.closed = true
  elseif self.connecting and now() - self.at > Link.GIVE_UP then
    self.error, self.closed = Link.text(T.why), true
    if T.link == self then T.link = nil end
  end
end

function Link:poll()
  local msgs = self.inbox
  self.inbox = {}
  return msgs
end

function Link:send(msg)
  if self.closed then return end
  if msg.type == "lobby_hello" and Link.before then self.out[#self.out + 1] = Json.encode(Link.before()) end
  self.out[#self.out + 1] = Json.encode(msg)
end

function Link:close(again)
  if T.link ~= self then self.closed = true return end
  if #self.out > 0 and not self.connecting then T.push({ "send", table.concat(self.out, "\n") }) end
  self.closed, T.link = true, nil
  if T.state ~= "off" and not again and not next(T.sides) then T.push({ "stop" }) T.state = "off" end
end

function Link.wake() if T.push then T.push({ "wake" }) end end
function Link.quit() if T.push then T.push({ "quit" }) T.push, T.thread, T.state = nil, nil, "off" end end

Link.TEXT = {
  offline = "No internet. Turn on Wi-Fi or mobile data.",
  dns = "The internet does not answer. Try again in a moment.",
  slow = "The world does not answer. Try again in a moment.",
  proxy = "This network does not allow games. Try other Wi-Fi or mobile data.",
  portal = "This Wi-Fi wants you to sign in first. Open your web browser, sign in, and come back.",
  full = "The world is full today. Try again tomorrow. You can still play with people near you.",
  closed = "The world is closed right now. You can still play with people near you.",
  old = "Your app is too old for the world. Please update it.",
  broken = "Something went wrong. Close the app and open it again.",
}
function Link.text(why) return Link.TEXT[why or "slow"] or Link.TEXT.slow end

return Link
