local Levels = assert(loadfile("lib/TerrainLevels.lua"))()
local Pairs = assert(loadfile("lib/Gen3Tilesets.lua"))()
local Distance = assert(loadfile("lib/RenderDistance.lua"))({
  require = function(n)
    if n == "ModSetting" then
      return { new = function() return { get = function() return false end } end }
    end
    return {}
  end,
})

local Horizon = assert(loadfile("lib/Gen3Horizon.lua"))({
  require = function(n)
    if n == "TerrainLevels" then return Levels end
    if n == "Gen3Tilesets" then return Pairs end
    if n == "RenderDistance" then return Distance end
    if n == "ScreenBounds" then return assert(loadfile("lib/ScreenBounds.lua"))() end
    if n == "BuildBudget" then return { check = function() end } end
    if n == "Gen3Elevation" then return { field = function() return nil end } end
    if n == "Mat4" then return { translate = function(x, y, z) return { x, y, z } end } end
    if n == "Voxel3D" then return { FACE_SHADE = { [1]=0.84,[2]=0.72,[3]=1.0,[5]=0.90,[6]=0.68 } } end
    return {}
  end,
})

local function makeField(w, h, fn)
  local cells = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local c = fn(x, y)
      c.x, c.y = x, y
      cells[Levels.key(x, y)] = c
    end
  end
  return { width = w, height = h, cells = cells, signature = w .. "x" .. h }
end

local function makeMap(id, w, h, pair, field, mapType)
  return {
    id = id,
    mapType = mapType or 3,
    environment = "ROUTE",
    midLayout = { width = w, height = h, pair = pair or "general__rustboro" },
    _field = field,
  }
end

-- 1. Border-crossing alignment stability: Rustboro <-> Route 115 <-> Route 114
local fRust = makeField(8, 8, function() return { height = 0, floor = true, cls = "PLATEAU", kind = "flat" } end)
local f115 = makeField(8, 12, function(x, y)
  if y < 6 then return { height = 80, floor = false, cls = "MASS", kind = "cliff" } end
  return { height = 16, floor = true, cls = "PLATEAU", kind = "flat" }
end)
local f114 = makeField(8, 8, function(x, y)
  if y < 4 then return { height = 64, floor = false, cls = "MASS", kind = "cliff" } end
  return { height = 32, floor = true, cls = "PLATEAU", kind = "flat" }
end)

local mRust = makeMap("EM_RUSTBORO_CITY", 8, 8, "general__rustboro", fRust, 2)
local m115 = makeMap("EM_ROUTE115", 8, 12, "general__fallarbor", f115, 3)
local m114 = makeMap("EM_ROUTE114", 8, 8, "general__fallarbor", f114, 3)
local fieldFn = function(def) return def._field end

local regionsA = {
  { def = mRust, x = 0, y = 0, w = 8, h = 8, floorField = fRust, floorOffset = 0 },
  { def = m115, x = 0, y = -12, w = 8, h = 12, floorField = f115, floorOffset = -16 },
}
local worldA = {
  { id = "EM_ROUTE115", def = m115, ox = 0, oy = -12 },
  { id = "EM_ROUTE114", def = m114, ox = 0, oy = -20 },
}
local alignedA = Horizon.alignRegions(regionsA, worldA, fieldFn, 160)
local offA = {}
for _, r in ipairs(alignedA) do offA[r.id] = r.floorOffset end
assert(offA.EM_RUSTBORO_CITY == 0, "Rustboro anchor must stay 0")
assert(offA.EM_ROUTE115 == -16, "Route 115 anchor must stay -16")
assert(offA.EM_ROUTE114 ~= nil, "2-hop Route 114 must be aligned")

