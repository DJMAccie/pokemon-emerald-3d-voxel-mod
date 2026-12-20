-- Pack.colosseumSurfaces: the ball pictures of ice and metal, and the colour of grey rock.
package.path = "./?.lua;./?/init.lua;" .. package.path
local Pack = require("mods.emerald_3d_voxel_mod.models.lib.pack")

local function ok(value, message) if not value then error("FAIL " .. message, 0) end end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function model(species, uv, rgba)
  return { species = species, textures = { { w = 1, h = 1, rgba = rgba or "\100\100\100\255" } },
    prims = { { vertexSemantics = "normal", nverts = 2, uv = uv, nrm = { 1, 0, 0, 0, -1, 0 } } } }
end

local ice = model(378, { 0, 1, 0, 1 })
Pack.colosseumSurfaces(ice)
local uv = ice.prims[1].uv
ok(near(uv[1], .98) and near(uv[2], .5) and near(uv[3], .5) and near(uv[4], .98), "the picture follows the normals")
ok(ice.textures[1].rgba == "\100\100\100\255", "other species keep their colours")

local mapped = model(378, { 0, 1, .5, 1 })
Pack.colosseumSurfaces(mapped)
ok(mapped.prims[1].uv[3] == .5 and mapped.prims[1].uv[1] == 0, "real coordinates stay")

local old = model(95, { 0, 1, 0, 1 })
Pack.colosseumSurfaces(old)
ok(old.prims[1].uv[1] == 0, "Stadium 2 models stay")

local rock = model(377, { .2, .2, .3, .3 })
Pack.colosseumSurfaces(rock)
local r, g, b, a = rock.textures[1].rgba:byte(1, 4)
ok(r > g and g > b and a == 255, "grey rock turns brown")
local eyes = model(377, { .2, .2, .3, .3 }, "\255\120\40\255")
Pack.colosseumSurfaces(eyes)
ok(eyes.textures[1].rgba == "\255\120\40\255", "the orange eyes stay")
for _, species in ipairs({ 337, 377 }) do
  local white = model(species, { .2, .2, .3, .3 }, "\255\255\255\255")
  Pack.colosseumSurfaces(white)
  ok(white.textures[1].rgba:byte(3) < 255, "white rock takes the colour without going past 255")
end
local skin = model(367, { .2, .2, .3, .3 }, "\100\100\100\100")
Pack.colosseumSurfaces(skin)
r, g, b, a = skin.textures[1].rgba:byte(1, 4)
ok(b > g and g > r and a == 255, "Huntail's one-channel skin is blue and solid")
local soft = model(377, { .2, .2, .3, .3 }, "\100\100\100\50")
Pack.colosseumSurfaces(soft)
ok(soft.textures[1].rgba:byte(4) == 50, "a real alpha channel stays")
local rose = model(315, { .2, .2, .3, .3 })
rose.textures[2] = { w = 1, h = 1, rgba = "\100\100\100\255" }
for i = 1, 17 do rose.prims[i] = { tex = i > 5 and i < 10 and 2 or 1, vertexSemantics = "normal", nverts = 1, uv = { .2, .2 }, nrm = { 0, 0, 1 } } end
Pack.colosseumSurfaces(rose)
local function petal(i) return rose.textures[rose.prims[i].tex].rgba:byte(1, 3) end
r, g, b = petal(6); ok(r > b and b > g and rose.prims[7].tex == rose.prims[6].tex, "the right rose is red")
r, g, b = petal(8); ok(b > g and g > r and rose.prims[9].tex == rose.prims[8].tex, "the left rose is blue")
ok(rose.prims[1].tex == 1 and rose.texCount == 4, "the body keeps its picture")
print("colosseum_surface_test ok")
