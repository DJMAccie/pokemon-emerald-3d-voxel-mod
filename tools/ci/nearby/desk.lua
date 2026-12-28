-- Gen 3: the desk (START > ONLINE) and the link battle and trade of the games themselves. The numbers of the Pokemon are made up. GPL-3.0.
local Client, Protocol = require('src.online.Client'), require('src.link.Protocol')
local Version = require('src.core.GameVersion')
local M = {}

-- The data that comes from a ROM, for a few Pokemon: the trick of tests/modkit/cases/unified_gen3_battle_hooks.lua of the engine.
local installed
local function install(version)
  if installed then return installed end
  local Kit, NM = require('tests.modkit'), require('tests.fixture_data.game3_native_menus')
  local Pokemon, Moves, Space = require('src.core.game3.pokemon'), require('src.core.game3.battle.moves'), require('src.core.game3.scripting.space')
  Version.set(version); require('src.import.gba.versions').select(version); require('src.core.game3.profile').reset()
  local cache, encode = require('src.core.game3.dataset').cache(), require('src.core.SaveSerializer').encode
  local made, read, exists = {}, cache.read, cache.exists
  cache.read = function(self, path, ...) return made[path] or NM.bytes(version, path) or read(self, path, ...) end
  cache.exists = function(self, path, ...) return NM.bytes(version, path) ~= nil or exists(self, path, ...) end
  local fs = love.filesystem
  local fread, fload, finfo = fs.read, fs.load, fs.getInfo
  fs.read = function(p, ...) local b = NM.bytes(version, p); return b and require('src.import.CacheBlob').encode(p, b) or fread(p, ...) end
  fs.load = function(p, ...) local b = NM.bytes(version, p); if b then return loadstring(b, '@' .. p) end return fload(p, ...) end
  fs.getInfo = function(p, ...) local b = NM.bytes(version, p); return b and {type = 'file', size = #b} or finfo(p, ...) end
  local data = Kit.sdk.gen3Data()
  local gp, moves, items, national = data.gen3Pokemon, data.gen3Moves._rom, data.gen3Items._byId, {[4] = 4, [5] = 5, [16] = 16, [29] = 29, [151] = 151}
  local X = require('tests.engine._xgen_fixture').raw('emerald')                  -- BULBASAUR and PIKACHU, for a trade with the old games
  for _, id in ipairs {1, 25} do gp._names[id], gp._stats[id], gp._types[id], gp._abilities[id], gp._speciesMeta[id], national[id] = X.names[id], X.stats[id], X.types[id], X.abilities[id], X.meta[id], id end
  for id, move in pairs(X.battleMoves.moves) do if not moves[id] then moves[id], gp._moveNames[id] = move, X.moveNames[id] end end
  items[200] = {name = 'LEFTOVERS', pocket = 'ITEMS', price = 100}
  for k, v in pairs(gp) do Pokemon[k] = v end
  Pokemon._cache, Pokemon._romMoveNames, Pokemon._battleMoves = cache, gp._moveNames, moves
  Pokemon._national = {toNational = national, toSpecies = national}
  local function file(name, t) made['data/generated/gba/' .. name] = encode(t) end
  file('pokemon/names.lua', gp._names); file('pokemon/stats.lua', gp._stats); file('pokemon/types.lua', gp._types); file('pokemon/abilities.lua', gp._abilities); file('pokemon/meta.lua', gp._speciesMeta)
  file('pokemon/battle_moves.lua', {moves = moves}); file('items/pack.lua', {items = items})
  require('src.core.game3.dex').packReader = function(_, name) return name:find('order') and 'return {count = 202}' or 'return {count = 202, toHoenn = {}, toNational = {}}' end
  local picture = love.graphics.newImage('none.png')
  Pokemon._front = setmetatable({}, {__index = function() return {image = picture, w = 64, h = 64} end}); Pokemon._back = Pokemon._front
  Moves._rom, Moves._romLoaded = moves, true
  Moves.BY_NUM = {[1] = 'POUND', [10] = 'SCRATCH', [33] = 'TACKLE', [52] = 'EMBER', [57] = 'SURF'}; Moves._numByName = {}; for id, name in pairs(Moves.BY_NUM) do Moves._numByName[name] = id end
  require('src.core.game3.items_data')._byId = items
  Space.bundle = {text = setmetatable({}, {__index = function(t, k) t[k] = {{t = 'text', s = tostring(k)}, {t = 'eos'}}; return t[k] end}), events = {}, maps = {}, textTables = {}}
  Space.ensureBundle = function() return Space.bundle end
  installed = data
  return data
end

local function mon(species, level, moves, owner, id, item)
  local Pokemon = require('src.core.game3.pokemon')
  local m = {species = species, level = level, moves = moves, personality = id * 1000 + species * 25, item = item or 0, heldItem = item or 0, ivs = {hp = 20, atk = 20, def = 20, spe = 20, spa = 20, spd = 20}, evs = {hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0},
    otName = owner, otId = id, friendship = 70}
  m.exp = require('src.core.game3.summary_data').expForLevel(Pokemon.growthRate(species), level); Pokemon.applyStats(m); m.hp = m.maxHp
  return m
end

local function run(session, data)
  local Runtime = require('src.core.game3.runtime')
  local game = {data = data, session = session, options = {}, phase = 'field', save = {player = {name = session.name}, options = {}}}
  session.game, session.options = nil, session.options or {}
  Runtime.active, Runtime.session, Runtime._game, Runtime._mod = true, session, game, nil
  return game
end

-- A game with a save file. E3D_FLAGS = no: a player who is not Champion yet.
function M.game(P)
  local data, version, path = install(P.mine), P.mine, require('src.core.SaveData').saveFilename()
  local Schema, SaveData, Family = require('src.core.game3.save_schema_firered'), require('src.core.SaveData'), require('src.core.game3.link.family')
  if Family.of(version) == 'rse' then require('src.core.game3.save_sections').newGame = function() end end      -- words and contests of a new game, only in a ROM
  local text, session = love.filesystem.read(path), nil
  if text then
    session = Schema.fromSaveTable(SaveData.decode(text))
  else
    local id = P.first and 11111 or 22222
    session = Schema.newGame({version = version, name = P.name, rngSeed = id, runScript = function() end}); session.trainerId = id
    session.party = {mon(P.first and 25 or 1, 20, {P.first and 84 or 33, 45}, P.name, id), mon(29, 12, {33}, P.name, id)}
    if not Family.isRubySapphire(version) and os.getenv('E3D_FLAGS') ~= 'no' then
      require('src.core.game3.dex').enableNational(session); session.dex.nationalUnlocked = true; session.flags[Family.flag(version, Family.PROGRESS_FLAG[Family.of(version)])] = true
      session.specialSaveWarpFlags = Family.CHAMPION_SAVEWARP
    end
  end
  local game = run(session, data)
  game.saveGame = function() return love.filesystem.write(path, SaveData.encode(Schema.toSaveTable(session))) end
  game.saved = function() return SaveData.decode(love.filesystem.read(path)) end
  if not text then game:saveGame() end
  return game
end

-- Both take the desk of START > ONLINE, option AUTO, and get a link from the room, as Field3 and the engine do it.
local function profile(P) local avatar = {name = P.name, trainerId = 1, gender = 0, version = P.mine, canLinkNationally = os.getenv('E3D_FLAGS') ~= 'no'}
  return {engine = 3, version = P.mine, engineVersion = '1', apiVersion = 2, fingerprint = 'aa', rulesetId = 'g3_link', kind = 'vanilla'}, avatar end
local function sit(P, activity)
  local mine, avatar = profile(P); local start
  Client.on('match_start', function(m) start = m end)
  assert(Client.queueDirect({activity = activity, profile = mine, avatar = avatar, auto = true}) ~= false)
  local found = P.try(function() return start and Client.room() and #Client.room().players == 2 end, os.getenv('E3D_FLAGS') == 'no' and 5 or 20)
  return found and start
end
local function link(P, kind, game)
  local Link = require('src.core.game3.link')
  local t = require('src.core.game3.link.relay_transport').new(Client.roomSession(), {client = Client})
  local live = require('src.link.Game3Link').attach(t, {seat = t:seat(), seats = 2, game = game, linkType = kind}); Link.attach(live)
  P.wait('link', function() Link.update(1 / 60); return live:isReady() end)
  return Link, live, t:seat()
end

function M.fight(P, seat, seed)
  local data = install(P.mine); Version.set(P.mine)
  local party = seat == 0 and {mon(4, 50, {10, 52}, P.name, 1), mon(151, 50, {1, 57}, P.name, 1, 200), mon(16, 50, {33, 10}, P.name, 1)} or {mon(5, 50, {10, 52}, P.name, 2), mon(29, 50, {33}, P.name, 2, 200), mon(151, 50, {1, 52}, P.name, 2)}
  local game = run({version = P.mine, name = P.name, trainerId = seat + 1, secretId = 2, gender = seat, party = party, bag = {}, flags = {}, vars = {}, options = {}, gameStats = {}, store = {flags = {}, vars = {}}}, data)
  local LB, Battle, Ui, Commands = require('src.core.game3.link.battle'), require('src.core.game3.battle'), require('src.core.game3.battle.ui'), require('src.core.game3.battle.commands')
  local Link = require('src.core.game3.link'); if not Link.link then link(P, LB.arenaLinkType(LB.MODE_OF.single), game) end      -- a second battle uses the same link
  local packed, over, began, turns, steps, before = {}, nil, P.now(), 0, 0, nil
  for i, m in ipairs(party) do packed[i] = Protocol.packMon3(m) end
  Ui._pendingCommand = nil
  LB.startArena({mode = 'single', seat = seat, seats = 2, seed = seed, myParty = packed, profile = {rule = {}}, headless = true, autoFight = false, session = Client.roomSession()}, function(r) over = r or 'none' end)
  P.wait('end of the battle', function()
    for _ = 1, Battle.isActive() and 10 or 1 do
      if over then break end
      steps = steps + 1; Link.update(1 / 60); if LB._spec then LB.update(1 / 60) end
      if Battle.isActive() then
        local st = Battle._st
        if Battle._phase == 'command' and Ui._pendingCommand == nil then
          if before ~= st.turn then before = st.turn; turns = turns + 1; if P.kill == 'battle' and turns == 3 then P.die() end; began = P.now() end
          local m, can = st.player.mon, {}
          for i = 1, 4 do if m.moves[i] and (tonumber(m.pp and m.pp[i]) or 0) > 0 then can[#can + 1] = i end end
          Ui._pendingCommand = Commands.playerAction(st, 1, can[(st.turn or 0) % math.max(1, #can) + 1] or 1)
        end
        Battle.update(0, nil)
      end
    end
    return over
  end, 90)
  P.say('result', tostring(over) .. ' ' .. tostring(LB.endReason)); P.say('over', ('%.1f'):format(P.now() - began)); P.say('same.turns', turns)
  local st = Battle.getState and Battle.getState() or Battle._st
  local function hp(list) local t = {}; for i, m in ipairs(list or {}) do t[i] = m.hp end; return table.concat(t, '/') end
  if st then P.say('same.hp', hp(seat == 0 and st.playerParty or st.foeParty) .. ' ' .. hp(seat == 0 and st.foeParty or st.playerParty)) end
end
function M.desk_battle(P) local start = assert(sit(P, 'battle_single'), 'no partner'); M.fight(P, Client.seat(), start.seed) end
-- They sit down again in the same room; one of the two is slow to leave the first battle.
function M.desk_battles(P)
  local start = assert(sit(P, 'battle_single'), 'no partner')
  for _ = 1, 2 do M.fight(P, Client.seat(), start.seed); if not P.first then P.try(function() return false end, 5) end end
end

-- ------- trading

local function party(game) local t = {}; for i, m in ipairs(game.saved().party) do t[i] = m.species .. ':' .. m.otName end; return table.concat(t, ' ') end
local function finish(P, game)
  local LT = require('src.core.game3.link.trade')
  P.try(function() return #LT.pendingTrades() == 0 end, P.kill and 0 or 90)
  P.say('party', party(game)); P.say('pending', #LT.pendingTrades())
end
local function quiet() love.graphics = nil end                    -- no trade film: the engine then steps through it without a screen

local LT = function() return require('src.core.game3.link.trade') end
-- In the UNION ROOM: one puts a Pokemon on the board and the other answers with an invitation.
function M.board_trade(P)
  local game = M.game(P); P.say('before', party(game)); quiet()
  local mine, avatar = profile(P)
  assert(Client.joinPlaza('union', mine, avatar, 40, {xgen = 1}))
  local other = P.wait('other trainer', function() for _, m in ipairs((Client.plaza() or {}).members or {}) do if m.id ~= Client.you().id and m.online ~= false then return m end end end)
  if P.first then assert(Client.invite(other.id, 'trade', {ruleset = 'g3_link', board = {species = 25, level = 20, personality = 7}}, mine))
  else P.wait('invite', function() local i = Client.invites()[1]; return i and (Client.replyInvite(i.id, true) or true) end) end
  P.wait('room', function() return Client.room() and #Client.room().players == 2 and Client.seat() end)
  local Link = link(P, LT().LINKTYPE.TRADE, game)
  local over
  if LT().isLeader() then LT().registerTradeMonAndGetIsEgg(1) else LT().registerTradeMon(1) end
  assert(LT().startUnionRoomTrade(function(got, why) over = got and 'traded' or tostring(why) end))
  P.wait('end of the trade', function() Link.update(1 / 60); LT().update(1 / 60); return over end, 90)
  P.say('state', over)
  Client.leaveRoom(); finish(P, game)
end

function M.desk_trade(P)
  local game = M.game(P); P.say('before', party(game)); quiet()
  if not sit(P, 'trade') then P.say('state', 'nobody'); return finish(P, game) end
  local LT = LT()
  local Link = link(P, LT.LINKTYPE.TRADE, game)
  local over, asked, picked = nil, 0, 0
  LT.startMenu({screen = false, onDone = function(got, why) over = got and 'traded' or tostring(why) end})
  P.wait('end of the trade', function()
    Link.update(1 / 60); LT.update(1 / 60)
    if LT.state == 'menu' and #LT.peerParty > 0 and picked == 0 then
      picked = picked + 1; local ok, why = LT.offer(1)
      if not ok then over = 'refused ' .. tostring(why) end
    end
    if LT.state == 'confirm' and asked == 0 then asked = asked + 1; LT.confirm(true) end
    if LT.state == 'canceled' or LT.state == 'exit' then over = LT.state .. ' ' .. tostring(LT.lastResult) end
    return over
  end, 90)
  P.say('state', over)
  Client.leaveRoom(); finish(P, game)
end
function M.settle(P) local game = M.game(P); quiet(); require('src.core.game3.link.trade').resumePending(); finish(P, game) end

return M
