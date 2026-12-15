-- Emerald 3D: the turning voxel emerald of the launcher. It fills from the bottom while the ROM is unpacked. GPL-3.0.
local Gem = {}
local R = 8                    -- half width in voxels
local GIRDLE, TABLE = 10, 14   -- widest layer, layer of the flat top
local PITCH = .36              -- how far we look down on it (sine)

local function radius(y)
  if y <= GIRDLE then return .6 + (R - .1) * y / GIRDLE end
  return R + .5 - (y - GIRDLE) * .95
end

local function solid(x, y, z)
  if y < 0 or y > TABLE then return false end
  local r, ax, az = radius(y), math.abs(x), math.abs(z)
  return ax <= r and az <= r and ax + az <= r * 1.42
end

-- Facet of a voxel: one of eight sides, as the angle its side looks at.
local function facet(x, z) return math.floor(math.atan2(z, x) / (math.pi / 4) + .5) * (math.pi / 4) end

local voxels = {}              -- [layer][x][z] = facet angle, only voxels that can be seen
for y = 0, TABLE do
  voxels[y] = {}
  for x = -R - 1, R + 1 do
    voxels[y][x] = {}
    for z = -R - 1, R + 1 do
      if solid(x, y, z) and not (solid(x + 1, y, z) and solid(x - 1, y, z) and solid(x, y + 1, z)
          and solid(x, y, z + 1) and solid(x, y, z - 1)) then voxels[y][x][z] = facet(x, z) end
    end
  end
end

local mesh, vertices = nil, {}

local function quad(n, ax, ay, bx, by, cx, cy, dx, dy, r, g, b)
  local points = { ax, ay, bx, by, cx, cy, ax, ay, cx, cy, dx, dy }
  for i = 0, 5 do
    local v = vertices[n + i + 1] or {}
    vertices[n + i + 1] = v
    v[1], v[2], v[3], v[4], v[5], v[6], v[7] = points[i * 2 + 1], points[i * 2 + 2], 0, 0, r, g, b
  end
  return n + 6
end

-- colors: { dark, mid, light, ghost }, each { r, g, b }; fill 0..1 = part of the stone that is there.
function Gem.draw(cx, cy, size, yaw, fill, colors)
  local c, s = math.cos(yaw), math.sin(yaw)
  local n, lit = 0, fill * (TABLE + 1)
  local function shade(y, light)
    if y >= lit then
      local g, k = colors.ghost, .94 + light * .1
      return g[1] * k, g[2] * k, g[3] * k
    end
    local a, b, t = colors.dark, colors.mid, light * 2
    if light > .5 then a, b, t = colors.mid, colors.light, light * 2 - 1 end
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
  end
  -- Grid axes on the screen; the loops run from far to near, so the nearest voxel is drawn last.
  local xx, xy, zx, zy, up = c * size, s * size * PITCH, -s * size, c * size * PITCH, size * .91
  local xdir, zdir = s >= 0 and 1 or -1, c >= 0 and 1 or -1
  for y = 0, TABLE do
    for x = -(R + 1) * xdir, (R + 1) * xdir, xdir do
      for z = -(R + 1) * zdir, (R + 1) * zdir, zdir do
        local angle = voxels[y][x][z]
        if angle then
          local px = cx + x * xx + z * zx
          local py = cy + x * xy + z * zy - (y - TABLE / 2) * up
          local toLight = math.cos(angle + yaw - 2.2) * .5 + .5      -- light from the left front
          local base = y >= TABLE and .8 or (y > GIRDLE and .36 or .06) + toLight * .5
          base = base + ((x * 7 + y * 3 + z * 5) % 4 - 1.5) * .035          -- so the blocks stay visible
          -- corners of the cube top, relative to the voxel middle
          local ax, ay, bx, by = (xx + zx) / 2, (xy + zy) / 2, (xx - zx) / 2, (xy - zy) / 2
          if not solid(x, y + 1, z) then
            local r, g, b = shade(y, math.min(1, base + .14))
            n = quad(n, px - ax, py - ay - up, px + bx, py + by - up, px + ax, py + ay - up, px - bx, py - by - up, r, g, b)
          end
          if not solid(x + xdir, y, z) then
            local r, g, b = shade(y, base)
            local fx, fy = xx / 2 * xdir, xy / 2 * xdir
            n = quad(n, px + fx - zx / 2, py + fy - zy / 2 - up, px + fx + zx / 2, py + fy + zy / 2 - up,
              px + fx + zx / 2, py + fy + zy / 2, px + fx - zx / 2, py + fy - zy / 2, r, g, b)
          end
          if not solid(x, y, z + zdir) then
            local r, g, b = shade(y, math.max(0, base - .07))
            local fx, fy = zx / 2 * zdir, zy / 2 * zdir
            n = quad(n, px + fx - xx / 2, py + fy - xy / 2 - up, px + fx + xx / 2, py + fy + xy / 2 - up,
              px + fx + xx / 2, py + fy + xy / 2, px + fx - xx / 2, py + fy - xy / 2, r, g, b)
          end
        end
      end
    end
  end
  if not mesh then mesh = love.graphics.newMesh(40000, "triangles", "stream") end
  for i = n + 1, #vertices do vertices[i] = nil end
  mesh:setVertices(vertices, 1, n)
  mesh:setDrawRange(1, n)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(mesh)
end

return Gem
