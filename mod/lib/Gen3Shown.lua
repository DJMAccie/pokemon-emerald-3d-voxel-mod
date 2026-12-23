-- The scene that is on the screen now, and what the others ask of it: a cell, the height of the floor, the deck that is cut away.
local V=...
local Furniture=V.require('Gen3Furniture')
local Player=require('src.core.game3.player')
local TerrainLevels=V.require('TerrainLevels')
local M={}
M.scene={} -- set by Gen3Scene; empty when no scene is ready
function M.debugRaw(cx,cy)return M.scene.cells and M.scene.cells[cx..':'..cy] end
-- How high the floor lies under a point of the map.
function M.groundAt(x,z,elev)
 if not M.scene.floorRegions then return 0 end
 for _,r in ipairs(M.scene.floorRegions)do
  local lx,lz=x-r.x*16,z-r.y*16
  if lx>=0 and lz>=0 and lx<r.w*16 and lz<r.h*16 then
   local dc=Furniture.cell(M.scene.cells,r.x+math.floor(lx/16),r.y+math.floor(lz/16))
   if dc and dc.rockSupport then return dc.rockSupport end
   if elev==3 or elev==1 then
    if dc and dc.shape and dc.shape.cyclingRoad=='deck' then return r.floorOffset or 0 end
   end
   return TerrainLevels.at(r.floorField,lx,lz)+(r.floorOffset or 0)
  end
 end
 return 0
end
-- The player under a bridge or a cycling road: the deck over them is left out.
function M.deckCut(p)
 local e=Player.elevation
 local pcx,pcy=math.floor(((Player.px or 0)+8)/16),math.floor(((Player.py or 0)+8)/16)
 local want
 if e~=4 then
  for _,r in ipairs(p.deckV)do if math.abs(r[1]-pcx)<=1 and math.abs(r[2]-pcy)<=1 then want=pcx..':'..pcy;break end end
 end
 if want then M.cutAt={pcx,pcy,p} elseif M.cutAt and M.cutAt[3]==p then M.cutAt=nil end
 if want==p.cutKey then return end
 p.cutKey=want
 local function apply(mesh,idx,cut)
  if not mesh then return end
  if not cut then mesh:setVertexMap(idx);return end
  local map,n={},0
  for k=1,#idx,6 do
   if not cut[idx[k]] then for j=0,5 do n=n+1;map[n]=idx[k+j] end end
  end
  mesh:setVertexMap(map)
 end
 if not want then apply(p.under,p.underIdx);apply(p.over,p.overIdx);return end
 local cut={}
 for _,r in ipairs(p.deckV)do if math.abs(r[1]-pcx)<=4 and math.abs(r[2]-pcy)<=4 then for v=r[3],r[4]do cut[v]=true end end end
 apply(p.under,p.underIdx,cut);apply(p.over,p.overIdx,cut)
end
-- Whoever stands on a piece of deck that is cut away goes with it.
function M.onCutDeck(eo)
 local at=M.cutAt
 if not at or eo.elevation==3 or eo.elevation==1 or math.abs(((Player.px or 0)+8)/16-at[1]-.5)>2 or math.abs(((Player.py or 0)+8)/16-at[2]-.5)>2 then return false end
 local cx,cy=math.floor(((eo.px or eo.cellX*16)+8)/16),math.floor(((eo.py or eo.cellY*16)+8)/16)
 local c=M.scene.cells and M.scene.cells[cx..':'..cy]
 return c and c.shape and c.shape.cyclingRoad=='deck' and math.abs(cx-at[1])<=4 and math.abs(cy-at[2])<=4 or false
end
return M
