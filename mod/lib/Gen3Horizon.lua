-- Simplified distant terrain / mountain horizon built from aligned floorFields
local V = ...

local Budget = V.require("BuildBudget")
local Distance = V.require("RenderDistance")
local Elevation = V.require("Gen3Elevation")
local Levels = V.require("TerrainLevels")
local Bounds = V.require("ScreenBounds")
local Mat4 = V.require("Mat4")
local Pairs = V.require("Gen3Tilesets")
local Voxel3D = V.require("Voxel3D")

local M = {}

M.STEP = 2       -- coarse grid cell span (2x2 cells = 32x32 world px)
M.REACH = 160    -- cells around current map (~2560 world px)
M.TREE_H = 24    -- canopy lift for forest ridges
M.MIN_H = 16     -- skip completely flat maps (no mountain relief)
M.KEEP = 32      -- cached per-map static meshes

-- Tileset-secondary biome palette (R-43): {rockTop, rockSide, grass, tree, sand, treeSide}
local BIOME_COLS = 6
local BIOMES = {
  default     = { {0.68,0.50,0.42}, {0.48,0.33,0.28}, {0.36,0.64,0.36}, {0.24,0.50,0.26}, {0.78,0.72,0.46}, {0.18,0.38,0.20} },
  fallarbor   = { {0.74,0.71,0.55}, {0.54,0.52,0.38}, {0.48,0.58,0.40}, {0.34,0.46,0.30}, {0.76,0.72,0.52}, {0.25,0.35,0.23} },
  lavaridge   = { {0.64,0.44,0.36}, {0.45,0.29,0.24}, {0.44,0.58,0.34}, {0.26,0.48,0.24}, {0.76,0.68,0.44}, {0.19,0.36,0.18} },
  lilycove    = { {0.67,0.49,0.42}, {0.47,0.32,0.27}, {0.36,0.64,0.36}, {0.24,0.50,0.26}, {0.78,0.72,0.46}, {0.18,0.38,0.20} },
  rustboro    = { {0.67,0.53,0.44}, {0.48,0.35,0.29}, {0.36,0.64,0.36}, {0.24,0.50,0.26}, {0.78,0.72,0.46}, {0.18,0.38,0.20} },
  mauville    = { {0.66,0.52,0.43}, {0.47,0.34,0.28}, {0.38,0.64,0.36}, {0.25,0.50,0.26}, {0.78,0.72,0.46}, {0.19,0.38,0.20} },
  fortree     = { {0.62,0.48,0.40}, {0.44,0.32,0.26}, {0.32,0.58,0.32}, {0.20,0.44,0.22}, {0.76,0.70,0.46}, {0.15,0.33,0.17} },
  mossdeep    = { {0.68,0.50,0.42}, {0.48,0.33,0.28}, {0.36,0.64,0.36}, {0.24,0.50,0.26}, {0.78,0.72,0.46}, {0.18,0.38,0.20} },
  sootopolis  = { {0.82,0.83,0.80}, {0.64,0.66,0.65}, {0.38,0.62,0.42}, {0.26,0.48,0.30}, {0.78,0.74,0.54}, {0.19,0.36,0.23} },
  ever_grande = { {0.64,0.54,0.46}, {0.46,0.37,0.31}, {0.36,0.64,0.38}, {0.24,0.50,0.28}, {0.78,0.72,0.46}, {0.18,0.38,0.21} },
}
local BIOME_ORDER = {
  "default", "fallarbor", "lavaridge", "lilycove", "rustboro",
  "mauville", "fortree", "mossdeep", "sootopolis", "ever_grande",
}
local BIOME_ROW = {}
for i, name in ipairs(BIOME_ORDER) do BIOME_ROW[name] = i end

local paletteImg
local function paletteImage()
  if paletteImg then return paletteImg end
  if not (love and love.image and love.image.newImageData
          and love.graphics and love.graphics.newImage) then return nil end
  local rows = #BIOME_ORDER
  local ok, img = pcall(function()
    local data = love.image.newImageData(BIOME_COLS, rows)
    for r, name in ipairs(BIOME_ORDER) do
      local cols = BIOMES[name]
      for c = 1, BIOME_COLS do
        local rgb = cols[c]
        data:setPixel(c - 1, r - 1, rgb[1], rgb[2], rgb[3], 1)
      end
    end
    local image = love.graphics.newImage(data)
    image:setFilter("nearest", "nearest")
    image:setWrap("clamp", "clamp")
    data:release()
    return image
  end)
  if ok and img then paletteImg = img end
  return paletteImg
end

local function biomeUV(secondary, col)
  local row = BIOME_ROW[secondary] or 1
  return (col - 0.5) / BIOME_COLS, (row - 0.5) / #BIOME_ORDER
