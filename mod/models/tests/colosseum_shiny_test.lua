-- lib/shiny.lua: the change of colour between two pictures of the ROM, put on the pictures of a model.
package.path = "./?.lua;./?/init.lua;" .. package.path
local Shiny = require("mods.emerald_3d_voxel_mod.models.lib.shiny")
local function ok(value, message) if not value then error("FAIL " .. message, 0) end end
local function px(r, g, b, a) return string.char(r, g, b, a or 255) end

local BLUE, SILVER, CREAM, RED, GOLD = px(60, 110, 200), px(170, 170, 176), px(240, 230, 190), px(200, 50, 50), px(230, 170, 40)
local clear = px(9, 9, 9, 0)
local rows = Shiny.pairs(BLUE .. BLUE .. CREAM .. RED .. clear, SILVER .. SILVER .. CREAM .. GOLD .. px(200, 0, 0, 0))
ok(#rows == 3, "one row per colour, without the empty pixels")
ok(Shiny.pairs(BLUE, BLUE) == nil, "two equal pictures change nothing")
ok(Shiny.pairs(BLUE, nil) == nil and Shiny.pairs(BLUE, BLUE .. BLUE) == nil, "a missing or other picture changes nothing")

local r, g, b = Shiny.colour(rows, 40, 130, 170) -- another blue than on the picture
ok(math.max(r, g, b) - math.min(r, g, b) < 25, "blue becomes silver, not olive")
r, g, b = Shiny.colour(rows, 238, 232, 200)
ok(math.abs(r - 238) < 8 and math.abs(g - 232) < 8 and math.abs(b - 200) < 8, "what does not change stays")
r, g, b = Shiny.colour(rows, 210, 60, 70)
ok(r > g and g > b + 40, "red becomes gold")
local dark = Shiny.colour(rows, 20, 50, 90)
local light = Shiny.colour(rows, 70, 140, 220)
ok(light > dark + 40, "the shades of the model stay")

local model = { species = 376, textures = { { rgba = px(40, 130, 170, 77) .. px(238, 232, 200, 0) } } }
ok(Shiny.recolour(model, nil) == false and model.textures[1].rgba:byte(1) == 40, "no pictures: the normal colours")
ok(Shiny.recolour(model, rows) and #model.textures[1].rgba == 8, "the size stays")
ok(model.textures[1].rgba:byte(4) == 77 and model.textures[1].rgba:byte(8) == 0, "the alpha stays")
ok(Shiny.fromRom(376) == nil, "outside the game there are no pictures and no error")
print("PASS colosseum shiny")
