-- Walls of a map: cliffs, buildings and rooms that are not a model, and the open sides of raised ground. J, c, b: see Gen3BuildPieces.
local V=...
local Shapes=V.require('Gen3TileShape')
local Roof=V.require('Gen3RoofDetails')
local Terrain=V.require('Gen3Terrain')
local Mass=V.require('Gen3Mass')
local CABINS=V.require('InteriorDiorama').CABINS
local Quads=V.require('Gen3Quads')
local quad,uvFor,plane=Quads.quad,Quads.uvFor,Quads.plane
local swatch,wallColumn=Quads.swatch,Quads.wallColumn
local isDeck=V.require('Gen3BuildCells').isDeck
local M={}
local DECK_THICKNESS=6
local NO_SLOPE={0,0,0,0}
local SLOPE_EDGE={['-1:0']={1,4,2,3},['1:0']={2,3,1,4},['0:-1']={1,2,4,3},['0:1']={4,3,1,2}}
local RISER_PX={[0]={1,8},[0x263]={2,8},[0x264]={2,8},[0x26F]={2,8},[0x277]={2,8}}

-- A cliff without a height drawing: its top, its face and the round corners.
function M.cliff(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 local M=J.scene
 M.cliffCount=M.cliffCount+1
 if c.mass and Mass.usable(c.mass,cells,c) then
  local g,wet=Mass.ground(c.mass,cells,c)
  local seaUnder,level=false,false
  g=g or shape.ground
  if not wet then
   local sea,land
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    if n and n.shape then
     if n.shape.kind=='water' and (n.base or 0)==0 then sea=n
     elseif (n.collision or 0)==0 and (n.base or 0)<8 then land=true end
    end
   end
   if sea and not land then g,wet,seaUnder=sea.mid,true,true end
  end
  if not wet then
   local votes,best,bn={},nil,0
   local same=false
   local anyLevel=false
   for dy=-1,1 do for dx=-1,1 do
    local n=(dx~=0 or dy~=0) and cells[(c.cx+dx)..':'..(c.cy+dy)]
    if n and n.shape and (n.shape.kind=='flat' or n.shape.kind=='grass') and (n.collision or 0)==0 and n.ts==ts and not n.boundary
     and math.abs((n.base or 0)-(c.base or 0))<8 then anyLevel=true end
   end end
   for dy=-1,1 do for dx=-1,1 do
    local n=(dx~=0 or dy~=0) and cells[(c.cx+dx)..':'..(c.cy+dy)]
    if n and n.shape and (n.shape.kind=='flat' or n.shape.kind=='grass') and (n.collision or 0)==0 and n.ts==ts and not n.boundary
     and (not anyLevel or math.abs((n.base or 0)-(c.base or 0))<8) then
     if n.mid==g then same=true end
     votes[n.mid]=(votes[n.mid] or 0)+1
     if votes[n.mid]>bn then best,bn=n.mid,votes[n.mid] end
     if math.abs((n.base or 0)-(c.base or 0))<8 then level=true end
    end
   end end
   if best and not same then g=best end
  end
  local gu=uvFor(ts,g) or uvFor(ts,1) or uv
  local cb=c.base or 0
  if not wet and not level and cb>=8 then gu=uv end
  local rh=c.mass.rock and c.mass.rock.H and c.mass.rock.H[c]
  local under=(rh and math.abs(rh-cb)<.5) and .3 or 0
  if wet then plane(b.wv,b.wi,x,z,gu,.05) else plane(b.v,b.i,x,z,gu,cb-under) end
  if (wet or seaUnder) and cb>.5 then
   local suv=V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or uv
   for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    local nb=n and n.shape and n.shape.kind=='water' and 0 or (n and n.base or 0)
    if n and n.mass~=c.mass and nb<cb-.5 then
     local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
     local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
     local y1=cb
     while y1>nb+.01 do
      local y0=math.max(nb,y1-16);local rows=y1-y0
      local v0=suv[3][2]-(suv[3][2]-suv[1][2])*rows/16;local vb=suv[3][2]
      quad(b.v,b.i,{{ax,y0,az},{bx,y0,bz},{bx,y1,bz},{ax,y1,az}},{{suv[1][1],vb},{suv[2][1],vb},{suv[2][1],v0},{suv[1][1],v0}},.82)
      y1=y0
     end
    end
   end
  end
  if not seaUnder and not wet then
   for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    if n and n.shape and (n.shape.kind=='cliff' or n.shape.kind=='caveWall') and (n.base or 0)<cb-.5 then
     local nb=n.base or 0
     local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
     local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
     quad(b.v,b.i,{{ax,nb,az},{bx,nb,bz},{bx,cb,bz},{ax,cb,az}},gu,.78)
    end
   end
  end
  for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.mass~=c.mass and n.shape.kind~='cliff' and n.shape.kind~='caveWall' and n.shape.kind~='water' and n.shape.kind~='steps' and not n.stairs then
    local nb=n.base or 0
    if nb~=cb and not seaUnder then
     local ax,az=x+(d[1]>0 and 15.5 or d[1]<0 and .5 or 0),z+(d[2]>0 and 15.5 or d[2]<0 and .5 or 0)
     local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
     if nb<cb then
      local y1=cb
      while y1>nb+.01 do
       local y0=math.max(nb,y1-16);local rows=y1-y0
       local v0=uv[3][2]-(uv[3][2]-uv[1][2])*rows/16;local vb=uv[3][2]
       quad(b.v,b.i,{{ax,y0,az},{bx,y0,bz},{bx,y1,bz},{ax,y1,az}},{{uv[1][1],vb},{uv[2][1],vb},{uv[2][1],v0},{uv[1][1],v0}},.78)
       y1=y0
      end
     else
      quad(b.v,b.i,{{ax,math.min(nb,cb),az},{bx,math.min(nb,cb),bz},{bx,math.max(nb,cb),bz},{ax,math.max(nb,cb),az}},gu,.78)
     end
    end
   end
  end
 elseif not shape.bank then plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv) end
 if shape.seaRock then
  local wmid,wbase
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.shape and n.shape.kind=='water' and n.ts==ts then wmid,wbase=n.mid,n.base or 0;break end end
  if wmid then plane(b.wv,b.wi,x,z,uvFor(ts,wmid) or uv,wbase+.05) end
 end
 if c.mass and Mass.usable(c.mass,cells,c) then
 else
  Terrain.append(cells,c,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,uvFor)
 end