local regionsB = {
  { def = m115, x = 0, y = 0, w = 8, h = 12, floorField = f115, floorOffset = 0 },
  { def = mRust, x = 0, y = 12, w = 8, h = 8, floorField = fRust, floorOffset = 16 },
  { def = m114, x = 0, y = -8, w = 8, h = 8, floorField = f114, floorOffset = offA.EM_ROUTE114 - offA.EM_ROUTE115 },
}
local worldB = {
  { id = "EM_RUSTBORO_CITY", def = mRust, ox = 0, oy = 12 },
  { id = "EM_ROUTE114", def = m114, ox = 0, oy = -8 },
}
local alignedB = Horizon.alignRegions(regionsB, worldB, fieldFn, 160)
local offB = {}
for _, r in ipairs(alignedB) do offB[r.id] = r.floorOffset end
local shift = offB.EM_ROUTE115 - offA.EM_ROUTE115
assert(offB.EM_RUSTBORO_CITY - offA.EM_RUSTBORO_CITY == shift, "Rustboro relative height snapped")
assert(offB.EM_ROUTE114 - offA.EM_ROUTE114 == shift, "Route 114 relative height snapped")

-- 2. Land routes (mapType=3) included; ocean routes (6), underwater (5) & caves (4) excluded
local mOcean = makeMap("EM_ROUTE126", 8, 8, "general__mossdeep", f114, 6)
local mUnder = makeMap("EM_UNDERWATER_ROUTE126", 8, 8, "general__underwater", f114, 5)
local mCave = makeMap("EM_VICTORY_ROAD_1F", 8, 8, "general__cave", f114, 4)
local alignedLand = Horizon.alignRegions(
  { { def = m114, x = 0, y = 0, w = 8, h = 8, floorField = f114, floorOffset = 0 } },
  {
    { id = "EM_ROUTE126", def = mOcean, ox = 8, oy = 0 },
    { id = "EM_UNDERWATER_ROUTE126", def = mUnder, ox = 0, oy = 8 },
    { id = "EM_VICTORY_ROAD_1F", def = mCave, ox = -8, oy = 0 },
  },
  fieldFn, 160)
