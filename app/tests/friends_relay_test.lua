-- Tests of the relay: friends in the world and their questions (src/relay/Here.lua). From the project root: luajit app/tests/friends_relay_test.lua
package.path = "app/tests/?.lua;" .. package.path
local W = require("relay_world")
local Json, Step = require("src.link.Json"), require("src.relay.Step")
local R = W.start()
local P = W.profile
local may, leaf, wes = W.player("MAY", P("emerald")), W.player("LEAF", P("ruby")), W.player("WES", P("emerald"))
local all = { may, leaf, wes }
local function id(C) return C.you().id end
local function here(map, x, more)
  local s = { type = "e3d_here", map = map, w = 40, h = 20, x = x or 5, y = 5, z = 3, face = "down", go = "walk", game = "emerald" }
  for k, v in pairs(more or {}) do s[k] = v end
  return s
end
local function say(C, msg) C.link.t:send(msg) end
local function heard(C) W.run(.05) local out = {} for _, m in ipairs(C.seen) do if m.type:sub(1, 4) == "e3d_" then out[#out + 1] = m end end C.seen = {} return out end
local function hush() W.run(3) for _, C in ipairs(all) do C.seen = {} end end
local function nothing(C, what) local got = heard(C) assert(#got == 0, what .. ": " .. Json.encode(got)) end
local function one(C, kind, from) local got = heard(C) assert(#got == 1 and got[1].type == kind and got[1].id == (from and id(from)), kind .. ": " .. Json.encode(got)) return got[1] end

-- ------- a step: every field is checked, on both sides of the line
assert(Step.read(here("H_A_1", 5, { n = 16, mon = 25, form = 2, shiny = true, girl = true, hop = true, busy = "battle" })).mon == 25)
for _, bad in ipairs({ { map = "a b" }, { map = "H_" .. ("X"):rep(60) }, { map = 5 }, { map = "../x" }, { w = 0 }, { w = 5000 }, { h = "9" }, { x = 1e9 }, { x = -40 }, { y = .5 }, { y = 0 / 0 }, { x = 1 / 0 }, { face = "north" }, { face = {} }, { go = "fly" }, { game = "doom" }, { game = false } }) do
  assert(not Step.read(here("H_A", 5, bad)), Json.encode(bad))
end
local soft = Step.read(here("H_A", 5, { n = 0, z = 99, mon = -3, form = 1000, shiny = "yes", girl = 1, hop = "x", busy = "asleep", name = "X", evil = {} }))
assert(soft.z == 3 and not (soft.n or soft.mon or soft.form or soft.shiny or soft.girl or soft.hop or soft.busy or soft.name or soft.evil), "what is not needed falls away")
local many = {} for i = 1, 50 do many[i] = "H_M" .. i end
local n = 0 for _ in pairs(Step.around(many)) do n = n + 1 end assert(n == 6) assert(not next(Step.around({ 1, {}, "a b" })) and not next(Step.around("x")))

-- ------- who sees whom
hush()
say(may, here("H_A")) nothing(may, "alone") nothing(leaf, "leaf is not in the world")
say(leaf, here("H_A", 7, { game = "ruby", name = "EVIL", id = "zz" }))
local m = one(may, "e3d_here", leaf) assert(m.x == 7 and m.name == "LEAF" and m.game == "ruby", "the name is the one of the relay")
m = one(leaf, "e3d_here", may) assert(m.x == 5 and m.name == "MAY", "the newcomer hears at once who is there")
say(wes, here("H_B")) nothing(may, "another map") nothing(leaf, "another map") nothing(wes, "another map")
say(wes, here("H_B", 1, { around = { "H_A", "H_C" } })) assert(#heard(wes) == 2) assert(one(may, "e3d_here", wes).map == "H_B", "the map beside his") one(leaf, "e3d_here", wes)
say(may, here("H_A", 6, { n = 16 })) assert(one(wes, "e3d_here", may).n == 16) one(leaf, "e3d_here", may) nothing(may, "never his own steps")
say(wes, here("H_C", 1, { around = { "H_B" } })) m = one(may, "e3d_here", wes) assert(m.map == nil, "gone") one(leaf, "e3d_here", wes) assert(#heard(wes) == 2)
say(wes, here("H_A", 1)) assert(#heard(wes) == 2) one(may, "e3d_here", wes) one(leaf, "e3d_here", wes)
say(wes, { type = "e3d_here" }) one(may, "e3d_here", wes) one(leaf, "e3d_here", wes) say(wes, { type = "e3d_here" }) nothing(may, "gone once")
for _, bad in ipairs({ { map = 7 }, { map = "H_A" }, here("H_A", 1e300) }) do bad.type = "e3d_here" say(wes, bad) end nothing(may, "wrong lines")

-- ------- too fast: at most 12 a second go on, and the last one always arrives
hush()
local got, last = 0, 0
for i = 1, 200 do
  say(leaf, here("H_A", i % 40, { game = "ruby" })) W.run(.01)
  for _, s in ipairs(heard(may)) do got, last = got + 1, s.x end
end
W.run(1) for _, s in ipairs(heard(may)) do got, last = got + 1, s.x end
local seconds = 200 * .1 + 1
assert(got <= seconds * 12 + 6 and got > seconds * 9, got .. " steps in " .. seconds .. " s") assert(last == 0, "the last one: " .. last)

-- ------- the line is cut: gone at once, and back again
hush() W.offline = leaf W.cut(leaf) m = one(may, "e3d_here", leaf) assert(m.map == nil)
W.offline = nil W.run(6) assert(leaf.state() == "online") nothing(may, "he has to say where he is")
say(leaf, here("H_A", 9, { game = "ruby" })) assert(one(may, "e3d_here", leaf).x == 9) assert(#heard(leaf) == 1)
W.kill(wes) hush()

-- ------- do you want to trade?
all = { may, leaf }
local function ask(a, b, what) say(a, { type = "e3d_ask", to = id(b), what = what or "trade" }) end
ask(may, leaf) assert(one(leaf, "e3d_ask", may).what == "trade") nothing(may, "wait")
say(leaf, { type = "e3d_answer", to = id(may), why = "no" }) assert(one(may, "e3d_answer", leaf).why == "no") nothing(leaf, "done")
say(leaf, { type = "e3d_answer", to = id(may), yes = true }) nothing(may, "answers once")
hush() ask(may, leaf, "battle") heard(leaf) say(leaf, { type = "e3d_answer", to = id(may), yes = true })
local a, b = one(may, "e3d_answer", leaf), one(leaf, "e3d_answer", may)
assert(a.pin == b.pin and a.pin:match("^%d%d%d%d$") and a.what == "battle" and b.what == "battle" and not a.why, "the same number for both")
say(may, { type = "e3d_off" }) one(leaf, "e3d_off", may) say(leaf, { type = "e3d_off" }) nothing(may, "it is over already")
-- both at the same time: that is a yes; another question: the first one stays
hush() ask(may, leaf) heard(leaf) ask(leaf, may) a, b = one(may, "e3d_answer", leaf), one(leaf, "e3d_answer", may) assert(a.pin == b.pin and a.pin)
hush() ask(may, leaf) heard(leaf) ask(leaf, may, "battle") assert(one(leaf, "e3d_answer", may).why == "asks") say(leaf, { type = "e3d_answer", to = id(may), yes = true }) assert(one(may, "e3d_answer", leaf).what == "trade")
-- nobody answers, he does not want to any more, he goes away, he leaves the map
hush() ask(may, leaf) heard(leaf) W.run(19) nothing(may, "still time") W.run(3) assert(one(may, "e3d_answer", leaf).why == "late") one(leaf, "e3d_off", may) say(leaf, { type = "e3d_answer", to = id(may), yes = true }) nothing(may, "too late")
hush() ask(may, leaf) heard(leaf) say(may, { type = "e3d_off" }) one(leaf, "e3d_off", may)
hush() ask(may, leaf) heard(leaf) say(leaf, { type = "e3d_here" }) got = heard(may) assert(#got == 2 and got[1].type == "e3d_here" and got[2].why == "gone")
ask(may, leaf) assert(one(may, "e3d_answer", leaf).why == "gone", "not in sight")
say(leaf, here("H_A")) hush() ask(may, leaf) heard(leaf) W.offline = leaf W.cut(leaf) got = heard(may) assert(got[#got].why == "gone")
W.offline = nil W.run(6) say(leaf, here("H_A")) hush()
-- not with everybody, and not all the time
wes = W.player("WES", P("emerald")) all = { may, leaf, wes } say(wes, here("H_A")) hush()
ask(may, leaf) heard(leaf) ask(wes, leaf) assert(one(wes, "e3d_answer", leaf).why == "busy", "one question at a time") 
ask(leaf, wes) one(wes, "e3d_ask", leaf) say(leaf, { type = "e3d_answer", to = id(may), yes = true }) assert(one(leaf, "e3d_answer", may).pin and one(may, "e3d_answer", leaf).pin) one(wes, "e3d_off", leaf)
for _, bad in ipairs({ { to = id(leaf) }, { to = id(leaf), what = "money" }, { to = {}, what = "trade" }, { to = id(may), what = {} } }) do bad.type = "e3d_ask" say(wes, bad) end W.run(1)
hush() W.run(12) heard(may) n = 0
for _ = 1, 40 do ask(may, wes) say(may, { type = "e3d_off" }) end
for _, q in ipairs(heard(wes)) do if q.type == "e3d_ask" then n = n + 1 end end assert(n == 4, n .. " questions")
hush() W.run(12) wes.createRoom({ intent = "battle", profile = P("emerald") }) hush() ask(may, wes) assert(one(may, "e3d_answer", wes).why == "busy", "he sits in a room") wes.leaveRoom() hush()
-- the numbers are never the number of an open room
W.run(12) hush() local pins = {} R.random = function(k) pins[#pins + 1] = true return #pins <= 3 and 7 or 8 end
wes.queueDirect({ activity = "trade", profile = P("emerald"), avatar = W.avatar("emerald"), pin = "0007", auto = false }) W.run(.2)
ask(may, leaf) heard(leaf) say(leaf, { type = "e3d_answer", to = id(may), yes = true }) assert(one(may, "e3d_answer", leaf).pin == "0008") one(leaf, "e3d_answer", may)

-- ------- with that number both really get into one room, through the engine's own client
wes.leaveDirect() R.random = function(k) return math.random(0, k - 1) end hush()
W.run(12) ask(may, leaf) heard(leaf) say(leaf, { type = "e3d_answer", to = id(may), yes = true })
local pin = one(may, "e3d_answer", leaf).pin
for _, C in ipairs({ may, leaf }) do C.queueDirect({ activity = "trade", profile = P(C == may and "emerald" or "ruby"), avatar = W.avatar(C == may and "emerald" or "ruby"), pin = pin, auto = false }) W.run(.2) end
assert(may.room() and leaf.room() and may.room().id == leaf.room().id and #may.room().players == 2, "together")
say(may, { type = "e3d_here" }) say(leaf, { type = "e3d_here" }) W.run(.2) assert(may.room() and leaf.room(), "leaving the world does not touch the room")

-- ------- nothing stays
for _, C in ipairs({ may, leaf, wes }) do W.kill(C) end W.run(200)
assert(#R.people == 0) collectgarbage()
W.finish("friends relay")
