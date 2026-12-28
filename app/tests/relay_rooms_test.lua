-- Tests of the relay: hello, the list, rooms, battles, lost connections. From the project root: luajit app/tests/relay_rooms_test.lua
package.path = "app/tests/?.lua;" .. package.path
local W = require("relay_world")
local Json = require("src.link.Json")
local R = W.start()

local function raw(ip)                                         -- a connection without the engine's client
  local conn, wire = R:open({ ip = ip or "10.0.0.7" }), {}
  conn.wire = wire
  return conn, wire, function(msg) R:line(conn, type(msg) == "string" and msg or Json.encode(msg)) return wire[#wire] and Json.decode(wire[#wire]) end
end

-- hello
do
  local _, wire, say = raw()
  assert(say({ type = "ping", t = 5 }).t == 5)
  say({ type = "room_leave" }) say("no json") say("[1,2]") say('{"type":{}}') say("{}") say('{"type":"lobby_hello","protocol":1e999}')
  assert(#wire == 1, "before the hello only a ping gets an answer")
  assert(say({ type = "resume", session = "x" }).reason == "resume_expired")
  local no = say({ type = "lobby_hello", protocol = 3, name = "OLD", engineVersion = "0.4.19" })
  assert(no.type == "upgrade_required" and no.text:find("0.4.19") and #no.text <= 160 and wire.closed)
  _, wire, say = raw()
  say({ type = "lobby_hello", protocol = 2, engineVersion = "0.4.20" })
  assert(wire.closed)
  _, wire, say = raw()
  assert(say({ type = "lobby_hello", protocol = 3, engineVersion = "0.4.20", r = 2 }).text == "Update the app on both devices.")
  _, wire, say = raw()
  say({ type = "lobby_hello", protocol = 3, r = 1, name = " A\1\n\195B\237\160\128\255C ", engineVersion = "0.4.20" })
  assert(Json.decode(wire[1]).you.name == "ABC", "a name that every screen can draw")
  assert(not wire[2]:find('"profile"'))
  say({ type = "lobby_hello", protocol = 3, name = "TWICE", engineVersion = "0.4.20" })
  assert(#wire == 2, "a second hello is ignored")
end
W.run(50)
assert(#R:players() == 1 and not R:players()[1].online, "who says nothing for 45 seconds is away")
W.run(121)
assert(#R:players() == 0 and not next(R.conns), "and forgotten after two minutes")

-- too long, too fast, too quiet
do
  local conn, wire, say = raw()
  say(("x"):rep(262145))
  assert(wire.closed and conn.gone)
  _, wire, say = raw()
  for _ = 1, 1001 do say('{"type":"ping","t":1}') end
  assert(wire.closed and #wire == 1000)
  _, wire = raw()
  W.run(31)
  assert(wire.closed, "30 seconds to say hello")
end

-- the list of everybody
local red, blue = W.player("RED", W.profile("red")), W.player("BLUE", W.profile("blue"))
W.run(0.5)
assert(red.state() == "online" and #red.lobby() == 2 and #R:players() == 2 and R:players()[2].version == "blue" and R:players()[2].engine == 1)
blue.setPresence({ status = "busy" })
W.run(0.5)
for _, row in ipairs(red.lobby()) do assert(row.verified == false and (row.name ~= "BLUE" or row.status == "busy")) end
local quiet = W.sent
W.run(5)
assert(W.sent - quiet < 12, "nothing is sent when nothing changes")

-- a battle of generation 1
local function mon(name) return { species = name, level = 5, moves = {} } end
local function seatRoom(a, b, profile, other, intent, pin)
  a.createRoom({ intent = intent or "battle", profile = profile, private = pin ~= nil, pin = pin })
  W.run()
  local join = b.joinRoom(a.room().room, "player", other or profile, pin)
  W.run()
  assert(join.done and not join.error, join.error)
  return R.rooms[a.room().room]
end
local function types(C) local out = {} for _, m in ipairs(W.take(C)) do out[#out + 1] = m.type .. (m.n and ":" .. m.n or "") end return table.concat(out, " ") end
local g1 = W.profile("red", "gen1_faithful")
local room = seatRoom(red, blue, g1, W.profile("blue", "gen1_faithful"))
assert(room.id:match("^ra1b2c3d4%x%x%x%x%x%x%x%x$") and room.stage == "waiting" and red.role() == "host" and blue.role() == "guest")
red.ready({ mon("A") }, "0a") W.run()
assert(red.room().stage == "ready" and red.room().players[1].ready)
red.ready({}) W.run()
assert(red.room().stage == "waiting", "an empty team is not ready any more")
red.ready({ mon("A") }, "0a") blue.ready({ mon("B") }, "0b") W.run()
local start = W.last(red, "match_start")
assert(start.peerName == "BLUE" and start.theirParty[1].species == "B" and start.seed > 0 and start.seed < 2147483647 and start.match == room.id .. "-m1")
assert(W.last(blue, "match_start").seed == start.seed and W.last(blue, "match_start").theirParty[1].species == "A" and red.room().seed == start.seed)

-- messages go to the other one only, each with his own numbers; the queue empties
for i = 1, 5 do W.send(red, { type = "action", kind = "move", slot = i % 4 }) W.send(blue, { type = "hash", turn = i, value = "x" }) end
W.send(red, { type = "trade_commit", n = 1, digests = {} }) W.send(red, { type = "whatever" }) W.send(red, { type = "game3_bye" })
W.run()
assert(types(blue) == ("action "):rep(5):sub(1, -2) and types(red) == ("hash "):rep(5):sub(1, -2))
W.run()
assert(room.members[1].low == 6 and room.members[2].low == 6 and room.members[1].bytes == 0 and not next(room.members[1].queue))

-- the connection is lost: both sides go on, nothing gets lost and nothing comes twice
W.offline = red
W.cut(red)
W.run()
assert(blue.room().players[1].online == false and red.state() == "reconnecting")
for i = 1, 600 do W.send(blue, { type = "hash", turn = i, value = "x" }) if i % 50 == 0 then W.run(0.3) end end
W.send(red, { type = "action", kind = "move", slot = 3 })
W.offline = nil
W.run(9)
assert(red.state() == "online" and red.room().room == room.id and blue.room().players[1].online)
local got = W.take(red)
assert(#got == 600 and got[1].turn == 1 and got[600].turn == 600 and types(blue) == "action" and red.duplicates() == 0)
W.run()
assert(room.members[1].bytes == 0)

-- a second connection of the same player takes over
do
  local token = R.byId[red.you().id].token
  local first = red.link
  local _, wire, say = raw()
  say({ type = "resume", session = token, ack = room.members[1].low - 1 })
  assert(first.wire.closed and Json.decode(wire[1]).resumed and table.concat(wire):find('"yourSeq":'))
  W.run(3)                                                     -- the real client comes back itself, and takes it again
  assert(wire.closed and red.state() == "online" and red.room())
end

-- the result: both agree, then a rematch in the same room
red.report("win") blue.report("lose") W.run()
local result = W.last(blue, "room_result")
assert(result.how == "agreed" and result.winner == "RED" and result.winnerId == red.you().id and red.room().stage == "waiting" and room.seed == nil)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
assert(room.match == room.id .. "-m2" and room.stage == "battling")
red.sendRaw({ type = "room_report", match = room.id .. "-m1", result = "win" }) W.run()
assert(not room.reportAt, "a report of the match before does not count")
red.report("win") W.run(19)
assert(not room.settled)
W.run(2)
assert(W.last(red, "room_result").how == "reported", "nobody else says anything for 20 seconds")
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
red.report("draw") blue.report("draw") W.run()
assert(W.last(red, "room_result").how == "agreed" and not W.last(red, "room_result").winner)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
blue.report("win") W.run() red.report("win") W.run()
assert(W.last(red, "room_result").how == "disputed" and W.last(red, "room_result").winner == "BLUE")

-- he leaves in the battle: the other one hears it, wins, and only then is the row gone
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
red.leaveRoom() W.run()                                        -- the host's client sends room_close and room_leave
assert(types(blue) == "forfeit" and W.last(blue, "room_result").how == "forfeit" and W.last(blue, "room_result").winner == "BLUE")
assert(#blue.room().players == 1 and blue.room().host == blue.you().id and room.stage == "waiting")
blue.leaveRoom() W.run()
assert(not next(R.rooms) and not red.room() and not blue.room())

-- he reported and left, but the other one still plays the last turn: the room stays until that one is ready too
room = seatRoom(red, blue, g1)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
W.send(red, { type = "action", kind = "move", slot = 1 }) red.report("win") red.leaveRoom() W.run()
assert(blue.room() and #blue.room().players == 2 and blue.room().players[1].online == false and types(blue) == "action")
blue.report("lose") W.run()
assert(W.last(blue, "room_result").how == "agreed" and #blue.room().players == 1)
blue.leaveRoom() W.run()

-- PIN and other reasons why somebody cannot come in
red.createRoom({ intent = "trade", profile = g1, private = true, pin = "0427" }) W.run()
local id = red.room().room
local function try(C, pin, profile, room_) local j = C.joinRoom(room_ or id, "player", profile or g1, pin) W.run() return j.reason, W.last(C, "join_error") end
assert(try(blue) == "pin_required")
local why, msg = try(blue, "1111")
assert(why == "bad_pin" and msg.triesLeft == 4)
assert(try(blue, "0427", W.profile("gold")) == "profile_mismatch" and W.last(blue, "join_error").field == "engine")
assert(try(blue, "0427", W.profile("red", "gen1_faithful", "zz")) == "profile_mismatch" and W.last(blue, "join_error").field == "fingerprint")
assert(try(blue, "0427", nil, "r0000000000000000") == "not_found")
for _ = 1, 3 do try(blue, "2222") end
why, msg = try(blue, "3333")
assert(why == "pin_locked" and msg.retryAt > W.wall())
assert(try(blue, "0427") == "pin_locked", "also with the right PIN")
local other = W.player("GREEN", W.profile("red"), "10.0.0.2")
assert(not try(other, "0427") and #red.room().players == 2 and not Json.encode(red.room()):find("0427"))
local late = W.player("LATE", W.profile("red"), "10.0.0.3")
assert(try(late, "0427") == "full")
red.leaveRoom() other.leaveRoom() W.run()
assert(not next(R.rooms))

-- a leave that the relay never heard: the next room takes care of it
room = seatRoom(red, blue, g1)
W.offline = red W.cut(red) W.run() red.leaveRoom() W.offline = nil W.run(3)
assert(red.state() == "online" and #blue.room().players == 2)
red.createRoom({ intent = "battle", profile = g1 }) W.run()
assert(#blue.room().players == 1 and R.rooms[red.room().room])
red.leaveRoom() blue.leaveRoom() W.run()
-- and when they had already talked, the relay sees it at once: his count of messages began again
room = seatRoom(red, blue, g1)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
W.send(blue, { type = "hash", turn = 1, value = "x" }) W.run() assert(types(red) == "hash") W.run()
W.offline = red W.cut(red) W.run() red.leaveRoom() W.offline = nil W.run(3)
assert(red.state() == "online" and #blue.room().players == 1 and W.last(blue, "room_result").how == "forfeit" and not red.room())
blue.leaveRoom() W.run()

-- the line breaks at the moment that the battle starts: he hears it when he is back, and only once
for _, both in ipairs({ true, false }) do
  room = seatRoom(red, blue, g1)
  local heard = 0
  red.on("match_start", function() heard = heard + 1 end)
  red.ready({ mon("A") }) blue.ready({ mon("B") })
  if both then W.cut(red) else W.run() W.cut(red) end
  W.run(3)
  assert(heard == 1 and red.state() == "online" and red.room().stage == "battling", "heard " .. heard)
  red.leaveRoom() blue.leaveRoom() W.run()
end
-- his partner agreed to a trade and left; he is alone in the room, loses his line and comes back
red.createRoom({ intent = "trade", profile = g1 }) W.run() blue.joinRoom(red.room().room, "player", g1) W.run()
room = R.rooms[red.room().room]
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
W.send(red, { type = "trade_confirm", digest = "0000000000000001" }) W.run() red.leaveRoom() W.run()
assert(#room.members == 1 and room.stage == "battling")
W.cut(blue) W.run(3)
assert(blue.state() == "online" and blue.room())
blue.leaveRoom() W.run()

-- away for too long; a waiting room that nobody uses
room = seatRoom(red, blue, g1)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
W.offline = red W.cut(red) W.run(119)
assert(#blue.room().players == 2)
W.run(4)
assert(types(blue) == "forfeit" and W.last(blue, "room_result").how == "disconnect" and #blue.room().players == 1)
W.offline = nil W.run(16)
assert(red.state() == "online" and red.room() == nil, "his session is gone; the client says hello again by itself")
W.run(880)
assert(blue.room()) W.run(30)
assert(not blue.room() and W.last(blue, "room_closed").reason == "idle")
for _ = 1, 3 do W.run(1) end

-- generation 3: starts when it is full, keeps its seed, two different games may play
local em, fr = W.player("MAY", W.profile("emerald", "g3_single")), W.player("LEAF", W.profile("emerald", "g3_single"))
room = seatRoom(em, fr, W.profile("emerald", "g3_single"), W.profile("emerald", "g3_single"))
local seed = room.seed
assert(room.stage == "battling" and seed and W.last(fr, "match_start").engine == 3 and not W.last(fr, "match_start").theirParty)
local function battle()                                        -- both games send their setup: now they fight
  for _, C in ipairs({ em, fr }) do W.send(C, { type = "game3_battle_setup", party = {} }) end
  W.run()
end
battle()
assert(room.fight[0] and room.fight[1])
W.send(em, { type = "party", mons = {} }) W.send(em, { type = "game3_battle_action", turn = 1 }) W.run()
assert(types(fr):find("game3_battle_action") and not types(fr):find("party"))
em.report("win") fr.report("lose") W.run()
assert(W.last(em, "room_result").how == "agreed" and em.room().seed == seed and em.room().stage == "battling" and em.room().match == room.match)
battle()                                                       -- they sit down again, without a new match_start
em.leaveRoom() W.run()                                         -- host: room_close and room_leave
assert(#fr.room().players == 2 and fr.room().players[1].online == false)
local inner = W.take(fr)
assert(inner[#inner].type == "forfeit" and inner[#inner].seat == 0 and inner[#inner].relay and W.last(fr, "room_result").how == "forfeit")
fr.report("win") W.run()
assert(#fr.room().players == 1, "he is done, so the row of the leaver goes: that walks him out of the Colosseum")
fr.leaveRoom() W.run()
-- nobody fights: a leave is only a leave
room = seatRoom(em, fr, W.profile("emerald", "g3_single"), W.profile("emerald", "g3_single"))
em.leaveRoom() W.run()
assert(#fr.room().players == 1 and #W.take(fr) == 0 and room.stage == "battling")
fr.leaveRoom() W.run()

-- a battle for four: the partner of the leaver loses with him
local four = { em, fr, W.player("BRENDAN", W.profile("emerald")), W.player("GOLDY", W.profile("emerald")) }
local multi = W.profile("emerald", "g3_multi")
em.createRoom({ intent = "battle", profile = multi }) W.run()
for i = 2, 4 do four[i].joinRoom(em.room().room, "player", W.profile(({ "", "emerald", "emerald", "emerald" })[i], "g3_multi")) W.run() end
room = R.rooms[em.room().room]
assert(room.stage == "battling" and #room.members == 4 and four[4].seat() == 3)
for _, C in ipairs(four) do W.send(C, { type = "game3_battle_setup", party = {} }) end W.run()
four[3].leaveRoom() W.run()
result = W.last(fr, "room_result")
assert(result.how == "forfeit" and #result.winners == 2 and result.winners[1] == fr.you().id and result.winners[2] == four[4].you().id)
for _, i in ipairs({ 1, 2, 4 }) do assert(types(four[i]):find("forfeit")) four[i].report("win") end W.run()
assert(#fr.room().players == 3 and fr.room().players[3].seat == 3, "chairs keep their number")
for _, C in ipairs(four) do C.leaveRoom() end W.run()
assert(not next(R.rooms))

-- somebody who never reads: his queue does not grow forever
room = seatRoom(red, blue, g1)
red.ready({ mon("A") }) blue.ready({ mon("B") }) W.run()
W.offline = red W.cut(red)
for i = 1, 4200 do W.send(blue, { type = "hash", turn = i, value = "x" }) if i % 20 == 0 then W.run(0.1) end end
assert(#blue.room().players == 1 and W.last(blue, "room_result").how == "disconnect")
W.offline = nil W.run(16)
assert(red.state() == "online" and not red.room() and W.last(red, "room_closed").reason == "backlog")
blue.leaveRoom() W.run()

-- a full host
local small = W.start({ maxPlayers = 2 })
R = small
W.run(20)
local ok, no = 0, 0
for _, C in ipairs(W.clients) do if C.state() == "online" then ok = ok + 1 elseif C.state() == "error" then no = no + 1 assert(C.error():find("full"), C.error()) end end
assert(ok == 2 and no == #W.clients - 2, "two are in, the others read that it is full")

-- goodbye
local room2 = {}
for _, C in ipairs(W.clients) do if C.state() == "online" then room2[#room2 + 1] = C end end
room2[1].createRoom({ intent = "battle", profile = g1 }) W.run()
assert(room2[1].room())
R:stop()
for _ = 1, 2 do for _, C in ipairs(W.clients) do C.update(0) end end
assert(room2[1].state() == "reconnecting" and not room2[1].room() and not next(R.conns) and not next(R.rooms))
W.finish("relay rooms")
