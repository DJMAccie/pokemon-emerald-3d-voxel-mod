-- Helper of the relay tests: a relay and players that run the engine's own Client.lua, with a clock that we turn ourselves.
-- The "network" is a list of lines in memory; it can be cut. Every message goes through the real JSON code. GPL-3.0.
package.path = "app/?.lua;app/tests/?.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;" .. package.path
local World = { time = 1000, dt = 0.05, problems = 0, clients = {}, sent = 0 }
love = { timer = { getTime = function() return World.time end } }
math.randomseed(tonumber(os.getenv("SEED")) or 7)
local Json = require("src.link.Json")
local Relay = require("src.relay.Relay")

function World.wall() return 1798000000000 + math.floor(World.time * 1000) end

-- A new relay with the ledger of the one before, like a program that starts again. opts go to Relay.new.
function World.start(opts)
  if World.relay then for _, C in ipairs(World.clients) do World.cut(C) end end
  local new = { now = function() return World.time end, wallMs = World.wall, random = function(n) return math.random(0, n - 1) end,
    instance = "a1b2c3d4e5f60718", engineVersion = "0.4.20", log = function(text) World.problems = World.problems + 1 print(text) end,
    send = function(conn, line)
      World.sent = World.sent + 1
      assert(not line:find("\n"), "one line")
      if conn.wire then conn.wire[#conn.wire + 1] = line end
    end,
    drop = function(conn) if conn.wire then conn.wire.closed = true end end,
    ledger = { load = function() return World.disk and Json.decode(World.disk) end, save = function(t)
      if World.diskFull then return nil, "disk full" end
      World.disk = Json.encode(t)
      if World.diskHalf then World.diskHalf = nil return nil, "half of it is written" end
      return true
    end } }
  for k, v in pairs(opts or {}) do new[k] = v end
  World.relay = Relay.new(new)
  return World.relay
end

local function dial(C)
  return function()
    if World.offline == C or World.offline == true then return nil, "no network" end
    local wire = {}
    local conn = World.relay:open({ ip = C.ip or "10.0.0.1" })
    conn.wire = wire
    local relay, t = World.relay, { paired = true, closed = false }
    C.link = { conn = conn, wire = wire, t = t, relay = relay }
    function t:update() if wire.closed and #wire == 0 then self.closed = true end end
    function t:poll()
      local out = {}
      for i, line in ipairs(wire) do
        wire[i] = nil
        local msg = assert(Json.decode(line), "the relay sends good JSON")
        if C.trace then print(C.name, line) end
        if msg.type == "ping" then self:send({ type = "pong", t = msg.t }) elseif msg.type ~= "pong" then
          if msg.type:sub(1, 4) ~= "e3d_" then out[#out + 1] = msg end      -- src/nearby/Nearby.lua keeps ours away from the client
          C.seen[#C.seen + 1] = msg
        end
      end
      return out
    end
    function t:send(msg)
      if self.closed or wire.dead then return end
      C.said[#C.said + 1] = msg.type == "room_msg" and msg.msg.type or msg.type
      if C.before and C.before(msg) == false then return end
      relay:line(conn, Json.encode(msg))
    end
    function t:close() if not self.closed then self.closed = true relay:closed(conn) end end
    return t
  end
end

-- A player: the engine's client, a fresh copy for everyone. profile.version decides the game.
function World.player(name, profile, ip)
  package.loaded["src.online.Client"] = nil
  local C = require("src.online.Client")
  C.name, C.ip, C.seen, C.said = name, ip, {}, {}
  C.reset()
  C.configure({ relayAddress = "nearby:1", engineVersion = "0.4.20", connect = dial(C) })
  C.connect({ name = name, profiles = { profile }, presence = { where = "game", version = profile and profile.version } })
  World.clients[#World.clients + 1] = C
  World.run(0.1)
  return C
end

-- The line is cut without a word, and what was on its way is lost. The client may connect again (unless World.offline).
function World.cut(C)
  local link = C.link
  if not link then return end
  link.t.closed, link.wire.dead = true, true
  for i = #link.wire, 1, -1 do link.wire[i] = nil end
  link.relay:closed(link.conn)
end

-- The app of this player is gone for good.
function World.kill(C)
  World.cut(C)
  for i, other in ipairs(World.clients) do if other == C then table.remove(World.clients, i) break end end
end

function World.run(seconds)
  local till = World.time + (seconds or 0.2)
  repeat
    World.time = World.time + World.dt
    World.relay:tick()
    for _, C in ipairs(World.clients) do C.update(World.dt) end
  until World.time >= till
end

function World.outcome(room, digest)                           -- what a game hears when it asks how a trade ended
  local answer = {}
  local conn = World.relay:open({ ip = "10.0.0.9" })
  conn.wire = answer
  World.relay:line(conn, Json.encode({ type = "e3d_outcome", room = room, digest = digest }))
  World.relay:closed(conn)
  return answer[1] and Json.decode(answer[1]).outcome
end

function World.send(C, msg) C.roomSession():send(msg) end       -- a message of the game to the others in the room
function World.take(C) return C.room() and C.roomSession():poll() or {} end

function World.last(C, kind)                                   -- the newest message of this type
  for i = #C.seen, 1, -1 do if C.seen[i].type == kind then return C.seen[i], i end end
end

local ENGINE = { red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2 }

function World.profile(version, ruleset, print)
  local engine = ENGINE[version] or 3
  return { engine = engine, version = version, engineVersion = "0.4.20", apiVersion = 3, fingerprint = print or (engine < 3 and "aa" .. engine or "f" .. version), rulesetId = ruleset or engine == 3 and "g3_link" or "union", kind = "vanilla", rule = {} }
end

function World.avatar(version, name) return { name = name or version:upper(), trainerId = 7, gender = 0, version = version, style = "g3:1", canLinkNationally = true } end

-- At the end of a test: no mistake in the relay, nothing that a client could not read.
function World.finish(what)
  for _, C in ipairs(World.clients) do assert(C.dropped() == 0, C.name .. " could not read a message: " .. tostring(C.lastDrop and C.lastDrop())) end
  assert(World.problems == 0, "the relay logged a problem")
  print(what .. " tests passed")
end

return World
