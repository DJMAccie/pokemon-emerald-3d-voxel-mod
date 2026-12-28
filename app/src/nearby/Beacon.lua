-- Emerald 3D: find each other on the own network. "Who hosts?" goes to every address as a small UDP packet, only a host answers. No broadcast
-- or multicast is needed: iPhones may not use those and many Android phones do not hear them. Never waits. GPL-3.0.
--   E3D1?                          who hosts?
--   E3D1!{ json }                  I do: { id, name, game, gen, port, players, max, kind, v, app, rules, door }
--   E3D1-<id>                      this host stops: he goes to another one
--   E3D1=<room>.<digest>           how did this trade end? The answer is the same text and " commit", " abort" or " open"
local socket = require("socket")
local Json = require("src.link.Json")
local Nets = require("src.nearby.Nets")
local Beacon = { PORT = 7878, GUEST = 15, MAX = 512, RULES = require("src.relay.Relay").RULES }  -- a host is on PORT + 0..14, the same number for TCP and UDP; a guest hears trade questions on PORT + GUEST
Beacon.__index = Beacon
local PIECE = 200                                               -- Linux keeps a packet for an empty address 3 s and a socket holds about 250 of them, so each piece gets a new socket

-- opts: now() seconds; info() -> the answer as a table, or nil when we do not host; outcome(room, digest) -> text or nil; gone(id) = that host stopped;
-- for tests: port = the first port, nets = function that gives the networks
function Beacon.new(opts)
  return setmetatable({ now = opts.now, info = opts.info, outcome = opts.outcome, gone = opts.gone, port = opts.port or Beacon.PORT, nets = opts.nets or Nets.list,
    asks = {}, queue = {}, at = 1, near = {}, asked = {}, second = 0 }, Beacon)
end

-- ------------------------------------------------------------------ the side that answers

function Beacon:listen(port)
  self:deaf()
  local u = socket.udp4()
  u:settimeout(0)
  local ok, err = u:setsockname("*", port)
  if not ok then u:close() return nil, err end
  self.ear, self.near = u, self.nets()
  return true
end

function Beacon:deaf()
  if self.ear then self.ear:close() end
  self.ear = nil
end

function Beacon:answer(text, ip, port)
  if self.second ~= math.floor(self.now()) then self.second, self.asked = math.floor(self.now()), {} end
  local n = (self.asked[ip] or 0) + 1
  self.asked[ip] = n
  if n > 20 or not (Nets.private(ip) or Nets.has(self.near, ip)) then return end
  if text == "E3D1?" then
    local info = self.info()
    if info then self.ear:sendto("E3D1!" .. Json.encode(info), ip, port) end
  elseif text:match("^E3D1%-%x+$") and #text == 21 then
    self.gone(text:sub(6))
  else
    local room, digest = text:match("^E3D1=(r%x+)%.(%x+)$")
    local outcome = room and #room == 17 and #digest == 16 and self.outcome(room, digest)
    if outcome then self.ear:sendto(text .. " " .. outcome, ip, port) end
  end
end

-- ------------------------------------------------------------------ the side that asks

function Beacon:ask(ip, port, text)
  self.queue[#self.queue + 1] = { ip, port, text or "E3D1?" }
end

-- One round over this computer and all addresses around us. A host is on the first port, or on the next when that was taken.
function Beacon:sweep(text)
  if self.queue[self.at + PIECE] then return end                -- the last round is still going out
  self.near = self.nets()
  for port = self.port, self.port + self.GUEST do self:ask("127.0.0.1", port, text) end
  for _, port in ipairs { self.port, self.port + 1, text and self.port + self.GUEST } do
    for _, net in ipairs(self.near) do
      for n = net.first, net.last do
        local ip = Nets.text(n)
        if ip ~= net.ip then self:ask(ip, port, text) end
      end
    end
  end
  if self.near[1] then self:ask("255.255.255.255", self.port, text) end   -- one more, for people outside our 254 addresses
end

function Beacon:send()
  if not self.queue[self.at] then return end
  local u = socket.udp4()
  u:settimeout(0)
  u:setsockname("*", 0)
  u:setoption("broadcast", true)
  for _ = 1, PIECE do
    local q = self.queue[self.at]
    if not q then break end
    local _, err = u:sendto(q[3], q[1], q[2])
    if err == "timeout" then break end                          -- full: the rest goes with the next socket
    self.at = self.at + 1
  end
  if not self.queue[self.at] then self.queue, self.at = {}, 1 end
  self.asks[#self.asks + 1] = { u = u, over = self.now() + 2.5 }
end

local function whole(v, low, high) return type(v) == "number" and v >= low and v <= high and v % 1 == 0 end
local function match(v, pattern, max) if type(v) == "string" and #v <= max then return v:match(pattern) end end

-- The answer of a host, or nil when anything in it is odd.
function Beacon.read(text, ip, port)
  if #text > Beacon.MAX or text:sub(1, 5) ~= "E3D1!" then return end
  local t = Json.decode(text:sub(6), Beacon.MAX)
  if type(t) ~= "table" or not match(t.id, "^%x+$", 16) or #t.id ~= 16 or t.port ~= port or type(t.name) ~= "string" then return end
  if not whole(t.players, 0, 99) or not whole(t.max, 1, 99) or not whole(t.rules, 1, 999) or not match(t.v, "^[%w%.%-]+$", 24) then return end
  local name = t.name:gsub("[^ -~]", ""):gsub("[<>&\"']", ""):sub(1, 16)
  return { id = t.id, ip = ip, port = port, name = name ~= "" and name or "TRAINER", game = match(t.game, "^%l+$", 12), gen = whole(t.gen, 1, 3) and t.gen or nil,
    players = t.players, max = t.max, kind = t.kind == "phone" and "phone" or "computer", v = t.v, app = match(t.app, "^[%w%.%-]+$", 24), rules = t.rules, door = t.door == true }
end

-- Call this often. Gives what came in: hosts, and { room =, digest =, outcome = }.
function Beacon:step()
  for _ = 1, self.ear and 64 or 0 do
    local text, ip, port = self.ear:receivefrom(Beacon.MAX)
    if text then self:answer(text, ip, port) elseif ip == "timeout" then break end   -- Windows gives an error for each closed port: read on
  end
  self:send()
  local got, now = {}, self.now()
  for i = #self.asks, 1, -1 do
    local a = self.asks[i]
    for _ = 1, 64 do
      local text, ip, port = a.u:receivefrom(Beacon.MAX + 1)
      if text and port >= self.port and port <= self.port + Beacon.GUEST then
        local room, digest, outcome = text:match("^E3D1=(r%x+)%.(%x+) (%l+)$")
        if room then got[#got + 1] = { room = room, digest = digest, outcome = outcome } else got[#got + 1] = Beacon.read(text, ip, port) end
      elseif not text and ip == "timeout" then break end
    end
    if now > a.over then a.u:close(); table.remove(self.asks, i) end
  end
  return got
end

function Beacon:close()
  self:deaf()
  for _, a in ipairs(self.asks) do a.u:close() end
  self.asks, self.queue, self.at = {}, {}, 1
end

return Beacon
