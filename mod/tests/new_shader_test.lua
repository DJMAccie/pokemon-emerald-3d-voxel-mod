-- NewShader: LÖVE 11 gets a shader as it is; on LÖVE 12 our attributes get the places 3, 4, ... after LÖVE's own three,
-- and a shader with our own matrix gets its y turned around.
local major, got = 12, nil
love = { getVersion = function() return major end, graphics = { newShader = function(...) got = { ... } return "shader" end } }
local N = dofile("lib/NewShader.lua")
local src = "#ifdef VERTEX\nattribute vec3 VertexNormal;\nattribute vec4 FxPrim; // colour\nvec4 position(mat4 theirs, vec4 v) { return vp * v; }\n#endif"
assert(N.make(src) == "shader")
assert(got[1]:find("layout(location = 3) attribute vec3 VertexNormal;\nlayout(location = 4) attribute vec4 FxPrim; // colour", 1, true), got[1])
assert(got[1]:find("vec4 position11(mat4 theirs, vec4 v)", 1, true) and got[1]:find("clip.y = -clip.y", 1, true), got[1])
local flat = "#ifdef VERTEX\nvec4 position(mat4 theirs, vec4 v) { return theirs * v; }\n#endif"
N.make(flat); assert(got[1] == flat, "a shader with the matrix of LÖVE must stay")
N.make("pixel", src); assert(got[1] == "pixel" and got[2]:find("position11", 1, true))
major = 11; N.make(src, "b"); assert(got[1] == src and got[2] == "b")
-- Android: fine numbers everywhere, and effect keeps LÖVE's own line but takes its places from the source
love.graphics.getRendererInfo = function() return "OpenGL ES" end
N.make("#pragma language glsl3\nuniform float a;\nvec4 effect(vec4 c,Image t,vec2 uv,vec2 px){return Texel(t,uv);}")
assert(got[1]:find("^#pragma language glsl3\n#ifdef GL_ES\nprecision highp float;\nprecision highp sampler2D;\n#endif\nuniform"), got[1])
assert(got[1]:find("mediump vec4 effect(mediump vec4 c, lowp Image t, mediump vec2 coarse1, mediump vec2 coarse2) {"
  .. " vec2 uv = VaryingTexCoord.st; vec2 px = love_PixelCoord;return Texel(t,uv);}", 1, true), got[1])
N.make("precision highp float; own"); assert(got[1] == "precision highp float; own")

-- the real shaders: which of them turn
local function read(file) local f = assert(io.open(file)); local text = f:read("*a"); f:close(); return text end
local function turned(text) return N.convert(text):find("position11", 1, true) ~= nil end
local seen = 0
for file, want in pairs({ ["lib/Voxel3D.lua"] = "+-", ["lib/ShadowMap.lua"] = "+", ["lib/Water.lua"] = "+", ["lib/TowerGraveMist.lua"] = "+",
  ["lib/Gen3FieldModels.lua"] = "+", ["lib/ForestAtmos.lua"] = "-+", ["lib/Sky.lua"] = "-", ["models/lib/renderer.lua"] = "++++" }) do
  local text, have = read(file), ""
  for at in text:gmatch("()vec4 position%(") do
    local stop = text:find("]]", at, true)
    have = have .. (turned(text:sub(at, stop - 1)) and "+" or "-")
  end
  assert(have == want, file .. ": " .. have .. " instead of " .. want); seen = seen + 1
  if want:find("+", 1, true) then
    assert(text:find("NewShader", 1, true), file .. " must build its shader with NewShader")
  end
end
print("PASS shaders for LÖVE 11 and 12, " .. seen .. " files")
