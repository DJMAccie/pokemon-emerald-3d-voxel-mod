-- From the project root, luajit app/tests/wonder_test.lua [game folder of app/assemble.sh]. WONDER TRADE in all 11 games, on a disk that can break at every step.
-- The code of the engine is real: conversion, unpacking, Pokedex, evolution, save files, menus, text boxes. There is no ROM here, so the POKéMON, moves, maps and pictures are made up.
local GAME = arg[1] or os.tmpname()
if not arg[1] then os.remove(GAME); local ok = os.execute('bash app/assemble.sh ' .. GAME .. ' > /dev/null'); assert(ok == 0 or ok == true, 'app/assemble.sh') end
package.path = GAME .. '/?.lua;' .. GAME .. '/?/init.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;' .. package.path
local real, said = print, {}
local fine, trace = xpcall(function()
love = require('tests.love_stub')
print = function(...) said[#said + 1] = table.concat({...}, ' ') end
local Logger = require('src.core.Logger'); for _, k in ipairs {'warn', 'info', 'error'} do Logger[k] = function() end end
local Version, SaveData, Save2 = require('src.core.GameVersion'), require('src.core.SaveData'), require('src.core.gen2.Save')
local Datasets, Model, Txn = require('src.online.xgen.Datasets'), require('src.online.union.TradePrepModel'), require('src.online.union.TradeTxn')
local House, Wonder = require('src.link3d.House'), require('src.link3d.Wonder')
local seed = 1
local function rnd(n) seed = seed * 16807 % 2147483647; return seed % n end
love.math.random = function(a, b) if not b then a, b = 1, a end; return a + rnd(b - a + 1) end

-- ---- made-up POKéMON with the numbers of the real Pokedex. A family of 7: 1 -16-> 2 -36-> 3, 4 -stone or friendship-> 5, 6 -trade-> 7
local MAX, MOVES, HM = {151, 251, 386}, {165, 251, 354}, {[15] = 'CUT', [19] = 'FLY', [57] = 'SURF', [70] = 'STRENGTH', [148] = 'FLASH', [127] = 'WATERFALL', [250] = 'WHIRLPOOL', [249] = 'ROCK SMASH', [291] = 'DIVE'}
local RARE = {[201] = 1}; for _, r in ipairs {{144, 146}, {150, 151}, {243, 245}, {249, 251}, {377, 386}} do for n = r[1], r[2] do RARE[n] = 1 end end
local function word(n) local s = ''; for _ = 1, 3 do s = string.char(65 + n % 26) .. s; n = math.floor(n / 26) end; return s end
local function evo(n, gen)
  local k, to, way = (n - 1) % 7, n + 1, nil
  if k == 0 then way = {'level', 16} elseif k == 1 then way = {'level', 36} elseif k == 3 then way = {gen > 1 and n % 2 == 0 and 'friend' or 'stone'} elseif k == 5 then way = {'trade'} end
  if way and to <= MAX[gen] and not RARE[n] and not RARE[to] then return to, way[1], way[2] end
end
local function learn(n, gen) local list = {}; for i, level in ipairs {1, 1, 4, 8, 13, 19, 25, 31, 40, 50} do list[i] = {level, (n * 7 + i * 13) % MOVES[gen] + 1} end; return list end
local function inside(n) return n <= 251 and n or n == 292 and 303 or n == 278 and 317 or n + 25 end -- the numbers inside a cartridge of generation 3; SHEDINJA is 303 and always has 1 HP
local function raw(gen)
  if gen < 3 then
    local out = {pokemon = {}, moves = {}, items = {LEFTOVERS = {id = 'LEFTOVERS', name = 'LEFTOVERS', index = 146}, FLOWER_MAIL = {id = 'FLOWER_MAIL', name = 'FLOWER MAIL', index = 158}}}
    for id = 1, MOVES[gen] do local key = 'M' .. id; out.moves[key] = {index = id, id = key, name = HM[id] or 'MOVE ' .. word(id), type = 'NORMAL', power = 40, pp = 20, accuracy = 100} end
    for n = 1, MAX[gen] do
      local key, to, how, level = 'P' .. n, evo(n, gen)
      local way = {level = {'LEVEL', 'EVOLVE_LEVEL'}, stone = {'ITEM', 'EVOLVE_ITEM'}, trade = {'TRADE', 'EVOLVE_TRADE'}, friend = {0, 'EVOLVE_HAPPINESS'}}
      local d = {id = key, name = 'MON' .. word(n), dex = n, types = {'NORMAL', 'NORMAL'}, baseStats = {hp = 40 + n % 90, attack = 50, defense = 50, speed = 50, special = 50, specialAttack = 50, specialDefense = 50},
        catchRate = 45, growthRate = gen == 1 and 'MEDIUM_SLOW' or 'GROWTH_MEDIUM_SLOW', genderRatio = ({0, 31, 127, 254, 255})[n % 5 + 1], tmhm = {}, evolutions = {}}
      if to then d.evolutions[1] = {method = way[how][gen], level = level or gen == 1 and 1 or nil, species = 'P' .. to, into = 'P' .. to, item = how == 'stone' and 'LEFTOVERS' or nil} end
      d[gen == 1 and 'learnset' or 'levelMoves'] = {}
      if gen == 1 then d.level1Moves = {} end
      for _, r in ipairs(learn(n, gen)) do
        if gen == 1 and r[1] == 1 then table.insert(d.level1Moves, 'M' .. r[2]) else table.insert(d.learnset or d.levelMoves, {level = r[1], move = 'M' .. r[2]}) end
      end
      out.pokemon[key] = d
    end
    if gen == 2 then out.pokemon.growthRates = {GROWTH_MEDIUM_SLOW = {numerator = 6, denominator = 5, squared = -15, linear = 100, constant = 140}} end
    return out
  end
  local t = {names = {[0] = '??????????'}, national = {toNational = {}, toSpecies = {}}, types = {}, stats = {}, meta = {}, abilities = {}, learnsets = {}, eggMoves = {}, evolutions = {}, battleMoves = {moves = {}}, moveNames = {[0] = '-'},
    tmhm = {machines = {}, learnsets = {}}, tutor = {moves = {}, learnsets = {}}, typeNames = {[0] = 'NORMAL'}, items = {items = {[200] = {name = 'LEFTOVERS'}, [121] = {name = 'ORANGE MAIL', fieldUseName = 'ItemUseOutOfBattle_Mail'}}}}
  for id = 1, MOVES[3] do t.moveNames[id] = HM[id] or 'MOVE ' .. word(id); t.battleMoves.moves[id] = {type = 0, power = 40, pp = 20, accuracy = 100, priority = 0, effect = 0} end
  for n = 1, MAX[3] do
    local i, to, how, level = inside(n), evo(n, 3)
    t.names[i], t.national.toNational[i], t.national.toSpecies[n], t.types[i], t.learnsets[i], t.eggMoves[i] = 'MON' .. word(n), n, i, {0, 0}, learn(n, 3), {}
    t.stats[i], t.abilities[i] = {hp = 40 + n % 90, atk = 50, def = 50, spe = 50, spa = 50, spd = 50}, {65, n % 3 == 0 and 34 or 0}
    t.meta[i] = {genderRatio = ({0, 31, 127, 254, 255})[n % 5 + 1], growthRate = n % 6, friendship = 70, catchRate = 45}
    t.evolutions[i] = to and {{method = ({level = 4, stone = 7, trade = 5, friend = 1})[how], param = level or how == 'stone' and 95 or 0, target = inside(to)}} or {}
  end
  return t
end
local RAW = {raw(1), raw(2), raw(3)}
local GAMES = {red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2, ruby = 3, sapphire = 3, emerald = 3, firered = 3, leafgreen = 3}
local ORDER, DATA = {'red', 'blue', 'yellow', 'gold', 'silver', 'crystal', 'ruby', 'sapphire', 'emerald', 'firered', 'leafgreen'}, {}
for _, v in ipairs(ORDER) do DATA[v] = assert(Datasets.build(v, RAW[GAMES[v]])) end
Model.datasetSource = function(v) return DATA[v] end
local Dex, P3 = require('src.core.game3.dex'), require('src.core.game3.pokemon')
local HOENN, count = {}, 0; for n = 3, 386, 2 do if count < 190 then count = count + 1; HOENN[inside(n)] = count end end
Dex.packReader = function(_, rel) local t = {}; for i, n in pairs(HOENN) do t[#t + 1] = ('[%d]=%d'):format(i, n) end; return 'return {count = 202, order = {}, toNational = {}, toHoenn = {' .. table.concat(t, ',') .. '}}' end
Dex.resetPacks()
do
  local t = RAW[3]
  P3._names, P3._types, P3._stats, P3._speciesMeta, P3._abilities, P3._learnsets, P3._eggMoves = t.names, t.types, t.stats, t.meta, t.abilities, t.learnsets, t.eggMoves
  P3._evolutions, P3._national, P3._romMoveNames, P3._moveNames, P3._battleMoves, P3._tmhm = t.evolutions, t.national, t.moveNames, t.moveNames, t.battleMoves.moves, t.tmhm
end

-- ---- a disk that can die or be full at one step
local disk
local fs = {}
local function files() return disk.files end
-- how: 'cut' = the power is off from here, 'full' = no write works from here, 'once' = only this one does not. half = a part of the text is there
local function step(name, body)
  if disk.dead then return false end
  disk.ops = disk.ops + 1
  if disk.at and (disk.ops == disk.at or disk.how == 'full' and disk.ops > disk.at) and (body or disk.how == 'cut') then
    if disk.how == 'cut' then disk.dead = true end
    if body and disk.half then files()[name] = body:sub(1, math.floor(#body * disk.half)) elseif disk.after and disk.how == 'cut' then files()[name] = body end
    return false
  end
  return true
end
function fs.getInfo(n) return files()[n] and {type = 'file', size = #files()[n]} or nil end
function fs.read(n) return files()[n] end
function fs.write(n, b) if not step(n, b) then return disk.dead and true or false, 'No space left' end; files()[n] = b; return true end
function fs.append(n, b) return fs.write(n, (files()[n] or '') .. b) end
function fs.remove(n) if step(n) then files()[n] = nil end; return true end
function fs.createDirectory() return true end
function fs.getDirectoryItems() return {} end
SaveData.portableFs = function() return fs end
local function newDisk(from) disk = {files = {}, ops = 0}; for k, v in pairs(from and from.files or {}) do disk.files[k] = v end; return disk end
newDisk()

-- ---- games and POKéMON
local Runtime = require('src.core.game3.runtime')
local Schema, Game1, Game2, Game3 = require('src.core.game3.save_schema_firered'), require('src.core.Game'), require('src.core.Game2'), require('src.core.Game3')
require('src.core.game3.save_sections').newGame = function() end
local session
Runtime.getSession = function() return session end
local serial = 0
local function mon(version, n, level, change)
  local gen, data = GAMES[version], DATA[version]
  serial = serial + 1
  local rec = assert(House.make(data, {national = 0, level = level}, function(sp) return sp.national == n end, rnd), 'no ' .. n .. ' at level ' .. level)
  rec.ot, rec.otName, rec.otId = 'RED', gen == 3 and 'RED' or nil, serial
  local report = Model.convert(version, version, rec); assert(report.ok, 'the test itself')
  local m = assert(Txn.newAdapter({data = RAW[gen]}, version):native(report.final))
  for k, v in pairs(change or {}) do m[k] = v end
  return m
end
local function game(version, party, national)
  Version.set(version)
  local gen, g = GAMES[version], nil
  if gen == 3 then require('src.import.gba.versions').select(version); require('src.core.game3.profile').reset() end
  if gen == 1 then g = setmetatable({save = SaveData.newGame and SaveData.newGame(version) or {}, data = RAW[1]}, {__index = Game1}); g.save.version = version
    g.save.player = g.save.player or {}; g.save.player.name, g.save.player.id = 'RED', 1; g.save.pokedex = {seen = {}, owned = {}}
  elseif gen == 2 then g = setmetatable({save = Save2.newGame({playerName = 'RED'}), data = RAW[2]}, {__index = Game2}); g.save.version = version
  else session = Schema.newGame({version = version, name = 'RED', rngSeed = 1, runScript = function() end})
    if national then Dex.enableNational(session); session.national_dex_unlocked, session.dex.nationalUnlocked = true, true end
    g = setmetatable({session = session, phase = 'field', data = {}}, {__index = Game3})
  end
  (g.session or g.save).party = party
  return g, Txn.newAdapter(g, version)
end
local function load(version)
  if GAMES[version] == 1 then return SaveData.load(version) elseif GAMES[version] == 2 then return Save2.load(version) end
  local t = SaveData.load(version); return t and Schema.fromSaveTable(t)
end
local function ids(version, party) local t, a = {}, Txn.newAdapter({}, version); for i, m in ipairs(party) do t[i] = Txn.identityOf(GAMES[version], a:pack(m)) end; return table.concat(t, ' ') end
local function flat(t) return require('src.core.SaveSerializer').encode(t) end

-- 1. thousands of random POKéMON: legal, near the level, no rare ones, a mix, only what this game knows
for _, v in ipairs(ORDER) do
  local gen, data = GAMES[v], DATA[v]
  for _, national in ipairs(gen == 3 and {false, true} or {false}) do
    local g, adapter = game(v, {}, national)
    local kinds, names, most, shiny, far, total = {}, {}, 0, 0, 0, (v == 'red' or v == 'gold') and 5000 or gen == 3 and 1000 or 500
    for i = 1, total do
      local n; repeat n = rnd(MAX[gen]) + 1 until not RARE[n]
      local level = i % 9 == 0 and rnd(4) + 2 or rnd(99) + 2
      local rec, trainer = Wonder.partner(adapter, {species = data.nationalToLocal[n], level = level}); assert(rec, v .. ': nothing for level ' .. level)
      local to = data.localToNational[rec.species]
      local sp = data.species[to]
      local a, b = Datasets.chain(data, n), Datasets.chain(data, to); assert(not RARE[to] and a[#a] ~= b[#b], 'not the family of the one that goes')
      assert(math.abs(rec.level - level) <= 2 and rec.level >= 2 and rec.level <= 100, 'level')
      local k = (to - 1) % 7
      assert((k ~= 1 or data.species[to - 1].evolutions[1] == nil or rec.level >= 16) and (k ~= 2 or not sp.evolvesFrom or rec.level >= 36) and (k ~= 4 and k ~= 6 or not sp.evolvesFrom or rec.level >= 20), 'evolved too early')
      assert(k ~= 0 or #sp.evolutions == 0 or rec.level <= 26, 'waited too long')
      if gen == 3 and not national then assert(v:find('red') or v:find('green') or HOENN[rec.species], 'not in HOENN'); assert(not (v:find('red') or v:find('green')) or to <= 151, 'not in KANTO') end
      assert(#rec.moves >= 1 and #rec.moves <= 4)
      for _, m in ipairs(rec.moves) do
        local ok; for _, row in ipairs(sp.levelMoves) do ok = ok or data.localToMove[m.id] == row.move and row.level <= rec.level end
        assert(ok and m.pp == 20, 'a move it can have')
      end
      local name = rec.otName or rec.ot; assert(name == trainer and #name <= 7 and name ~= 'RED')
      local m = assert(adapter:native(rec)); assert(m.hp == (m.maxHp or m.stats.hp) and m.hp > 0 and (rec.item or 0) == 0, ('%s hp %s of %s'):format(sp.name, m.hp, tostring(m.maxHp)))
      assert(Model.convert(v, v, adapter:pack(m)).ok, 'it can be traded again')
      if gen == 3 then
        for _, c in ipairs {{'nature', m.personality % 25}, {'metLocation', 254}, {'metLevel', m.level}, {'metGame', Version.gameCode(v)}, {'nickname', sp.name}, {'friendship', 70}} do assert(m[c[1]] == c[2], c[1] .. ' ' .. tostring(m[c[1]])) end
        shiny = shiny + (P3.isShiny and P3.isShiny(m) and 1 or 0)
      elseif gen == 2 then shiny = shiny + (m.shiny and 1 or 0) end
      kinds[to] = (kinds[to] or 0) + 1; most = math.max(most, kinds[to]); names[name] = true
    end
    local different, who = 0, 0; for _ in pairs(kinds) do different = different + 1 end; for _ in pairs(names) do who = who + 1 end
    assert(different >= (gen == 3 and not national and 100 or gen == 1 and 120 or 180) and most < total / 12 and who == 16 and shiny <= 8, ('%s: %d kinds, one came %d times of %d, %d names, %d shiny'):format(v, different, most, total, who, shiny))
    real(('%-9s %5d random ones, %3d kinds, %d shiny%s'):format(v, total, different, shiny, gen == 3 and (national and ', National Dex' or ', own region') or ''))
  end
end
assert(#said == 0, said[1])

-- 2. the trade itself: one goes, one comes, everything else stays; the Pokedex knows it; the evolution of a trade; and the save on the disk says the same
local function party(v) return {mon(v, 25, 30), mon(v, 1, 12), mon(v, 51, 41)} end
local function owns(v, save, species) local d = GAMES[v] == 3 and save.dex or save.pokedex; if GAMES[v] == 3 then return Dex.isCaught(save.dex, species) end; return (d.owned or d.caught)[species] == true and d.seen[species] == true end
local partner = Wonder.partner
local function comes(v, n, level) Wonder.partner = function(adapter) local rec = adapter:pack(mon(v, n, level)); rec.ot, rec.otName, rec.otId = 'MOSS', GAMES[v] == 3 and 'MOSS' or nil, 777; return Model.convert(v, v, rec).final, 'MOSS' end end
for _, v in ipairs(ORDER) do
  local gen, data = GAMES[v], DATA[v]
  newDisk(); local g, adapter = game(v, party(v), true); local save = adapter:save()
  local one, two, three = save.party[1], save.party[2], save.party[3]
  local before = ids(v, {one, three})
  Wonder.partner = partner
  local t = assert(Wonder.swap(adapter, 2))
  assert(#save.party == 3 and save.party[1] == one and save.party[3] == three and save.party[2] ~= two and t.sent == two, v .. ': only this one changed')
  local new = adapter:pack(save.party[2])
  assert(owns(v, save, new.species), v .. ': the Pokedex');
  assert(gen == 3 or save.party[2].traded, 'grows faster, as every traded one')
  local again = assert(load(v)); assert(ids(v, again.party) == ids(v, save.party) and ids(v, {again.party[1], again.party[3]}) == before and owns(v, again, new.species), v .. ': the save on the disk')
  assert(not files()[SaveData.saveFilename(v) .. '.tmp'])
  -- it evolves by the trade
  comes(v, 6, 30); t = assert(Wonder.swap(adapter, 1))
  assert(t.name == data.species[6].name and t.evolved == data.species[7].name and adapter:pack(t.received).species == data.nationalToLocal[6], v .. ': evolved ' .. tostring(t.evolved))
  assert(adapter:pack(save.party[1]).species == data.nationalToLocal[7] and owns(v, save, data.nationalToLocal[7]) and owns(v, save, data.nationalToLocal[6]), v .. ': both in the Pokedex')
  again = load(v); assert(ids(v, again.party) == ids(v, save.party) and adapter:pack(again.party[1]).species == data.nationalToLocal[7])
  assert(Model.convert(v, v, adapter:pack(save.party[1])).ok, 'after it evolved it can be traded with real TRAINERS')
  assert(gen < 3 or flat(save.questLog or {}):find('MOSS') == nil, 'nothing about another TRAINER in the story')
end

-- a full party with an EGG, trade after trade in the same save: always six, the others stay as they are, the disk says the same, never the same one twice
Wonder.partner = partner
for _, v in ipairs(ORDER) do
  newDisk(); local list = {}; for i, n in ipairs {25, 3, 51, 25, 3, 3} do list[i] = mon(v, n, ({5, 100, 36, 6, 50, 99})[i]) end
  local g, adapter = game(v, list); local save, swaps = adapter:save(), 0; if GAMES[v] > 1 then list[4].isEgg = true end
  for _ = 1, 20 do
    local i, was, seen = rnd(6) + 1, {}, {}; for k, m in ipairs(save.party) do was[k] = {m, flat(m)} end
    if not Wonder.look(adapter, i, 'A_POKECENTER') then
      assert(Wonder.swap(adapter, i)); swaps = swaps + 1; assert(#save.party == 6 and ids(v, load(v).party) == ids(v, save.party), v .. ': the disk')
      for k, m in ipairs(save.party) do assert((m == was[k][1] and flat(m) == was[k][2]) == (k ~= i), v .. ': only this one'); assert(m.isEgg or m.hp > 0 and Model.convert(v, v, adapter:pack(m)).ok, v) end
      for id in ids(v, save.party):gmatch('%S+') do assert(not seen[id], v .. ': a copy'); seen[id] = true end
    end
  end
  assert(swaps > 5, v .. ': ' .. swaps)
end

-- 3. the power goes, or the disk is full, at every step of the trade: afterwards the party in the save is the old one or the new one, never something between
Wonder.partner = partner
for _, v in ipairs {'red', 'yellow', 'gold', 'crystal', 'ruby', 'emerald', 'firered'} do
  local cuts, old, new, halves = 0, 0, 0, 0
  for _, how in ipairs {{'cut'}, {'cut', after = true}, {'cut', half = 0}, {'cut', half = 0.6}, {'full'}, {'full', half = 0.4}, {'once'}, {'once', half = 0.4}} do
    local at = 1
    repeat
      newDisk(); local g, adapter = game(v, party(v), true); assert(adapter:write()); assert(adapter:write())
      local save, was = adapter:save(), nil
      if v == 'emerald' then save.party[1].nickname = 'NEW NAME' end                                       -- not in the save file yet: must not get lost either
      was = ids(v, save.party); local whole = {flat(save.party), flat(save.pokedex or {}), flat(save.dex or {})}
      disk.ops, disk.at, disk.how, disk.half, disk.after = 0, at, how[1], how.half, how.after
      local t, why = Wonder.swap(adapter, 2)
      local hit = disk.ops >= at
      if how[1] ~= 'cut' then
        local now = ids(v, save.party)
        if t then assert(now ~= was, v) else
          assert((why == 'save' or why == 'half') and now == was, v .. ': still in the party'); halves = halves + (why == 'half' and 1 or 0); assert(flat(save.party) == whole[1] and flat(save.pokedex or {}) == whole[2] and flat(save.dex or {}) == whole[3], v .. ': and nothing else changed') end
      end
      if why == 'half' then disk.at = nil; assert(adapter:write()) end                                      -- the text asks for a save by the player: then the old party is on the disk too
      newDisk(disk); local back = load(v); assert(back, ('%s: no save left, %s at step %d'):format(v, how[1], at))
      local found, mine = ids(v, back.party), {was, ids(v, save.party)}
      assert(found == mine[1] or found == mine[2] or hit and #back.party == 3 and found:find(ids(v, {save.party[1]}), 1, true) and found:find(ids(v, {save.party[3]}), 1, true), v .. ': something between')
      if how[1] ~= 'cut' and (t or why == 'half') then assert(found == mine[2], v .. ': it said that it was done, or that it was not') end
      if found == was then old = old + 1 else new = new + 1 end
      cuts, at = cuts + 1, at + 1
    until not hit
  end
  assert(old > 10 and new > 5 and halves > 0); real(('%-9s %d times the power went or the disk was full: %d times the old party, %d times the new one'):format(v, cuts, old, new))
end

-- 4. nothing can be saved (TOUR), nothing found, the party changed: nothing happens
for _, v in ipairs(ORDER) do
  newDisk(); local g, adapter = game(v, party(v), true); local save = adapter:save(); local was = flat(save.party)
  g.writeSave, g.saveGame = function() return false end, function() return false end
  local t, why = Wonder.swap(adapter, 1); assert(not t and why == 'save' and flat(save.party) == was and next(files()) == nil, v .. ': TOUR')
  g.writeSave, g.saveGame = nil, nil
  Wonder.partner = function() end; t, why = Wonder.swap(adapter, 1); assert(not t and why == 'none' and flat(save.party) == was)
  Wonder.partner = partner; local write = adapter.write
  adapter.write = function(self) save.party[1], save.party[2] = save.party[2], save.party[1]; return write(self) end
  t, why = Wonder.swap(adapter, 1); assert(not t and why == 'busy', v .. ': another one stands there')
end

-- 5. who has to stay, and the warning
for _, v in ipairs(ORDER) do
  local gen = GAMES[v]
  local function look(list, i, change, map) local g, adapter = game(v, list, true); if change then change(adapter:save(), adapter) end; return Wonder.look(adapter, i, map) end
  local no, name, move = look({mon(v, 25, 30), mon(v, 1, 12)}, 1); assert(no == nil and name == DATA[v].species[25].name and not move, tostring(no) .. tostring(move))
  assert(look({mon(v, 25, 30)}, 1):find('last POKéMON that can battle'), 'the last one')
  assert(look({mon(v, 25, 30), mon(v, 1, 12, {hp = 0})}, 1):find('last POKéMON'), 'the others fainted')
  assert(look({mon(v, 25, 30, {hp = 0}), mon(v, 1, 12)}, 1) == nil, 'this one fainted: it may go')
  local cut = mon(v, 25, 30); cut.moves[1] = gen == 3 and 15 or {id = 'M15', pp = 20, maxPp = 20}
  local CENTER = gen == 1 and 'VIRIDIAN_POKECENTER' or gen == 2 and 'POKECENTER_2F' or 'FR_VIRIDIAN_CITY_POKEMON_CENTER_1F'
  local function knows(n, ...) local m = mon(v, n, 20); for i, id in ipairs {...} do m.moves[i] = gen == 3 and id or {id = 'M' .. id, pp = 20, maxPp = 20} end; return m end
  for _, map in ipairs {CENTER, 'INDIGO_PLATEAU_LOBBY', 'SEVII_ONE_ISLAND_POKECENTER'} do no, name, move = look({cut, mon(v, 1, 12)}, 1, nil, map); assert(no == nil and move == 'CUT', 'an HM move: a warning') end
  -- the only one with an HM move could be the only way off an island: not where there is no PC
  for _, map in ipairs {'ROUTE_20', 'SEAFOAM_ISLANDS_B4F', 'EM_ROUTE124', false} do no = look({cut, mon(v, 1, 12)}, 1, nil, map); assert(no and no:find('is the only one here that knows CUT.\fYou could get stuck', 1, true), v .. ': ' .. tostring(no)) end
  no, name, move = look({cut, knows(1, 15)}, 1); assert(no == nil and move == 'CUT', 'another one knows it too')
  for _, list in ipairs {{57, 15}, {15, 57}} do no = look({knows(25, unpack(list)), knows(1, 15)}, 1); assert(no and no:find('knows SURF'), v .. ': every HM move counts: ' .. tostring(no)) end
  if gen > 1 then local egg = knows(1, 15); egg.isEgg = true; assert(look({cut, mon(v, 1, 12), egg}, 1):find('only one here'), 'an EGG can not CUT') end
  if gen > 1 then
    assert(look({mon(v, 25, 30, {isEgg = true}), mon(v, 1, 12)}, 1):find('EGG'))
    assert(look({mon(v, 25, 30), mon(v, 1, 12, {isEgg = true})}, 1):find('last POKéMON'), 'an EGG does not battle')
    local item, mail = gen == 2 and 'LEFTOVERS' or 200, gen == 2 and 'FLOWER_MAIL' or 121
    assert(look({mon(v, 25, 30, {item = item, heldItem = gen == 3 and item or nil}), mon(v, 1, 12)}, 1):find('is holding LEFTOVERS.\fIt would be gone'))
    assert(look({mon(v, 25, 30, {item = mail, heldItem = gen == 3 and mail or nil}), mon(v, 1, 12)}, 1):find('is holding MAIL'))
  end
  -- a trade with a real TRAINER that was cut off
  newDisk(); no = look({mon(v, 25, 30), mon(v, 1, 12)}, 1, function(save, adapter) assert(Txn.journalPut(v, {key = 'a', at = os.time(), out = {identity = Txn.identityOf(gen, adapter:pack(save.party[1]))}})) end); assert(no:find('did not end yet'), no)
  no = look({mon(v, 25, 30), mon(v, 1, 12)}, 1); assert(no == nil, 'another one may go')
end
newDisk()
do
  local g, adapter = game('emerald', {mon('emerald', 25, 30), mon('emerald', 1, 12)}, true)
  local LT = require('src.core.game3.link.trade'); local text = flat({v = 1, entries = {{room = 'r', digest = 'd', at = os.time(), sent = adapter:pack(session.party[1])}}})
  LT.journalIo = {read = function() return text end, write = function() return true end, remove = function() return true end}
  assert(Wonder.look(adapter, 1):find('did not end yet') and Wonder.look(adapter, 2) == nil); LT.journalIo = nil
end

-- 6. RED to CRYSTAL with the real menus: START > WONDER, every box, every way back, and the trade
local StateStack, Font = require('src.core.StateStack'), require('src.render.Font')
local input = {pressed = {}}
function input:wasPressed(k) return self.pressed[k] == true end
input.isDown, input.heldRepeat, input.wasRepeated = input.wasPressed, function() return false end, function() return false end
local Screens = require('src.ui.Screens')
require('src.core.gen2.EngineFlags').bind(require('tests.fixture_data.gen2_engine_flags').GOLD)
RAW[2].gen2Trade = {}
RAW[2].text = setmetatable({}, {__index = function(_, key) return 'text' end})                          -- the words of the ROM
for _, v in ipairs {'red', 'yellow', 'gold', 'crystal'} do
  local gen = GAMES[v]
  local g, adapter, boxes, save
  local function frame(key) input.pressed = key and {[key] = true} or {}; local top = g.stack:top(); if top and top.update then top:update(1 / 60) end; input.pressed = {} end
  local function top() return g.stack:top() end
  local function text() local b, t = top(), {}; for _, page in ipairs(b and b.pages or {}) do for _, line in ipairs(page) do t[#t + 1] = line end end; return table.concat(t, ' '):gsub('%s+', ' ') end
  local function read(what) for _ = 1, 400 do if text():find(what, 1, true) then break end; frame() end; assert(text():find(what, 1, true), ('%s: "%s", not "%s"'):format(v, text(), what))
    for _, page in ipairs(top().pages) do assert(#page <= 4); for _, line in ipairs(page) do assert(Font.width(line) <= 144, 'too long for the box: ' .. line) end end
    local b = top(); for _ = 1, 3000 do if top() ~= b then return end; frame('a') end; error('stays: ' .. what) end
  local function answer(key) for _ = 1, 40 do frame() end; frame(key); for _ = 1, 30 do frame() end end
  local function visit(list, change)
    newDisk(); g, adapter = game(v, list or party(v)); save = g.save
    g.stack, g.input, g.modStatus = StateStack.new and StateStack.new() or setmetatable({states = {}}, {__index = StateStack}), input, nil
    local world = {player = {surfing = false, moving = false, cellX = 1, cellY = 1, facing = 'down'}, map = {id = 'HOME', def = {}}, playerState = 0, mapScenes = {}, update = function() end,
      eventTables = {tradeTexts = setmetatable({}, {__index = function(_, key) return 'Bye {STRBUF}!' end}), tradeBuffers = {}}}
    if gen == 1 then g.overworld = world; g.stack:push(world); world.captureSave = function() end else g.world = world; world.acceptsMenuInput = function() return not world.busy end end
    if change then change(world) end
    if gen == 1 then Screens.push(g, 'StartMenu') else Screens.push(g, 'Gen2StartMenu', {save = save, onClose = function() g.stack:pop() end, onChoose = function() error('not this row') end}) end
    local menu, row = top(), nil
    for i, item in ipairs(menu.items) do if item.label == 'WONDER' then row = i; assert(menu.items[i + 1].label == 'QUIT', 'before QUIT') end end
    assert(row, v .. ': the row'); if gen == 2 then for _, d in ipairs(menu.items[row].desc) do assert(#d <= 10) end end
    while (menu.list or menu).index ~= row do frame('down') end
    frame('a'); frame('a')                                                                             -- pressed twice
    boxes = g.stack
    return world
  end
  local home = gen == 1 and 1 or 0
  local function back(what) for _ = 1, 60 do if #g.stack.states == home then return end; frame() end; error(v .. ': not back in the field: ' .. what .. ' "' .. text() .. '"') end
  local function pick(i) for _ = 2, i do frame('down') end; frame('a') end
  local NAME = DATA[v].species
  -- B in the list, NO, B at the question: nothing happens
  visit(); local was = flat(save.party); read('get a random one'); frame('b'); back('B in the list')
  Screens.push(g, 'PartyMenu', {}); g.stack:pop()
  assert(flat(save.party) == was and next(files()) == nil)
  for _, key in ipairs {'a', 'b'} do visit(); read('get a random one'); pick(2); read("can't get " .. NAME[1].name .. ' back. Give it away?'); answer(key); assert(top() and top().pages == nil, 'the list again'); frame('b'); back(key); assert(#save.party == 3 and next(files()) == nil, 'NO is the first answer') end
  -- the trade, and it evolves; the animation to its end or away with B. A is pressed all the time: nothing happens twice
  for _, skip in ipairs {false, true} do
    comes(v, 6, 13); local swaps, swap = 0, Wonder.swap; Wonder.swap = function(...) swaps = swaps + 1; return swap(...) end
    local one = visit() and save.party[1]; read('get a random one'); pick(1); read('Give it away?'); frame('up'); answer('a')
    for _ = 1, 200 do if swaps > 0 then break end; frame('a') end
    assert(swaps == 1 and save.party[1] ~= one and adapter:pack(save.party[1]).species == 'P7' and ids(v, load(v).party) == ids(v, save.party), v .. ': saved before the animation')
    local anim = top(); assert(anim.pages == nil and (gen == 1 and anim.phase or gen == 2 and anim.frame), v .. ': the animation')
    local frames = 0; while top() == anim do frame(skip and frames == 30 and 'b' or 'a'); frames = frames + 1; assert(frames < 6000, 'the animation ends') end
    assert(skip and frames == 31 or not skip and frames > 300, v .. ': ' .. frames .. ' frames'); if not skip then real(('%-9s the animation takes %d seconds, B skips it'):format(v, frames / 60)) end
    read('You got ' .. NAME[6].name .. '!'); read(NAME[6].name .. ' evolved into ' .. NAME[7].name .. '!'); back('done')
    Wonder.swap = swap; assert(swaps == 1 and #save.party == 3, 'once')
    -- a second visit with this save: no explanation
    require('src.link3d.Wonder').open(g, gen); assert(top().pages == nil, 'the list at once'); frame('b'); back('the second visit')
  end
  if gen == 2 then comes(v, 25, 13); visit(nil, function(world) world.eventTables = {} end); read('get a random one'); pick(1); read('Give it away?'); frame('up'); answer('a'); read('You got ' .. NAME[25].name .. '!'); back('without pictures') end
  Wonder.partner = partner
  -- who has to stay: it says why and shows the list again
  visit({mon(v, 25, 30), mon(v, 1, 12, {hp = 0})}); read('get a random one'); pick(1); read('last POKéMON that can battle'); frame('b'); back('the last one')
  local cut = mon(v, 25, 30); cut.moves[1] = {id = 'M15', pp = 20, maxPp = 20}; visit({cut, mon(v, 1, 12)}); read('get a random one'); pick(1); read('is the only one here that knows CUT. You could get stuck. Please do this in a POKéMON CENTER.'); frame('b'); back('CUT')
  visit({cut, mon(v, 1, 12)}, function(world) world.map.id = 'POKECENTER_2F' end); read('get a random one'); pick(1); read('knows CUT. You may need that move'); answer('b'); frame('b'); back('CUT in a center')
  if gen == 2 then visit({mon(v, 25, 30, {item = 'LEFTOVERS'}), mon(v, 1, 12)}); read('get a random one'); pick(1); read('is holding LEFTOVERS'); frame('b'); back('item') end
  for _, few in ipairs {{}, {mon(v, 25, 30)}} do visit(few); read('at least two'); back('too few') end
  -- not here and not now; and what is not idle any more at YES
  for _, w in ipairs {{'on the water', function(world) world.player.surfing = true; world.playerState = require('src.world.gen2.FieldMoves').PLAYER_SURF end}, {"can't do that now", function(world) world.map.id = 'UNION_ROOM' end}, {"can't do that now", function() g.linkSession = {} end},
    {"can't do that now", function(world) world.busy, world.transitioning = true, true end}} do visit(nil, w[2]); read(w[1]); back(w[1]) end
  local world = visit(); read('get a random one'); pick(2); read('Give it away?'); world.busy, world.transitioning = true, true; frame('up'); answer('a'); read("can't do that now. Nothing was traded"); back('late'); assert(next(files()) == nil)
  -- a full disk
  visit(); was = flat(save.party); read('get a random one'); pick(2); read('Give it away?'); disk.at, disk.how = 1, 'full'; frame('up'); answer('a'); read("couldn't be saved. Nothing was traded"); back('full'); assert(flat(save.party) == was)
  disk.at = nil; visit(); local swap = Wonder.swap; Wonder.swap = function() return nil, 'half' end; read('get a random one'); pick(2); read('Give it away?'); frame('up'); answer('a'); read('went wrong. Nothing was traded. Please SAVE the game yourself now.'); back('half'); Wonder.swap = swap
end
-- no row in the Bug Catching Contest
do
  local Contest = require('src.core.gen2.BugContest'); local active = Contest.isActive; Contest.isActive = function() return true end
  local g = game('gold', party('gold')); g.stack = {}
  for _, item in ipairs(Screens.get and require('src.ui.gen2.StartMenu').new(g, {save = g.save}).items or require('src.ui.gen2.StartMenu').new(g, {save = g.save}).items) do assert(item.label ~= 'WONDER') end
  Contest.isActive = active
end

-- 7. the five games of generation 3: START > ONLINE > WONDER TRADE, without a connection, in the real boxes and lists. The map and the player are not real
local TextIR = require('src.core.game3.scripting.text_ir')
local Space, Player, Warp = require('src.core.game3.scripting.space'), require('src.core.game3.player'), require('src.core.game3.warp')
Space.ensureBundle = function() return {text = setmetatable({}, {__index = function(_, k) return TextIR.fromAscii(k == 'gText_Yes' and 'YES' or k == 'gText_No' and 'NO' or 'text') end})} end
package.loaded['src.ui.game3.rs.font_faces'] = {load = function(_, name, language) return {name = name, language = language, nativeIndexed = true, widths = setmetatable({}, {__index = function() return 6 end}), quads = {}, boundaryQuads = {}, height = 16, pitch = 16, letterSpacing = 0, glyphs = 256} end}
package.loaded['src.online.Connect'] = {start = function() error('WONDER TRADE needs no connection') end, state = function() return 'offline' end}
local Field3, Link, Field, Task, Hud = require('src.link3d.Field3'), require('src.core.game3.link'), require('src.core.game3.field'), require('src.core.game3.task'), require('src.ui.game3.hud')
local Message, Choice, Party, Stack, Scene = require('src.ui.game3.message'), require('src.ui.game3.choice'), require('src.ui.game3.party_menu'), require('src.ui.game3.stack'), require('src.core.game3.trade_scene')
Player.syncSavePosition = function() end
for name, f in pairs(require('src.ui.game3.rs.party_chrome')) do if type(f) == 'function' then package.loaded['src.ui.game3.rs.party_chrome'][name] = function() return true end end end -- pictures again
do local icon = {}; for i = 1, 2 do icon[i] = 0 end; Party.heldItemSheet = function() return {image = love.graphics.newImage('x'), quads = setmetatable({}, {__index = function() return icon end}), w = 8, h = 8} end end
require('src.core.game3.audio').isCryFinished = function() return true end                              -- no sound here
for _, v in ipairs {'emerald', 'ruby', 'sapphire', 'firered', 'leafgreen'} do
  local rs, data, g, save = v == 'ruby' or v == 'sapphire', DATA[v], nil, nil
  local function frame(key)
    input.pressed = key and {[key] = true} or {}
    local layer, list = Stack.top() or false, Choice.generation
    Task.update(1 / 60); Message.tick(); Hud.update(g, 1 / 60, layer, list); input.pressed = {}
  end
  local function text() if Message._pages and not rs then local t = {}; for _, p in ipairs(Message._pages) do t[#t + 1] = type(p) == 'table' and (p.text or p.plain) or tostring(p) end; return table.concat(t, ' '):gsub('%s+', ' ') end; return (Message.currentPage():gsub('%s+', ' ')) end
  local function free() return not Field.isLocked() and not Message.isOpen() and not Choice.isOpen() and not Stack.busy() end
  local function untilTrue(what, fn) for _ = 1, 3000 do if fn() then return end; frame() end; error(('%s: %s did not happen; on the screen: %s; %s'):format(v, what, text(), tostring(said[#said])), 2) end
  local function read(what)
    untilTrue('"' .. what .. '"', function() return Message.isOpen() and text():find(what, 1, true) end)
    for _ = 1, 60 do if not Message.isOpen() or Choice.isOpen() then return end; for _ = 1, 90 do frame() end; if not Choice.isOpen() then frame('a') end; if Message.isOpen() and not rs and not text():find(what, 1, true) then return end end
    error('"' .. what .. '" stays')
  end
  local function visit(list, change)
    newDisk(); g = game(v, list or party(v), true); save = session
    g.input, g.data = input, {maps = {HERE_ROUTE101 = {mapType = 1, warps = {}}}}
    Runtime._game, Runtime._mod = g, nil
    session.store = session.store or {flags = {}, vars = {}}; Space.store, Space.mapId, session.map, session.x, session.y = session.store, 'HERE_ROUTE101', 'HERE_ROUTE101', 5, 5
    Player.cellX, Player.cellY, Player.surfing, Player.underwater, Player.biking, Player.facing, Player.elevation, Player.moving = 5, 5, false, false, false, 'down', 3, false
    Link.link, Field._locks, Space.vm = nil, {}, nil
    if change then change() end
    Field3.open(g, session); Field3.open(g, session)                                                    -- pressed twice
    assert(Field.isLocked(), 'the player stands still')
  end
  local function row(n) untilTrue('the list', Choice.isOpen); for _ = 2, n do frame('down') end; frame('a') end
  local function pick(i) untilTrue('the party', Party.isOpen); for _ = 1, 5 do frame() end; for _ = 2, i do frame('down') end; frame('a') end
  local function out(what) untilTrue(what .. ': free again', free); assert(Field3.busy == nil) end
  local WONDER = 5
  visit(); local was = flat(save.party); row(WONDER); read('get a random one'); untilTrue('the party', Party.isOpen); frame('b'); out('B in the party'); assert(flat(save.party) == was and next(files()) == nil)
  for _, key in ipairs {'a', 'b'} do visit(); was = flat(save.party); row(WONDER); read('get a random one'); pick(2); read('Give it away?'); assert(Choice.isOpen() and Choice.cursor == 2, 'NO first'); frame(key); untilTrue('the party again', Party.isOpen); frame('b'); out(key); assert(flat(save.party) == was and next(files()) == nil) end
  for _, skip in ipairs {false, true} do
    comes(v, 6, 13); visit(); local one, two = save.party[1], save.party[2]; row(WONDER); read('get a random one'); pick(1); read('Give it away?'); frame('up'); frame('a'); frame('a')
    untilTrue('the animation', Scene.isOpen)
    assert(save.party[1] ~= one and save.party[2] == two and save.party[1].species == data.nationalToLocal[7] and ids(v, load(v).party) == ids(v, save.party), v .. ': saved before the animation')
    local frames = 0; while Scene.isOpen() do frame(skip and frames == 60 and 'b' or frames % 2 == 0 and 'a' or nil); frames = frames + 1; assert(frames < 7100, 'the animation ends') end
    assert(not skip or frames < 110, 'B skips it')
    if not skip then real(('%-9s the animation without the pictures of the ROM takes %d seconds'):format(v, frames / 60)) end
    read('You got ' .. data.species[6].name .. '!'); read(data.species[6].name .. ' evolved into ' .. data.species[7].name .. '!'); out('done'); assert(#save.party == 3)
  end
  Wonder.partner = partner
  visit({mon(v, 25, 30), mon(v, 1, 12, {hp = 0})}); row(WONDER); read('get a random one'); pick(1); read('last POKéMON'); untilTrue('the party again', Party.isOpen); frame('b'); out('the last one')
  visit({mon(v, 25, 30, {item = 200, heldItem = 200}), mon(v, 1, 12)}); row(WONDER); read('get a random one'); pick(1); read('is holding LEFTOVERS'); untilTrue('the party again', Party.isOpen); frame('b'); out('item')
  local surf = mon(v, 25, 30); surf.moves[1] = 57
  visit({surf, mon(v, 1, 12)}); row(WONDER); read('get a random one'); pick(1); read('is the only one here that knows SURF'); untilTrue('the party again', Party.isOpen); frame('b'); out('SURF')
  visit({surf, mon(v, 1, 12)}, function() Space.mapId = 'HERE_POKEMON_CENTER_1F'; g.data.maps[Space.mapId] = {mapType = 8, warps = {}} end); row(WONDER); read('get a random one'); pick(1); read('knows SURF. You may need that move'); frame('b'); untilTrue('the party again', Party.isOpen); frame('b'); out('SURF in a center')
  for _, few in ipairs {{}, {mon(v, 25, 30)}} do visit(few); row(WONDER); read('at least two'); out('too few') end
  -- TOUR: nothing can be saved
  visit(); g.saveGame = function() return false end; was = flat(save.party); row(WONDER); read('get a random one'); pick(2); read('Give it away?'); frame('up'); frame('a'); read("couldn't be saved. Nothing was traded"); out('TOUR'); assert(flat(save.party) == was and next(files()) == nil)
  visit(); local swap = Wonder.swap; Wonder.swap = function() return nil, 'half' end; row(WONDER); read('get a random one'); pick(2); read('Give it away?'); frame('up'); frame('a'); read('The save went wrong.'); out('half'); Wonder.swap = swap
  -- a script starts, a battle, the water: not now
  local world = {isRunning = function() return true end, tick = function() end}
  visit(nil, function() Space.vm = world end); read("can't do that now"); Space.vm = nil; out('a script')
  visit(); row(WONDER); read('get a random one'); pick(2); read('Give it away?'); Space.vm = world; frame('up'); frame('a'); read("can't do that now. Nothing was traded"); Space.vm = nil; out('late'); assert(next(files()) == nil)
  for _, line in ipairs(said) do assert(not line:find('^%[wonder%]') and not line:find('^%[online%]') and not line:find('error'), line) end
end
end, function(e) return debug.traceback(e, 2) end)
print = real
if not arg[1] then os.execute('rm -rf ' .. GAME) end
if not fine then print(trace); print('last words of the engine: ' .. tostring(said[#said])); os.exit(1) end
print('ok')
