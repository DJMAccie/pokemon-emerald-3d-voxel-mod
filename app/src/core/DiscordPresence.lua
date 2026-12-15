-- Emerald 3D: do not show the player's game on Discord under the name of another project. GPL-3.0.
local function nothing() end
return setmetatable({}, { __index = function() return nothing end })
