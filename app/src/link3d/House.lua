-- Makes one random POKéMON from the data of the player's own game, as a TRAINER of the same level could have it. GPL-3.0
local Datasets = require("src.online.xgen.Datasets")
local House = {}

-- never given away: the legendary ones, those of events, and UNOWN, whose letters have a list of their own (numbers of the National Dex)
local RARE = { [201] = true }
for _, r in ipairs({ { 144, 146 }, { 150, 151 }, { 243, 245 }, { 249, 251 }, { 377, 386 } }) do for n = r[1], r[2] do RARE[n] = true end end

-- TRAINERS that do not exist. Gen 3 knows if they are a boy (first row) or a girl
local NAMES = { "BRAMBLE", "CINDER", "COPPER", "DRIFT", "GORSE", "QUARRY", "ZEPHYR", "THISTLE",
  "BRACKEN", "LARK", "MOSS", "PEBBLE", "RIPPLE", "SNOWDY", "SORREL", "TANSY" }

local EARLY, LATE = 20, 10     -- an evolution without a level (stone, trade, friendship) from here; nobody waits longer than this many levels with one that has a level
local BY_LEVEL = { [4] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true, [14] = true } -- Gen 3 numbers its ways to evolve

local function levelOf(data, evo)
  if data.generation == 3 then return BY_LEVEL[evo.method] and tonumber(evo.param) or nil end
  local level = tonumber(evo.level)
  return level and level > 1 and level or nil
end

-- does this kind of POKéMON exist at this level? No early evolutions, no CATERPIE of level 80
local function fits(data, n, level)
  local chain = Datasets.chain(data, n)
  for i = 2, #chain do
    for _, evo in ipairs(data.species[chain[i]].evolutions) do
      if evo.into == chain[i - 1] and level < (levelOf(data, evo) or EARLY) then return false end
    end
  end
  for _, evo in ipairs(data.species[n].evolutions) do if level > (levelOf(data, evo) or 100) + LATE then return false end end
  local first = data.species[n].levelMoves[1]
  return first ~= nil and first.level <= level
end

-- data = the table of Datasets, given = { national =, level = } of the POKéMON that goes away, allowed(species) = the rules of the story or nil,
-- random(n) = 0 to n - 1. Gives a record that the engine can unpack and the name of its TRAINER, or nil
function House.make(data, given, allowed, random)
  local level = math.max(2, math.min(100, given.level - 2 + random(5)))
  local chain, list = Datasets.chain(data, given.national), {}
  for n, sp in pairs(data.species) do
    local own = Datasets.chain(data, n)
    if not RARE[n] and own[#own] ~= chain[#chain] and fits(data, n, level) and (not allowed or allowed(sp)) then list[#list + 1] = n end
  end
  if #list == 0 then return nil end
  table.sort(list)
  local sp = data.species[list[random(#list) + 1]]
  local ids, seen = {}, {}
  for _, row in ipairs(sp.levelMoves) do -- like a wild one: the last four moves it learned
    if row.level <= level and not seen[row.move] then
      seen[row.move], ids[#ids + 1] = true, row.move
      if #ids > 4 then table.remove(ids, 1) end
    end
  end
  local moves, who = {}, random(#NAMES)
  for i, id in ipairs(ids) do moves[i] = { id = data.moves[id].localKey, pp = data.moves[id].pp, ppUps = 0 } end
  local rec, name = { species = sp.localKey, level = level, moves = moves, otId = random(65536) }, NAMES[who + 1]
  if data.generation < 3 then
    rec.ot = name
    rec.dvs = { attack = random(16), defense = random(16), speed = random(16), special = random(16) } -- also decide on shiny and boy or girl
    rec.statExp = { hp = 0, attack = 0, defense = 0, speed = 0, special = 0 }
    if data.generation == 1 then rec.exp, rec.catchRate = sp.exp[level], sp.catchRate
    else rec.experience, rec.happiness, rec.pokerus = sp.exp[level], 70, 0 end
    return rec, name
  end
  rec.exp, rec.nickname, rec.otName, rec.otSecretId, rec.otGender = sp.exp[level], sp.name, name, random(65536), who < #NAMES / 2 and 0 or 1
  rec.personality = random(65536) * 65536 + random(65536)
  rec.nature = rec.personality % 25
  rec.abilityNum = (sp.abilities[2] or 0) ~= 0 and rec.personality % 2 or 0
  rec.ability = sp.abilities[rec.abilityNum + 1]
  rec.ivs, rec.evs = {}, {}
  for _, k in ipairs({ "hp", "atk", "def", "spe", "spa", "spd" }) do rec.ivs[k], rec.evs[k] = random(32), 0 end
  rec.item, rec.friendship, rec.pokerus, rec.language, rec.pokeball, rec.markings, rec.ribbons = 0, sp.friendship or 70, 0, 2, 4, 0, 0
  rec.metLocation, rec.metLevel, rec.metGame = 254, level, require("src.core.GameVersion").gameCode(data.version) -- 254 = "met in a trade"
  rec.modernFatefulEncounter = false
  return rec, name
end

return House
