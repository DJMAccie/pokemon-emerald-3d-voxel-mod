-- Emerald 3D, meeting place in the cloud: everything between a raw connection and the relays. A line keeps its place for GRACE seconds when its
-- connection breaks (see src/world/Steady.lua), so the relay and the other players do not notice. One relay for the world, one for each code of
-- friends, one pool for the random swap. Plain Lua 5.1, no clock, no files: `o` brings them. GPL-3.0.
local Json = require("src.link.Json")
local Pool = require("src.relay.Pool")
local Relay = require("src.relay.Relay")
local Steady = require("src.world.Steady")

local Meet = {}
Meet.__index = Meet
Meet.GRACE = 25                          -- longer than Line.GRACE of the app (20)
Meet.BUSY, Meet.QUIET = 40, 120          -- seconds without a word: somebody who plays, somebody who stands around. The app speaks every 15 and 50
Meet.CODES, Meet.TRIES = 50, 20          -- rooms of friends at once; codes that one address may try per hour

-- o: now, wallMs, random(n), send(socket, bytes), drop(socket, why), log, save(name, text), find(name) -> text, list(prefix) -> { [name] = text },
--    apply(ops) -> true, instance, poolInstance, last (highest number of a swap), players, limits, bad (word check)
function Meet.new(o)
  local self = setmetatable({ o = o, lines = {}, of = {}, dirty = {}, relays = {}, tries = {} }, Meet)
  self.pool = Pool.new({ now = function() return o.wallMs() / 1000 end, random = o.random, instance = o.poolInstance, last = o.last, badWord = o.bad, set = (o.limits or {}).SWAP,
    send = function(conn, msg) conn.home:say(conn, msg) end,
    store = { find = function(name) local t = o.find(name) return t and Json.decode(t) end,
      load = function() local out = {} for name, text in pairs(o.list("m:")) do out[name] = Json.decode(text) end return out end,
      apply = function(ops)
        local list = {}
        for i, op in ipairs(ops) do list[i] = { op[2], op[1] == "put" and Json.encode(op[3]) or nil } end
        return o.apply(list)
      end } })
  return self
end

