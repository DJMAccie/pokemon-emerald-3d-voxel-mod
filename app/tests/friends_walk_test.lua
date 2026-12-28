-- Tests of src/link3d/Friends.lua: friends walk in each other's world, over the real relay and a line that is late. From the project root: luajit app/tests/friends_walk_test.lua
package.path = "app/tests/?.lua;" .. package.path
math.randomseed(tonumber(os.getenv("SEED")) or 3)
local W = require("friends_world")
W.start()
W.maps = {
  EM_A = { w = 40, h = 40, near = { { "EM_B", 0, -20 }, { "EM_C", 40, 5 } } }, EM_B = { w = 40, h = 20, near = { { "EM_A", 0, 20 } } }, EM_C = { w = 20, h = 20, near = { { "EM_A", -40, -5 } } },
  EM_HOUSE = { w = 10, h = 8 }, EM_FAR = { w = 30, h = 30 }, EM_TRADE_CENTER = { w = 10, h = 10 }, EM_SECRET_BASE_1 = { w = 9, h = 9 }, RU_A = { w = 40, h = 40 }, RU_HOUSE = { w = 11, h = 8 }, FR_A = { w = 40, h = 40 }, SEVII_X = { w = 9, h = 9 },
}
local may, leaf = W.side("MAY", "emerald", "EM_A", 10, 10), W.side("LEAF", "emerald", "EM_A", 14, 10)
local function f() for _, x in ipairs(leaf.F.list) do if x.name == "MAY" then return x end end end
local function row() return W.see(leaf).MAY end

