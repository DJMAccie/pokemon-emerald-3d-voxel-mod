-- Make the app icon from the gem of the launcher: "$(tools/engine/runtime.sh)" app/icon <out.png>   (1024 x 1024, Mac icon grid)
local Gem = assert(loadfile(love.filesystem.getSource() .. "/../src/launcher/Gem.lua"))()
function love.load(arg)
  local function rgb(r, g, b) return { r / 255, g / 255, b / 255 } end
  local colors = { dark = rgb(11, 74, 52), mid = rgb(31, 154, 100), light = rgb(166, 236, 185), ghost = rgb(216, 211, 194) }
  local S = 2                                                    -- drawn twice as large, then made smaller: smooth edges
  local big = love.graphics.newCanvas(1024 * S, 1024 * S)
  love.graphics.setCanvas({ big, depth = true, stencil = true }); love.graphics.clear(0, 0, 0, 0)
  love.graphics.scale(S)
  love.graphics.setColor(236 / 255, 231 / 255, 216 / 255); love.graphics.rectangle("fill", 100, 100, 824, 824, 186, 186, 64)
  love.graphics.setColor(1, 1, 1); Gem.draw(512, 552, tonumber(arg[2]) or 33, tonumber(arg[3]) or .3, 1, colors)
  love.graphics.setCanvas(); love.graphics.origin()
  local out = love.graphics.newCanvas(1024, 1024); big:setFilter("linear", "linear")
  love.graphics.setCanvas(out); love.graphics.clear(0, 0, 0, 0); love.graphics.setColor(1, 1, 1); love.graphics.setBlendMode("alpha", "premultiplied")
  love.graphics.draw(big, 0, 0, 0, 1 / S, 1 / S); love.graphics.setCanvas()
  local f = assert(io.open(arg[1], "wb")); f:write(out:newImageData():encode("png"):getString()); f:close(); love.event.quit()
end
