-- From the project root, luajit app/tests/field_test.lua. START > ONLINE in the game folder of app/assemble.sh: the link, message, list and save code is real, the relay, the maps and the walking are not.
-- The last part (needs luasocket) starts two real players: peer <game folder> <port> <name> <frames to wait> <number of the row>. They find each other with src/nearby, one of them becomes the host.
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
  local socket = require('socket'); love = {timer = {getTime = socket.gettime, sleep = socket.sleep}}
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
local Link, Union = require('src.core.game3.link'), require('src.core.game3.link.union_room')
local Field, Task, Hud = require('src.core.game3.field'), require('src.core.game3.task'), require('src.ui.game3.hud')
local Message, Choice, SaveMenu, Direct = require('src.ui.game3.message'), require('src.ui.game3.choice'), require('src.ui.game3.save_menu'), require('src.ui.game3.link_menu').Direct
local Stack, Pin = require('src.ui.game3.stack'), require('src.ui.game3.pin_entry')
local Version = require('src.core.GameVersion')

local function frame(key)
  input.pressed = key and {[key] = true} or {}
  if PEER then Connect.update(1 / 60); Client.update(1 / 60); Nearby.update(1 / 60); love.timer.sleep(0.003) end
  if net.left then net.left = net.left - 1; if net.left <= 0 then net.left = nil; client._state = net.err and 'error' or 'online'; client._profiles = {LIVE} end end
  if busy > 0 then busy = busy - 1; if busy == 0 then local go = arrive; arrive = nil; go() end end
  local top, list = Stack.top() or false, Choice.generation
  Task.update(1 / 60)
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

-- 0. one of the two players of part 10: in, says hello to the other, and out again. Whoever is out first goes on until the other is out too, because he may be the host
if PEER then
  local name, row, room = arg[4], tonumber(arg[6]), arg[6] == '1' and 'TRADE_CENTER' or 'COLOSSEUM'
  Link.sendTrainerCard, vm.ctx.activeMoves = function() return true end, {}
  new('emerald', 'EM_ROUTE101'); session.name = name; run(tonumber(arg[5]))
  open(); pick(row); if row == 1 then read('UNION ROOM') end; save(); mode('auto')
  untilTrue('the room', function() return space.mapId:find(room) end); vm.running = row ~= 1; gone('in the room'); vm.running = false
  untilTrue('the link', function() return Link.link and Link.link:isReady() end)
  assert(Link.link.peerHello.game3.version == 'emerald' and Client.dropped() == 0)
  run(60); Link.exitLinkRoom(vm.ctx, vm.adapters)
  untilTrue('outside', function() return space.mapId == 'EM_ROUTE101' end); run(20)
  assert(player.cellX == 12 and player.cellY == 7 and var() == 0 and not Link.link and free() and Client.room() == nil, 'back on the same cell')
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

-- 10. two real programs with the real relay and the real search: at the same moment (two hosts must become one) and one after the other
local ok, socket = pcall(require, 'socket')
if not ok or package.config:sub(1, 1) == '\\' then real('no luasocket or no sh: no real players') return end
for i, t in ipairs {{0, 1}, {900, 2}} do
  local port, players = 20000 + (math.floor(socket.gettime() * 1000) % 1500 + i) * 16, {}
  for n, name in ipairs {'ANNA', 'BERT'} do players[n] = io.popen(('luajit %s peer %s %d %s %d %d 2>&1'):format(arg[0], GAME, port, name, n == 2 and t[1] or 0, t[2])) end
  local a, b = players[1]:read('*a'), players[2]:read('*a'); players[1]:close(); players[2]:close()
  assert(a:find('ANNA %l+ ok') and b:find('BERT %l+ ok') and (a .. b):find('host ok') and (a .. b):find('guest ok'), a .. '\n' .. b)
end
end, debug.traceback)
print = real
if PEER then if not fine then print(trace) end return end
os.execute('rm -rf ' .. GAME)
if not fine then error(trace, 0) end
print('field tests passed')