end

-- One cell of a wall or a building: roof, front and floor. Returns the picture that is left for its sides.
function M.column(J,c,b,uv)
 local ts,x,z,shape,column=c.ts,c.cx*16,c.cy*16,c.shape,c.column
 local cells,def=J.cells,J.def
 if not (column.indoor and CABINS[def.id or ''] and not cells[c.cx..':'..(column.first-1)]) then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
 end
 if not column.stageHidden then
 if column.indoor or c.cy>=(column.wallTop or column.first+column.roofs) then
  local row=c.cy-(column.wallTop or column.first+column.roofs)
  local step=column.rowStep or column.height/column.walls
  local top=column.height-row*step
  local low=top-step
  local trimTop=shape.trimTop or (row==0 and column.indoor and Shapes.blackTop(c))
  if row==0 and trimTop then
   local k=trimTop/16
   top=top-step*k
   local v=uv[1][2]+(uv[4][2]-uv[1][2])*k
   uv={{uv[1][1],v},{uv[2][1],v},uv[3],uv[4]}
  end
  local front=column.front
  if not column.indoor then V.require('GlassMask').facade(ts,c.mid)end
  local slant=c.secondary=='pokemon_center' and (c.mid==0x208 or c.mid==0x20F)
  if slant then
   for px=0,15 do
    local k=c.mid==0x208 and 15-px or px
    if k<16 then
     local u0=uv[1][1]+(uv[2][1]-uv[1][1])*px/16;local u1=uv[1][1]+(uv[2][1]-uv[1][1])*(px+1)/16
     local v0=uv[1][2]+(uv[4][2]-uv[1][2])*k/16
     local t0=top-(top-low)*k/16
     quad(b.v,b.i,{{x+px,t0,front},{x+px+1,t0,front},{x+px+1,low,front},{x+px,low,front}},{{u0,v0},{u1,v0},{u1,uv[3][2]},{u0,uv[4][2]}})
    end
   end
  else
  quad(b.v,b.i,{{x,top,front},{x+16,top,front},{x+16,low,front},{x,low,front}},uv)
  end
  if not slant then
  do
   -- Every building is a closed box, so a turned camera never looks into an open shell.
   local u,t=(uv[1][1]+uv[2][1])*.5,uv[1][2]
   local solid=swatch(ts,u,t)
   local own=uv
   local function band(px)
    if column.indoor and not shape.sideArt then return own end
    px=wallColumn(ts,c.mid,px)
    local bu=uv[1][1]+(uv[2][1]-uv[1][1])*px/16
    return {{bu,uv[1][2]},{bu,uv[2][2]},{bu,uv[3][2]},{bu,uv[4][2]}}
   end
   local tiled=column.indoor and not shape.sideArt
   local function face(pts,t,sh)
    if not tiled then quad(b.v,b.i,pts(top,low),t,sh);return end
    local y=top
    while y>low+.01 do
     local yb=math.max(low,y-16);local f=(y-yb)/16
     local T,B=t[1][2],t[1][2]+(t[4][2]-t[1][2])*f
     quad(b.v,b.i,pts(y,yb),{{t[1][1],T},{t[2][1],T},{t[3][1],B},{t[4][1],B}},sh);y=yb
    end
   end
   -- The pale brick flats have doorless window rows. Wrap whole bays instead of a single pixel.
   local brick=c.pair=='general__rustboro' and (c.mid==0x242 or (c.mid>=0x214 and c.mid<=0x216) or (c.mid>=0x21C and c.mid<=0x21E))
   for _,dx in ipairs({-1,1})do
    if Roof.sideVisible(cells,c,dx)then local sx=dx<0 and x or x+16
     if brick then
      local inner=cells[(c.cx-dx)..':'..c.cy]
      local tile=inner and inner.mid==0x242 and 0x242 or (c.cy==column.last and 0x21D or 0x215)
      for z0=column.back,column.front-1,16 do
       local z1=math.min(z0+16,column.front)
       quad(b.v,b.i,{{sx,top,z0},{sx,top,z1},{sx,low,z1},{sx,low,z0}},uvFor(ts,tile),.82)
      end
     else
      face(function(a,bb)return {{sx,a,column.back},{sx,a,column.front},{sx,bb,column.front},{sx,bb,column.back}}end,band(dx<0 and 2.5 or 13.5),.82)
     end
    end
   end
   local wallArt=brick and {own[2],own[1],own[4],own[3]} or band(2.5)
   if (column.indoor or column.roofs==0) and c.cy==math.max(column.first,column.wallTop or column.first) then
    local cap=column.indoor and solid or band(8)
    quad(b.v,b.i,{{x,top,column.back},{x+16,top,column.back},{x+16,top,column.front},{x,top,column.front}},cap,.95)
   end
   if (not column.indoor or column.lowerMid) and c.cy==column.last and low>.01 then
    local base=band(2.5)
    if column.lowerMid then base=uvFor(ts,column.lowerMid) or base end
    quad(b.v,b.i,{{x,low,column.front},{x+16,low,column.front},{x+16,0,column.front},{x,0,column.front}},base,.9)
    for _,ddx in ipairs({-1,1})do if Roof.sideVisible(cells,c,ddx)then local sx=ddx<0 and x or x+16
     quad(b.v,b.i,{{sx,low,column.back},{sx,low,column.front},{sx,0,column.front},{sx,0,column.back}},base,.8)
    end end
    quad(b.v,b.i,{{x+16,low,column.back},{x,low,column.back},{x,0,column.back},{x+16,0,column.back}},base,.7)
   end
   face(function(a,bb)return {{x+16,a,column.back},{x,a,column.back},{x,bb,column.back},{x+16,bb,column.back}}end,wallArt,.7)
  end
  end
 else
  do
   local rm=c.roofMid or c.mid
   local below=cells[c.cx..':'..(c.cy+1)]
   local topRow=c.cy==column.first and column.roofs>=2 and below and below.shape.kind=='roof'
   local walk=((c.collision or 0)==0 or topRow) and not c.roofMid
   if walk and b.roofMids[rm]~=true then b.roofMids[rm]='over' else b.roofMids[rm]=true end
  end
  uv=uvFor(ts,c.roofMid or c.mid)
  local row=c.cy-column.first
  local isFront=column.roofType=='front'
  local artBack=isFront and (Roof.ridge(column)) or column.back
  local artRows=math.max(column.artRows or column.roofs,1)
  local up=(column.first+column.roofs-1)-c.cy
  local z1=column.front-(column.front-artBack)*up/artRows
  local z0=column.front-(column.front-artBack)*(up+1)/artRows
  local function roofY(a)return Roof.height(column,a) end
  local fu=Roof.sideVisible(cells,c,-1) and .78 or Roof.sideVisible(cells,c,1) and .22 or .5
  local fv=row==0 and .8 or row==column.roofs-1 and .3 or .5
  local fillUv=uv
  do local belowRoof=cells[c.cx..':'..(c.cy+1)]
   if b.roofMids[c.roofMid or c.mid]=='over' and belowRoof and belowRoof.shape.kind=='roof' then
    fillUv=uvFor(ts,belowRoof.roofMid or belowRoof.mid) or uv;fv=.5
   end
  end
  local roofFill=swatch(ts,fillUv[1][1]+(fillUv[2][1]-fillUv[1][1])*fu,fillUv[1][2]+(fillUv[3][2]-fillUv[1][2])*fv)
  for j=row==0 and math.floor((column.roofInset or 0)/4) or 0,3 do
   local a,bz=z0+(z1-z0)*j/4,z0+(z1-z0)*(j+1)/4
   local t0,t1=uv[1][2]+(uv[3][2]-uv[1][2])*j/4,uv[1][2]+(uv[3][2]-uv[1][2])*(j+1)/4
   local q={{uv[1][1],t0},{uv[2][1],t0},{uv[3][1],t1},{uv[4][1],t1}}
   quad(b.rv,b.ri,{{x,roofY(a),a},{x+16,roofY(a),a},{x+16,roofY(bz),bz},{x,roofY(bz),bz}},q)
   local function eave(A,B,dx,dz)
    V.require('RoofEaves').edge(A,B,dx,dz,q,function(v,t,shade)quad(b.rv,b.ri,v,t,shade)end)
   end
   if Roof.sideVisible(cells,c,-1)then eave({x,roofY(bz),bz},{x,roofY(a),a},-2,0)end
   if Roof.sideVisible(cells,c,1)then eave({x+16,roofY(a),a},{x+16,roofY(bz),bz},2,0)end
   if not isFront and row==0 and j==math.floor((column.roofInset or 0)/4)then eave({x,roofY(a),a},{x+16,roofY(a),a},0,-2)end
   if isFront and row==0 and j==0 then
    local zb=column.back
    local zr=artBack
    quad(b.v,b.i,{{x,roofY(zb),zb},{x+16,roofY(zb),zb},{x+16,roofY(zr),zr},{x,roofY(zr),zr}},roofFill,.8)
    if a>zr+.01 then quad(b.v,b.i,{{x,roofY(zr),zr},{x+16,roofY(zr),zr},{x+16,roofY(a),a},{x,roofY(a),a}},roofFill,1) end
    eave({x,roofY(zb),zb},{x+16,roofY(zb),zb},0,-2)
    if Roof.sideVisible(cells,c,-1)then eave({x,roofY(a),a},{x,roofY(zr),zr},-2,0);eave({x,roofY(zr),zr},{x,roofY(zb),zb},-2,0)end
    if Roof.sideVisible(cells,c,1)then eave({x+16,roofY(zr),zr},{x+16,roofY(a),a},2,0);eave({x+16,roofY(zb),zb},{x+16,roofY(zr),zr},2,0)end
   end
   if row==column.roofs-1 and j==3 then eave({x+16,roofY(bz),bz},{x,roofY(bz),bz},0,2)end
   local north=not isFront and row==0 and j==math.floor((column.roofInset or 0)/4)
   local south=row==column.roofs-1 and j==3
   for _,side in ipairs({-1,1})do if Roof.sideVisible(cells,c,side)then
    local xx=side<0 and x or x+16
    for _,endcap in ipairs({{north,a,-2},{south,bz,2}})do if endcap[1]then
     V.require('RoofEaves').corner({xx,roofY(endcap[2]),endcap[2]},side*2,endcap[3],q,
      function(v,t,shade)quad(b.rv,b.ri,v,t,shade)end)
    end end
   end end
   local wallCell=cells[c.cx..':'..column.last]
   local sideMid=wallCell.mid
   local side=uvFor(ts,sideMid) or uvFor(ts,wallCell.mid)
   local u=(side[1][1]+side[2][1])*.5
   local t=side[1][2]+(side[3][2]-side[1][2])*.2
   local solid=swatch(ts,u,t)
   for _,dx in ipairs({-1,1})do
    if Roof.sideVisible(cells,c,dx) then
     local sx=dx<0 and x or x+16
     local foot=column.indoor and 0 or column.height
     quad(b.v,b.i,{{sx,roofY(a),a},{sx,roofY(bz),bz},{sx,foot,bz},{sx,foot,a}},solid,.82)
     if isFront and row==0 and j==0 then
      local zb,zr=column.back,artBack
      quad(b.v,b.i,{{sx,roofY(zb),zb},{sx,roofY(zr),zr},{sx,foot,zr},{sx,foot,zb}},solid,.82)
      if a>zr+.01 then quad(b.v,b.i,{{sx,roofY(zr),zr},{sx,roofY(a),a},{sx,foot,a},{sx,foot,zr}},solid,.82) end
     end
    end
   end
   if not isFront and row==0 and j==math.floor((column.roofInset or 0)/4) then
    local foot=column.indoor and 0 or column.height
    quad(b.v,b.i,{{x+16,roofY(a),a},{x,roofY(a),a},{x,foot,a},{x+16,foot,a}},solid,.74)
   end
  end
 end
 end
 return uv
