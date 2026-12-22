-- Verify underwater seaweed wild Pokemon spawning in wilds/lib/gen3/init.lua
local MB_SEAWEED = 0x22
local MB_SEAWEED_NO_SURFACING = 0x12A
local MB_DEEP_WATER = 0x11

local curDef = {
  id = "EM_UNDERWATER_ROUTE126",
  mapType = 5,
  midLayout = { width = 16, height = 16, pair = "general__underwater" },
}
local function isSeaweedCell(x, y)
  return x >= 8 and x <= 11 and y >= 6 and y <= 9
end

local savedLoaded = {}
local function stub(name, tbl)
  savedLoaded[name] = package.loaded[name]
  package.loaded[name] = tbl
end

stub("src.core.game3.mb", {
  id = function(n)
    if n == "SEAWEED" then return MB_SEAWEED end
    if n == "SEAWEED_NO_SURFACING" then return MB_SEAWEED_NO_SURFACING end
    return nil
  end,
})
stub("src.core.game3.player", { cellX = 6, cellY = 6, px = 96, py = 96, facing = "right" })
stub("src.core.game3.map", {
  current = "EM_UNDERWATER_ROUTE126",
  currentDef = function() return curDef end,
  ensureMidLayout = function() return curDef.midLayout end,
})
stub("src.core.game3.collision", {
  isWater = function(x, y) return x >= 0 and y >= 0 and x < 16 and y < 16 end,
  isWalkable = function() return false end,
  warpAt = function() return nil end,
  behavior = function(x, y)
    if isSeaweedCell(x, y) then return (x + y) % 2 == 0 and MB_SEAWEED or MB_SEAWEED_NO_SURFACING end
    return MB_DEEP_WATER
  end,
  behaviorOn = function(_, x, y)
    if isSeaweedCell(x, y) then return MB_SEAWEED end
    return MB_DEEP_WATER
  end,
})
stub("src.core.game3.objects", { blocks = function() return false end })
stub("src.core.game3.encounters", {
  ensureLoaded = function() end,
  terrainAt = function() return nil end, -- simulate FRLG encounterTypes returning 0/nil on Emerald seaweed
  tableFor = function(map)
    if map == "EM_UNDERWATER_ROUTE126" then
      return { water = { slots = { { species = 170, minLevel = 20, maxLevel = 30 } } } }
    end
    return nil
  end,
})
stub("src.core.game3.pokemon", {
  name = function(s) return s == 170 and "CHINCHOU" or nil end,
  national = function(s) return s end,
  speciesFromNational = function(n) return n end,
})
stub("src.core.game3.field", { interact = function() end, locked = false, running = true })
stub("src.mods.Gen3Compat", { worldBusy = function() return false end })
stub("src.core.game3.dex", { isCaught = function() return false end, nationalEnabled = function() return true end })
stub("src.core.game3.summary_data", { isShiny = function() return false end })

local opts = {
  enabled = true, spawn_density = "normal", water_spawns = "swimming_sprites",
  cave_spawns = "reachable", town_pokemon = false, all_species = false,
  national_dex = false, enable_idle = true, enable_wander = true,
  enable_aggressive = false, enable_hidden = false, random_encounters = true,
}
local function readMod(_, path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

local origLove = _G.love
_G.love = {
  math = { random = math.random },
  graphics = {
    newCanvas = function() return { setFilter = function() end, getDimensions = function() return 16, 144 end } end,
    newShader = function() return {} end,
    push = function() end, pop = function() end, reset = function() end,
    setCanvas = function() end, clear = function() end, setScissor = function() end,
    setColor = function() end, draw = function() end,
  },
}
math.randomseed(42)

-- Stub sub-modules loaded via mod:read
local origRead = readMod
local mod = {
  id = "emerald_3d_voxel_mod",
  world = { game = { phase = "field", session = { party = {} } } },
  exports = {},
  options = { get = function(_, k) return opts[k] end, define = function() end },
  hooks = { wrap = function() end },
  log = { info = function() end },
  read = function(self, path)
    if path == "wilds/lib/gen3/actors.lua" then
      return "return function() local A={base=0,rows={},sprites={}}; function A.add(id,m,x,y,g) local r={id=id,map=m,cellX=x,cellY=y,px=x*16,py=y*16,graphicsId=g,facing='down'}; A.rows[id]=r; return r end; function A.clear() A.rows={} end; return A end"
    end
    if path == "wilds/lib/gen3/settings.lua" then return "return function() return {} end" end
    if path == "wilds/lib/gen3/sheets.lua" then return "return function() return {step=function() end,forget=function() end,get=function() return nil end,span=function() return 16 end} end" end
    if path == "wilds/lib/gen3/presentation.lua" then
      return "return function() return {sprite=function(s) return 100+s end,apply=function() end,ready=function() return true end,flies=function() return false end} end"
    end
    if path == "wilds/lib/gen3/followers.lua" then return "return function() return {rows={},reset=function() end,cross=function() end,update=function() end,leader=function() end} end" end
    if path == "wilds/lib/gen3/flyers.lua" then return "return function() return {reset=function() end,update=function() end} end" end
    if path == "wilds/lib/gen3/catching.lua" then return "return function() return {resetInput=function() end,update=function() end,beginCatch=function() end} end" end
    if path == "wilds/lib/gen3/identity.lua" then return "return function() return {assign=function(r) r.personality=1;r.shiny=false;return r end,begin=function() return true end} end" end
    if path == "wilds/lib/shared_simulation.lua" then return "return {new=function() return {} end}" end
    return origRead(self, path)
  end,
}

local init = assert(loadfile("wilds/lib/gen3/init.lua"))()
init(mod)
local S = mod.exports.wilds
S.update(0.016)

local n = 0
for _, r in pairs(S.spawns) do
  n = n + 1
  assert(r.species == 170, "expected underwater Chinchou (170)")
  assert(r.terrain == "water", "expected water terrain")
  assert(isSeaweedCell(r.cellX, r.cellY), "underwater spawn escaped seaweed patch: " .. r.cellX .. "," .. r.cellY)
end
assert(n > 0, "expected wild Pokemon to spawn in underwater seaweed even when Encounter.terrainAt returns nil")

-- Restore globals
_G.love = origLove
for k, v in pairs(savedLoaded) do package.loaded[k] = v end

print("3/3 checks passed")
