-- Emerald 3D: everything of nearby play that listens or searches: relay, beacon and router door. It runs in its own thread, so a game that loads a
-- map does not stop the others. Started as a thread with two channels and the options, or (tests without threads) used with require. GPL-3.0.
--   in:  { cmd = "info", info } "sweep" "ask" ip port | "host" | "leave" alone hosts | "door" | "shut" | "outcome" room digest | "check" | "quit"
--   out: { ev = "host", ... } "gone" id | "hosting" port id | "failed" text | "left" | "kept" | "count" n | "nets" n | "door" state ip port key text | "outcome" room digest outcome
local socket = require("socket")
local Beacon = require("src.nearby.Beacon")
local Door = require("src.nearby.Door")
local Relay = require("src.relay.Relay")
local Serializer = require("src.core.SaveSerializer")
local Server = require("src.relay.Server")
local Worker = {}
Worker.__index = Worker

local now = love and love.timer and love.timer.getTime or socket.gettime
local files = love and love.filesystem

-- ------------------------------------------------------------------ chance and files

local pool, at = "", 1
local function refill()                                         -- the ids and keys must not be guessed, so they come from the system
  local f = io.open("/dev/urandom", "rb")
  if f then pool = f:read(512) or ""; f:close(); return end
  local ffi = require("ffi")
  pcall(ffi.cdef, "unsigned char SystemFunction036(void *buffer, unsigned long size);")
  local b = ffi.new("uint8_t[512]")
  assert(ffi.load("advapi32").SystemFunction036(b, 512) ~= 0)
  pool = ffi.string(b, 512)
end
local function random(n)
  if at + 3 > #pool then
    at = 1
    if not pcall(refill) or #pool < 512 then
      local t = {}
      for i = 1, 512 do t[i] = string.char(math.floor(math.random() * 256 + socket.gettime() * 1e6 + i * os.clock() * 1e6) % 256) end
      pool = table.concat(t)
    end
  end
  local a, b, c, d = pool:byte(at, at + 3)
  at = at + 4
  return (((a * 256 + b) * 256 + c) * 256 + d) % n
end
local function hex(n) local t = {} for i = 1, n do t[i] = ("%x"):format(random(16)) end return table.concat(t) end

-- The book of a port: { instance, ledger } = who the relay on this port is, and how its trades ended. A port has one owner at a time, so two
-- windows of the app on one computer never write in the same book.
local function readBook(port)
  for _, name in ipairs { "nearby" .. port .. ".lua", "nearby" .. port .. ".new" } do
    local text = files and files.read(name)
    local book = type(text) == "string" and Serializer.decode(text, { maxBytes = 4194304 })
    if book and type(book.instance) == "string" and book.instance:match("^%x+$") and #book.instance == 16 then return book end
  end
end
local function writeBook(port, book)                            -- first next to it: when the app is stopped halfway, one of the two is whole
  if not files then return true end
  local text = Serializer.encode(book)
  local ok, err = files.write("nearby" .. port .. ".new", text)
  if ok then ok, err = files.write("nearby" .. port .. ".lua", text) end
  return ok and true or nil, err
end

-- ------------------------------------------------------------------ the worker

-- opts: engineVersion; for tests: port, nets (a list), gateways, ssdp, pmp. say(event) brings the news to the manager.
function Worker.new(opts, say)
  local self = setmetatable({ opts = opts, say = say, port = opts.port or Beacon.PORT, info = {}, count = 0, netCount = -1, slept = now() }, Worker)
  self.beacon = Beacon.new { now = now, port = opts.port, nets = opts.nets and function() return opts.nets end, info = function() return self:card() end,
    outcome = function(room, digest) return self:outcome(room, digest) end, gone = function(id) self.say { ev = "gone", id = id } end }
  self.beacon:listen(self.port + Beacon.GUEST)                  -- not a host yet, but this device may know how a trade ended
  return self
end

function Worker:newRelay(port, book)
  local log = function(text) print("[relay] " .. tostring(text)) end
  local store = { load = function() return book.ledger end, save = function(t) book.ledger = t; return writeBook(port, book) end }
  return Relay.new { now = now, wallMs = function() return math.floor(socket.gettime() * 1000) end, random = random, instance = book.instance,
    engineVersion = self.opts.engineVersion, ledger = store, log = log }
end

-- What we tell somebody who asks for hosts.
function Worker:card()
  if not self.server then return end
  local c, i = { id = self.id, port = self.server.port, players = self.count, max = self.relay.maxPlayers or 32, name = "TRAINER", rules = Beacon.RULES }, self.info
  for k, v in pairs(i) do c[k] = v end
  c.door = self.door ~= nil and self.door.state ~= "failed" or nil
  return c
end

local function idle(port)                                       -- does no relay run on this port? A relay always has the UDP port too
  local u = socket.udp4()
  local free = u:setsockname("*", port)
  u:close()
  return free
end

-- How did this trade end? The relay of this run knows all of its own trades. After that the books: of an earlier run, or of another window of this app.
function Worker:outcome(room, digest)
  for _, relay in ipairs { self.relay or self.past, self.relay and self.past } do
    local known = relay:outcome(room, digest)
    if known ~= "unknown" then return known end
  end
  for port = self.port, self.port + Beacon.GUEST - 1 do
    local book = readBook(port)
    local ledger = book and book.ledger
    if type(ledger) == "table" and type(ledger.rows) == "table" then
      for _, row in ipairs(ledger.rows) do if row.room == room and row.digest == digest then return "commit" end end
      -- a trade is written down before anybody hears of it: when its relay stopped and it is not in the book, it did not happen
      if room:sub(2, 9) == book.instance:sub(1, 8) and tonumber(room:sub(10), 16) >= (tonumber(ledger.floor) or 1e99) and idle(port) then return "abort" end
    end
  end
