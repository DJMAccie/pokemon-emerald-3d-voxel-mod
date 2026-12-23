-- love.graphics.newShader for our own shaders. LÖVE 11 on a computer gets the source as it is.
-- On Android the numbers in a shader are too coarse, see M.gles.
-- LÖVE 12 (the iPhone app) differs in two ways, and both are put right here:
-- 1. It counts our own vertex attributes from 0 and so puts them on top of its own three (position, texture, colour):
--    "attribute index 0 is used more than once". Each one gets a fixed place, from 3 on.
-- 2. In a canvas, up is up. In LÖVE 11 it is down, and the matrices of the mod are made for that. So a shader that
--    uses our matrix and not the one of LÖVE (the first parameter of position) gets its y turned around.
local FIRST = 3
local M = {}

local function count(source, word)
  local _, n = source:gsub("%f[%w_]" .. word .. "%f[^%w_]", "")
  return n
end

function M.convert(source)
  local at = FIRST - 1
  source = source:gsub("attribute(%s+%w+%s+%w+%s*;)", function(rest)
    at = at + 1
    return ("layout(location = %d) attribute%s"):format(at, rest)
  end)
  local matrix = source:match("vec4%s+position%s*%(%s*mat4%s+([%w_]+)")
  if matrix and count(source, matrix) == 1 then
    source = source:gsub("vec4%s+position%s*%(", "vec4 position11(", 1) .. [[

#ifdef VERTEX
vec4 position(mat4 projection, vec4 vertex) {
  vec4 clip = position11(projection, vertex);
  clip.y = -clip.y;
  return clip;
}
#endif
]]
  end
  return source
end

-- OpenGL ES (Android): the pixel stage counts in mediump and reads a texture in lowp, the vertex stage counts in highp.
-- 1. A uniform that both stages name then has two precisions and the shader does not link. So all of it gets highp.
-- 2. effect gets its places in mediump: too coarse for one texel of a big sheet. It takes them from the source instead.
--    Its own line must stay as in LÖVE's prototype.
-- A shader that names its precisions itself stays as it is.
function M.gles(source)
  if source:find("precision highp float", 1, true) or source:find("#define STADIUM_FLOAT", 1, true) then return source end
  local pragma, rest = source:match("^(%s*#pragma language %w+[^\n]*\n)(.*)$")
  rest = (rest or source):gsub("vec4%s+effect%s*%(%s*vec4%s+([%w_]+)%s*,%s*Image%s+([%w_]+)%s*,%s*vec2%s+([%w_]+)%s*,%s*vec2%s+([%w_]+)%s*%)%s*{",
    "mediump vec4 effect(mediump vec4 %1, lowp Image %2, mediump vec2 coarse1, mediump vec2 coarse2) {"
    .. " vec2 %3 = VaryingTexCoord.st; vec2 %4 = love_PixelCoord;")
  return (pragma or "") .. "#ifdef GL_ES\nprecision highp float;\nprecision highp sampler2D;\n#endif\n" .. rest
end

function M.make(source, ...)
  local convert
  if love.getVersion and love.getVersion() >= 12 then convert = M.convert
  elseif love.graphics.getRendererInfo and love.graphics.getRendererInfo() == "OpenGL ES" then convert = M.gles
  else return love.graphics.newShader(source, ...) end
  local parts = { ... }
  for i, part in ipairs(parts) do parts[i] = convert(part) end
  local ok, shader = pcall(love.graphics.newShader, convert(source), (unpack or table.unpack)(parts))
  if not ok then print("[emerald-3d] shader: " .. tostring(shader)); error(shader, 0) end -- our callers go on without it
  return shader
end

return M
