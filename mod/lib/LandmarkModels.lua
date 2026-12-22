-- Landmarks
local V=...
local SpriteVoxel=V.require('SpriteVoxel')
local M={log=false}
local built={}

local TRUCK={width=48,relief=false,boxes={}}
do
 local function art(x,y,w,h) return {x=x,y=y,w=w or 1,h=h or 1} end
 local ink,rubber,steel,silver,white,light=art(5,30),art(9,42),art(6,30),art(5,27),art(6,16),art(4,16)
 local function box(x,X,y,Y,d,D,color,side,top)
  local boxes=TRUCK.boxes
  boxes[#boxes+1]={x0=x,x1=X,y0=y,y1=Y,d0=d,d1=D,
   paint={all=color,south=side,north=side,top=top}}
 end

 -- Keep the sprite's roof and both profiles at one texel per voxel.
 box(16,48,6,24,0,16,art(17,25),art(16,24,32,18),art(16,8,32,16))
 box(4,16,6,21,0,16,steel,art(4,27,12,15),white)
 box(1,4,6,13,0,16,white,art(1,35,3,7),white)
 box(1,47,4,6,3,13,ink)
 -- Raked glass, pillars and reflected sky.
 for i=0,1 do
  local x,y=2+i,13+3*i
  box(x,4,y,y+3,0,16,white)
  box(x,x+1,y,y+3,1,15,ink)
  box(x,x+1,y,y+3,2,14,art(8,33))
  box(x,x+1,y,y+3,4+i*2,6+i*2,steel)
 end
 box(3,5,19,21,0,16,white)
 box(0,2,5,7,0,16,steel)
 box(0,2,7,8,0,16,silver)
 box(1,2,8,12,4,12,ink)
 for y=8,10,2 do box(1,2,y,y+1,5,11,steel) end
 -- Double doors inside the rear frame.
 box(47,48,6,23,1,15,ink)
 box(46,48,5,7,0,16,steel)
 for _,d in ipairs({1,12}) do
  box(0,2,9,12,d,d+3,steel)
  box(0,1,10,12,d,d+3,light)
  local a=d==1 and 2 or 8
  box(47,48,8,22,a,a+6,art(17,25))
  box(47,48,9,21,a+1,a+5,art(17,8))
  box(47,48,12,14,d==1 and 6 or 9,d==1 and 7 or 10,silver)
 end

 -- Flush tyre faces replace the lower body pixels at each wheel arch.
 for _,cx in ipairs({10,36}) do
  for _,d in ipairs({0,12}) do
   for y=0,8 do
    local r=math.floor(math.sqrt(20-(y-4)^2))
    box(cx-r,cx+r+1,y,y+1,d,d+4,rubber)
   end
   for y=2,6 do
    local r=math.abs(y-4)==2 and 1 or 2
    box(cx-r,cx+r+1,y,y+1,d,d+4,steel)
   end
   box(cx-1,cx+2,3,6,d,d+4,silver)
   box(cx,cx+1,4,5,d,d+4,ink)
  end
 end
end

-- The ferry (S.S. Tidal): the drawing shows it from the south and from above, so a point y above the water and d behind
-- the south side is on row 35-y-d. The four rows of spray below it are left out.
local FERRY={width=96,relief=false,boxes={}}
do
 local function art(x,y,w,h) return {x=x,y=y,w=w or 1,h=h or 1} end
 local red,grey,coral,white,pale,dark,gold=art(20,34),art(20,33),art(20,31),art(1,14),art(62,9),art(19,12),art(76,11)
 local function box(x,X,y,Y,d,D,color,side,top)
  FERRY.boxes[#FERRY.boxes+1]={x0=x,x1=X,y0=y,y1=Y,d0=d+4,d1=D+4,
   paint={all=color,south=side and art(x,36-Y,X-x,Y-y),north=side and art(x,36-Y,X-x,Y-y),
    top=top==true and art(x,36-Y-D,X-x,D-d) or top}}
 end
 -- hull: a raked round bow in the west, a round stern in the east
 local WEST,EAST={[0]=5,3,1,[14]=1,[15]=3,[16]=5,[17]=7,[18]=9},{[15]=94,[16]=93,[17]=92,[18]=91}
 for _,b in ipairs({{0,2,red,6},{2,3,grey,5},{3,6,coral,3},{6,8,grey,1},{8,9,white,0}})do
  local y,Y,color,rake=b[1],b[2],b[3],b[4]
  local bow,deck=rake>1 and 11 or 9,Y==9
  if deck then box(9,18,y,Y,0,19,color,true,true);box(18,82,y,Y,0,19,color,true,pale);box(82,91,y,Y,0,19,color,true,true)
  else box(bow,91,y,Y,0,19,color,true) end
  for d=0,18 do
   local x=(WEST[d] or 0)+rake
   if x<bow then box(x,bow,y,Y,d,d+1,color,nil,deck) end
   if d<18 then box(91,EAST[d] or 95,y,Y,d,d+1,color,nil,deck) end
  end
 end
 -- cabin with sloping ends; the mast on its roof stands up, clean roof takes the place of its drawing
 for y=9,16 do box(18+math.floor((y-9)*.8),69-(y-9),y,y+1,0,17,y>10 and y<14 and dark or pale,true) end
 box(25,49,17,18,0,17,pale,true,true);box(49,57,17,18,0,17,pale,true,art(36,1,8,17));box(57,60,17,18,0,17,pale,true,true)
 box(51,54,18,22,6,9,red);box(53,54,22,29,7,8,white)
 -- two funnels
 for d=0,12,12 do for _,s in ipairs({{0,1,73,80},{1,5,71,81},{5,6,73,80}})do
  box(s[3],s[4],9,10,d+s[1],d+s[2],gold);box(s[3],s[4],10,11,d+s[1],d+s[2],red);box(s[3],s[4],11,13,d+s[1],d+s[2],gold,nil,true)
 end end
