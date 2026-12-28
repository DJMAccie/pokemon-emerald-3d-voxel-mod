-- From the project root, luajit app/tests/field_test.lua. START > ONLINE in the game folder of app/assemble.sh: the link, message, list and save code is real, the relay, the maps and the walking are not.
-- The last part (needs luasocket) starts real players: peer <game folder> <port> <name> <frames to wait> <number of the row>. They find each other with src/nearby, one of them becomes the host.
-- In place of the row: ask, answer or look = friends who meet in the world (src/link3d/Friends.lua and Meet.lua), and a third one who sees them.
local PEER = arg[1] == 'peer'
local GAME = PEER and arg[2] or os.tmpname()
if not PEER then os.remove(GAME); local ok = os.execute('bash app/assemble.sh ' .. GAME .. ' > /dev/null'); assert(ok == 0 or ok == true, 'app/assemble.sh') end
package.path = GAME .. '/?.lua;' .. GAME .. '/?/init.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;' .. package.path
local real = print
local fine, trace = xpcall(function()
require('tests.fixture_data.game3_items').install()
local FakeRelay = require('tests.g3link_fake_relay')
local function pretend(name, m) package.loaded[name] = m; return m end
local said = {}
print = function(...) said[#said + 1] = table.concat({...}, ' ') end   -- the engine talks a lot; a test that fails still shows its own text

-- the world
local MAPS = {}
for map, kind in pairs {EM_ROUTE101 = 3, FR_ROUTE_4 = 3, RU_ROUTE101 = 3, EM_LITTLEROOT_TOWN = 1, EM_SAFARI_ZONE_NORTH = 3, EM_VICTORY_ROAD_1F = 4, EM_LILYCOVE_CITY_CONTEST_HALL = 8,
  EM_LITTLEROOT_TOWN_BRENDANS_HOUSE_1F = 8, EM_OLDALE_TOWN_POKEMON_CENTER_1F = 8, EM_OLDALE_TOWN_POKEMON_CENTER_2F = 8, EM_ROUTE104_MR_BRINEYS_HOUSE = 8, EM_OLDALE_TOWN_MART = 8, EM_ROUTE110_TRICK_HOUSE_ENTRANCE = 8,
  EM_LILYCOVE_CITY_DEPARTMENT_STORE_ELEVATOR = 8, EM_INSIDE_OF_TRUCK = 8, EM_BATTLE_FRONTIER_OUTSIDE_WEST = 6, EM_SECRET_BASE_RED_CAVE1 = 9, EM_UNDERWATER_ROUTE124 = 5, EM_PETALBURG_CITY_GYM = 8,
  EM_SAFARI_ZONE_REST_HOUSE = 8, FR_FUCHSIA_CITY_SAFARI_ZONE_ENTRANCE = 8, FR_VIRIDIAN_CITY_HOUSE = 8, FR_SAFFRON_CITY_POKEMON_CENTER_1F = 8, EM_MARINE_CAVE_ENTRANCE = 4, SEVII_ONE_ISLAND_POKECENTER = 8, SEVII_ONE_ISLAND_POKECENTER_2F = 8, SEVII_ONE_ISLAND_HARBOR = 8} do MAPS[map] = {mapType = kind, warps = {{x = 1, y = 1}}} end
for _, room in ipairs {'TRADE_CENTER', 'BATTLE_COLOSSEUM_2P', 'BATTLE_COLOSSEUM_4P'} do
  for _, p in ipairs {'EM_', 'FR_', 'RU_'} do MAPS[p .. room] = {mapType = 8, warps = {{x = 5, y = 8, mapGroup = 0x7F, mapNum = 0x7F, destWarp = 128}}} end
end
local input = {pressed = {}}
function input:wasPressed(k) return self.pressed[k] == true end
input.isDown = input.wasPressed
local session, vm, saves, warps, client, player, space
local game = {data = {maps = MAPS}, input = input, save = {player = {name = 'RED'}, options = {}}, saveGame = function() saves = saves + 1; return saves > 0 end}
player = pretend('src.core.game3.player', {facing = 'up', elevation = 3, setVisible = function() end, syncSavePosition = function() end})
pretend('src.core.game3.runtime', {_game = game, _mod = {}, getSession = function() return session end, isActive = function() return true end})
pretend('src.core.game3.bridge', {persistSessionOnly = function() end})
pretend('src.core.game3.battle', {isActive = function() return false end})
local busy = 0                                                        -- frames that a warp still takes
local arrive
local function stand(map, x, y) space.mapId, session.map, session.x, session.y, player.cellX, player.cellY = map, map, x, y, x, y end
pretend('src.core.game3.map', {load = function(_, _, map, at) stand(map, at.x, at.y) end})
pretend('src.core.game3.warp', {isBusy = function() return busy > 0 end, scripted = function(_, _, kind, map, x, y, facing, cb)
  warps[#warps + 1] = {kind = kind, map = map, x = x, y = y}
  busy, arrive = 10, function() stand(map, x, y); if cb then cb() end end
end})
vm = {ctx = {specialVars = {}, stringVars = {}}, adapters = {log = function() end, playSe = function() end}, running = false}
function vm:isRunning() return self.running end
space = pretend('src.core.game3.scripting.space', {vm = vm, ensureBundle = function() return nil end, startScript = function() return false end, scriptKey = function() end})
local LIVE = {engine = 3, engineVersion = '0.4.20', fingerprint = 'f00dcafe', kind = 'vanilla'}
pretend('src.online.ArenaData', {liveProfile3 = function(_, rules) local p = {rulesetId = rules}; for k, v in pairs(LIVE) do p[k] = v end; return p end})
local net = {}                                                        -- what the manager of src/nearby does: found = frames until somebody is there, err = what goes wrong
local Client, Connect, Nearby
if PEER then
  local socket = require('socket'); love = {timer = {getTime = socket.gettime, sleep = socket.sleep}}; local disk = {}
  love.filesystem = {read = function(n) return disk[n] end, write = function(n, t) disk[n] = t; return true end, remove = function(n) disk[n] = nil end, getInfo = function(n) return disk[n] and {size = #disk[n]} or nil end}
  Client, Connect, Nearby = require('src.online.Client'), require('src.online.Connect'), require('src.nearby.Nearby')
  Nearby.opts = {port = tonumber(arg[3]), nets = {}, gateways = {'127.0.0.1'}, ssdp = 9, pmp = 9}
  Nearby.install(); Connect.persistName, Connect.storedName = function() end, function() end; assert(Connect.setName(arg[4]))
else
  pretend('src.online.Connect', {state = function() return client._state end, error = function() return net.err end, disconnect = function() client._state = 'offline'; net.stopped = true end,
    start = function() if net.refuse then return false, net.refuse end; client._state = 'connecting'; net.left = net.found; return true end})
end

-- without a ROM there are no texts; those of RUBY and SAPPHIRE come from Field3 itself and are tried with the real module
local RomText = require('src.core.game3.rom_text')
local TextIR = require('src.core.game3.scripting.text_ir')
local keys = setmetatable({}, {__index = function(_, k) return TextIR.fromAscii('<' .. k .. '>') end})
space.ensureBundle = function() return {text = keys} end
pretend('src.ui.game3.rs.font_faces', {load = function(_, name, language) return {name = name, language = language, nativeIndexed = true, widths = setmetatable({}, {__index = function() return 6 end}), quads = {}, boundaryQuads = {}, height = 16, pitch = 16, letterSpacing = 0, glyphs = 256} end})
local Field3 = require('src.link3d.Field3')
local Friends                                                         -- only in the parts that use them
local Link, Union = require('src.core.game3.link'), require('src.core.game3.link.union_room')
local Field, Task, Hud = require('src.core.game3.field'), require('src.core.game3.task'), require('src.ui.game3.hud')
local Message, Choice, SaveMenu, Direct = require('src.ui.game3.message'), require('src.ui.game3.choice'), require('src.ui.game3.save_menu'), require('src.ui.game3.link_menu').Direct
local Stack, Pin = require('src.ui.game3.stack'), require('src.ui.game3.pin_entry')
local Version = require('src.core.GameVersion')

local walk                                                            -- fn: the player walks around
local function frame(key)
  input.pressed = key and {[key] = true} or {}
  if PEER then Connect.update(1 / 60); Client.update(1 / 60); Nearby.update(1 / 60); love.timer.sleep(arg[6] == 'stay' and 0.015 or 0.003) end
  if net.left then net.left = net.left - 1; if net.left <= 0 then net.left = nil; client._state = net.err and 'error' or 'online'; client._profiles = {LIVE} end end
  if busy > 0 then busy = busy - 1; if busy == 0 then local go = arrive; arrive = nil; go() end end
  local top, list = Stack.top() or false, Choice.generation
  if Friends then Friends.tick(); Friends.rows({}, 0); if walk then walk() end end
  Task.update(1 / 60)
  if Friends and key == 'a' and not Hud.busy() then Friends.press() end      -- see the patch of field.lua in app/assemble.sh
  Message.tick()
  Hud.update(game, 1 / 60, top, list)
  input.pressed = {}
end
local function run(n) for _ = 1, n do frame() end end
local function text() local t = {}; for _, p in ipairs(Message._pages or {}) do t[#t + 1] = type(p) == 'table' and (p.text or p.plain) or tostring(p) end; return table.concat(t, ' ') end
local function untilTrue(what, fn) for _ = 1, 3000 do if fn() then return end; frame() end; error(what .. ' did not happen; on the screen: ' .. text() .. '; log: ' .. tostring(said[#said]), 2) end
local function free() return not Field.isLocked() and not Message.isOpen() and not Choice.isOpen() and not Direct.isOpen() and not Stack.busy() end
local heard
local function box(what) untilTrue('text "' .. what .. '"', function() heard = text(); return Message.isOpen() and heard:gsub('%s+', ' '):find(what, 1, true) end) end
local function read(what) box(what); for _ = 1, 40 do if not Message.isOpen() or not text():gsub('%s+', ' '):find(what, 1, true) then return end; run(120); frame('a') end; error('"' .. what .. '" stays') end
local function menu() untilTrue('the list', function() return Choice.active and Message.isOpen() end) end
local function pick(n) menu(); for _ = 2, n do frame('down') end; frame('a') end
local function mode(key) untilTrue('the modes', function() return Direct.view == 'modes' end); for i, k in ipairs(Direct.MODES) do if k == key then for _ = 2, i do frame('down') end end end; frame('a') end
local function save(yes) read('saved first'); untilTrue('the save screen', SaveMenu.isOpen); if yes == false then frame('b') else for _ = 1, 400 do if not SaveMenu.isOpen() then return end; frame('a') end end end
local var = function() return Link.getVar(nil, Link.VAR_CABLE_CLUB_STATE) end

local function new(version, map)
  Version.set(version)
  saves, warps, net, busy, arrive, said = 0, {}, {found = 5}, 0, nil, {}
  session = {version = version, store = {flags = {}, vars = {}}, map = map, x = 12, y = 7, name = 'RED', gender = 0, trainerId = 0x1234, party = {{species = 1, level = 12, hp = 20, maxHp = 20}, {species = 4, level = 9, hp = 20, maxHp = 20}},
    bag = {pockets = {items = {}}}}
  space.mapId, space.store, vm.running = map, session.store, false
  player.cellX, player.cellY, player.surfing, player.underwater, player.biking, player.elevation = 12, 7, nil, nil, nil, 3
  LIVE.version = version
  if not PEER then client = FakeRelay.client({state = 'offline', id = '0000beef'}); pretend('src.online.Client', client) end
  Link.link, Link._live = nil, nil
  Field3.told = nil
  Field._locks = {}
end
local function open() Field3.open(game, session); assert(Field.isLocked(), 'the player stands still') end
local function gone(what) untilTrue(what .. ': free again', free); assert(Field3.busy == nil, what .. ': nothing runs on') end
-- the relay found a partner
local function match(kind, other)
  local room = FakeRelay.room({seats = 2, intent = kind, stage = 'battling'})
  for _, p in ipairs(room.players) do p.avatar = {name = 'BLUE', trainerId = 1, gender = 0, version = other or session.version, canLinkNationally = true} end
  local whole = room.roomTable
  function room:roomTable() local t = whole(self); for i, p in ipairs(self.players) do t.players[i].avatar = p.avatar end; return t end
  client.bindRoom(room, 0)
  return room
end

-- the world for src/link3d/Friends.lua. Off again with Friends = nil
local function friends()
  for id, m in pairs(MAPS) do m.id, m.width, m.height, m.midLayout = id, 40, 30, {width = 40, height = 30} end
  local Map = package.loaded['src.core.game3.map']
  Map.world, Map.neighborList, Map.currentDef = {}, {}, function() return MAPS[space.mapId] end
  setmetatable(Map, {__index = function(_, k) if k == 'current' then return space.mapId end end})
  pretend('src.core.game3.ow_sprites', {avatars = function() return {} end, avatarGraphicsId = function(state) return state end, avatarState = function() return 'NORMAL' end})
  pretend('src.core.game3.collision', {isWalkable = function() return true end})
  player.facing, player.moving = 'right', false
  Friends = require('src.link3d.Friends')
end

-- 0. one of the players of part 10: in, says hello to the other, and out again. Whoever is out first goes on until the other is out too, because he may be the host
-- Friends in the world: ANNA stands on 12, BERT walks from 20 to 13 and ANNA asks him to trade; CARL sees them walk, go to their room and come back
local function meet(name, what, others)
  local seen, most, steps, goal = {}, 0, 0, what == 'answer' and 13 or what == 'ask' and 12 or 16
  friends(); session.party[1].personality, player.stepFrames, player.cellX, player.cellY = 1, 16, what == 'answer' and 20 or goal, what == 'look' and 9 or 7
  if what ~= 'ask' then player.facing = 'left' end
  Nearby.setGame('emerald'); Nearby.go()                                -- the page Online of the launcher, or its choice of the last time
  function walk()                                                       -- like the engine: a tile in 16 frames, the next one begins when the last one ends
    if player.moving then steps = steps + 1; if steps == 16 then player.cellX, player.moving = player.targetX, false end end
    if player.cellX ~= goal and #Friends.list == others and Friends.list[others].m and not player.moving then player.targetX, player.targetY, player.moving, steps = player.cellX - 1, player.cellY, true, 0 end
    local rows = {}
    for i = 1, Friends.rows(rows, 0) do seen[rows[i].px] = true end
    most = math.max(most, #rows)
  end
  if what == 'stay' then                                                -- three who stand around, and the app of the host is gone from one moment to the next
    untilTrue('three', function() return #Friends.list == 2 and Friends.list[1].m and Friends.list[2].m end); run(200)
    if Nearby.state().hosting then real(name .. ' was host ok'); io.stdout:flush(); os.exit(0) end
    local away, start = 0, love.timer.getTime()
    untilTrue('a new host', function() away = math.max(away, 2 - #Friends.list); return Nearby.state().phase == 'online' and #Friends.list == 1 and Friends.list[1].id and not Friends.list[1].lost and love.timer.getTime() > start + 5 end)
    run(200); return assert(#Friends.list == 1 and away == 1, 'the other one never went away: ' .. away .. ' ' .. love.timer.getTime() - start)
  end
  if what == 'answer' then untilTrue('the walk', function() return player.cellX == 13 and not player.moving end)
  else untilTrue('BERT walks up to ANNA', function() local f = Friends.at(13, 7); return f and f.name == 'BERT' and not f.len end); for px = 13 * 16, 19 * 16 do assert(seen[px], 'every pixel of the way: ' .. px) end end
  if what == 'look' then
    untilTrue('they go to their room', function() return #Friends.list == 0 end); untilTrue('and come back', function() return #Friends.list == 2 end)
    return assert(most == 2 and Client.room() == nil)
  end
  if what == 'ask' then run(30); frame('a'); pick(1); box('Waiting for BERT') else box('ANNA: Would you like to trade'); pick(1) end
  save(); walk = nil
end
if PEER then
  local name, row, room = arg[4], tonumber(arg[6]), arg[6] == '2' and 'COLOSSEUM' or 'TRADE_CENTER'
  Link.sendTrainerCard, vm.ctx.activeMoves = function() return true end, {}
  new('emerald', 'EM_ROUTE101'); session.name = name; run(tonumber(arg[5]))
  if row then open(); pick(row); if row == 1 then read('UNION ROOM') end; save(); mode('auto') else meet(name, arg[6], tonumber(arg[7])) end
  if arg[6] ~= 'look' and arg[6] ~= 'stay' then
    local home = player.cellX
    untilTrue('the room', function() return space.mapId:find(room) end); vm.running = row == 2; gone('in the room'); vm.running = false
    untilTrue('the link', function() return Link.link and Link.link:isReady() end)
    assert(Link.link.peerHello.game3.version == 'emerald' and Client.dropped() == 0)
    run(60); Link.exitLinkRoom(vm.ctx, vm.adapters)
    untilTrue('outside', function() return space.mapId == 'EM_ROUTE101' end); run(20)
    assert(player.cellX == home and player.cellY == 7 and var() == 0 and not Link.link and free() and Client.room() == nil, 'back on the same cell')
  end
  assert(not Friends or not Friends.broken); assert(Nearby.kept(), 'online stays on'); Nearby.keep(true); Nearby.keep(false); assert(not Nearby.kept()); Nearby.keep(false)
  real(name .. (Nearby.state().hosting and ' host' or ' guest') .. ' ok'); io.stdout:flush(); run(600)
  return
end

-- 1. a trade from a route and back to the same cell, in three families of games
for _, g in ipairs {{'emerald', 'EM_', 'EM_ROUTE101', 'EMERALD, RUBY and SAPPHIRE'}, {'firered', 'FR_', 'FR_ROUTE_4', 'FIRERED and LEAFGREEN here'}, {'ruby', 'RU_', 'RU_ROUTE101', 'RUBY, SAPPHIRE and EMERALD here'}} do
  new(g[1], g[3]); open(); pick(1)
  read(g[4])
  box('Looking for TRAINERS nearby')
  save(); assert(saves == 1, 'saved before the search')
  mode('auto')
  untilTrue('the queue', function() return client.last('queueDirect') end)
  local q = client.last('queueDirect')[1]; assert(q.activity == 'trade' and q.auto == true)
  run(200); assert(Field.isLocked() and #warps == 0, 'waits')
  match('trade')
  untilTrue('the trade room', function() return space.mapId == g[2] .. 'TRADE_CENTER' end)
  gone('in the trade room'); assert(Link.link and var() ~= 0)
  local home = session.dynamicWarp; assert(home.map == g[3] and home.x == 12 and home.y == 7 and home.warpId == -1, 'the way back is this cell')
  Link.doLinkRoomExit(); run(20)
  assert(space.mapId == g[3] and player.cellX == 12 and player.cellY == 7 and var() == 0 and not Link.link, 'back on the same cell, no link, no link room')
end

-- 2. battles; the lock stays until the script of the room has put the player in his place
for n, activity in pairs {[2] = 'battle_single', [3] = 'battle_double'} do
  new('emerald', 'EM_LITTLEROOT_TOWN'); open(); pick(n)
  save(); mode('auto')
  untilTrue('the queue', function() return client.last('queueDirect') end); assert(client.last('queueDirect')[1].activity == activity)
  match('battle')
  untilTrue('the battle room', function() return space.mapId == 'EM_BATTLE_COLOSSEUM_2P' end)
  assert(Field3.busy, 'still walking'); vm.running = true; run(3); gone('in the battle room'); vm.running = false
  Link.doLinkRoomExit(); run(20); assert(space.mapId == 'EM_LITTLEROOT_TOWN' and player.cellX == 12 and var() == 0)
end
new('emerald', 'EM_LITTLEROOT_TOWN'); open(); pick(2); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end)
match('battle'); untilTrue('room', function() return #warps == 1 and busy == 0 end); Link.closeLink('gone'); gone('the other left while we walked in')

-- 3. the UNION ROOM
new('emerald', 'EM_ROUTE101')
local Plaza, ran, healed = require('src.core.game3.link.union_plaza_map'), 0, 0
local keep = {Plaza.ensure, Plaza.entry, Union.run, Union.onUnionRoomMap, Link.healPlayerParty}
Plaza.ensure, Plaza.entry = function() end, function() return 6, 11 end
Union.run, Union.onUnionRoomMap, Link.healPlayerParty = function() ran = ran + 1 end, function() return space.mapId == Plaza.MAP_ID end, function() healed = healed + 1 end
open(); pick(4); save(); gone('in the UNION ROOM')
assert(space.mapId == Plaza.MAP_ID and ran == 1 and healed == 1 and var() == 0 and session.dynamicWarp.map == 'EM_ROUTE101' and session.dynamicWarp.x == 12 and session.dynamicWarp.y == 7)
new('emerald', 'EM_ROUTE101'); table.remove(session.party); open(); pick(4); read('at least two'); pick(6); gone('one Pokemon')
Plaza.ensure, Plaza.entry, Union.run, Union.onUnionRoomMap, Link.healPlayerParty = unpack(keep)

-- 4. away again at every step, nothing changed
local function nothing(what) gone(what); assert(#warps == 0 and var() == 0 and session.dynamicWarp == nil and not Link.link, what) end
new('emerald', 'EM_ROUTE101'); open(); menu(); frame('b'); nothing('B in the first list')
new('emerald', 'EM_ROUTE101'); open(); pick(6); nothing('EXIT')
new('emerald', 'EM_ROUTE101'); net.found = 1e6; open(); pick(2); box('Looking for'); run(200); frame('b'); assert(net.stopped, 'the search stops'); menu(); frame('b'); nothing('B while looking'); assert(saves == 0)
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(false); menu(); frame('b'); nothing('B in the save screen'); assert(saves == 0)
new('emerald', 'EM_ROUTE101'); saves = -5; open(); pick(2); save(); read('Without a save'); menu(); frame('b'); nothing('a save that fails')
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); untilTrue('modes', function() return Direct.view == 'modes' end); frame('b'); pick(6); nothing('B in the modes'); assert(not client.last('queueDirect') and saves == 1)
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end); run(100); frame('b'); assert(client.last('leaveDirect'), 'left the queue'); menu()
pick(2); mode('auto'); untilTrue('q', function() return client.count('queueDirect') == 2 end); assert(saves == 1, 'saved once'); frame('b'); menu(); frame('b'); nothing('B while waiting')
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('choose'); untilTrue('the names', function() return Direct.view == 'choose' end); run(50); frame('b'); menu(); frame('b'); nothing('B in the names')
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('pin'); untilTrue('the PIN', Pin.isOpen); frame('b'); run(30); if Direct.view == 'modes' then frame('b') end; menu(); frame('b'); nothing('B in the PIN')

-- 5. no connection, and a connection that goes away
new('emerald', 'EM_ROUTE101'); net.err = 'no network'; open(); pick(1); read('EMERALD'); read('no network'); menu(); frame('b'); nothing('no network')
new('emerald', 'EM_ROUTE101'); net.refuse = 'mods'; open(); pick(2); read('Mods that change'); menu(); frame('b'); nothing('mods')
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end); client._state = 'error'; read('connection was lost'); menu(); frame('b'); nothing('lost while waiting')
new('emerald', 'EM_ROUTE101'); open(); pick(2); read('saved first'); client._state = 'offline'; net.found = 30
untilTrue('the save screen', SaveMenu.isOpen); for _ = 1, 400 do if not SaveMenu.isOpen() then break end; frame('a') end; mode('auto'); frame('b'); menu(); frame('b'); nothing('the host changed during the save: connects again')

new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end)
client._state = 'reconnecting'; run(600); assert(Direct.isOpen() and Field3.busy, 'the host changed while we wait: go on'); client._state = 'online'; run(60); match('battle'); untilTrue('the battle room', function() return space.mapId == 'EM_BATTLE_COLOSSEUM_2P' end); vm.running = true; gone('after a new host')
new('emerald', 'EM_ROUTE101'); open(); pick(2); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end); client._state = 'reconnecting'; run(60); frame('b'); menu(); frame('b'); nothing('B while there is no host')
new('ruby', 'RU_ROUTE101'); open(); pick(1); read('in the UNION ROOM'); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end); match('trade', 'firered'); read('in the UNION ROOM only'); menu(); assert(client.last('leaveRoom')); frame('b'); nothing('RUBY with FIRERED')
new('ruby', 'RU_ROUTE101'); open(); pick(1); read('in the UNION ROOM'); save(); mode('auto'); untilTrue('q', function() return client.last('queueDirect') end); match('trade', 'emerald'); untilTrue('RUBY with EMERALD', function() return space.mapId == 'RU_TRADE_CENTER' end); gone('RUBY with EMERALD')

-- 6. places and states
new('emerald', 'EM_ROUTE101')
for map, yes in pairs {EM_ROUTE101 = 1, FR_ROUTE_4 = 1, EM_LITTLEROOT_TOWN = 1, EM_LITTLEROOT_TOWN_BRENDANS_HOUSE_1F = 1, EM_OLDALE_TOWN_POKEMON_CENTER_1F = 1, EM_OLDALE_TOWN_POKEMON_CENTER_2F = 1, EM_ROUTE104_MR_BRINEYS_HOUSE = 1,
  EM_OLDALE_TOWN_MART = 1, FR_VIRIDIAN_CITY_HOUSE = 1, FR_SAFFRON_CITY_POKEMON_CENTER_1F = 1, EM_SAFARI_ZONE_NORTH = 0, EM_VICTORY_ROAD_1F = 0, EM_LILYCOVE_CITY_CONTEST_HALL = 0, EM_ROUTE110_TRICK_HOUSE_ENTRANCE = 0,
  EM_LILYCOVE_CITY_DEPARTMENT_STORE_ELEVATOR = 0, EM_INSIDE_OF_TRUCK = 0, EM_BATTLE_FRONTIER_OUTSIDE_WEST = 0, EM_SECRET_BASE_RED_CAVE1 = 0, EM_UNDERWATER_ROUTE124 = 0, EM_PETALBURG_CITY_GYM = 0, EM_SAFARI_ZONE_REST_HOUSE = 0,
  FR_FUCHSIA_CITY_SAFARI_ZONE_ENTRANCE = 0, EM_MARINE_CAVE_ENTRANCE = 0, SEVII_ONE_ISLAND_POKECENTER = 1, SEVII_ONE_ISLAND_POKECENTER_2F = 1, SEVII_ONE_ISLAND_HARBOR = 0, EM_TRADE_CENTER = 0, EM_BATTLE_COLOSSEUM_2P = 0} do
  space.mapId = map; assert((Field3.refuse(session) == nil) == (yes == 1), map)
end
space.mapId = nil; session.map = nil; assert(Field3.refuse(session), 'no map')
for key, what in pairs {surfing = 'water', underwater = 'water', biking = 'BIKE'} do new('emerald', 'EM_ROUTE101'); player[key] = true; open(); read(what); nothing(key) end
new('emerald', 'EM_ROUTE101'); player.cellX, player.cellY = 1, 1; open(); read('a few steps'); nothing('on a door')
new('emerald', 'EM_ROUTE101'); vm.running = true; open(); read("can't do that now"); nothing('during a script')
new('emerald', 'EM_ROUTE101'); session.store.vars = {}; Link.setVar(nil, Link.VAR_CABLE_CLUB_STATE, 5); open(); menu(); frame('b'); nothing('an old link room number goes away')
for _, p in ipairs {{{species = 1, hp = 9, maxHp = 20, level = 5, isEgg = true}, 2, 'can battle'}, {{species = 1, hp = 9, maxHp = 20, level = 5}, 3, 'two'}, {{species = 1, hp = 9, maxHp = 20, level = 5}, 1, 'at least two'}} do
  new('emerald', 'EM_ROUTE101'); session.party = {p[1]}; open(); pick(p[2]); read(p[3]); menu(); frame('b'); nothing(p[3]); assert(client.state() == 'offline', 'told before the search')
end

-- 7. an error never keeps the player
new('emerald', 'EM_ROUTE101'); local direct = Union.directModes; Union.directModes = function() error('boom') end
open(); pick(2); save(); nothing('an error'); Union.directModes = direct
assert(table.concat(said, '\n'):find('%[online%].*boom'), 'the error is in the log')
new('emerald', 'EM_ROUTE101'); open(); menu(); local old = session; session = {version = 'emerald', store = {flags = {}, vars = {}}, party = {}}; run(3); gone('another save was loaded'); session = old
new('emerald', 'EM_ROUTE101'); open(); open(); menu(); frame('b'); nothing('open twice')

-- 8. the app was closed in a link room: a loaded save starts outside of it
local Schema = require('src.core.game3.save_schema_firered')
for _, id in ipairs {-1, 3} do
  new('firered', 'FR_ROUTE_4')
  local s = Schema.newGame({gender = 0})
  s.map, s.x, s.y, s.dynamicWarp, s.vars[Link.VAR_CABLE_CLUB_STATE] = 'FR_TRADE_CENTER', 5, 8, {map = 'FR_ROUTE_4', warpId = id, x = 12, y = 7}, 5
  local c = Schema.fromSaveTable(Schema.toSaveTable(s))
  assert(c.map == 'FR_ROUTE_4' and c.x == 12 and c.y == 7 and c.vars[Link.VAR_CABLE_CLUB_STATE] == (id == -1 and 0 or 5), 'only when he came in with START > ONLINE')
end
Field3.loaded({version = 'emerald'}); Field3.loaded({version = 'ruby', dynamicWarp = 'x'}); Field3.loaded({version = 'emerald', dynamicWarp = {warpId = -1}})

-- 9. RUBY and SAPPHIRE have no texts for the wireless desk, the others keep those of their ROM
new('ruby', 'RU_ROUTE101'); open(); assert(RomText.plain('gText_UR_Exit') == 'EXIT' and RomText.overrides.gText_UR_Exit); menu(); frame('b'); nothing('ruby')
new('firered', 'FR_ROUTE_4'); open(); assert(RomText.overrides.gText_UR_Exit == nil and RomText.plain('gText_UR_Exit') == '<gText_UR_Exit>'); menu(); frame('b'); nothing('firered')

-- 11. a friend beside us in the world: A, a question, yes or no (src/link3d/Meet.lua). The relay is not here: we read what is said to it and give its answers
local Net = pretend('src.nearby.Nearby', {on = {}, said = {}}); function Net.say(m) if m then Net.said[#Net.said + 1] = m end; return true end
local function hear(kind, t) t = t or {}; t.type = kind; t.id = t.id or 'may1'; Net.on[kind](t) end
local function spoke(kind) for i = #Net.said, 1, -1 do if Net.said[i].type == kind then return Net.said[i] end end end
local function beside(id, name) hear('e3d_here', {id = id, name = name, map = 'H_ROUTE101', w = 40, h = 30, x = 13, y = 7, face = 'left', go = 'walk', game = 'emerald', mon = 25}) end
local function meets()                                                -- a new day: MAY stands beside us
  if Friends then hear('e3d_here'); run(5) end
  new('emerald', 'EM_ROUTE101'); session.party[1].personality = 1; friends(); beside('may1', 'MAY'); run(4000); Net.said = {}
  assert(Friends.at(13, 7) and free())
end
local function quiet(what) nothing(what); assert(not Friends.broken); Friends.tick() end
local function battle() return client.last('queueDirect') end
meets(); frame('a'); menu(); assert(text():find('MAY')); frame('b'); quiet('B'); frame('a'); pick(3); quiet('BYE'); assert(not spoke('e3d_ask'))
player.facing = 'up'; frame('a'); quiet('nobody there'); player.facing = 'right'; player.moving = true; frame('a'); assert(free()); player.moving = false
-- no, busy, no answer, away, and we do not want to any more
for why, what in pairs {no = 'not now', busy = 'is busy', cant = "can't come", late = "didn't answer", gone = "isn't here", ['?'] = "isn't here"} do
  meets(); frame('a'); pick(1); box('Waiting for MAY'); assert(spoke('e3d_ask').to == 'may1' and spoke('e3d_ask').what == 'trade'); run(50); hear('e3d_answer', {why = why}); read(what); quiet(why)
end
meets(); frame('a'); pick(2); box('Waiting'); assert(spoke('e3d_ask').what == 'battle'); run(30); frame('b'); quiet('B while waiting'); assert(spoke('e3d_off'))
meets(); frame('a'); pick(2); box('Waiting'); for _, m in ipairs {{pin = 5, what = 'battle'}, {pin = '12', what = 'battle'}, {pin = '1234', what = 'trade'}, {id = 'other', pin = '1234', what = 'battle'}} do hear('e3d_answer', m) end; hear('e3d_off', {id = 'other'}); run(60); assert(Message.isOpen()); run(1600); quiet('wrong answers, and no answer at all')
-- yes: the save, and the same number for both
meets(); frame('a'); pick(1); box('Waiting'); hear('e3d_answer', {pin = '0427', what = 'trade'}); save(); untilTrue('the pin', battle); local q = battle()[1]; assert(q.pin == '0427' and q.auto == false and q.activity == 'trade' and saves == 1)
run(100); match('trade'); untilTrue('the room', function() return space.mapId == 'EM_TRADE_CENTER' end); gone('in the trade room'); assert(session.dynamicWarp.map == 'EM_ROUTE101' and session.dynamicWarp.x == 12 and not spoke('e3d_off'))
Link.doLinkRoomExit(); run(20); assert(space.mapId == 'EM_ROUTE101' and player.cellX == 12 and free()); Friends.tick()
-- the friend turns back: while we save, and while we wait for him
meets(); frame('a'); pick(2); box('Waiting'); hear('e3d_answer', {pin = '0427', what = 'battle'}); read('saved first'); hear('e3d_off'); untilTrue('save', SaveMenu.isOpen); for _ = 1, 400 do if not SaveMenu.isOpen() then break end; frame('a') end; read("isn't here"); quiet('off during the save'); assert(not battle())
meets(); frame('a'); pick(2); box('Waiting'); hear('e3d_answer', {pin = '0427', what = 'battle'}); save(); untilTrue('the pin', battle); run(50); hear('e3d_off'); read("isn't here"); quiet('off while we wait'); assert(client.last('leaveDirect') and spoke('e3d_off'))
meets(); frame('a'); pick(2); box('Waiting'); hear('e3d_answer', {pin = '0427', what = 'battle'}); save(); untilTrue('the pin', battle); run(50); frame('b'); quiet('we turn back'); assert(client.last('leaveDirect') and spoke('e3d_off'))
meets(); frame('a'); pick(2); box('Waiting'); hear('e3d_answer', {pin = '0427', what = 'battle'}); save(false); quiet('no save'); assert(spoke('e3d_off'))
-- the friend asks us
meets(); hear('e3d_ask', {what = 'trade'}); box('MAY: Would you like to trade'); pick(1); untilTrue('yes', function() return spoke('e3d_answer') end); assert(spoke('e3d_answer').yes == true and spoke('e3d_answer').to == 'may1'); hear('e3d_answer', {pin = '0001', what = 'trade'}); save(); untilTrue('the pin', battle); assert(battle()[1].pin == '0001'); match('trade'); untilTrue('the room', function() return space.mapId == 'EM_TRADE_CENTER' end); gone('asked')
Link.doLinkRoomExit(); run(20)
meets(); hear('e3d_ask', {what = 'battle'}); box('Would you like to battle'); pick(2); quiet('NO'); assert(spoke('e3d_answer').why == 'no'); Net.said = {}; hear('e3d_ask', {what = 'battle'}); run(5); assert(free() and spoke('e3d_answer').why == 'no', 'no second question after a no'); run(1900); Net.said = {}; hear('e3d_ask', {what = 'battle'}); box('battle'); hear('e3d_off'); read("isn't here"); quiet('he does not want to any more'); assert(not spoke('e3d_answer'))
meets(); hear('e3d_ask', {what = 'trade'}); menu(); hear('e3d_off'); read("isn't here"); quiet('off at the list')
meets(); hear('e3d_ask', {what = 'trade'}); pick(1); run(700); read("isn't here"); quiet('the relay does not answer')
-- not now: he walks, he is in a menu, a script or a battle; a question that comes back too late is gone
meets(); player.moving = true; hear('e3d_ask', {what = 'trade'}); run(200); assert(free() and not spoke('e3d_answer')); player.moving = false; box('MAY: Would'); frame('b'); menu(); frame('b'); quiet('after the walk')
meets(); player.moving = true; hear('e3d_ask', {what = 'trade'}); run(700); assert(spoke('e3d_answer').why == 'busy'); player.moving = false; run(5); quiet('walks on')
meets(); vm.running = true; hear('e3d_ask', {what = 'trade'}); run(150); assert(not Message.isOpen() and spoke('e3d_answer').why == 'busy'); vm.running = false; run(5); quiet('during a script')
meets(); Message.show('HELLO', {stay = true}); hear('e3d_ask', {what = 'trade'}); run(150); assert(text() == 'HELLO' and spoke('e3d_answer').why == 'busy'); Message.close(); run(5); quiet('during a text')
meets(); hear('e3d_ask', {what = 'money'}); hear('e3d_ask', {id = 'nobody', what = 'trade'}); hear('e3d_ask', {id = {}, what = 'trade'}); run(150); quiet('wrong questions'); assert(#Net.said < 3)
-- we can't: on the water, one POKéMON
meets(); player.surfing = true; frame('a'); pick(1); read('on the water'); quiet('water'); player.surfing = nil; table.remove(session.party); hear('e3d_ask', {what = 'trade'}); pick(1); read('at least two'); quiet('one POKéMON'); assert(spoke('e3d_answer').why == 'cant' and not spoke('e3d_ask'))
-- both ask: at the same time is a yes, he was faster, another question
meets(); frame('a'); pick(1); box('Waiting'); hear('e3d_ask', {what = 'trade'}); run(20); hear('e3d_answer', {pin = '0427', what = 'trade'}); save(); untilTrue('the pin', battle); frame('b'); quiet('both')
meets(); frame('a'); menu(); hear('e3d_ask', {what = 'battle'}); box('MAY: Would you like to battle'); pick(2); quiet('he was faster'); assert(spoke('e3d_answer').why == 'no' and not spoke('e3d_ask'))
meets(); frame('a'); pick(1); box('Waiting'); hear('e3d_ask', {what = 'battle'}); hear('e3d_answer', {why = 'asks'}); box('MAY: Would you like to battle'); pick(1); hear('e3d_answer', {pin = '0427', what = 'battle'}); save(); untilTrue('the pin', battle); assert(battle()[1].activity == 'battle_single'); frame('b'); quiet('another question')
-- another save in the middle of it, and after that all works again
meets(); hear('e3d_ask', {what = 'trade'}); menu(); old = session; session = {version = 'emerald', store = {flags = {}, vars = {}}, party = {}}; run(3); gone('another save'); session = old; run(3); hear('e3d_ask', {what = 'trade'}); box('MAY: Would'); frame('b'); menu(); frame('b'); quiet('asked again')
-- the short texts: one after the other, not twice in a minute, never during a script, a text or the name of a map
local shown, Font = {}, require('src.ui.game3.frlg_font')
local Window = require('src.ui.game3.window')
local print0, frame0, wide = Window.printPx, Window.stdFrame, Font.measure
Window.printPx, Window.stdFrame, Font.measure = function(t) shown.text = t end, function(t) shown.box = t end, function(t) return #t * 6 end
local function now() shown = {}; Friends.draw(); return shown.text end
meets(); beside('leaf2', 'LEAF'); run(15); assert(now() == 'LEAF is here!' and shown.box.left + shown.box.w == 29); beside('wes3', 'WWWWWWWWWWWWWWWW'); run(100); assert(now() == 'LEAF is here!'); run(60); assert(now() == 'WWWWWWWWWWWWWWWW is here!' and shown.box.left >= 2); run(200); assert(not now())
hear('e3d_here', {id = 'leaf2'}); run(20); assert(now() == 'LEAF left.'); vm.running = true; run(1); assert(not now(), 'away at once when a script begins'); vm.running = false; run(3); assert(not now()); beside('leaf2', 'LEAF'); run(20); assert(not now(), 'not twice in a minute')
vm.running = true; hear('e3d_here', {id = 'wes3'}); run(100); assert(not now()); vm.running = false; run(5); assert(now() == 'WWWWWWWWWWWWWWWW left.', 'after the script'); run(3700); vm.running = true; hear('e3d_here', {id = 'leaf2'}); run(500); vm.running = false; run(5); assert(not now(), 'that was too long ago')
assert(not Friends.broken); Window.printPx, Window.stdFrame, Font.measure, Friends = print0, frame0, wide, nil

-- 10. two and three real programs with the real relay and the real search: at the same moment (two hosts must become one), one after the other, and friends who meet in the world
local ok, socket = pcall(require, 'socket')
if not ok or package.config:sub(1, 1) == '\\' then real('no luasocket or no sh: no real players') return end
for i, t in ipairs {{0, 1}, {900, 2}, {0, 'ask', 'answer'}, {300, 'ask', 'answer', 'look'}, {0, 'stay', 'stay', 'stay'}} do
  local port, players = 20000 + (math.floor(socket.gettime() * 1000) % 1500 + i) * 16, {}
  for n, name in ipairs {'ANNA', 'BERT', t[4] and 'CARL'} do players[n] = io.popen(('luajit %s peer %s %d %s %d %s %d 2>&1'):format(arg[0], GAME, port, name, n == 2 and t[1] or 0, t[3] and t[n + 1] or t[2], t[4] and 2 or 1)) end
  local all = {}
  for n, player in ipairs(players) do all[n] = player:read('*a'); player:close(); assert(all[n]:find(('%s %%l*%%s?%%l+ ok'):format(({'ANNA', 'BERT', 'CARL'})[n])), all[n]) end
  all = table.concat(all); assert(all:find('host ok') and all:find('guest ok') and select(2, all:gsub('host ok', '')) == (t[2] == 'stay' and 2 or 1), all)
end
end, debug.traceback)
print = real
if PEER then if not fine then print(trace) end return end
os.execute('rm -rf ' .. GAME)
if not fine then error(trace, 0) end
print('field tests passed')
