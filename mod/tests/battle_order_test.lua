-- The 3D bodies follow the battle that is SHOWN, not the one that the engine has worked out already: with its real battle, texts and order of events.
-- A knock-out: the attack, the hit, and only then the fall. ROAR and TRANSFORM: the new Pokemon comes when the picture changes. SUBSTITUTE: the doll
-- is seen. And after the battle nothing of it stays behind.
require('src.core.game3.profile').reset(); require('src.core.GameVersion').set('emerald'); require('src.import.gba.versions').select('emerald')
local P, Moves = require('src.core.game3.pokemon'), require('src.core.game3.battle.moves')
P._types = {}
P.types, P.abilityId, P.national = function() return { 0, 0 } end, function() return 0 end, function(s) return s end
P.adjustFriendshipOnBattleFaint, P.currentMapSec = function() end, function() end
Moves._romLoaded, Moves._numByName, Moves._rom = true, {}, {}
for id = 1, 354 do
  Moves.BY_NUM[id] = 'MOVE' .. id
  Moves._rom[id] = { effect = 0, power = 80, type = 0, accuracy = 100, pp = 20, secondaryEffectChance = 0, target = 0, priority = 0, flags = 0 }
end
local function name(id) return 'MOVE' .. tostring(id) end; P.name = name
Moves.displayName, P.moveName, P.romMoveName = name, name, name
local Adapter = require('src.core.game3.battle.adapter'); Adapter.textSink = function(id) return id end
local State, Engine = require('src.core.game3.battle.state'), require('src.core.game3.battle.engine')
local Anim, AnimSeq, Task = require('src.core.game3.battle.anim'), require('src.core.game3.battle.anim_seq'), require('src.core.game3.task')
local inBattle, Battle = true, { isActive = function() return true end }
package.loaded['src.core.game3.battle'] = setmetatable({ isActive = function() return inBattle end }, { __index = Battle })
Battle = package.loaded['src.core.game3.battle']