function Meet:relay(code)
  local r = self.relays[code or "world"]
  if r then return r end
  local o = self.o
  local limits = { PING = 1e9, SILENT = 1e9 }                  -- the line looks after that
  for k, v in pairs(o.limits or {}) do limits[k] = v end
  local ledger = code and { load = function() end, save = function() return true end }
    or { load = function() local t = o.find("ledger") return t and Json.decode(t) end, save = function(t) return o.save("ledger", Json.encode(t)) end }
  r = Relay.new({ now = o.now, wallMs = o.wallMs, random = o.random, log = o.log, limits = limits, maxPlayers = code and 8 or o.players,
    world = code == nil, tag = function(who) return who end, ledger = ledger,
    instance = code and ("%08x"):format(o.random(4294967296)) or o.instance,
    send = function(conn, line)
      local L = conn.t
      L.say[#L.say + 1] = line
      self.dirty[L] = true
    end,
    drop = function(conn, why) self:stop(conn.t, why) end })
  r.pool, r.code = self.pool, code
  self.relays[code or "world"] = r
  return r
end

-- ------- connections. info: ip, code (a room of friends) or nil, who = 8 signs made from the secret number of the app or nil

function Meet:open(socket, info)
  if info.code and not self.relays[info.code] then             -- nobody waits there: a new room, or somebody who guesses
    local n = 0
    for name in pairs(self.relays) do if name ~= "world" then n = n + 1 end end
    local hour = math.floor(self.o.now() / 3600)
    if self.hour ~= hour then self.hour, self.tries = hour, {} end
    self.tries[info.ip] = (self.tries[info.ip] or 0) + 1
    if n >= Meet.CODES or self.tries[info.ip] > Meet.TRIES then return self.o.drop(socket, "busy") end
  end
  self.of[socket] = info
end

local function hello(self, socket, info, text)
  local id, got = text:match('"line":"(%x*)"'), tonumber(text:match('"got":(%d+)'))
  if not id or not got then return self.o.drop(socket, "bad hello") end
  local L = self.lines[id]
  if L then                                                    -- back again: the old connection, if any, is dead
    if L.socket then self.of[L.socket] = nil self.o.drop(L.socket, "came back") end
  else
    local new = {}
    for i = 1, 32 do new[i] = ("%x"):format(self.o.random(16)) end
    L = { id = table.concat(new), steady = Steady.new(self.o.now), say = {}, busy = 0 }
    L.steady.id, got = L.id, 0
    self.lines[L.id] = L
    local relay = self:relay(info.code)
    L.conn = relay:open({ ip = info.ip })
    L.conn.t, L.conn.home, L.conn.id = L, relay, info.who or L.id
    if info.who then L.conn.me = { who = info.who, blocked = {} } end
  end
  L.socket, L.heard, L.lost, self.of[socket] = socket, self.o.now(), nil, L
  L.steady:drop(got)
  self.o.send(socket, L.steady:hello())
  for _, m in ipairs(L.steady.keep) do self.o.send(socket, L.steady:head(m[1]) .. m[2]) end
end

function Meet:data(socket, bytes)
  local L = self.of[socket]
  if not L then return end
  if not L.id then return hello(self, socket, L, bytes) end
  L.heard = self.o.now()
  local text, bad = L.steady:unpack(bytes)
  if bad then self:closed(socket) return self.o.drop(socket, bad) end
  if text then
    L.busy = L.heard
    for line in text:gmatch("[^\n]+") do if not L.conn.gone then L.conn.home:line(L.conn, line) end end
  end
  self:flush()
end

-- bye = the app closed the line itself, so nobody has to keep his place
function Meet:closed(socket, bye)
  local L = self.of[socket]
  self.of[socket] = nil
  if not L or not L.id then return end
  L.socket, L.lost = nil, self.o.now()
  if bye then self:stop(L, nil, true) end
  self:flush()
end

function Meet:stop(L, why, bye)
  if not self.lines[L.id] then return end
  self.lines[L.id] = nil
  local conn, s = L.conn, L.conn.s
  if not conn.gone then conn.home:closed(conn) end
  if bye and s and not s.conn then conn.home:forget(s) end
  if L.socket then
    self:flush(L)
    self.of[L.socket] = nil
    self.o.drop(L.socket, why)
  end
end

-- everything that was said to one player during one event goes in one message
function Meet:flush(one)
  for L in pairs(one and { [one] = true } or self.dirty) do
    if #L.say > 0 then
      local data, fits = L.steady:pack(table.concat(L.say, "\n"))
      L.say = {}
      if L.socket then self.o.send(L.socket, data) end
      if not fits then self:stop(L, "too much") end
    end
    self.dirty[L] = nil
  end
end

function Meet:tick()
  local now, late = self.o.now(), {}
  for _, L in pairs(self.lines) do
    if L.socket and now - L.heard > (now - L.busy < 60 and Meet.BUSY or Meet.QUIET) then
      local socket = L.socket
      self.of[socket], L.socket, L.lost = nil, nil, now
      self.o.drop(socket, "silent")
    end
    if L.lost and now - L.lost > Meet.GRACE then late[#late + 1] = L
    elseif L.socket and L.steady.owe and now - L.steady.owe > 5 then self.o.send(L.socket, L.steady:head(0)) end
  end
  for _, L in ipairs(late) do self:stop(L) end
  for name, relay in pairs(self.relays) do
    relay:tick()
    if relay.code and not next(relay.conns) and #relay.people == 0 then self.relays[name] = nil end
  end
  self.pool:tick()
  self:flush()
end

-- is there anybody whose place has to be kept? When not, the object may sleep.
function Meet:empty()
  if next(self.of) or next(self.lines) then return false end
  for _, relay in pairs(self.relays) do if #relay.people > 0 then return false end end
  return true
end

return Meet
