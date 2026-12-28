-- A made-up Gen 2 game with three made-up Pokemon, just enough for the link battle of the engine. GPL-3.0.
local Mon = require('src.battle.gen2.Mon')
local function move(id, power, pp) return {id = id, name = id, power = power, type = 'NORMAL', accuracy = 100, accuracyRaw = 255, pp = pp, effect = 'EFFECT_NORMAL_HIT'} end
local function species(id, index, hp, attack, defense, speed) return {id = id, index = index, name = id, baseStats = {hp = hp, attack = attack, defense = defense, speed = speed, specialAttack = 40, specialDefense = 45}, types = {'NORMAL', 'NORMAL'},
  catchRate = 45, baseExp = 65, growthRate = 'GROWTH_MEDIUM_FAST', genderRatio = 31, levelMoves = {{level = 1, move = 'TACKLE'}}, evolutions = {}} end
local flags = {}; for id, name in pairs(require('src.save_convert.data.gen2_engine_flags').gs) do flags[id + 1] = name end
local DATA = {
  gen2Constants = {engineFlagOrder = flags},
  pokemon = {growthRates = {GROWTH_MEDIUM_FAST = {numerator = 1, denominator = 1, squared = 0, linear = 0, constant = 0}}, QUICK = species('QUICK', 1, 45, 50, 40, 90), SLOW = species('SLOW', 2, 60, 45, 50, 20), TANK = species('TANK', 3, 70, 40, 60, 35)},
  moves = {TACKLE = move('TACKLE', 35, 35), SCRATCH = move('SCRATCH', 40, 35), STRUGGLE = move('STRUGGLE', 50, 1)},
  text = require('tests.gen2_battle_text_fixture')(),
  type_chart = {battleRules = require('tests.gen2_battle_rules_fixture')(), types = {NORMAL = {id = 'NORMAL', index = 0, category = 'physical'}}, matchups = {}},
  items = {LEFTOVERS = {id = 'LEFTOVERS', index = 1, name = 'LEFTOVERS', pocket = 'ITEM', heldEffect = 'HELD_LEFTOVERS'}, KINGS_ROCK = {id = 'KINGS_ROCK', index = 2, name = 'KINGS ROCK', pocket = 'ITEM', heldEffect = 'HELD_FLINCH', heldParameter = 30}},
}
local function fighter(id, level, item)
  local dvs = {attack = 15, defense = 15, speed = 15, special = 15}; dvs.hp = Mon.hpDV(dvs)
  local mon = Mon.new(DATA, id, level, {dvs = dvs}); mon.moves = {{id = 'TACKLE', pp = 35, maxPp = 35}, {id = 'SCRATCH', pp = 35, maxPp = 35}}; mon.item = item
  return mon
end
return function(name, seat)
  local button
  local stack = {list = {}}
  function stack:push(s, ...) self.list[#self.list + 1] = s; if s.enter then s:enter(...) end end
  function stack:pop() return table.remove(self.list) end
  function stack:top() return self.list[#self.list] end
  function stack:clear() self.list = {} end
  function stack:update(dt) local t = self:top(); if t and t.update then t:update(dt) end end
  local party = seat == 0 and {fighter('QUICK', 15), fighter('SLOW', 18, 'LEFTOVERS'), fighter('TANK', 20)} or {fighter('SLOW', 15), fighter('QUICK', 18, 'KINGS_ROCK'), fighter('TANK', 20)}
  return {data = DATA, stack = stack, options = {}, input = {wasPressed = function(_, b) return button == b end, isDown = function() return false end, step = function() end},
    save = {version = 'gold', party = party, player = {name = name, id = 1234}, inventory = {}, pokedex = {seen = {}, caught = {}}}}, function(b) button = b end
end
