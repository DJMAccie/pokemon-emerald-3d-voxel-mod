local Shape=dofile('lib/Gen3TileShape.lua')
-- Battle Tower Multi Corridor, native rows 0 and 1, plus the floor in front.
local rows={{0x22A,0x2B0,0x2A5,0x2A6,0x2B1,0x22A},
            {0x222,0x2B8,0x2AD,0x2AE,0x2B9,0x222},
            {0x203,0x277,0x203,0x203,0x277,0x203}}
local cells={}
for row,tiles in ipairs(rows)do
 for i,mid in ipairs(tiles)do
  local x,y=i+4,row-1
  local coll=(i==1 or i==6) and row<3 and 7 or 0
  local behavior=(mid==0x2AD or mid==0x2AE) and 0x69 or nil
  local shape=Shape.of('general','battle_frontier',mid,behavior,coll)
  cells[x..':'..y]={cx=x,cy=y,pair='general__battle_frontier',mid=mid,shape=shape,collision=coll}
 end
end
Shape.layout(cells)
for x=5,10 do
 for y=0,1 do
  local c=cells[x..':'..y]
  local col=c.column
  assert(col and col.indoor and col.front==32 and col.height==32,'broken doorway at '..x..','..y)
  if x>=6 and x<=9 then assert(c.collision==0) end
 end
 assert(not cells[x..':2'].column,'corridor floor became a wall')
end
assert(Shape.of('general','battle_frontier',0x255,nil,0).kind=='roomWall')
assert(Shape.of('general','battle_frontier',0x222,nil,0).kind=='flat')