end

-- The open sides of a raised floor, down to what lies beside it.
function M.sides(J,c,b,uv,base,ledgeUV)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells,def,deckLow=J.cells,J.def,J.deckLow
 local deck=isDeck(c)
 local ftree=def and def.id=='EM_FORTREE_CITY' and shape.kind=='tree' and shape.canopy and not deck
 local base=c.pinnedStone and c.base or ftree and (c.canopyBottom or base) or base
 local dropMid=V.require('Gen3Cave').dropFloor(c)
 local uv=(c.pinnedStone or shape.exitRock or (dropMid and V.require('Gen3Blocks').grassTop(ts,dropMid))) and V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or (dropMid and uvFor(ts,dropMid)) or uv
 local inCave=V.require('Gen3Blocks').CAVE_TOP[c.pair] -- the last planks of a cave bridge lie on the rock
 if not deck and (c.collision or 0)~=0 and not inCave then
  for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and (n.base or 0)==base and (isDeck(n) or (n.shape and n.shape.cyclingRoad=='deck')) then deck=true;break end
  end
 end
 local lowest,lowN
 for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
  local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
  local inBand=n and n.civic and n.shape.kind=='cliff'
  local lowWall=n and n.shape.kind=='caveWall' and shape.kind=='flat' and (n.base or 0)<base-.25 -- a wall that ends below this floor leaves its side open
  if n and (n.shape.kind~='cliff' or not n.blocks or n.pinnedStone or inBand) and (n.shape.kind~='caveWall' or lowWall) and n.shape.kind~='steps' and not n.stairs and not (ftree and n.shape.kind=='tree') then
   local low=n.flagSea and 0 or lowWall and n.base-16 or n.base or 0
   if def and def.id=='EM_FORTREE_CITY' and n.shape.kind=='tree' and shape.kind~='tree' and n.cx>=0 and n.cy>=0
    and n.cx<def.midLayout.width and n.cy<def.midLayout.height then low=n.canopyBottom or 0 end
   local uv=(lowWall or inCave and not deck and (c.collision or 0)>7) and V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or uv
   if n.civic then
    for k=1,8 do for _,sx in ipairs({-k,k})do
     local q=cells[(n.cx+sx)..':'..n.cy]
     if q and q.shape and q.shape.kind=='cliff' and not q.civic then uv=uvFor(q.ts,q.mid) or uv;goto found end
    end end
    ::found::
   end
   -- The floating decks have timber skirts, even beneath the huts.
   if c.pair=='general__pacifidlog' and base-low==8 and
      ((c.mid>=0x050 and c.mid<=0x053) or (c.mid>=0x210 and c.mid<=0x214) or (c.mid>=0x218 and c.mid<=0x21C) or c.mid==0x220 or c.mid==0x221 or c.mid==0x224) then uv=uvFor(ts,0x221) or uv
   elseif c.boundary and shape.kind=='tree' and c.primary=='general' and low<base then
    -- Continue the coastal cliff below the forest instead of repeating the crown on its vertical face.
    uv=uvFor(ts,0x0A9) or uv
   elseif c.pair=='general__slateport' and low<base and n.shape.kind=='flat' and
      (c.mid==0x23C or (c.mid>=0x2B8 and c.mid<=0x2BB)) then
    uv=uvFor(ts,0x0A9) or uv
   elseif c.primary=='general' and shape.kind=='flat' and (c.mid==0x06C or c.mid==0x071 or c.mid==0x0BE) and low<base then
    uv=uvFor(ts,0x0A9) or uv
   elseif ledgeUV and c.floor and c.floor.bareDrop and not (n.floor and n.floor.ledge) and not n.stairs and not (n.floor and n.floor.step) then uv=ledgeUV
   elseif (low<=base-8 or c.treeOwned and low<base) and not deck and not ftree and not c.boundary and (c.prop or c.treeOwned or shape.whiteRail or shape.kind=='tree' or (c.bldModel and c.pair=='general__mossdeep' and n.mid==0x19E) or (shape.kind=='ledge' and c.primary=='general') or n.shape.kind=='water' or (c.hmap and c.pair=='general__lavaridge') or n.flagSea or (c.primary=='general' and (c.mid==0x071 or c.mid==0x241 or c.mid==0x271 or (c.pair=='general__sootopolis' and c.mid==0x2D9) or (c.pair=='general__mossdeep' and c.mid==0x2B1))) or (c.hmap and V.require('Gen3Blocks').plantTop(ts,c.mid))) then
    uv=V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or uv
   end
   if low<base or (low==base and n.jumpSlope and (not c.jumpSlope or (d[1]~=0 and c.slope[3]>n.slope[3]))) then
    if not lowest or low<lowest then lowest,lowN=low,n end
    local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
    local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
    local function band(y0,y1,rows)
     if c.primary=='secret_base' then
      local px=RISER_PX[c.mid] or RISER_PX[0]
      local u=uv[1][1]+(uv[2][1]-uv[1][1])*(px[1]+.5)/16
      local v=uv[1][2]+(uv[3][2]-uv[1][2])*(px[2]+.5)/16
      quad(b.v,b.i,{{ax,y0,az},{bx,y0,bz},{bx,y1,bz},{ax,y1,az}},{{u,v},{u,v},{u,v},{u,v}},.78)
      return
     end
     local v0=uv[3][2]-(uv[3][2]-uv[1][2])*rows/16
     local vb=uv[3][2]
     quad(b.v,b.i,{{ax,y0,az},{bx,y0,bz},{bx,y1,bz},{ax,y1,az}},{{uv[1][1],vb},{uv[2][1],vb},{uv[2][1],v0},{uv[1][1],v0}},.78)
    end
    local cs,ns,e=c.slope or NO_SLOPE,n.slope or NO_SLOPE,SLOPE_EDGE[d[1]..':'..d[2]]
    local sloped=not deck and not ftree and c.primary~='secret_base' and low==(n.base or 0) and base==c.base
     and (cs[e[1]]~=0 or cs[e[2]]~=0 or ns[e[3]]~=0 or ns[e[4]]~=0)
    if (deck and shape.planks) or V.require('Gen3Fortree').isDeck(c) then -- wooden decks have their own slab and posts
    elseif deck then
     local t=math.min(DECK_THICKNESS,base-low)
     band(base-t,base,t)
    elseif sloped then
     local ta,tb,ba,bb=base+cs[e[1]],base+cs[e[2]],low+ns[e[3]],low+ns[e[4]]
     if ta-ba>.01 or tb-bb>.01 then
      local vb,span=uv[3][2],uv[3][2]-uv[1][2]
      local va,vbb=vb-span*math.min(16,math.max(0,ta-ba))/16,vb-span*math.min(16,math.max(0,tb-bb))/16
      quad(b.v,b.i,{{ax,ba,az},{bx,bb,bz},{bx,tb,bz},{ax,ta,az}},{{uv[1][1],vb},{uv[2][1],vb},{uv[2][1],vbb},{uv[1][1],va}},.78)
     end
    else
     local y=low
     while y<base do
      local h=math.min(16,base-y)
      band(y,y+h,h);y=y+h
     end
    end
   end
  end
 end
 local under=deckLow[c]
 if under then
  lowest,lowN=under[1],under[2]
  local face=V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or uv
  for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   local y=lowest
   local top=n and math.min(base,deckLow[n] and deckLow[n][1] or n.base or 0) or y
   local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
   local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
   while y<top-.25 do
    local h=math.min(16,top-y);local v=face[3][2]-(face[3][2]-face[1][2])*h/16
    quad(b.v,b.i,{{ax,y,az},{bx,y,bz},{bx,y+h,bz},{ax,y+h,az}},{{face[1][1],face[3][2]},{face[2][1],face[3][2]},{face[2][1],v},{face[1][1],v}},.6)
    y=y+h
   end
  end
 end
 if deck and lowest then
  local y=base-math.min(DECK_THICKNESS,base-lowest)
  if not shape.planks then quad(b.v,b.i,{{x,y,z+16},{x+16,y,z+16},{x+16,y,z},{x,y,z}},uv,.6) end
  if under and shape.underGrass then -- its ground is drawn above
  elseif lowN.shape.kind=='water' then
   -- Continue water under the deck without copying the north bank into the pond.
   local water=lowN.mid
   if c.pair=='general__fortree' and lowN.cy==c.cy-1 then
    if water==0x0B1 or water==0x0C2 then water=0x0A1 elseif water==0x0C4 then water=0x0BA end
   end
   plane(b.wv,b.wi,x,z,uvFor(ts,water) or uv,lowest+.05)
  else
   -- Beside a tree the floor under the deck is the tree's ground, not a flat piece of its crown.
   plane(b.v,b.i,x,z,lowN.shape.kind=='tree' and uvFor(ts,lowN.shape.groundMid or lowN.shape.ground) or uvFor(ts,lowN.mid) or uv,lowest)
  end
 end
end
return M
