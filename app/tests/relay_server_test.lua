-- Tests of the relay behind real sockets: ports, the door for friends far away, bad clients, goodbye, the program of its own.
-- From the project root: luajit app/tests/relay_server_test.lua
package.path = "app/?.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;" .. package.path
local found, socket = pcall(require, "socket")
if not found then print("relay server tests skipped: no luasocket") return end
love = { timer = { getTime = socket.gettime } }
local Json = require("src.link.Json")
local Relay = require("src.relay.Relay")
local Server = require("src.relay.Server")
local problems = 0

local function open(opts)
  opts = opts or {}
  local relay = Relay.new({ now = socket.gettime, wallMs = function() return math.floor(socket.gettime() * 1000) end, random = function(n) return math.random(0, n - 1) end,
    instance = "a1b2c3d4e5f60718", engineVersion = "0.4.20", maxPlayers = opts.maxPlayers, limits = opts.limits, log = function(t) problems = problems + 1 print(t) end })
  opts.relay, opts.bind = relay, "127.0.0.1"
  opts.port, opts.tries = opts.port or 0, opts.tries or 1
  return Server.open(opts)
end

local servers = {}
local function run(seconds) local till = socket.gettime() + (seconds or 0.05) repeat for _, S in ipairs(servers) do assert(S:step(0.002)) end until socket.gettime() > till end