end
M._biomeUV = biomeUV

local function isWhiteCraterMid(mid)
  if not mid then return false end
  return (mid >= 0x2A8 and mid <= 0x2BA)
    or (mid >= 0x338 and mid <= 0x33A)
    or (mid >= 0x340 and mid <= 0x34F)
end

local function isOutdoor(def)
  if not (def and def.midLayout) then return false end
  local mt = tonumber(def.mapType)
  if mt == 5 or mt == 6 then return false end
  local spec = Pairs.resolve(def.midLayout.pair)
  if Pairs.cave(spec) then return false end
  return Pairs.outdoor(def)
end

local function touching(a, b)
  local side = (a.x + a.w == b.x or b.x + b.w == a.x) and a.y < b.y + b.h and b.y < a.y + a.h
  local top = (a.y + a.h == b.y or b.y + b.h == a.y) and a.x < b.x + b.w and b.x < a.x + a.w
  return side or top
end

local function pairDelta(a, b)
  local ra = { x = a.x, y = a.y, w = a.w, h = a.h, floorField = a.floorField }
  local rb = { x = b.x, y = b.y, w = b.w, h = b.h, floorField = b.floorField }
  Levels.align({ ra, rb })
  return rb.floorOffset
end

-- Align current + direct regions (anchored) and 2-hop world maps deterministically.
function M.alignRegions(regions, world, fieldFn, reach)
  local root = regions and regions[1]
  if not (root and root.def and root.def.midLayout) then return {} end
  fieldFn = fieldFn or Elevation.field
  reach = reach or M.REACH
  local list, byDef = {}, {}
  for i, r in ipairs(regions) do
    if isOutdoor(r.def) then
      local hadField = r.floorField ~= nil
      local f = r.floorField or fieldFn(r.def)
      if Budget and Budget.check then Budget.check() end
      local anchored = i == 1 or hadField
      local entry = {
        def = r.def, id = r.def.id or tostring(i),
        x = r.x, y = r.y, w = r.w, h = r.h,
        floorField = f, floorOffset = anchored and (r.floorOffset or 0) or nil,
        anchored = anchored, hops = i == 1 and 0 or (anchored and 1 or nil),
      }
      list[#list + 1] = entry
      byDef[r.def] = entry
    end
  end
  local extra = {}
  for _, e in ipairs(world or {}) do
    local d = e.def
    if d and not byDef[d] and isOutdoor(d) then
      local L = d.midLayout
      local ox, oy = e.ox or 0, e.oy or 0
      if ox + L.width > -reach and ox < root.w + reach
         and oy + L.height > -reach and oy < root.h + reach then
        extra[#extra + 1] = { def = d, id = e.id or d.id or "", x = ox, y = oy, w = L.width, h = L.height }
      end
    end
  end
  table.sort(extra, function(a, b) return a.id < b.id end)
  for _, e in ipairs(extra) do
    e.floorField = fieldFn(e.def)
    if Budget and Budget.check then Budget.check() end
    list[#list + 1] = e
    byDef[e.def] = e
  end
  for _ = 1, 8 do
    local changed = false
    for _, b in ipairs(list) do
      if not b.anchored and b.floorField then
        local bestOff, bestHops, bestId
        for _, a in ipairs(list) do
          if a ~= b and a.floorField and a.floorOffset ~= nil and touching(a, b) then
            local d = pairDelta(a, b)
            if d ~= nil then
              local cand = a.floorOffset + d
              local hops = (a.hops or 1) + 1
              local better = bestOff == nil or hops < bestHops
                or (hops == bestHops and (math.abs(cand) < math.abs(bestOff)
                  or (math.abs(cand) == math.abs(bestOff) and (cand < bestOff or (cand == bestOff and a.id < bestId)))))
              if better then bestOff, bestHops, bestId = cand, hops, a.id end
            end
          end
        end
        if bestOff ~= nil and (b.floorOffset == nil or bestOff ~= b.floorOffset or bestHops < (b.hops or 99)) then
          b.floorOffset, b.hops, changed = bestOff, bestHops, true
        end
      end
    end
    if not changed then break end
  end
  for _, r in ipairs(list) do r.floorOffset = r.floorOffset or 0 end
  return list
end

local FACE = Voxel3D.FACE_SHADE or { [1]=0.84, [2]=0.72, [3]=1.0, [5]=0.90, [6]=0.68 }

local function altShade(base, h)
  local k = math.max(0.86, math.min(1.06, 0.86 + 0.18 * ((h or 0) / 128)))
  return base * k
end

local function pushQuad(verts, idx, x1,y1,z1, x2,y2,z2, x3,y3,z3, x4,y4,z4, u, v, sh)
  local b = #verts
  verts[b + 1] = { x1, y1, z1, u, v, sh }
  verts[b + 2] = { x2, y2, z2, u, v, sh }
  verts[b + 3] = { x3, y3, z3, u, v, sh }
  verts[b + 4] = { x4, y4, z4, u, v, sh }
  local k = #idx
  idx[k + 1], idx[k + 2], idx[k + 3] = b + 1, b + 2, b + 3
  idx[k + 4], idx[k + 5], idx[k + 6] = b + 1, b + 3, b + 4
end

local function emitSide(verts, idx, x1, z1, x2, z2, yLo, yHi, base, isTree, faceSh, ru, rv, tu, tv)
  if yHi <= yLo then return end
  if isTree then
    local split = math.max(yLo, base)
    if yHi > split then
      pushQuad(verts, idx, x1,split,z1, x2,split,z2, x2,yHi,z2, x1,yHi,z1, tu, tv, altShade(faceSh, (split + yHi) * 0.5))
    end
    if split > yLo then
      pushQuad(verts, idx, x1,yLo,z1, x2,yLo,z2, x2,split,z2, x1,split,z1, ru, rv, altShade(faceSh, (yLo + split) * 0.5))
    end
  else
    pushQuad(verts, idx, x1,yLo,z1, x2,yLo,z2, x2,yHi,z2, x1,yHi,z1, ru, rv, altShade(faceSh, (yLo + yHi) * 0.5))
  end
end

-- Build simplified stepped terrain mesh in map-local coordinates.
function M.buildGeometry(field, secondary, step, layout)
  if not (field and field.cells and field.width and field.height) then return nil, nil, 0 end
  step = step or M.STEP
  local w, h = field.width, field.height
  local gw, gh = math.ceil(w / step), math.ceil(h / step)
  local checkWhite = secondary == "mossdeep" and layout and layout.midAt
  local grid = {}
  local mapMax = 0
  for gy = 0, gh - 1 do
    local row = {}
    grid[gy] = row
    local y0, y1 = gy * step, math.min(h - 1, (gy + 1) * step - 1)
    for gx = 0, gw - 1 do
      local x0, x1 = gx * step, math.min(w - 1, (gx + 1) * step - 1)
      local topH, rock, tree, sand, nonWater, white = -1e9, false, false, false, false, false
      for y = y0, y1 do
        for x = x0, x1 do
          local c = field.cells[Levels.key(x, y)]
          if c then
            local ch = math.max(c.height or 0, c.high or 0)
            if ch > topH then topH = ch end
            if c.cls == "MASS" or c.cls == "FACE" or c.kind == "cliff" then rock = true end
            if c.kind == "tree" then tree = true end
            if c.kind == "sand" then sand = true end
            if c.cls ~= "WATER" and c.kind ~= "water" then nonWater = true end
            if checkWhite and isWhiteCraterMid(layout:midAt(x, y)) then white = true; rock = true end
          end
        end
      end
      if topH < -1e8 then topH = 0 end
      if topH > mapMax then mapMax = topH end
      local col = rock and 1 or tree and 4 or sand and 5 or 3
      local visH = topH
      if tree and not rock and nonWater and topH >= 0 then visH = topH + M.TREE_H end
      local skip = (not nonWater) and topH <= 0
      row[gx] = {
        h = visH, base = topH, col = col, white = white, skip = skip,
        x0 = x0 * 16, z0 = y0 * 16, x1 = (x1 + 1) * 16, z1 = (y1 + 1) * 16,
      }
    end
  end
  if mapMax < M.MIN_H then return nil, nil, mapMax end
  local verts, idx = {}, {}
  local tu, tv = biomeUV(secondary, 6)
  for gy = 0, gh - 1 do
    local row = grid[gy]
    for gx = 0, gw - 1 do
      local cell = row[gx]
      if not cell.skip and cell.h > 0 then
        local x0, z0, x1, z1, ch = cell.x0, cell.z0, cell.x1, cell.z1, cell.h
        local rockBiome = cell.white and "sootopolis" or secondary
        local u, v = biomeUV(cell.col == 1 and rockBiome or secondary, cell.col)
        local ru, rv = biomeUV(rockBiome, 2)
        local isTree = cell.col == 4
        pushQuad(verts, idx, x0,ch,z0, x1,ch,z0, x1,ch,z1, x0,ch,z1, u, v, altShade(FACE[3], ch))
        local e = gx + 1 < gw and row[gx + 1] or nil
        local nhE = (e and not e.skip and e.h > 0) and e.h or 0
        emitSide(verts, idx, x1,z0, x1,z1, nhE, ch, cell.base, isTree, FACE[1], ru, rv, tu, tv)
        local wN = gx > 0 and row[gx - 1] or nil
        local nhW = (wN and not wN.skip and wN.h > 0) and wN.h or 0
        emitSide(verts, idx, x0,z1, x0,z0, nhW, ch, cell.base, isTree, FACE[2], ru, rv, tu, tv)
        local sN = gy + 1 < gh and grid[gy + 1][gx] or nil
        local nhS = (sN and not sN.skip and sN.h > 0) and sN.h or 0
        emitSide(verts, idx, x0,z1, x1,z1, nhS, ch, cell.base, isTree, FACE[5], ru, rv, tu, tv)
        local nN = gy > 0 and grid[gy - 1][gx] or nil
        local nhN = (nN and not nN.skip and nN.h > 0) and nN.h or 0
        emitSide(verts, idx, x1,z0, x0,z0, nhN, ch, cell.base, isTree, FACE[6], ru, rv, tu, tv)
      end
    end
  end
  if #verts == 0 then return nil, nil, mapMax end
  return verts, idx, mapMax
end

-- A prepared scene keeps drawing its horizon list while later scenes are prepared. So the cache
-- only lets go of a mesh it no longer needs: the mesh lives until no list holds it any more, and
-- the collector frees it then. Releasing it here drew a released mesh after ~32 maps in one game.
local meshCache, recent = {}, {}
local function touch(L)
  for i = #recent, 1, -1 do
    if recent[i] == L then table.remove(recent, i); break end
  end
  recent[#recent + 1] = L
end
local function cachedMesh(def, field)
  local L = def and def.midLayout
  if not (L and field) then return nil, 0 end
  local sig = field.signature or ""
  local hit = meshCache[L]
  if hit and hit.sig == sig then touch(L); return hit.mesh, hit.maxH end
  local spec = Pairs.resolve(L.pair, require("src.import.gba.versions").TILESET_PAIRS)
  local verts, idx, maxH = M.buildGeometry(field, spec and spec.secondary, M.STEP, L)
  if Budget and Budget.check then Budget.check() end
  local mesh = verts and Voxel3D.newMesh(verts, idx) or nil
  if mesh then Bounds.of(mesh, verts) end
  meshCache[L] = { sig = sig, mesh = mesh, maxH = maxH }
  touch(L)
  while #recent > M.KEEP do meshCache[table.remove(recent, 1)] = nil end
  return mesh, maxH
end

function M.prepare(cache, regions, world)
  local aligned = M.alignRegions(regions, world, Elevation.field, M.REACH)
  local out = {}
  for _, r in ipairs(aligned) do
    local mesh, maxH = cachedMesh(r.def, r.floorField)
    if mesh then
      out[#out + 1] = { mesh = mesh, ox = r.x, oy = r.y, yOff = r.floorOffset or 0, maxH = maxH }
    end
  end
  cache.horizon = out
  return out
end

function M.draw(cache, bounds, background, cx, cz, weatherDensity)
  local list = cache and cache.horizon
  if not (list and #list > 0 and bounds) then return false end
  local okW, Weather = pcall(require, "src.core.game3.weather")
  local weatherId = okW and Weather and Weather.current or 0
  if weatherId == 10 or weatherId == 14 then return false end
  local vp, any = Voxel3D.vp, false
  for _, item in ipairs(list) do
    local b = vp and Bounds.of(item.mesh)
    local x, y, z = item.ox * 16, item.yOff, item.oy * 16
    item.seen = not b or Bounds.rect(vp, b[1] + x, b[2] + y, b[3] + z, b[4] + x, b[5] + y, b[6] + z) ~= nil
    any = any or item.seen
  end
  if not any then return false end
  local img = paletteImage()
  if not img then return false end
  local prevFog = Voxel3D.fog
  local prevDetail = Voxel3D.surfaceDetail
  Voxel3D.surfaceDetail = false
  Voxel3D.glassMaskNow(nil)
  Voxel3D.setFog(Distance.horizonHaze(background, { cx, 0, cz }, bounds, weatherDensity, weatherId))
  for _, item in ipairs(list) do
    if item.seen then
      item.model = item.model or Mat4.translate(item.ox * 16, item.yOff, item.oy * 16)
      Voxel3D.draw(item.mesh, img, item.model)
    end
  end
  Voxel3D.surfaceDetail = prevDetail
  Voxel3D.setFog(prevFog)
  return true
end

function M.release()
  for _, entry in pairs(meshCache) do
    if entry.mesh then pcall(entry.mesh.release, entry.mesh) end
  end
  meshCache, recent = {}, {}
  if paletteImg then pcall(paletteImg.release, paletteImg); paletteImg = nil end
end

return M