end

local CUTTABLE_TREE={
 width=16,
 boxes={
  -- Wood trunk (4x4x4)
  {name='trunk',x0=6,x1=10,y0=0,y1=4,d0=6,d1=10,
   paint={south={x=6,y=12,w=4,h=3},north={x=6,y=12,w=4,h=3},
    east={x=6,y=12,w=4,h=3},west={x=6,y=12,w=4,h=3},
    bottom={x=6,y=13,w=4,h=2}}},
  -- Main foliage core (10x10x10)
  {name='crown_core',x0=3,x1=13,y0=4,y1=14,d0=3,d1=13,
   paint={south={x=1,y=1,w=14,h=11},north={x=1,y=1,w=14,h=11},
    top={x=3,y=1,w=10,h=6},bottom={x=3,y=8,w=10,h=4},
    east={x=1,y=1,w=14,h=11},west={x=1,y=1,w=14,h=11}}},
  -- Crown broad equator (14x6x8)
  {name='crown_wide',x0=1,x1=15,y0=6,y1=12,d0=4,d1=12,
   paint={south={x=1,y=1,w=14,h=11},north={x=1,y=1,w=14,h=11},
    top={x=1,y=1,w=14,h=5},bottom={x=1,y=7,w=14,h=4},
    east={x=1,y=1,w=14,h=11},west={x=1,y=1,w=14,h=11}}},
  -- Crown deep equator (8x6x12)
  {name='crown_deep',x0=4,x1=12,y0=6,y1=12,d0=2,d1=14,
   paint={south={x=1,y=1,w=14,h=11},north={x=1,y=1,w=14,h=11},
    top={x=3,y=1,w=10,h=6},bottom={x=3,y=8,w=10,h=4},
    east={x=1,y=1,w=14,h=11},west={x=1,y=1,w=14,h=11}}},
  -- Crown top crest (6x1x6)
  {name='crown_top',x0=5,x1=11,y0=14,y1=15,d0=5,d1=11,
   paint={top={x=4,y=1,w=8,h=3},south={x=4,y=1,w=8,h=1},north={x=4,y=1,w=8,h=1},
    east={x=4,y=1,w=1,h=1},west={x=11,y=1,w=1,h=1}}},
 },
}

local BREAKABLE_ROCK={
 width=16,
 boxes={
  -- Broad lower base (12x6x12)
  {name='base',x0=2,x1=14,y0=0,y1=6,d0=2,d1=14,
   paint={south={x=1,y=2,w=14,h=14},north={x=1,y=2,w=14,h=14},
    top={x=4,y=2,w=8,h=6},bottom={x=4,y=12,w=8,h=3},
    east={x=1,y=2,w=14,h=14},west={x=1,y=2,w=14,h=14}}},
  -- Upper block (8x5x8)
  {name='upper',x0=4,x1=12,y0=6,y1=11,d0=4,d1=12,
   paint={south={x=1,y=2,w=14,h=14},north={x=1,y=2,w=14,h=14},
    top={x=4,y=2,w=8,h=6},bottom={x=4,y=12,w=8,h=3},
    east={x=1,y=2,w=14,h=14},west={x=1,y=2,w=14,h=14}}},
  -- Top crest (4x2x5)
  {name='crest',x0=6,x1=10,y0=11,y1=13,d0=5,d1=10,
   paint={south={x=6,y=2,w=4,h=3},north={x=6,y=2,w=4,h=3},
    top={x=6,y=2,w=4,h=3},east={x=6,y=2,w=1,h=2},west={x=9,y=2,w=1,h=2}}},
  -- Side flanks (14x3x8)
  {name='flanks',x0=1,x1=15,y0=2,y1=5,d0=4,d1=12,
   paint={south={x=1,y=2,w=14,h=14},north={x=1,y=2,w=14,h=14},
    top={x=3,y=5,w=10,h=4},bottom={x=3,y=12,w=10,h=3},
    east={x=1,y=2,w=14,h=14},west={x=1,y=2,w=14,h=14}}},
 },
}