assert(#alignedLand == 1 and alignedLand[1].id == "EM_ROUTE114", "ocean/underwater/cave maps must be excluded from horizon meshes")

-- 3. Geometry: flat map skipped, mountain emits bounded verts, tree sides use treeSide (col 6)
local vFlat, _, maxFlat = Horizon.buildGeometry(fRust, "rustboro", 2)
assert(vFlat == nil and maxFlat == 0, "flat map should not emit horizon geometry")
local v115, i115, max115 = Horizon.buildGeometry(f115, "fallarbor", 2)
assert(v115 and #v115 > 0 and #i115 > 0 and max115 == 80, "mountain map should emit geometry up to 80px")
for _, v in ipairs(v115) do
  assert(v[2] >= 0 and v[2] <= 80, "vertex height out of bounds")
  assert(v[4] >= 0 and v[4] <= 1 and v[5] >= 0 and v[5] <= 1, "UV out of bounds")
end

local fTree = makeField(4, 4, function(x, y)
  if x < 2 and y < 2 then return { height = 16, floor = true, cls = "PLATEAU", kind = "tree" } end
  return { height = 0, floor = true, cls = "WATER", kind = "water" }
end)
local vTree = Horizon.buildGeometry(fTree, "lilycove", 2)
local treeSideU, treeSideV = Horizon._biomeUV("lilycove", 6)
local rockSideU, rockSideV = Horizon._biomeUV("lilycove", 2)
local sawTreeSide, sawRockSide = false, false
for _, v in ipairs(vTree) do
  if math.abs(v[4] - treeSideU) < 1e-4 and math.abs(v[5] - treeSideV) < 1e-4 then sawTreeSide = true end
  if math.abs(v[4] - rockSideU) < 1e-4 and math.abs(v[5] - rockSideV) < 1e-4 then sawRockSide = true end
end
assert(sawTreeSide and sawRockSide, "elevated tree must split into treeSide canopy and rockSide cliff")

-- 4. Mossdeep white crater tiles select sootopolis limestone biome row
local fCrater = makeField(4, 4, function(x, y)
  if x < 2 and y < 2 then return { height = 48, floor = false, cls = "MASS", kind = "cliff" } end
  return { height = 0, floor = true, cls = "WATER", kind = "water" }
end)
local layoutWhite = { midAt = function(self, x, y) return (x < 2 and y < 2) and 0x2B1 or 0x170 end }
local vCrater = Horizon.buildGeometry(fCrater, "mossdeep", 2, layoutWhite)
local _, sootV = Horizon._biomeUV("sootopolis", 1)
local sawLimestone = false
for _, v in ipairs(vCrater) do
  if math.abs(v[5] - sootV) < 1e-4 then sawLimestone = true end
end
assert(sawLimestone, "mossdeep white crater mids must select sootopolis limestone row")

-- 5. Horizon haze: native weather + companion weather contraction
local clearHaze = Distance.horizonHaze({0.5,0.7,0.9}, {0,0,0}, {0,0,100,100}, 0, 0)
local rainHaze = Distance.horizonHaze({0.5,0.7,0.9}, {0,0,0}, {0,0,100,100}, 0, 3)
local fogHaze = Distance.horizonHaze({0.5,0.7,0.9}, {0,0,0}, {0,0,100,100}, 0, 8)
local modHaze = Distance.horizonHaze({0.5,0.7,0.9}, {0,0,0}, {0,0,100,100}, 0.002, 0)
assert(clearHaze.horizon == true and clearHaze.start == 960, "clear horizon haze start")
assert(rainHaze.start < clearHaze.start and rainHaze.density > clearHaze.density, "native rain must contract horizon")
assert(fogHaze.start < rainHaze.start and fogHaze.density > rainHaze.density, "sandstorm/fog must contract horizon further")
assert(modHaze.start < clearHaze.start and modHaze.density > clearHaze.density, "companion weather mod must contract horizon")

-- 8. A scene that is still drawn keeps its meshes: the cache may forget a mesh, never release one in use.
do
  local made = 0
  local H2 = assert(loadfile("lib/Gen3Horizon.lua"))({
    require = function(n)
      if n == "TerrainLevels" then return Levels end
      if n == "Gen3Tilesets" then return Pairs end
      if n == "RenderDistance" then return Distance end
      if n == "ScreenBounds" then return assert(loadfile("lib/ScreenBounds.lua"))() end
      if n == "BuildBudget" then return { check = function() end } end
      if n == "Gen3Elevation" then return { field = fieldFn } end
      if n == "Mat4" then return { translate = function(x, y, z) return { x, y, z } end } end
      if n == "Voxel3D" then
        return {
          FACE_SHADE = { [1]=0.84,[2]=0.72,[3]=1.0,[5]=0.90,[6]=0.68 },
          newMesh = function()
            made = made + 1
            return { n = made, release = function(self) self.released = true end }
          end,
        }
      end
      return {}
    end,
  })
  H2.KEEP = 2
  local function hill(id)
    local f = makeField(8, 8, function(x) return { height = x < 4 and 0 or 48, floor = true, cls = "PLATEAU", kind = "flat" } end)
    return makeMap(id, 8, 8, "general__fallarbor", f, 3)
  end
  local function scene(def)
    local c = {}
    H2.prepare(c, { { def = def, x = 0, y = 0, w = 8, h = 8, floorField = def._field, floorOffset = 0 } }, {})
    return c
  end
  local m1, m2, m3, m4 = hill("A"), hill("B"), hill("C"), hill("D")
  local first = scene(m1)
  assert(#first.horizon == 1 and made == 1, "one mesh for one hill map")
  local mesh1 = first.horizon[1].mesh
  scene(m2); scene(m3); scene(m4)
  assert(not mesh1.released, "a mesh in a prepared scene must outlive its place in the cache")
  scene(m3)
  assert(made == 4, "a cached map is not built twice")
  local again = scene(m4)
  scene(m3); scene(m1)
  assert(made == 5, "the map used last stays cached: only the forgotten map is built again")
  assert(not again.horizon[1].mesh.released, "the newest scenes keep their meshes")
  H2.release()
end

print("8/8 checks passed")
