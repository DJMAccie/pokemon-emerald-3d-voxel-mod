-- A conservative world-space draw/build budget for the voxel neighborhood

local V = ...

local ModSetting = V.require("ModSetting")
local RenderDistance = {}

RenderDistance.setting = ModSetting.new(
  "renderDistance", "R.DIST",
  { "auto", 16, 32, 64, false },
  { "AUTO", "LOW", "MEDIUM", "FAR", "FULL" },
  1)

RenderDistance.forceFull=false

function RenderDistance.radius()
  if RenderDistance.forceFull then return nil end
  local ok, cells = pcall(RenderDistance.setting.get, RenderDistance.setting)
  if not ok or cells == false then return nil end
  if cells == "auto" then
    local okP, platform = pcall(require, "src.core.Platform")
    local caps = okP and platform.detect and platform.detect() or {}
    cells = (caps.console or caps.nx) and 16 or 32 -- a phone too: standing up it sees far, with 16 the world was a small disc in the sky
  end
  cells = tonumber(cells)
  if not cells then return nil end
  return math.max(16, math.min(64, cells)) * 16
end

function RenderDistance.haze(color,extent,origin,bounds)
 if not RenderDistance.radius() and bounds and origin then
  return {color=color,start=.8,density=16,heightK=0,origin=origin,bounds=bounds}
 end
 local radius=RenderDistance.radius() or extent or 1536
 local edge=math.max(96,radius-96)
 return {color=color,start=edge*.8,density=5/(edge*.2),heightK=0,origin=origin}
end
function RenderDistance.horizonHaze(color,origin,bounds,weatherDensity,weatherId)
 local start,density=960,0.00145
 if weatherId==6 or weatherId==8 or weatherId==9 then
  start,density=520,0.0032
 elseif weatherId==3 or weatherId==5 or weatherId==7 or weatherId==13 then
  start,density=760,0.0022
 end
 if (weatherDensity or 0)>0 then
  start=math.min(start,math.max(520,960-weatherDensity*220000))
  density=math.max(density,0.00145+weatherDensity*0.8)
 end
 return {color=color,start=start,density=density,heightK=0,origin=origin,bounds=bounds,horizon=true}
end
return RenderDistance