local PUSHABLE_BOULDER={
 width=16,
 boxes={
  -- Core mass (12x10x12)
  {name='core',x0=2,x1=14,y0=2,y1=12,d0=2,d1=14,
   paint={south={x=0,y=0,w=16,h=16},north={x=0,y=0,w=16,h=16},
    top={x=2,y=0,w=12,h=8},bottom={x=2,y=10,w=12,h=6},
    east={x=0,y=0,w=16,h=16},west={x=0,y=0,w=16,h=16}}},
  -- Broad equator (16x6x10)
  {name='wide',x0=0,x1=16,y0=4,y1=10,d0=3,d1=13,
   paint={south={x=0,y=0,w=16,h=16},north={x=0,y=0,w=16,h=16},
    top={x=2,y=0,w=12,h=8},bottom={x=2,y=10,w=12,h=6},
    east={x=0,y=0,w=16,h=16},west={x=0,y=0,w=16,h=16}}},
  -- Deep equator (10x6x14)
  {name='deep',x0=3,x1=13,y0=4,y1=10,d0=1,d1=15,
   paint={south={x=0,y=0,w=16,h=16},north={x=0,y=0,w=16,h=16},
    top={x=2,y=0,w=12,h=8},bottom={x=2,y=10,w=12,h=6},
    east={x=0,y=0,w=16,h=16},west={x=0,y=0,w=16,h=16}}},
  -- Top dome cap (8x2x8)
  {name='top_dome',x0=4,x1=12,y0=12,y1=14,d0=4,d1=12,
   paint={top={x=3,y=0,w=10,h=5},south={x=3,y=0,w=10,h=2},north={x=3,y=0,w=10,h=2},
    east={x=3,y=0,w=2,h=2},west={x=11,y=0,w=2,h=2}}},
  -- Base (10x2x10)
  {name='base',x0=3,x1=13,y0=0,y1=2,d0=3,d1=13,
   paint={bottom={x=3,y=12,w=10,h=4},south={x=3,y=12,w=10,h=2},north={x=3,y=12,w=10,h=2},
    east={x=3,y=12,w=2,h=2},west={x=11,y=12,w=2,h=2}}},
 },
}

local BIRCHS_BAG={
 width=16,
 boxes={
  -- Main pouch (11x10x8)
  {name='pouch',x0=3,x1=14,y0=0,y1=10,d0=3,d1=11,
   paint={south={x=2,y=1,w=13,h=14},north={x=2,y=1,w=13,h=14},
    top={x=3,y=1,w=10,h=6},bottom={x=4,y=12,w=8,h=3},
    east={x=2,y=1,w=13,h=14},west={x=2,y=1,w=13,h=14}}},
  -- Handle strap (8x4x3)
  {name='strap',x0=4,x1=12,y0=10,y1=14,d0=5,d1=8,
   paint={south={x=3,y=1,w=9,h=5},north={x=3,y=1,w=9,h=5},
    top={x=3,y=1,w=9,h=3},east={x=3,y=1,w=2,h=4},west={x=10,y=1,w=2,h=4}}},
 },
}

local RECIPES={
 [94]=TRUCK,
 [140]=FERRY,
 [82]=CUTTABLE_TREE,
 [86]=BREAKABLE_ROCK,
 [87]=PUSHABLE_BOULDER,
 [97]=BIRCHS_BAG,
}

function M.mesh(gid,spr)
 local n=tonumber(gid)
 if not n then return nil end
 local hit=built[n]
 if hit then return hit.mesh end
 local recipe=RECIPES[n]
 if not recipe then return nil end
 local mesh,stats=SpriteVoxel.build(spr,recipe)
 built[n]={mesh=mesh or false}
 if M.log then
  print(('[LANDMARK] gid=%d %s'):format(n,mesh
   and ('quads=%d boundaryFaces=%d boxes=%d'):format(stats.quads or 0,stats.faces or 0,stats.boxes or 0)
   or 'no model -- card path kept'))
 end
 return mesh
end

M.SCALE={[94]=1.4}
M.SOLID_CELLS={[94]={{-1,0},{1,0}}}
local held={} -- [index] = original collision value
local heldGrid
function M.syncCollision(on)
 local okC,Collision=pcall(require,'src.core.game3.collision')
 local okO,Objects=pcall(require,'src.core.game3.objects')
 if not (okC and okO) then return end
 local grid,w=Collision._grid,Collision._widthCells
 if grid~=heldGrid then held={};heldGrid=grid end -- a rebind rebuilt it
 if not (grid and w) then return end
 local want={}
 if on then
  for _,lid in ipairs(Objects._order or {})do
   local eo=Objects._byId and Objects._byId[lid]
   local cells=eo and eo.visible and not eo.hidden and M.SOLID_CELLS[tonumber(eo.graphicsId)]
   if cells then
    for _,d in ipairs(cells)do
     local x,y=(eo.cellX or 0)+d[1],(eo.cellY or 0)+d[2]
     if x>=0 and y>=0 and x<w then want[y*w+x+1]=true end
    end
   end
  end
 end
 for i,orig in pairs(held)do if not want[i] then grid[i]=orig;held[i]=nil end end
 for i in pairs(want)do
  if held[i]==nil and grid[i]==0 then held[i]=grid[i];grid[i]=0x07 end -- 0x07 = solid
 end
end

function M.release()
 for _,m in pairs(built)do if m.mesh then m.mesh:release() end end
 built={}
end

return M
