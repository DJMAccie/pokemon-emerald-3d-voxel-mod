-- Tests of the relay: battles and trades between generations, with the engine's own Union Room code (after its test
-- tests/engine/union_room_relay_test.lua). From the project root: luajit app/tests/relay_xgen_test.lua
package.path = "app/tests/?.lua;" .. package.path
local W = require("relay_world")
local Room = require("src.online.union.Room")
local R = W.start()
local FP = { red = "1111111111111111", gold = "3333333333333333", crystal = "4444444444444444", emerald = "6666666666666666", ruby = "7777777777777777", yellow = "1111111111111111" }

local function enter(version, name)
  local C = W.player(name, W.profile(version))
  local room = Room.new({ client = C })
  local profile = W.profile(version, nil, FP[version])
  room:join({ version = version, name = name, trainerId = 11, gender = 0, profile = profile, vanillaFingerprint = FP[version], gameplayMods = false })
  room.C = C
  return room
end
local rooms = {}
local function run(seconds) for _ = 1, math.ceil((seconds or 0.3) / 0.05) do W.run(0.05) for _, r in ipairs(rooms) do r:poll() if r:prep() then r:prep():poll() end end end end
for i, who in ipairs({ { "red", "RED" }, { "emerald", "MAY" }, { "gold", "GOLD" }, { "ruby", "TOM" }, { "yellow", "ASH" }, { "crystal", "KRIS" } }) do rooms[i] = enter(who[1], who[2]) run() end
local red, may, gold, tom, ash, kris = unpack(rooms)
assert(#red:members() == 5 and not red:error() and red:self().gen == 1)
local seen = {}
for _, p in ipairs(red:members()) do seen[p.name] = p end
assert(seen.MAY.gen == 3 and seen.GOLD.gen == 2 and not seen.MAY.legacy and seen.MAY.caps.gens["3"][1].version == "emerald")

local function meet(a, b, activity)                            -- a asks, b says yes; both in the prep, with rules
  local h = a:invite(b:self().id, activity) run()
  assert(#b:incoming() == 1, "the invite arrives")
  b:reply(b:incoming()[1].id, true) run()
  assert(h.state == "accepted" and a:xgRoom() and b:xgRoom(), h.why)
  return a:prep(), b:prep(), R.rooms[a:xgRoom().room]
end
local function status(of) for _, p in ipairs(tom:members()) do if p.id == of:self().id then return p.status end end end
local function gone(...) for _, r in ipairs({ ... }) do assert(not r.C.room(), "out of the room") assert(r:self(), "still in the Union Room") end end
local D1, D2, D3 = "00000000000000a1", "00000000000000b2", "00000000000000c3"

-- ------- a battle: generation 1 against 3 plays by the rules of generation 1
local pa, pb, room = meet(red, may, "xg_battle")
assert(pa.rules.ruleset == "g3u" and pa.rules.dexMax == 151 and pa.rules.moveMax == 165 and pa.rev == 1 and status(red) == "battling")
pa:ready(D1) run()
assert(pa.state ~= "go")
pa:roster(3, D1) run()
assert(pb.peer.roster.size == 3 and pa.mine.roster.size == 3)
W.offline = may.C W.cut(may.C) run() W.offline = nil run(2)      -- the snapshot may not mix up who has what
assert(pb.peer.roster.size == 3 and pb.mine.roster == nil and pb.rev == pa.rev)
pb:roster(2, D2) run()
assert(pa.size == 2 and pb.size == 2 and pa.rev == pb.rev)
pa:sizeRequest(1) run() pb:sizeRequest(1) run()
assert(pa.size == 1)
pb:sizeRequest(6) run()
assert(pa.size == 2)
pa:ready(D1) run()
pb:roster(2, D3) run()
assert(not pa.mine.ready and not pb.peer.ready, "a change takes back the yes")
pa:ready(D1) pb:ready(D3) run()
assert(pa.state == "go" and pb.state == "go" and pa.go.size == 2 and pa.go.seed == pb.go.seed and pa.go.seed > 0 and pa.go.match == room.match)
assert(room.stage == "battling" and red.C.room().engine == 3 and red.C.room().stage == "battling")
local function inner(r) local out = {} for _, m in ipairs(W.take(r.C)) do out[#out + 1] = m.type end return table.concat(out, " ") end
W.send(red.C, { type = "g3u_table", rows = {} }) W.send(may.C, { type = "g3u_table", rows = {} }) W.send(red.C, { type = "g3u_action", turn = 1, kind = "move", slot = 1 })
W.send(red.C, { type = "trade_confirm", digest = D1 }) W.send(red.C, { type = "xg_cancel", why = "x" }) W.run()
assert(inner(may) == "g3u_table g3u_action" and inner(red) == "", "only the lower generation sends the table")
-- red is done and leaves; may still sees the last turn
W.send(red.C, { type = "g3u_bye", reason = "over" }) red.C.report("win") red.C.leaveRoom() run()
assert(may.C.room() and #may.C.room().players == 2 and may.C.room().players[1].online == false and inner(may) == "g3u_bye")
may.C.report("lose") run()
assert(not may.C.room() and W.last(may.C, "room_closed").reason == "left")
gone(red, may)
assert(status(red) == "idle" and status(may) == "idle" and not next(R.rooms))
-- he only walks away: the other one hears it at once
pa, pb, room = meet(gold, tom, "xg_battle")
assert(pa.rules.dexMax == 251)
pa:counter(1) run()
assert(pb.rules.dexMax == 151 and pb.rules.moveGen == 1, "by the rules of generation 1, on request")
pa:roster(1, D1) run() pb:roster(1, D2) run() pa:ready(D1) pb:ready(D2) run()
assert(pb.state == "go" and pb.go.moveGen == 1)
gold.C.leaveRoom() run()
gone(gold, tom)
-- the same generation: its own battle; different data of generation 2 is refused
pa, pb, room = meet(red, ash, "xg_battle")
assert(pa.rules.ruleset == "native" and pa.rules.gen == 1)
pa:roster(1, D1) run() pb:roster(1, D2) run() pa:ready(D1) pb:ready(D2) run()
assert(red.C.room().engine == 1 and pa.go.gen == 1)
W.send(red.C, { type = "party", mons = {} }) W.send(red.C, { type = "g3u_hash", turn = 1 }) W.run()
assert(inner(ash) == "party")
red.C.leaveRoom() run()
gone(red, ash)
pa, pb = meet(gold, kris, "xg_battle")
assert(pa.blocked == "fingerprint" and pb.blocked == "fingerprint")
pa:cancel("back") run()
gone(gold, kris)
-- time: nobody comes back within two minutes
pa, pb = meet(red, may, "xg_battle")
W.offline = red.C W.cut(red.C) run(123)
assert(not may.C.room() and W.last(may.C, "room_closed").reason == "left")
W.offline = nil run(16)
assert(red.C.state() == "online" and red:self(), "he says hello again and is back in the Union Room")

-- ------- a trade: two rounds, the ledger, a refusal
pa, pb, room = meet(gold, red, "xg_trade")
assert(pa.rules.mode == "trade" and status(gold) == "trading")
pa:ready(D1) run()
pa:offer({ v = 1, source = { personality = 4294967295, list = { 1, 2 } } }, D1) run()
assert(pb.peer.offer.payload.source.personality == 4294967295 and pb.peer.offer.payload.source.list[2] == 2)
pb:offer({ v = 1 }, D2) run()
pa:ready(D3) pb:ready(D1) run()
assert(pa.state ~= "go" and pa.invalidated, "two different digests: both look again")
pa:ready(D3) pb:ready(D3) run()
assert(pa.state == "go" and pb.state == "go" and room.stage == "trading")
local id = room.id
W.send(gold.C, { type = "trade_confirm", digest = D1 }) W.run()
assert(not room.round[0], "only the digest of the offers")
W.send(gold.C, { type = "trade_confirm", digest = D3 }) W.run()
assert(W.outcome(id, D3) == "open")
W.send(red.C, { type = "trade_confirm", digest = D3 }) run()
assert(W.outcome(id, D3) == "commit" and pa.round == 1 and pb.round == 1 and room.stage == "prep" and not pa.mine.offer)
pa:offer({ v = 1 }, D1) run() pb:offer({ v = 1 }, D2) run() pa:ready(D2) pb:ready(D2) run()
W.send(gold.C, { type = "trade_confirm", digest = D2 }) run(29)
assert(room.round[0])
run(2)
assert(pa.round == 2 and W.outcome(id, D2) == "open", "timeout; both still sit there")
red.C.leaveRoom() run()
assert(W.outcome(id, D2) == "abort" and W.outcome(id, D3) == "commit" and pa.state == "closed" and pa.closed.why == "left")
gone(red, gold)
pa, pb = meet(gold, may, "xg_trade")
pa:cancel("refused:personality_unrepresentable") run()
assert(pb.closed.why == "cancel" and pb.closed.detail == "refused:personality_unrepresentable" and pb.closed.seat == 0)
gone(gold, may)
-- nothing happens for 15 minutes
pa, pb = meet(gold, may, "xg_trade")
run(905)
assert(pb.closed.why == "idle")
gone(gold, may)
assert(not next(R.rooms))
-- he asks and his line breaks; the other one says yes and goes away again: he hears no "yes" for a room that is gone
do
  local h = gold:invite(may:self().id, "xg_trade") run()
  W.offline = gold.C W.cut(gold.C) run()
  may:reply(may:incoming()[1].id, true) run()
  may.C.leaveRoom() run()
  W.offline = nil run(3)
  assert(h.state == "closed" and h.why == "target_left" and gold.C.state() == "online")
  gone(gold, may)
end
-- the ones who cannot meet
may:leave() run()
local h = red.C.invite(may.C.you().id, "xg_trade", {}, W.profile("red")) run()
assert(h.why == "not_plaza")
W.finish("relay xgen")