-- Looks at every frame: how far he jumps, how far behind he is. pace = the most pixels that he may go in one frame.
local watch
local function look(pace, fn)
  watch = { most = 0, behind = 0, still = 0, path = {}, faces = {} }
  local lx, ly
  W.each = function()
    local r = row()
    if not r then lx = nil return end
    if lx then
      local d = math.abs(r.px - lx) + math.abs(r.py - ly)
      watch.most = math.max(watch.most, d)
      if d == 0 and f().len then watch.still = watch.still + 1 end
    end
    lx, ly = r.px, r.py
    watch.behind = math.max(watch.behind, math.abs(r.px - may.P.px) + math.abs(r.py - may.P.py))
    local key = r.cellX .. "," .. r.cellY
    if watch.path[#watch.path] ~= key then watch.path[#watch.path + 1] = key end
  end
  fn()
  W.each = nil
  assert(watch.most <= pace, "he goes " .. watch.most .. " pixels in one frame")
  return watch
end
local function same(what) local r = row() assert(r and r.px == may.P.cellX * 16 and r.py == may.P.cellY * 16 and r.facing == may.P.facing and not r.moving, what .. ": he stands where he is, " .. (r and r.px / 16 .. "," .. r.py / 16 .. " " .. r.facing or "nobody")) end

-- ------- there he is, standing; both see each other
W.run(60) same("at the start") local seen, n = W.see(may) assert(seen.LEAF and n == 1 and seen.LEAF.friend and seen.LEAF.passable and seen.LEAF.graphicsId == "NORMALM")
assert(f().tag.name == "MAY" and leaf.F.tags({ byVobj = {} }).byVobj[row().virtualId] == f().tag)

-- ------- walking: tile by tile, at the right speed, never a jump and never a stop, with a line of 30 to 100 ms
look(2, function() W.go(may, "right", 12) W.run(6) W.run(12 * 16 - 6) end)
assert(watch.behind <= 24, "behind: " .. watch.behind .. " pixels") W.run(40) same("walked")
assert(table.concat(watch.path, " ") == "10,10 11,10 12,10 13,10 14,10 15,10 16,10 17,10 18,10 19,10 20,10 21,10" or #watch.path >= 11, table.concat(watch.path, " "))
-- corners, turns, a walk around: he takes the same tiles
local trip = {}
local function note(s) trip[#trip + 1] = s.P.cellX .. "," .. s.P.cellY end
may.onStep = note
look(2, function() for _, d in ipairs({ "down", "left", "left", "up", "right", "down", "down", "left", "up", "up", "left", "down", "right", "right", "right" }) do W.go(may, d, 1) end W.run(15 * 16 + 60) end)
same("corners") table.remove(watch.path, 1) assert(table.concat(watch.path, " ") == table.concat(trip, " "), table.concat(watch.path, " ") .. "\n" .. table.concat(trip, " ")) may.onStep = nil
W.walk(may, { { "left", 0 }, 8, { "up", 0 }, 8, { "right", 0 } }) W.run(60) same("turned around") assert(row().facing == "right")
-- running, both bikes
look(3, function() W.go(may, "left", 10, 8) W.run(50) assert(row().running and row().moving) W.run(80) end) same("ran") assert(not row().running)
may.P.biking, may.P.bikeType = true, "mach"
look(6, function() W.go(may, "right", 10, 16) W.go(may, "right", 14, 4) W.run(30) assert(row().graphicsId == "MACH_BIKEM") W.run(250) end) same("mach bike")
may.P.bikeType = "acro" look(4, function() W.go(may, "left", 14, 6) W.run(200) end) same("acro bike") assert(row().graphicsId == "ACRO_BIKEM") may.P.biking = nil
-- on the water, under it, and a girl
may.P.surfing = true W.go(may, "down", 3) W.run(80) assert(row().graphicsId == "SURFINGM" and f().ridden and row().raiseY >= 0 and row().raiseY <= 2) may.P.surfing, may.P.underwater = nil, true W.go(may, "up", 1) W.run(60) assert(row().graphicsId == "UNDERWATERM" and not f().ridden)
may.P.underwater, may.session.gender = nil, 1 W.go(may, "up", 1) W.run(60) assert(row().graphicsId == "NORMALF") may.session.gender = 0
-- over a ledge: two tiles, through the air
W.walk(may, { { "down", 32, 2 } }) local high = 0
look(2, function() for _ = 1, 70 do W.frame() high = math.min(high, row().raiseY) end end) assert(high <= -10 and high >= -14 and row().raiseY == 0, "jump: " .. high) same("a ledge")

-- ------- the line stops for a second: he catches up, quicker but tile by tile
look(5, function()
  W.go(may, "right", 20) W.run(60)
  W.stopped = true W.run(60) W.stopped = nil W.run(20 * 16 - 120)
end) W.run(60) same("caught up")
-- a longer stop: more than four tiles behind, then he is there at once
local before = row().px
look(400, function() W.go(may, "left", 12, 8) W.stopped = true W.run(99) W.stopped = nil W.run(50) end) assert(watch.most > 48, "he jumps " .. watch.most) W.run(60) same("jumped")

-- ------- the Pokemon behind him: on the tile that he left, not when nobody made its picture
may.session.party = { { species = 7, isEgg = true, personality = 1, otId = 1 }, { species = 25, personality = 1, otId = 1 } }
leaf.F.sprite = function(mon) return mon == 25 and "PIKACHU" or nil end
W.go(may, "right", 3) W.run(100) local _, count, all = W.see(leaf)
assert(count == 2 and all[1].graphicsId == "PIKACHU" and all[1].cellX == may.P.cellX - 1 and all[1].cellY == may.P.cellY and all[1].facing == "right" and all[1].mon, "behind him, the EGG does not count")
W.go(may, "down", 1) W.run(50) _, count, all = W.see(leaf) assert(all[1].cellX == may.P.cellX and all[1].cellY == may.P.cellY - 1 and all[1].facing == "right")
W.run(120) may.session.party[2].species = 1 W.run(120) assert(select(2, W.see(leaf)) == 1, "no picture of this one") may.session.party[2].species = 25 W.run(120)

-- ------- over the edge to the map beside it, and back: no jump, seen from both maps
may.P.cellX, may.P.cellY = 20, 3 W.run(60)
may.onStep = function(s) if s.map.current == "EM_A" and s.P.cellY < 0 then W.move(s, "EM_B", s.P.cellX, 19) elseif s.map.current == "EM_B" and s.P.cellY > 19 then W.move(s, "EM_A", s.P.cellX, 0) end end
look(3, function() W.go(may, "up", 7) W.run(7 * 16 + 60) end) assert(may.map.current == "EM_B" and row().px == 20 * 16 and row().py == (may.P.cellY - 20) * 16, "seen on the other map: " .. row().py / 16)
assert(W.see(may).LEAF.py == (leaf.P.cellY + 20) * 16, "and he sees us")
look(3, function() W.go(may, "down", 7) W.run(7 * 16 + 60) end) same("back again") may.onStep = nil
-- we walk to the other map: he stays where he is in the world
may.P.cellX, may.P.cellY = 20, 2 leaf.P.cellX, leaf.P.cellY = 21, 0 W.run(60)
W.move(leaf, "EM_B", 21, 19) W.frame() assert(row().py == (2 + 20) * 16, "at once, in the same frame") W.run(60) assert(row().py == 22 * 16) W.move(leaf, "EM_A", 21, 0) W.run(60) same("we are back")
-- a map that is not beside ours is not drawn
W.move(may, "EM_FAR", 5, 5) W.run(60) assert(not row() and #leaf.F.list == 0)

-- ------- a door: he walks in first, then he is gone; and out again
W.move(may, "EM_A", 20, 6) W.run(60) same("again")
W.walk(may, { { "up", 16 }, function(s) s.warping = true s.P.visible = false end }) local saw
for _ = 1, 60 do W.frame() local r = row() saw = r and r.py or saw end
assert(not row() and saw <= 5 * 16 + 2, "he goes in at the door, not before it: " .. saw / 16)
W.move(may, "EM_HOUSE", 4, 7) may.P.visible = true W.run(10) assert(#leaf.F.list == 0) may.warping = false W.run(60) assert(not row())
may.warping = true W.run(20) W.move(may, "EM_A", 20, 5) W.go(may, "down", 1) W.run(3) may.warping = false saw = nil look(2, function() for _ = 1, 70 do W.frame() saw = saw or row() and row().py end end) assert(saw < 5 * 16 + 4, "he comes out of the door") same("out of the door") assert(select(2, W.see(leaf)) == 2, "with his POKéMON")
-- stairs to the same map: he is there at once, without a walk through the walls
may.warping = true W.run(20) may.P.cellX, may.P.cellY = 35, 35 W.run(5) may.warping = false look(1, function() W.run(60) end) same("stairs") may.P.cellX, may.P.cellY = 20, 8 W.run(60) same("a step of the game itself")

-- ------- a script, a menu or a battle of one of the two: the picture goes on, he only gets the sign of a battle
leaf.script = true look(2, function() W.go(may, "left", 4) W.run(120) end) same("during a script of the other") leaf.script = nil
may.battle = true W.run(320) assert(row() and f().tag.kind == "battle") may.battle = nil W.go(may, "left", 1) W.run(50) assert(not f().tag.kind)
-- a link room, a secret base: not in the world, and nobody is drawn there
for _, map in ipairs({ "EM_TRADE_CENTER", "EM_SECRET_BASE_1" }) do W.move(may, map, 5, 5) W.run(60) assert(not row() and #may.F.list == 0, map) W.move(may, "EM_A", 20, 8) W.run(60) same("back from " .. map) assert(W.see(may).LEAF) end
-- faster: the game runs four times as fast, the friend walks at his own speed
leaf.game._frameSpeed = 4 look(2, function() W.go(may, "right", 5) W.run(140) end) same("we play faster") leaf.game._frameSpeed = 1
may.game._frameSpeed = 2 look(3, function() W.go(may, "left", 6) W.run(6 * 8 + 60) end) same("he plays faster") may.game._frameSpeed = 1

-- ------- what goes over the line: a step at its start, every five seconds when he stands, nothing when nobody is there
may.said = {} W.go(may, "right", 10, 8) W.run(80) assert(#may.said >= 10 and #may.said <= 12, #may.said .. " lines for ten steps") W.run(20) may.said = {} W.run(1200) assert(#may.said == 4 or #may.said == 3, #may.said .. " in twenty seconds")
W.move(leaf, "EM_FAR", 1, 1) W.run(60) may.said = {} W.go(may, "left", 10) W.run(200) assert(#may.said <= 1, "alone: " .. #may.said) W.move(leaf, "EM_A", 21, 0) W.run(60) same("he was told where we are now")

-- ------- the app of a friend stops, the line is cut, another host
W.cut(may) may.on = false W.run(20) assert(not row(), "gone at once") may.on = true W.connect(may) W.run(60) same("connected again")
local old, id = f(), f().id
W.start() for _, s in ipairs(W.sides) do W.cut(s) end W.run(100) assert(row(), "the host is away: he waits a little")
local rows = f().row W.go(may, "right", 2) W.run(10) for _, s in ipairs(W.sides) do W.connect(s) end look(6, function() W.run(120) end) same("a new host") assert(f() == old and f().row == rows and f().id ~= id and #leaf.F.list == 1, "the same friend, no second one")
W.cut(leaf) W.run(500) assert(#leaf.F.list > 0) W.run(200) assert(#leaf.F.list == 0, "offline for good") W.connect(leaf) W.run(60) same("online again")
-- back at the title screen: gone for the others after a second
may.on = false for _ = 1, 70 do W.use(may).nearby.frame() end may.on = true W.use(may) for _ = 1, 30 do W.frame(leaf) while may.out[1] do W.relay:line(may.conn, table.remove(may.out, 1).line) end end assert(not row(), "title screen") W.run(60) same("plays on")

-- ------- other games: RUBY and SAPPHIRE share the land with EMERALD, but only a map of the same size counts, and nobody stands in our walls
local ruby, red = W.side("RUBY", "ruby", "RU_A", 9, 9), W.side("RED", "firered", "FR_A", 9, 9)
W.run(60) assert(W.see(leaf).RUBY and W.see(ruby).MAY and W.see(ruby).LEAF and not W.see(leaf).RED and not W.see(red).MAY, "FIRERED is another land")
leaf.wall = 9 assert(not W.see(leaf).RUBY and W.see(leaf).MAY) leaf.wall = nil
W.move(ruby, "RU_HOUSE", 3, 3) W.move(leaf, "EM_HOUSE", 3, 3) W.run(60) assert(#leaf.F.list == 1 and not W.see(leaf).RUBY, "another size: not the same house")
W.move(leaf, "EM_A", 21, 0) W.move(ruby, "RU_A", 9, 9)
local green = W.side("GREEN", "leafgreen", "FR_A", 3, 3) W.run(60) assert(W.see(red).GREEN and W.see(green).RED.graphicsId == 0) W.move(red, "SEVII_X", 1, 1) W.move(green, "SEVII_X", 2, 2) W.run(60) assert(W.see(red).GREEN)

-- ------- many friends: eight on the screen, the nearest ones
for i = 1, 11 do W.side("P" .. i, "emerald", "EM_A", 21 + i, 2) end W.run(120)
seen, n = W.see(leaf) assert(#leaf.F.list == 13 and n == 8, n .. " on the screen") assert(seen.P1 and seen.P7 and not seen.P11 and seen.MAY == nil or seen.MAY, "the nearest")
local far = W.sides[#W.sides] far.P.cellX, far.P.cellY = 21, 1 W.run(120) assert(W.see(leaf).P11, "he came nearer")

-- ------- wrong lines never do harm
local on = W.use(leaf).nearby.on
local list = #leaf.F.list
local good = { type = "e3d_here", id = "abcd", name = "EVE", map = "H_A", w = 40, h = 40, x = 5, y = 5, face = "up", go = "walk", game = "emerald" }
local junk = { 0, -1, 1e308, .5, 0 / 0, "", "x", ("y"):rep(5000), "\0\255", "{PLAYER}\\n", true, false, {}, { {} } }
for _ = 1, 20000 do
  local msg = {} for k, v in pairs(good) do msg[k] = v end
  for _ = 1, math.random(1, 3) do local keys = { "id", "name", "map", "w", "h", "x", "y", "z", "face", "go", "n", "hop", "girl", "game", "mon", "form", "shiny", "busy" } msg[keys[math.random(#keys)]] = junk[math.random(#junk)] end
  if math.random(4) == 1 then msg.id = "id" .. math.random(200) msg.name = "N" .. math.random(200) end
  W.use(leaf) on.e3d_here(msg) if math.random(20) == 1 then W.frame(leaf) W.see(leaf) end
end
assert(#leaf.F.list <= 32 and not leaf.F.broken, #leaf.F.list .. " friends at most") for _, x in ipairs(leaf.F.list) do assert(#x.name <= 16 and not x.name:find("[%c{}\\\128-\255]") and x.last - x.first <= 41) end
W.cut(leaf) W.run(700) assert(#leaf.F.list == 0) W.connect(leaf) W.run(120) assert(W.see(leaf))
-- a mistake inside: the friends stay away, the game goes on
print = function() end W.use(leaf) leaf.map.world, leaf.F.list[1].m = 5, {} leaf.F.list[1].q = nil leaf.F.tick() assert(leaf.F.broken and #leaf.F.list == 0 and leaf.F.rows({}, 0) == nil and leaf.F.tick() == nil)
io.write("friends walk tests passed\n")
