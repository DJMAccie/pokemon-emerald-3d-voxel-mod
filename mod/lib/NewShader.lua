-- love.graphics.newShader for our shaders that have a vertex part. LÖVE 11 gets the source as it is.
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

function M.make(source, ...)
  if not (love.getVersion and love.getVersion() >= 12) then return love.graphics.newShader(source, ...) end
  local parts = { ... }
  for i, part in ipairs(parts) do parts[i] = M.convert(part) end
  return love.graphics.newShader(M.convert(source), (unpack or table.unpack)(parts))
end

return M
