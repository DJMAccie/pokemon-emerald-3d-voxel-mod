-- Every shader of the mod goes through a real driver: tools/ci/shaders.sh. A shader that fails is no error in the game: the water, the sky or the shadows are just gone.
local GAME = os.getenv("GAME"); package.path = GAME .. "/?.lua;" .. package.path
local made, bad, V = 0, 0, nil
local loaded = {}
V = { mod = { log = { warn = print, info = print }, options = {}, exports = {}, events = {} },
  require = function(n) loaded[n] = loaded[n] or assert(loadfile(GAME .. "/mods/emerald_3d_voxel_mod/lib/" .. n .. ".lua"))(V); return loaded[n] end,
  data = function(n) return assert(loadfile(GAME .. "/mods/emerald_3d_voxel_mod/data/" .. n .. ".lua"))(V) end }
local make = V.require("NewShader").make
package.loaded["mods.emerald_3d_voxel_mod.lib.NewShader"] = V.require("NewShader")
local function try(name, ...)
  local ok, why = pcall(make, ...); made = made + 1
  if not ok then bad = bad + 1; print("FAIL " .. name .. ": " .. tostring(why)) end
end
-- the texts with a shader in them that the functions of a module hold
local function texts(m)
  local seen, out = {}, {}
  local function walk(v)
    if seen[v] or v == V or v == _G then return end
    seen[v] = true
    if type(v) == "table" then for _, x in pairs(v) do if type(x) == "function" then walk(x) end end return end
    for i = 1, 60 do
      local k, x = debug.getupvalue(v, i)
      if not k then break end
      if type(x) == "string" and x:find("%f[%w]effect%s*%(") then out[k] = x elseif type(x) == "string" and x:find("position%s*%(") then out[k] = x
      elseif type(x) == "function" or type(x) == "table" then walk(x) end
    end
  end
  walk(m); return out
end
function love.load()
  print(love.graphics.getRendererInfo())
  for _, n in ipairs { "ShadowMap", "Voxel3D", "Gen3FieldPixels", "ForestAtmos", "Sky", "PhoneScale", "TiltShift", "Water", "Gen3FieldModels" } do
    local m = V.require(n); local t = texts(m)
    if n == "Water" then try(n, m._source(false)); try(n .. " sky", m._source(true)) elseif n == "Gen3FieldModels" then try(n, t.PIXEL, t.VERTEX)
    else for k, s in pairs(t) do try(n .. " " .. k, k == "RAY_SHADER" and "#define STEPS 24\n" .. s or s); if n == "Voxel3D" and k == "SHADER" then try(n .. " lite", "#define WORLD_LITE 1\n" .. s) end end end
  end
  local R = require("mods.emerald_3d_voxel_mod.models.lib.renderer")
  local all = texts(R); all.full, all.coarse = R.shaderSource(false), R.shaderSource(true)
  for k, s in pairs(all) do try("body " .. k, s); local b = R.bonedSource(s); if b then try("body with bones " .. k, b) end end
  print(made .. " shaders, " .. bad .. " failed"); os.exit(bad == 0 and made > 25 and 0 or 1)
end