-- bodies that only write down what they are told
local log = {}
local function note(what) log[#log + 1] = what end
local function body(dex)
  note(dex .. ' comes')
  return {
    playContext = function(_, n) note(dex .. ' ' .. n) return true end, playMove = function() note(dex .. ' attacks') return true end,
    update = function() return true end, isFinished = function() return false end, draw = function(_) return true end,
    metrics = function() return { height = 52, floor = 0, radius = 10, width = 20 } end, release = function() note(dex .. ' goes') end,
  }
end
local V = { mod = { exports = { modelsEnabled = function() return true end, battleEnabled = function() return true end, models = { apiVersion = 2, newInstance = body } }, log = { warn = print } } }
local cache = { Voxel3D = { vp = {}, eye = { 0, 0, 0 }, focus = { 0, 0, 1 }, tint = { 1, 1, 1 } }, BodyPalette = { body = function() end }, Shadows = { enabled = function() return false end },
  Gen3FieldPixels = { bodies = function(l) for i, b in ipairs(l) do b.draw({}); b.top, b.bottom = .1 * i, .5 end return true end } }
function V.require(n) if not cache[n] then cache[n] = assert(loadfile('lib/' .. n .. '.lua'))(V) end return cache[n] end
function V.data(n) return assert(loadfile('data/' .. n .. '.lua'))(V) end
love = { timer = { getTime = os.clock } }
local function wait(frames, o, key) Anim.tweenStage(frames, function() end, function() if o and o[key] then o[key]() end end) end
Anim.launchMove = function(_, o) note('attack') wait(60, o, 'onEnd') end
Anim.launchSpecial = function(_, o) wait(30, o, 'onEnd') end
Anim.launchShiny = Anim.launchSpecial
Anim.blinkMon = function(_, o) note('hit') wait(20, o, 'onComplete') end
local faint = Anim.faintMon
Anim.faintMon = function(id, o) note('falls') o.playSe = false return faint(id, o) end
local M = V.require('Gen3StadiumModels'); M.install()

local function mon(sp, hp) return { species = sp, level = 20, hp = hp or 60, maxHp = 60, moves = { 33 }, pp = { 35 }, attack = 50, defense = 20, spAtk = 50, spDef = 20, speed = 20 + sp, personality = 1, nickname = 'M' .. sp } end
local function frame() M.update(1 / 60); M.draw({}, { arenaYaw = 0 }, 0, 0, function() return 0 end); Task.update(1 / 60); Anim.update(1 / 60) end
local st, ad
local function battle(t)
  M.reset(); st = State.new(t); Battle._st = st; ad = Adapter.new(st)
  st.rng = function(a, b) return b or a or 0 end
  ad.rng = function() return function(lo, hi) return lo == 1 and hi == 100 and 1 or hi or lo or 0 end end      -- it always hits, and never by chance
  Anim.reset { headless = false }
  for i = 0, 1 do Anim.present(i).visible = true end
  for _ = 1, 5 do frame() end
  log = {}
end
-- `move` is worked out at once and then shown step by step; `each` looks at every frame
local function use(move, each)
  local out = {}
  Engine.resolveMove(st.player, st.enemy, move, 1, ad, st, out)
  AnimSeq.begin(out._anim, function() end)
  for _ = 1, 900 do
    frame()
    if each then each() end
    if not AnimSeq._steps then break end
    AnimSeq.update()
  end
end
local function order(what, ...)
  local at = 0
  for _, want in ipairs { ... } do
    local found
    for i = at + 1, #log do if log[i] == want then found = i break end end
    assert(found, ('%s: "%s" is not there, or too early: %s'):format(what, want, table.concat(log, ', ')))
    at = found
  end
end
local function count(want) local n = 0; for _, l in ipairs(log) do if l == want then n = n + 1 end end return n end

battle { wild = true, playerParty = { mon(1), mon(4) }, foeMon = mon(7, 1) }
use(33)
order('a knock-out', 'attack', 'falls', '7 faint'); assert(count('7 faint') == 1, 'it falls once')
for _ = 1, 60 do frame() end; assert(M.battle():growInScale(st.enemy) == nil, 'the body lies there for the length of its fall')
for _ = 1, 120 do frame() end; assert(M.battle():growInScale(st.enemy) == 0, 'and then it is gone')

battle { playerParty = { mon(1), mon(4) }, foeParty = { mon(7), mon(25) } }
Moves._rom[46].effect, Moves._rom[46].power = 28, 0
use(46, function() if Anim.shownBattler(1, st.enemy).species == 7 then assert(count('25 comes') == 0, 'ROAR: the new one is there too early') end end)
order('ROAR', '7 goes', '25 comes'); assert(count('25 comes') == 1 and count('7 comes') == 0, 'loaded once: ' .. table.concat(log, ', '))

battle { wild = true, playerParty = { mon(132) }, foeMon = mon(7) }
Moves._rom[144].effect, Moves._rom[144].power = 57, 0
local early
use(144, function() if Anim.present(0).pendingTransform and count('7 comes') > 0 then early = true end end)
assert(not early, 'TRANSFORM: changed before the picture did'); order('TRANSFORM', '7 comes')

battle { wild = true, playerParty = { mon(1) }, foeMon = mon(7) }
local function hidden(id) local back = M.hideNative(); local h = Anim.present(id).battlerInvisible == true; back() return h end
assert(hidden(1) and hidden(0))
st.enemy.substituteHP = 15; Anim.setSubstitute(1, true); for _ = 1, 5 do frame() end
assert(not hidden(1) and hidden(0) and M.battle():growInScale(st.enemy) == 0, 'the doll is a flat picture and the body is away')

assert(M.focusRange()); inBattle = false
assert(not M.focusRange() and not M.active and next(M.owned) == nil, 'after the battle the walking view gets nothing of it, and the bodies are released')
print('battle order ok')
