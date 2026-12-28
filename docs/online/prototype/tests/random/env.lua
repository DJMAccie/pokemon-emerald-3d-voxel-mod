-- test world: many players in one Lua process, each with his own disk; real engine code for save, journal, screen, conversion and unpacking
local W = "PROTOTYPE/random"
package.path = "./?.lua;./?/init.lua;" .. W .. "/src/?.lua;" .. W .. "/test/?.lua;WORK/ti/poc/?.lua;" .. package.path
love = require("tests.love_stub")
local Logger = require("src.core.Logger")
for _, k in ipairs({ "warn", "info", "error" }) do Logger[k] = function() end end
local realPrint = print
local E = { out = realPrint, W = W, logs = {} }
print = function(...) local t = {}; for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end; local l = table.concat(t, " "); E.logs[#E.logs + 1] = l end

local F = require("tests.engine._xgen_fixture")
local SaveData = require("src.core.SaveData")
local Save2 = require("src.core.gen2.Save")
local GameVersion = require("src.core.GameVersion")
local Datasets = require("src.online.xgen.Datasets")
local Model = require("src.online.union.TradePrepModel")
local Txn = require("src.online.union.TradeTxn")
local LT = require("src.core.game3.link.trade")
local Json = require("src.link.Json")
E.Json, E.Txn, E.LT, E.Model, E.SaveData = Json, Txn, LT, Model, SaveData

E.gen = tonumber(arg[1]) or 1
E.versions = ({ { "red" }, { "gold", "silver" }, { "emerald" } })[E.gen]
E.raw = {}
for _, v in ipairs(E.versions) do E.raw[v] = F.raw(v) end
-- a Pokemon that evolves by trade, so that the trade evolution runs too
if E.gen == 1 then E.raw.red.pokemon.IVYSAUR.evolutions = { { method = "TRADE", species = "MEWTWO" } }
elseif E.gen == 2 then for _, r in pairs(E.raw) do r.pokemon.IVYSAUR.evolutions = { { method = "EVOLVE_TRADE", into = "UMBREON" } } end
else E.raw.emerald.evolutions[2] = { { method = 5, param = 0, target = 150 } } end
E.data = {}
for v, r in pairs(E.raw) do E.data[v] = assert(Datasets.build(v, r)) end
Model.datasetSource = function(v) return E.data[v] end

if E.gen == 3 then
  require("g3data").install("emerald")
  local P, t = require("src.core.game3.pokemon"), E.raw.emerald
  P._names, P._types, P._stats, P._speciesMeta, P._abilities = t.names, t.types, t.stats, t.meta, t.abilities
  P._learnsets, P._eggMoves, P._evolutions, P._national = t.learnsets, t.eggMoves, t.evolutions, t.national
  P._romMoveNames, P._moveNames, P._battleMoves, P._tmhm, P._byName = t.moveNames, t.moveNames, t.battleMoves.moves, t.tmhm, nil
  require("src.core.game3.save_sections").newGame = function() end
  local Dex = require("src.core.game3.dex")
  Dex.packReader = function(_, rel) return rel:find("order") and "return { count = 202 }" or "return { count = 202, toHoenn = { [25] = 156, [277] = 1, [201] = 201 }, toNational = {} }" end
  Dex.resetPacks()
end

-- ---- disks that can die in the middle of a write
local Disk = {}
Disk.__index = Disk
function E.disk() return setmetatable({ files = {}, dead = false, ops = 0 }, Disk) end
E.current = nil
local fs = {}
local function hit(d, name, body)                    -- true = go on
  if d.dead then return false end
  d.ops = d.ops + 1
  if d.crashAt and d.ops >= d.crashAt then
    d.dead, d.crashAt = true, nil
    local how = E.random(3)                            -- before the write, a torn write, after the write
    if how == 1 and body then d.files[name] = body:sub(1, E.random(#body)) elseif how == 2 then d.files[name] = body end
    return false
  end
  return true
end
function fs.getInfo(n) local b = E.current.files[n]; return b and { type = "file", size = #b } or nil end
function fs.read(n) return E.current.files[n] end
function fs.write(n, b) if hit(E.current, n, b) then E.current.files[n] = b end; return true end
function fs.append(n, b) return fs.write(n, (E.current.files[n] or "") .. b) end
function fs.remove(n) if hit(E.current, n, nil) then E.current.files[n] = nil end; return true end
function fs.createDirectory() return true end
function fs.getDirectoryItems() return {} end
SaveData.portableFs = function() return fs end

-- ---- numbers that can be repeated
local s = 1
function E.seed(n) s = (n * 7919 + 12345) % 2147483647; if s == 0 then s = 1 end end
function E.random(n) s = (s * 16807) % 2147483647; return s % n end

-- ---- Pokemon and saves
local serial = 0
function E.mint(version)
  serial = serial + 1
  local r, data = E.random, E.data[version]
  local pick = ({ { "PIKACHU", "BULBASAUR", "IVYSAUR" }, { "PIKACHU", "BULBASAUR", "IVYSAUR", "CHIKORITA" }, { 25, 1, 2, 152, 277 } })[E.gen]
  local sp = pick[r(#pick) + 1]
  local nat = data.localToNational[sp]
  local level = 25 + r(20)
  local exp = data.species[nat].exp[level] + 1
  local m = { species = sp, level = level, otId = serial }
  local names = { "ZAPPY", "BOB", "LIEF" }
  if E.gen < 3 then
    m.ot, m.dvs = "T", { attack = r(16), defense = r(16), speed = r(16), special = r(16) }
    m.dvs.hp = (m.dvs.attack % 2) * 8 + (m.dvs.defense % 2) * 4 + (m.dvs.speed % 2) * 2 + m.dvs.special % 2
    m.statExp = { hp = r(9000), attack = 1, defense = 2, speed = 3, special = 4 }
    m.moves = { { id = sp == "PIKACHU" and "THUNDERSHOCK" or "TACKLE", pp = 20 } }
    m.nickname = r(2) == 0 and names[r(3) + 1] or nil
    if E.gen == 1 then
      m.exp, m.catchRate = exp, 190
      m.stats = require("src.pokemon.Stats").calc(E.raw[version].pokemon[sp], level, m.dvs, m.statExp)
      m.hp = m.stats.hp
    else
      local Mon, def = require("src.battle.gen2.Mon"), E.raw[version].pokemon[sp]
      m.experience, m.happiness, m.pokerus, m.name = exp, 90, 0, def.name
      m.stats = Mon.stats(def.baseStats, m.dvs, level, m.statExp); m.hp, m.maxHp = m.stats.hp, m.stats.hp
      m.item = r(3) == 0 and "LEFTOVERS" or nil
      m.moves[1].maxPp = 35
    end
  else
    local P = require("src.core.game3.pokemon")
    m.personality, m.otSecretId, m.otName, m.ot = r(65536) * 65536 + r(65536), r(65536), "T", "T"
    m.exp, m.friendship, m.pokeball, m.language = exp, 120, 4, 2
    m.ivs, m.evs = {}, {}
    for _, k in ipairs({ "hp", "atk", "def", "spe", "spa", "spd" }) do m.ivs[k], m.evs[k] = r(32), r(60) end
    m.moves, m.item = { sp == 25 and 84 or 33 }, r(3) == 0 and 200 or 0
    m.heldItem = m.item
    m.nickname = r(2) == 0 and names[r(3) + 1] or data.species[nat].name
    P.applyStats(m); m.hp = m.maxHp
  end
  return m
end

local Schema = E.gen == 3 and require("src.core.game3.save_schema_firered")
function E.newGame(version, name, national)
  local g
  if E.gen == 1 then
    g = { save = { version = version, party = {}, pokedex = { seen = {}, owned = {} }, player = { map = "PALLET_TOWN", x = 5, y = 5, facing = "down", name = name } }, data = E.raw[version] }
  elseif E.gen == 2 then
    local was = GameVersion.get(); GameVersion.set(version)
    local sv = Save2.newGame({ playerName = name }); GameVersion.set(was)
    sv.version = version
    g = { save = sv, data = E.raw[version] }
  else
    local ses = Schema.newGame({ version = version, name = name, rngSeed = 1, runScript = function() end })
    g = { session = ses }
    if national then require("src.core.game3.dex").enableNational(ses) end
  end
  E.party(g)
  return g
end
function E.party(g) local s = g.session or g.save; s.party = s.party or {}; return s.party end

local MAIN = {}
local function finish(g)
  if E.gen == 3 then
    -- the same order of writes as SaveData.save, which is what Game:saveGame ends in
    function g.saveGame()
      local main = SaveData.saveFilename("emerald")
      local text = SaveData.encode(Schema.toSaveTable(g.session))
      local prev = fs.read(main)
      if prev then fs.write(main .. ".bak", prev) end
      fs.write(main .. ".tmp", text); fs.remove(main); fs.write(main, text); fs.remove(main .. ".tmp")
      return true
    end
  end
  return g
end
E.finish = finish
function E.load(version)
  if E.gen == 1 then return finish({ save = assert((SaveData.load(version))), data = E.raw[version] }) end
  if E.gen == 2 then return finish({ save = assert((Save2.load(version))), data = E.raw[version] }) end
  local main = SaveData.saveFilename(version)
  local t
  for _, p in ipairs({ main, main .. ".tmp", main .. ".bak" }) do
    local b = fs.read(p)
    local ok, v = pcall(SaveData.decode, b or "")
    if b and ok and type(v) == "table" then
      t = v
      if p ~= main then fs.write(main, b); fs.remove(main .. ".tmp") end    -- like SaveData.load: the good copy becomes the save file again
      break
    end
  end
  return finish({ session = assert(Schema.fromSaveTable(assert(t, "no save left"))) })
end

function E.identity(rec) return Txn.identityOf(E.gen, rec) end
return E