end

local cmd = {}
function Worker:take(c) local ok, err = pcall(cmd[c.cmd], self, c); if not ok then print("[nearby] " .. tostring(err)) end end

function cmd.info(self, c) self.info = c.info end
function cmd.ask(self, c) self.beacon:ask(c.ip, c.port) end

function cmd.sweep(self)
  self.beacon:sweep()
  if #self.beacon.near ~= self.netCount then self.netCount = #self.beacon.near; self.say { ev = "nets", n = self.netCount } end
end

-- Become the host: the first port that nobody uses, for the relay (TCP) and the beacon (UDP).
function cmd.host(self)
  if self.server then return self.say { ev = "hosting", port = self.server.port, id = self.id } end
  local why
  for port = self.port, self.port + Beacon.GUEST - 1 do
    local free, err = self.beacon:listen(port)
    if free then
      local relay = self:newRelay(port, readBook(port) or { instance = hex(16) })
      self.server, err = Server.open { relay = relay, port = port, tries = 1 }
      if self.server then
        self.relay, self.id, self.count = relay, hex(16), 0
        return self.say { ev = "hosting", port = port, id = self.id }
      end
    end
    why = err
  end
  self.beacon:listen(self.port + Beacon.GUEST)
  self.say { ev = "failed", text = "This device cannot host (" .. tostring(why) .. ")." }
end

function cmd.leave(self, c)
  if c.alone and self:online() > 1 then return self.say { ev = "kept" } end
  if self.server then
    cmd.shut(self)
    self.server:close()                                         -- says goodbye to everybody
    for _, h in ipairs(c.hosts or {}) do self.beacon:ask(h.ip, h.port, "E3D1-" .. self.id) end      -- so that the others do not show us as a host any more
    self.past, self.server, self.relay = self.relay, nil, nil
    self.beacon:listen(self.port + Beacon.GUEST)
  end
  self.say { ev = "left" }
end

function cmd.door(self)
  if not self.server then return end
  cmd.shut(self)
  local key = random(65536)
  local port, err = self.server:door(key)
  if not port then return self.say { ev = "door", state = "failed", text = "This device cannot open a door (" .. tostring(err) .. ")." } end
  self.door, self.key, self.doorSaid = Door.open { port = port, now = now, nets = self.opts.nets, gateways = self.opts.gateways, ssdp = self.opts.ssdp, pmp = self.opts.pmp }, key, nil
end

function cmd.shut(self)
  if self.door then self.server:doorClose(); self.door:close(); self.closing = self.door end
  self.door = nil
end

function cmd.outcome(self, c)
  local known = self:outcome(c.room, c.digest)
  if known then return self.say { ev = "outcome", room = c.room, digest = c.digest, outcome = known } end
  self.beacon:sweep("E3D1=" .. c.room .. "." .. c.digest)
end

local function listenAgain(self)
  local before = self.server.port
  local port, err = self.server:listen()
  if not port then cmd.leave(self, {}); return self.say { ev = "failed", text = "The connection was lost (" .. tostring(err) .. ")." } end
  self.beacon:listen(port)
  if port ~= before then self.say { ev = "hosting", port = port, id = self.id } end
end

-- The app was asleep (a phone in the pocket): the system may have taken the sockets away. The players come back by themselves.
function cmd.check(self)
  if not self.server then return end
  self.beacon:listen(self.server.port)
  local c = socket.tcp4()
  c:settimeout(0.3)
  local alive = c:connect("127.0.0.1", self.server.port)
  c:close()
  if not alive then listenAgain(self) end
end

function cmd.quit(self)
  local door = self.door
  cmd.leave(self, {})
  if door then door:close(1) end
  self.beacon:close()
  self.done = true
end

function Worker:online()
  local n = 0
  for _, p in ipairs(self.relay and self.relay:players() or {}) do if p.online then n = n + 1 end end
  return n
end

local function step(self, wait)
  if now() - self.slept > 5 then cmd.check(self) end
  self.slept = now()
  if not self.server then if wait > 0 then socket.sleep(wait) end elseif not self.server:step(wait) then listenAgain(self) end
  local count = self:online()
  if count ~= self.count then self.count = count; self.say { ev = "count", n = count } end
  for _, got in ipairs(self.beacon:step()) do
    if got.room or got.id ~= self.id then got.ev = got.room and "outcome" or "host"; self.say(got) end
  end
  if self.closing then self.closing:step(); if self.closing.state == "closed" or self.closing.state == "failed" then self.closing = nil end end
  local d = self.door
  if d then
    d:step()
    local said = d.state .. tostring(d.ip) .. tostring(d.port)
    if said ~= self.doorSaid then
      self.doorSaid = said
      self.say { ev = "door", state = d.state, ip = d.ip, port = d.port, key = self.key, text = d.text }
      if d.state == "failed" then self.server:doorClose() end
    end
  end
end

function Worker:step(wait)
  local ok, err = pcall(step, self, wait)
  if not ok and err ~= self.err then self.err = err; print("[nearby] " .. tostring(err)) end      -- go on for the others
  if not ok and wait > 0 then socket.sleep(wait) end
end

-- ------------------------------------------------------------------ the thread

local inbox, outbox, opts = ...
if type(inbox) == "userdata" then
  require("love.timer")
  now = love.timer.getTime
  local self = Worker.new(opts, function(e) outbox:push(e) end)
  while not self.done do
    local c = inbox:pop()
    while c do self:take(c); c = inbox:pop() end
    if not self.done then self:step(0.05) end
  end
end

return Worker
