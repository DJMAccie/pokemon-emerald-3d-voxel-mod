-- Tests of the relay: Union Room, invites, chat, groups, minigames, direct corner. From the project root: luajit app/tests/relay_social_test.lua
package.path = "app/tests/?.lua;" .. package.path
local W = require("relay_world")
local R = W.start()
local P, A = W.profile, W.avatar
local may, leaf, wes = W.player("MAY", P("emerald")), W.player("LEAF", P("firered")), W.player("WES", P("emerald"))
local all = { may, leaf, wes }
local function id(C) return C.you().id end
local function row(C, of) for _, m in ipairs(C.plaza() and C.plaza().members or {}) do if m.id == id(of) then return m end end end
local function types(C) local out = {} for _, m in ipairs(W.take(C)) do out[#out + 1] = m.type end return table.concat(out, " ") end
local function leaveAll() for _, C in ipairs(W.clients) do if C.room() then C.leaveRoom() end end W.run() assert(not next(R.rooms)) end

-- ------- Union Room
may.joinPlaza("wireless", P("emerald"), A("emerald", "MAY"))
W.run(1.5)
assert(may.plazaCounts().union == 0 and may.plazaCounts().total == 0)
local version = { [may] = "emerald", [leaf] = "firered", [wes] = "emerald" }
for _, C in ipairs(all) do C.joinPlaza("union", P(version[C]), A(version[C], C.name), 40, { xgen = 1 }) W.run() end
assert(#may.plaza().members == 3 and may.plaza().you == 1 and wes.plaza().you == 3 and wes.plaza().instance == 1)
assert(row(leaf, may).avatar.gen == 3 and row(leaf, may).avatar.canLinkNationally and row(leaf, may).status == "idle")
W.run(1)
assert(may.plazaCounts().union == 3)
local rev = may.plaza().rev
may.setPresence({ status = "idle", board = { species = 25, level = 10, wantType = 13, personality = 4294967295 } }) W.run()
assert(row(leaf, may).board.personality == 4294967295 and may.plaza().rev ~= rev)
may.setPresence({ board = false }) W.run()
assert(not row(leaf, may).board)
local sent = W.sent
may.setPresence({ status = "idle" }) W.run()
assert(W.sent == sent, "the same again is not told")
W.offline = wes W.cut(wes) W.run()
assert(row(may, wes).online == false)
W.offline = nil W.run(2)
assert(row(may, wes).online and #wes.plaza().members == 3, "a resume brings the Union Room back")

-- ------- invites
local ask = may.invite(id(leaf), "trade", { ruleset = "g3_link", board = { species = 1, level = 2, personality = 3 } }, P("emerald")) W.run()
local inv = leaf.invites()[1]
assert(ask.state == "sent" and inv.from.name == "MAY" and inv.from.where == "union" and inv.from.avatar.version == "emerald" and inv.detail.board.species == 1)
leaf.replyInvite(inv.id, false) W.run()
assert(ask.state == "closed" and ask.why == "declined" and #leaf.invites() == 0)
ask = may.invite(id(leaf), "trade", {}, P("emerald")) W.run()
W.offline = leaf W.cut(leaf) W.run() W.offline = nil W.run(2)
assert(#leaf.invites() == 1, "he hears it again after a lost connection")
leaf.replyInvite(leaf.invites()[1].id, true) W.run()
assert(ask.state == "accepted" and may.room().room == leaf.room().room and may.room().intent == "trade" and may.room().stage == "battling" and may.seat() == 0 and leaf.seat() == 1)
assert(may.room().players[2].avatar.version == "firered" and may.room().players[2].avatar.canLinkNationally, "the trade check needs the avatar")
assert(row(wes, may).status == "trading" and row(wes, leaf).status == "trading")
local at, _ = select(2, W.last(may, "invite_closed")), nil
assert(select(2, W.last(may, "room_state")) > at, "first the answer, then the room")
W.run(1)
assert(may.plazaCounts().trade == 2 and may.plazaCounts().union == 1 and may.plazaCounts().total == 3)
ask = wes.invite(id(may), "trade", {}, P("emerald")) W.run()
assert(ask.why == "busy")
leaveAll()
assert(row(wes, may).status == "idle")
for _, case in ipairs({ { id(wes), "trade", "self" }, { "00000000", "trade", "offline" }, { id(may), "battle_multi", "bad_activity" }, { id(may), "tournament", "bad_activity" } }) do
  ask = wes.invite(case[1], case[2], {}, P("emerald")) W.run()
  assert(ask.why == case[3], tostring(ask.why) .. " " .. case[3])
end
ask = may.invite(id(wes), "battle_single", {}, P("emerald", nil, "modded")) W.run()
assert(ask.why == "profile_mismatch", "the same game with other data")
ask = may.invite(id(wes), "card", {}, P("emerald")) W.run(21)
assert(ask.why == "timeout" and #wes.invites() == 0)
-- both ask at the same time
local a, b = may.invite(id(wes), "battle_single", {}, P("emerald")), wes.invite(id(may), "battle_single", {}, P("emerald"))
W.run()
assert(a.state == "accepted" and b.state == "accepted" and may.seat() == 0 and wes.seat() == 1 and row(leaf, may).status == "battling")
leaveAll()
-- asked, and then into another room
a = may.invite(id(leaf), "trade", {}, P("emerald")) b = wes.invite(id(leaf), "card", {}, P("emerald")) W.run()
assert(#leaf.invites() == 2)
for _, i in ipairs(leaf.invites()) do if i.from.id == id(wes) then leaf.replyInvite(i.id, true) end end W.run()
assert(b.state == "accepted" and a.why == "busy" and #leaf.invites() == 0 and wes.room().intent == "card")
leaveAll()
-- too many
W.run(20)
for _ = 1, 11 do a = may.invite("00000000", "trade", {}, P("emerald")) end W.run()
assert(a.why == "rate_limited")
W.run(20)

-- the line of the one who asked breaks while he waits: his game always hears how it ended
W.run(20)
local function askAndCut(answer)
  local h = may.invite(id(leaf), "trade", {}, P("emerald"))
  if answer == "lost" then return h end
  W.run()
  W.cut(may)                                                   -- the relay thinks that he is still there for a moment, so the answer is lost
  if answer ~= "none" then leaf.replyInvite(leaf.invites()[1].id, answer) leaf.update(0) end
  W.run(3)
  return h
end
a = askAndCut(false)
assert(a.state == "closed" and a.why == "declined")
a = askAndCut("none")
assert(a.state == "sent" and #leaf.invites() == 1)
leaf.replyInvite(leaf.invites()[1].id, true) W.run()
assert(a.state == "accepted" and may.room())
leaveAll()
a = askAndCut(true)
assert(a.state == "accepted" and a.room == may.room().room and may.room().stage == "battling")
leaveAll()
W.run(20)
may.before = function(msg) return msg.type ~= "invite" end     -- his line is dead already, but nobody knows it: the question never arrives
a = may.invite(id(leaf), "trade", {}, P("emerald")) W.run() may.before = nil
assert(a.state == "sending") W.cut(may) W.run(3)
assert(a.state == "closed" and may.state() == "online")

-- ------- chat: two start, others walk up to them
a = may.invite(id(leaf), "chat", {}, P("emerald")) W.run() leaf.replyInvite(leaf.invites()[1].id, true) W.run()
assert(may.room().intent == "chat" and row(wes, may).status == "chatting" and #row(wes, may).group.members == 2 and row(wes, may).group.leader == id(may))
W.send(may, { type = "game3_chat_line", text = "HI" }) W.run()
assert(types(leaf) == "game3_chat_line")
a = wes.invite(id(leaf), "chat", { join = true }, P("emerald")) W.run()
assert(a.state == "accepted" and #wes.room().players == 3 and wes.seat() == 2 and wes.room().stage == "battling" and #row(may, wes).group.members == 3)
W.send(wes, { type = "game3_chat_line", text = "ME TOO" }) W.run()
assert(types(may) == "game3_chat_line" and types(leaf) == "game3_chat_line" and types(wes) == "")
may.leaveRoom() W.run()
assert(#wes.room().players == 2 and wes.seat() == 2 and not row(leaf, may).group)
leaveAll()
a = wes.invite(id(leaf), "chat", { join = true }, P("emerald")) W.run()
assert(a.why == "no_room")

-- ------- groups: the leader says yes, then starts
local tom = W.player("TOM", P("ruby"))
tom.groupList("battle_multi", P("ruby")) W.run()
assert(#tom.groups("battle_multi") == 0)
may.openGroup("battle_multi", P("emerald", "g3_multi"), A("emerald", "MAY")) W.run(0.5)
assert(tom.groups("battle_multi")[1].leader == id(may) and tom.groups("battle_multi")[1].version == "emerald" and row(leaf, may).recruiting.max == 4)
for _, C in ipairs({ leaf, wes, tom }) do C.joinGroup(id(may), P("ruby", "g3_multi"), A("ruby", C.name)) W.run() end
assert(#may.group().pending == 3 and W.last(may, "group_request").name == "TOM")
may.startGroup() W.run()
assert(W.last(may, "join_error").reason == "group_below_min")
may.acceptGroup(id(tom), false) W.run()
assert(not tom.group() and W.last(tom, "group_closed").why == "declined")
tom.joinGroup(id(may), P("ruby", "g3_multi"), A("ruby", "TOM")) W.run()
for _, C in ipairs({ leaf, wes, tom }) do may.acceptGroup(id(C), true) W.run() end
assert(#may.group().members == 4 and may.group().members[4].seat == 3 and row(leaf, may).recruiting.joined == 4)
W.offline = wes W.cut(wes) W.run()
assert(#may.group().members == 3 and may.group().members[3].seat == 2)
W.offline = nil W.run(2)
assert(not wes.group() and wes.state() == "online", "who was away hears that he is out")
wes.joinGroup(id(may), P("emerald", "g3_multi"), A("emerald", "WES")) W.run() may.acceptGroup(id(wes), true) W.run()
may.startGroup() W.run(0.5)
assert(#wes.room().players == 4 and wes.seat() == 3 and tom.seat() == 2 and wes.room().origin == "group" and not may.group() and not tom.group())
assert(select(2, W.last(tom, "group_closed")) > select(2, W.last(tom, "match_start")), "first the room, then the end of the group")
assert(#tom.groups("battle_multi") == 0 and not row(leaf, may).recruiting)
leaveAll()
tom.joinGroup("00000000", P("ruby"), A("ruby")) W.run()
assert(W.last(tom, "join_error").reason == "group_not_found")
may.openGroup("record_corner", P("emerald"), A("emerald", "MAY")) W.run() leaf.joinGroup(id(may), P("firered"), A("firered", "LEAF")) W.run()
may.openGroup("trade", P("emerald"), A("emerald", "MAY")) W.run()
assert(not leaf.group() and may.group().activity == "trade", "one group per leader")
may.leaveGroup() W.run()
assert(not may.group() and not next(R.groups))

-- ------- a minigame: when its leader is gone, another seat goes on
may.openGroup("minigame_jump", P("emerald"), A("emerald", "MAY")) W.run()
for _, C in ipairs({ leaf, tom }) do C.joinGroup(id(may), P("firered"), A("firered", C.name)) W.run() may.acceptGroup(id(C), true) W.run() end
may.startGroup() W.run()
assert(may.room().leader == 0 and may.room().intent == "minigame" and #may.room().players == 3)
for _, C in ipairs({ may, leaf }) do W.send(C, { type = "game3_mg_state", epoch = 1, state = {} }) end W.run()
assert(types(leaf) == "game3_mg_state" and types(tom) == "game3_mg_state" and types(may) == "", "only the leader says how it goes")
W.offline = may W.cut(may) W.run(2)
assert(leaf.room().leader == 0) W.run(2)
local new = W.take(leaf)
assert(leaf.room().leader == 1 and new[#new].type == "game3_mg_leader" and new[#new].seat == 1 and new[#new].prev == 0 and new[#new].epoch == 2)
W.offline = nil W.run(5)
assert(may.room() and may.room().leader == 1 and types(may):find("game3_mg_leader"))
leaf.leaveRoom() W.run()
assert(tom.room().leader == 2 and #tom.room().players == 2)
leaveAll()

-- ------- the direct corner
local function queue(C, activity, extra) local o = { activity = activity, ruleset = "g3_link", auto = true, profile = P(version[C] or "leafgreen"), avatar = A(version[C] or "leafgreen", C.name), preview = { 25, 6 } } for k, v in pairs(extra or {}) do o[k] = v end C.queueDirect(o) W.run() end
wes.directList("trade", P("emerald"), A("emerald", "WES")) W.run()
queue(may, "trade")
W.run(0.5)
assert(may.direct().queued and wes.directEntries("trade")[1].kind == "player" and wes.directEntries("trade")[1].name == "MAY" and wes.directEntries("trade")[1].preview[2] == 6)
W.offline = may W.cut(may) W.run(0.5)
assert(#wes.directEntries("trade") == 0)
W.offline = nil W.run(2.5)
assert(#wes.directEntries("trade") == 1 and may.direct().queued)
queue(leaf, "trade")
assert(may.room() and may.room().room == leaf.room().room and may.seat() == 0 and may.room().origin == "direct" and may.room().stage == "battling" and not may.direct().queued)
W.run(0.5)
assert(#wes.directEntries("trade") == 0)
leaveAll()
-- Emerald without the national link does not trade with FireRed, but it does with Emerald
local plain = A("emerald", "MAY") plain.canLinkNationally = false
queue(may, "trade", { avatar = plain }) queue(leaf, "trade")
assert(may.direct().queued and leaf.direct().queued and not may.room())
wes.directList(nil) queue(wes, "trade")
assert(may.room().room == wes.room().room and not leaf.room(), "the first two that fit")
leaveAll() leaf.leaveDirect() W.run()
assert(leaf.direct().why == "left" and not R.byId[id(leaf)].queue)
-- own room with a PIN, somebody chooses it
queue(may, "battle_double", { auto = false, pin = "1234", profile = P("emerald", "g3_double"), ruleset = "g3_double" })
leaf.directList("battle_double", P("firered", "g3_double")) W.run()
local entry = leaf.directEntries("battle_double")[1]
assert(entry.kind == "room" and entry.locked and entry.players == 1 and entry.room == may.direct().hosting and entry.version == "emerald")
queue(wes, "battle_double", { profile = P("emerald", "g3_double") })
assert(not wes.room(), "a PIN keeps the queue out")
local join = leaf.joinRoom(entry.room, "player", P("firered", "g3_double"), "9999") W.run()
assert(join.reason == "bad_pin")
join = leaf.joinRoom(entry.room, "player", P("firered", "g3_double"), "1234") W.run()
assert(not join.reason and leaf.room().stage == "battling" and leaf.room().locked)
leaveAll()
-- two friends who both set the same PIN meet; another PIN or another activity does not
local function pin(C, number, activity) queue(C, activity or "battle_single", { auto = false, pin = number, profile = P(version[C], "g3_single") }) end
pin(may, "1234") pin(wes, "4321") assert(may.room().room ~= wes.room().room)
pin(leaf, "1234", "battle_double") assert(#leaf.room().players == 1)
pin(leaf, "1234") assert(leaf.room().room == may.room().room and leaf.seat() == 1 and may.room().stage == "battling" and leaf.direct().why == "paired" and wes.room().stage == "waiting")
leaveAll()
pin(may, "1234") for i = 1, 6 do pin(leaf, "000" .. i) end pin(leaf, "1234") assert(#may.room().players == 1, "trying all numbers does not help")
leaveAll()
-- after a new host the client asks for the direct corner twice; the second time may not take him out of the room of the first
queue(may, "trade") queue(wes, "trade")
local room = may.room().room
queue(may, "trade") W.run(1)
assert(may.room().room == room and wes.room().room == room and #wes.room().players == 2)
leaveAll() may.leaveDirect() W.run()
-- Emerald and Ruby share one cable, FireRed is not on it
local ruby = W.player("RUBY", P("ruby")) version[ruby] = "ruby"
local cable = A("ruby", "RUBY") cable.canLinkNationally = false
queue(ruby, "trade", { avatar = cable }) queue(leaf, "trade")
assert(not leaf.room() and not ruby.room())
queue(may, "trade", { avatar = plain })
assert(may.room() and may.room().room == ruby.room().room and not leaf.room())
leaveAll() leaf.leaveDirect() ruby.disconnect() W.kill(ruby) W.run()
-- he left a room while his line was cut and nothing of it was confirmed: our app says it once more when he is back
queue(may, "trade") queue(wes, "trade") room = may.room().room
W.offline = may W.cut(may) may.leaveRoom() W.offline = nil W.run(2.5)
assert(may.state() == "online" and not may.room() and #wes.room().players == 2, "the relay cannot know")
may.sendRaw({ type = "room_leave", room = "r0000000000000000" }) W.run() assert(#wes.room().players == 2)
may.sendRaw({ type = "room_leave", room = room }) W.run() assert(#wes.room().players == 1)
leaveAll()
-- an own room without a PIN takes the first of the queue
queue(wes, "battle_double", { profile = P("emerald", "g3_double") })
queue(may, "battle_double", { auto = false, profile = P("emerald", "g3_double") })
assert(may.room() and wes.room() and wes.seat() == 1 and wes.direct().why == "paired")
leaveAll()
-- cancel while hosting: the client only sends direct_leave
queue(may, "record_corner", { auto = false })
assert(may.room().stage == "waiting")
may.leaveDirect() W.run()
assert(not may.room() and not next(R.rooms) and may.direct().why == "left")
-- somebody in the queue is invited for just this
queue(may, "battle_single", { profile = P("emerald", "g3_single") })
a = wes.invite(id(may), "battle_single", { ruleset = "g3_single" }, P("emerald", "g3_single")) W.run()
assert(a.state == "accepted" and wes.seat() == 0 and may.seat() == 1 and not may.direct().queued)
leaveAll()
-- four for a multi battle
for i, C in ipairs({ may, leaf, wes, tom }) do assert(not may.room()) queue(C, "battle_multi", { profile = P(i == 4 and "leafgreen" or version[C], "g3_multi") }) end
assert(#may.room().players == 4 and tom.seat() == 3 and #tom.room().players == 4)
leaveAll()

-- ------- a relay that starts again: everybody comes back by himself
may.joinPlaza("union", P("emerald"), A("emerald", "MAY"), 40, { xgen = 1 }) queue(wes, "trade") W.run()
R = W.start()
W.run(3)
assert(may.state() == "online" and #may.plaza().members == 3 and #R:players() == 4 and wes.direct().queued)
may.leavePlaza("union") W.run()
assert(#leaf.plaza().members == 2)

-- ------- 41 people in the Union Room: a second one opens; a place that is free is used again
R = W.start({ maxPlayers = 60 })
W.run(3)
for i = 1, 40 do
  local C = W.player("P" .. i, P("ruby"))
  C.joinPlaza("union", P("ruby"), A("ruby", "P" .. i), 40, { xgen = 1 }) W.run()
end
local count = {}
for _, plaza in ipairs(R.plazas) do count[#count + 1] = plaza.count end
assert(count[1] == 40 and count[2] == 2 and #W.clients[#W.clients].plaza().members == 2 and W.clients[#W.clients].plaza().instance == 2)
local full = R.plazas[1].members[5]
for _, C in ipairs(W.clients) do if C.you().id == full.id then C.leavePlaza("union") end end W.run()
local newer = W.player("NEW", P("ruby")) newer.joinPlaza("union", P("ruby"), A("ruby", "NEW"), 40, { xgen = 1 }) W.run()
assert(newer.plaza().instance == 1 and newer.plaza().you == 5 and #newer.plaza().members == 40)
newer.joinPlaza("union", P("ruby"), { name = "NEW", version = "red" }, 40, { xgen = 1 }) W.run()
assert(W.last(newer, "join_error").reason == "bad_avatar")
W.finish("relay social")