local function dial(port)                                      -- a client that knows nothing: only a socket
  local c = { sock = assert(socket.tcp4()), text = "" }
  assert(c.sock:connect("127.0.0.1", port))
  c.sock:settimeout(0)
  function c:send(text)                                        -- all of it, while the server goes on
    local at = 0
    while at < #text do
      local last, err, part = self.sock:send(text, at + 1)
      at = last or part
      if err == "closed" then return end
      if at < #text then run(0.001) end
    end
  end
  function c:say(msg) self:send(Json.encode(msg) .. "\n") end
  function c:hear(seconds)
    run(seconds)
    while true do
      local data, err, part = self.sock:receive(65536)
      self.text = self.text .. (data or part or "")
      if err == "closed" then self.closed = true end
      if err then break end
    end
    local out = {}
    self.text = self.text:gsub("([^\n]*)\n", function(line) out[#out + 1] = assert(Json.decode(line)) return "" end)
    return out
  end
  return c
end
local function pong(c, t)                                       -- is this connection alive?
  c:say({ type = "ping", t = t })
  for _, m in ipairs(c:hear()) do if m.type == "pong" and m.t == t then return true end end
end
local hello = { type = "lobby_hello", protocol = 3, name = "RED", engineVersion = "0.4.20", profiles = {} }

-- ------- ports
local S = assert(open())
servers[1] = S
assert(S.port > 0 and not open({ port = S.port }), "the port is taken")
local next_ = assert(open({ port = S.port, tries = 16 }))
assert(next_.port > S.port)
next_:close()

-- ------- a line in pieces, several lines at once, Windows line ends, nonsense
local a = dial(S.port)
local text = Json.encode(hello) .. "\r\n"
for i = 1, #text do a:send(text:sub(i, i)) if i % 40 == 0 then run(0.003) end end
local got = a:hear()
assert(got[1].type == "lobby_welcome" and got[1].you.name == "RED" and got[2].type == "lobby_list")
a:send('{"type":"ping","t":1}\n\n\nnot json\n{"type":"ping","t":2}\n{"type":"pi')
got = a:hear()
assert(#got == 2 and got[1].t == 1 and got[2].t == 2)
a:send('ng","t":3}\n')
assert(a:hear()[1].t == 3)
assert(#S.relay:players() == 1 and S.relay:players()[1].online)
a.sock:close() run()
assert(#S.links == 0 and not S.relay:players()[1].online)

-- ------- the reason arrives before the line is cut
local old = dial(S.port)
old:say({ type = "lobby_hello", protocol = 3, name = "OLD", engineVersion = "0.1.0" })
got = old:hear()
assert(#got == 1 and got[1].type == "upgrade_required" and old.closed)
old.sock:close() run()
assert(#S.links == 0)

-- ------- a line without end, half a megabyte
local long = dial(S.port)
long:send(("x"):rep(524288)) run()
long:hear()
assert(long.closed and #S.links == 0)

-- ------- one address may have 12 connections
local many = {}
for i = 1, 14 do many[i] = dial(S.port) run(0.01) end
assert(#S.links == 12)
for i = 1, 14 do many[i]:hear(0.001) assert((many[i].closed or false) == (i > 12)) many[i].sock:close() end
run()
assert(#S.links == 0)

-- ------- the door for friends far away: first the key
local port = assert(S:door(4711))
assert(port >= 7894 and port < 7910)
local friend = dial(port)
friend:say({ type = "e3d_key", key = 4711 }) friend:say(hello)
assert(friend:hear()[1].type == "lobby_welcome")
for _, wrong in ipairs({ { type = "e3d_key", key = 4712 }, { type = "e3d_key" }, { type = "e3d_key", key = "4711" }, hello, { type = "e3d_outcome", room = "ra1b2c3d400000001", digest = "0000000000000000" } }) do
  local c = dial(port)
  c:say(wrong)
  assert(#c:hear() == 0 and c.closed, "no key, no word")
  c.sock:close()
end
local quiet = dial(port)
quiet:send(("k"):rep(300))
assert(#quiet:hear() == 0 and quiet.closed)
for _ = 1, 5 do local c = dial(port) c:say({ type = "e3d_key", key = 1 }) run(0.02) c.sock:close() end
local right = dial(port)
right:say({ type = "e3d_key", key = 4711 }) right:say(hello)
assert(#right:hear() == 0 and right.closed, "after ten wrong keys the door is shut for a minute, also for the right one")
assert(pong(friend, 9), "who is inside stays")
S.wrong = {}
assert(S:door(8000) and S.key == 8000)
S:doorClose() run()
local shut = socket.tcp4() shut:settimeout(0.2)
assert(not shut:connect("127.0.0.1", port), "the door is closed")
shut:close()
assert(pong(friend, 10))
friend.sock:close() run()

-- ------- two players with the engine's client; one of the two never reads
local function client(name)
  package.loaded["src.online.Client"] = nil
  local C = require("src.online.Client")
  C.reset()
  C.configure({ relayAddress = "127.0.0.1:" .. S.port, engineVersion = "0.4.20" })
  C.connect({ name = name, profiles = { { engine = 1, version = "red", engineVersion = "0.4.20", apiVersion = 3, fingerprint = "aa", rulesetId = "gen1_faithful", kind = "vanilla" } } })
  return C
end
local red, blue = client("RED"), client("BLUE")
local function play(what, test, seconds)
  local till = socket.gettime() + (seconds or 5)
  repeat run(0.002) red.update(0) blue.update(0) if test() then return end until socket.gettime() > till
  error("this did not happen: " .. what)
end
play("both online", function() return red.state() == "online" and blue.state() == "online" and #red.lobby() >= 2 end)
red.createRoom({ intent = "trade", profile = red.profiles()[1] })
play("a room", function() return red.room() end)
blue.joinRoom(red.room().room, "player", blue.profiles()[1])
play("both in it", function() return blue.room() and #red.room().players == 2 end)
for _, C in ipairs({ red, blue }) do C.ready({ { species = "A", level = 5, moves = {} } }, "00") end
play("the start", function() return red.seat() == 0 and red.room().stage == "battling" and blue.room().stage == "battling" end)
local D = "0123456789abcdef"
for _, C in ipairs({ red, blue }) do C.roomSession():send({ type = "trade_confirm", digest = D }) end
local commits = 0
play("the trade on both sides", function() for _, C in ipairs({ red, blue }) do if C.roomSession():take("trade_commit") then commits = commits + 1 end end return commits == 2 end)
local ask = dial(S.port)
ask:say({ type = "e3d_outcome", room = red.room().room, digest = D })
assert(ask:hear()[1].outcome == "commit")
ask.sock:close()

-- ------- somebody asks for a lot and never reads: his line is cut, the server and the others do not wait for him
local deaf = dial(S.port)
deaf:say(hello) run()
local link = S.links[#S.links]
for _ = 1, 70 do S:queue(link, ("y"):rep(65536)) end
run(0.05)
assert(link.broken and not red.room().closed)
for _, l in ipairs(S.links) do assert(l ~= link) end
deaf.sock:close()

-- ------- the listener is taken away (a phone that slept); it opens again on the same port and nobody has to leave
local before = S.port
if package.config:sub(1, 1) == "/" then
  local ffi = require("ffi")
  ffi.cdef("int shutdown(int fd, int how);")
  ffi.C.shutdown(S.sock:getfd(), 2)
  local well, why = S:step(0)
  assert(not well and why, "step says that nobody can come in any more")
end
assert(S:listen() == before)
run()
local again = dial(before)
assert(pong(again, 1) and red.state() == "online")
again.sock:close()

-- ------- goodbye: everybody hears that the room is closed
S:close()
servers = {}
for _ = 1, 20 do red.update(0) blue.update(0) socket.sleep(0.002) end
assert(not red.room() and not blue.room() and red.state() == "reconnecting" and red.dropped() == 0 and blue.dropped() == 0)
local free = assert(open({ port = before }), "the port is free again")
free:close()

-- ------- the relay as a program: it starts, it remembers a trade after a hard stop
local lua, ledger = arg and arg[-1] or "luajit", os.tmpname()
if package.config:sub(1, 1) == "/" and os.execute("command -v " .. lua .. " > /dev/null") == 0 then
  os.remove(ledger)
  local root = ledger .. ".d"
  local here = io.popen("pwd"):read("*l")
  assert(os.execute(("mkdir -p '%s/src' && ln -s '%s'/gen1recomp/src/* '%s/src/' && ln -s '%s'/app/src/relay '%s/src/relay'"):format(root, here, root, here, root)) == 0)
  local function start()
    local out = io.popen(("cd '%s' && echo $$ && exec %s src/relay/standalone.lua %d 0.4.20 '%s' 2>&1"):format(root, lua, before, ledger))
    local pid, line = out:read("*l"), out:read("*l")
    assert(line and line:find("port " .. before), line)
    return out, pid
  end
  local function stop(out, pid) os.execute("kill -9 " .. pid) out:close() end
  local out, pid = start()
  local function talk(c, want)
    local till = socket.gettime() + 5
    repeat for _, m in ipairs(c:hear(0.01)) do if m.type == want or m.msg and m.msg.type == want then return m end end until socket.gettime() > till
    error("no " .. want)
  end
  local x, y = dial(before), dial(before)
  local profile = { engine = 3, version = "emerald", engineVersion = "0.4.20", apiVersion = 3, fingerprint = "f", rulesetId = "g3_link", kind = "vanilla" }
  x:say(hello) y:say(hello)
  x:say({ type = "room_create", intent = "trade", profile = profile })
  local room = talk(x, "room_state").room
  y:say({ type = "room_join", room = room, as = "player", profile = profile })
  talk(y, "match_start")
  x:say({ type = "room_msg", seq = 1, msg = { type = "game3_trade_confirm", digest = D } })
  y:say({ type = "room_msg", seq = 1, msg = { type = "game3_trade_confirm", digest = D } })
  talk(x, "trade_commit")
  stop(out, pid)
  out, pid = start()
  local z = dial(before)
  z:say({ type = "e3d_outcome", room = room, digest = D })
  assert(talk(z, "e3d_outcome").outcome == "commit")
  z:say({ type = "e3d_outcome", room = room, digest = "ffffffffffffffff" })
  assert(talk(z, "e3d_outcome").outcome == "abort")
  stop(out, pid)
  os.execute(("rm -rf '%s' '%s' '%s.new'"):format(root, ledger, ledger))
end
assert(problems == 0)
print("relay server tests passed")
