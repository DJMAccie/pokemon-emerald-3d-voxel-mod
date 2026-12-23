-- Second half of building a map: the pieces of each cell go into batches, one for each tileset, and the batches become meshes.
local V=...
local R=V.require('Voxel3D')
local Pairs=V.require('Gen3Tilesets')
local Furniture=V.require('Gen3Furniture')
local Stairs=V.require('Gen3Stairs')
local Outdoor=V.require('Gen3Outdoor')
local Mass=V.require('Gen3Mass')
local Elevation=V.require('Gen3Elevation')
local SceneCache=V.require('Gen3SceneCache')
local Budget=V.require('BuildBudget')
local Standing=V.require('Gen3Objects')
local Canopy=V.require('Gen3Canopy')
local Decks=V.require('Gen3Decks')
local BuildingModels=V.require('BuildingModels')
local VoxelBuildings=V.require('Gen3VoxelBuildings')
local Tiles=require('src.core.game3.tileset_native')
local Reef=V.require('Gen3Reef')
local Quads=V.require('Gen3Quads')
local quad,uvFor,plane=Quads.quad,Quads.uvFor,Quads.plane
local flightAxis,flightTreads,swatch=Quads.flightAxis,Quads.flightTreads,Quads.swatch
local Cells=V.require('Gen3BuildCells')
local openSky=Cells.openSky
local Pieces=V.require('Gen3BuildPieces')
local Walls=V.require('Gen3BuildWalls')
local CamClear=V.require('Gen3CamClear')
local M={}
M.firstArea=false
local WATER_LAP=.06

-- What stands on the cell itself, by its shape. Returns the picture of the cell, for its sides.
local function piece(J,c,b,uv,flight)
 local ts,x,z,shape,column=c.ts,c.cx*16,c.cy*16,c.shape,c.column
 local cells,def,leaf,li,treeGroups,deckLow,lampNight,M=J.cells,J.def,J.leaf,J.li,J.treeGroups,J.deckLow,J.lampNight,J.scene
 if shape.kind=='deckFace' or shape.kind=='deckBack' or shape.kind=='deckMixed' or shape.kind=='deckFloor' or shape.kind=='deckEdge' or shape.kind=='deckHead' or shape.kind=='deckRamp' then
  if not c.stageHidden then Decks.append(def,c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,cells) end
 elseif shape.kind=='masonry' then
  if not c.stageHidden then V.require('Gen3Masonry').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif c.stairs or (shape.kind=='steps' and not flight) or shape.kind=='ladder' then
  Pieces.steps(J,c,b,uv)
 elseif shape.ashPine then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if not c.stageHidden and V.require('Gen3AshPine').is(c) then V.require('Gen3AshPine').append(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif shape.lamp then
  local Lamp=V.require('Gen3Lamp')
  local on=Lamp.is(c,cells)
  plane(b.v,b.i,x,z,(on and uvFor(ts,shape.ground)) or uv)
  if on and not c.stageHidden then Lamp.append(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,cells,lampNight) end
 elseif Stairs.wallKind(c) then
  local w=cells[(c.cx-1)..':'..c.cy]
  Stairs.appendWall(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,w and w.mid)
 elseif shape.kind=='stand' then
  Pieces.stand(J,c,b,uv)
 elseif shape.kind=='rail' then
  Pieces.rail(J,c,b,uv)
 elseif shape.kind=='obwall' then
  Pieces.obliqueWall(J,c,b,uv)
 elseif shape.kind=='boat' then
  Pieces.boat(J,c,b,uv)
 elseif shape.kind=='marketSign' then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if not c.stageHidden then V.require('Gen3Market').sign(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif shape.kind=='marketPot' then
  local q=#b.v
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  b.skipOver[#b.skipOver+1]=q
  if not c.stageHidden then V.require('Gen3Market').append(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif shape.kind=='lathe' then
  local q=#b.v
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  b.skipOver[#b.skipOver+1]=q
  local L=V.require('Gen3Lathe')
  if not c.stageHidden and L.owns(c,shape.lathe) then
   (shape.lathe.tower and L.tower or L.append)(c,cells,shape.lathe,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor)
  end
 elseif shape.kind=='extrude' then
  Pieces.extrude(J,c,b,uv)
 elseif shape.kind=='posts' then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  local overPosts=V.require('Gen3Fence').overInk(c)
  if not c.stageHidden and V.require('Gen3Fence').posts(c,function(p,t,sh)local k=#b.v;quad(b.v,b.i,p,t,sh);if overPosts then b.underSkip[#b.underSkip+1]=k end end,uvFor)==0 then
   V.require('Gen3Fence').extrude(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,shape.h or 6,shape.light)
  end
 elseif shape.raftStep then
  Pieces.raftStep(J,c,b,uv)
 elseif shape.logPair then
  Pieces.logs(J,c,b,uv)
 elseif shape.kind=='pier' then
  Pieces.pier(J,c,b,uv)
 elseif shape.kind=='fence' then
  if shape.waterGround then plane(b.wv,b.wi,x,z,uvFor(ts,shape.ground) or uv,.05)
  else plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv) end
  if not c.stageHidden then
   local Fence=V.require('Gen3Fence')
   -- These draw with whole pictures of which only a part is in the over layer: both layers, as the ground does.
   local over=not (shape.whiteRail or shape.stoneRail or shape.deckRail or shape.bollard) and Fence.overInk(c)
   Fence.append(c,function(p,t,sh)local k=#b.v;quad(b.v,b.i,p,t,sh);if over then b.underSkip[#b.underSkip+1]=k end end,uvFor,cells)
  end
 elseif shape.kind=='hang' then
  Pieces.hang(J,c,b,uv)
 elseif shape.kind=='octaHall' then
  if c.cx==6 and c.cy==6 then V.require('Gen3OctaHall').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif shape.kind=='partition' then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if not c.stageHidden then V.require('Gen3Partition').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif shape.leagueGate then
  local Gate=V.require('Gen3LeagueGate')
  local q=#b.v
  plane(b.v,b.i,x,z,uvFor(ts,Gate.ground(c)) or uv)
  if Gate.overArt(c.mid) then b.skipOver[#b.skipOver+1]=q end
  if not c.stageHidden and Gate.owns(c,cells) then
   -- For the camera the roof is a canopy the player walks under, and the posts are no wall (Gen3CamClear).
   local first,roofFirst=#b.v+1,nil
   Gate.append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,
    function(p,t,sh)local k=#b.v;quad(b.v,b.i,p,t,sh);b.underSkip[#b.underSkip+1]=k end,uvFor,function()roofFirst=#b.v+1 end)
   roofFirst=roofFirst or #b.v+1
   if roofFirst>first then b.camSkipV[#b.camSkipV+1]={c.cx,c.cy,first,roofFirst-1} end
   if #b.v>=roofFirst then b.canopyV[#b.canopyV+1]={c.cx,c.cy,roofFirst,#b.v} end
  end
 elseif shape.cyclingRoad then
  local deckFirst,groundFirst=#b.v+1,nil
  V.require('Gen3CyclingRoad').append(c,cells,ts,{
   solid=function(p,t,shade)quad(b.v,b.i,p,t,shade)end,
   ground=function(p,t,shade)groundFirst=groundFirst or #b.v+1;quad(b.v,b.i,p,t,shade)end,
   water=function(p,t,shade)quad(b.wv,b.wi,p,t,shade)end},uvFor)
  if shape.cyclingRoad=='deck' then b.deckV[#b.deckV+1]={c.cx,c.cy,deckFirst,(groundFirst or #b.v+1)-1} end
 elseif c.pair=='general__fortree' and ((c.bldModel and c.bldModel.name=='fortree_treehouse') or (c.base==32 and (c.mid==0x233 or c.mid==0x237))) then
  if c.base==0 then plane(b.v,b.i,x,z,uvFor(ts,0x001)) end
 elseif c.pair=='general__mossdeep' and c.base==0 and
   (c.mid==0x29C or (c.mid>=0x2F2 and c.mid<=0x2F4)) and
   (cells[c.cx..':'..(c.cy-1)] or {}).mid==0x170 then
  -- Where a roof or canopy projects north of the cliff, continue the open sea below it.
  plane(b.wv,b.wi,x,z,uvFor(ts,0x170) or uv,.05)
 elseif c.pair=='general__pacifidlog' and c.base==0 and
   ((c.mid>=0x208 and c.mid<=0x20C) or (c.mid>=0x230 and c.mid<=0x233)) then
  -- The roof projects past the raft in the drawing. The water continues behind the raised deck.
  plane(b.wv,b.wi,x,z,uvFor(ts,0x170) or uv,.05)
 elseif c.primary=='general' and (c.mid==0x1E8 or c.mid==0x1E9) and shape.kind=='flat' then
  -- Keep the bank and replace the painted crown below it with grass.
  local grass=uvFor(ts,0x001) or uv
  local function half(t)return (t[1][2]+t[3][2])*.5 end
  quad(b.v,b.i,{{x,0,z},{x+16,0,z},{x+16,0,z+8},{x,0,z+8}},
   {uv[1],uv[2],{uv[2][1],half(uv)},{uv[1][1],half(uv)}})
  quad(b.v,b.i,{{x,0,z+8},{x+16,0,z+8},{x+16,0,z+16},{x,0,z+16}},
   {{grass[1][1],half(grass)},{grass[2][1],half(grass)},grass[3],grass[4]})
 elseif c.civic or c.bldModel then
  plane(b.v,b.i,x,z,(c.bldModel and c.bldModel.groundMid and uvFor(ts,c.bldModel.groundMid)) or uvFor(ts,shape.ground) or uvFor(ts,c.civic and c.civic.variant=='saffron' and 0x2E5 or 1) or uv)
 elseif shape.gateWing then
   plane(b.v,b.i,x,z,uvFor(ts,shape.gateWing) or uv,48)
   local function edge(dx,dy,ax,az,bx,bz)
    local n=cells[(c.cx+dx)..':'..(c.cy+dy)]
    if n and n.shape and n.shape.gateWing then return end
    for k,tile in ipairs({0x31C,0x337,0x339})do
     local h=k*16
     quad(b.v,b.i,{{ax,h,az},{bx,h,bz},{bx,h-16,bz},{ax,h-16,az}},uvFor(ts,tile) or uv,dx==0 and .84 or .76)
    end
   end
   edge(-1,0,x,z,x,z+16);edge(1,0,x+16,z+16,x+16,z)
   edge(0,-1,x+16,z,x,z);edge(0,1,x,z+16,x+16,z+16)
 elseif shape.reef then
  plane(b.wv,b.wi,x,z,shape.nativeReefFloor and uv or uvFor(ts,0x170) or uv,.05)
  Reef.append(c,cells,uv,function(v,t,sh)quad(b.v,b.i,v,t,sh)end)
 elseif shape.kind=='feeder' then
  local foot=cells[c.cx..':'..(c.cy+1)]
  if foot and foot.mid==0x319 then plane(b.wv,b.wi,x,z,uvFor(ts,0x0A1),.05)
  else plane(b.v,b.i,x,z,uvFor(ts,shape.ground)) end
  if not c.stageHidden then Outdoor.append(c,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor,cells) end
 elseif c.pair=='general__pacifidlog' and (c.mid==0x228 or c.mid==0x229 or c.mid==0x22C)
   and (cells[c.cx..':'..(c.cy-1)] or {}).base==8 and c.base==0 then
  -- The gold rows belong to the raft face. Keep only the foam at water level.
  local sea=uvFor(ts,0x170) or uv
  local function strip(t,a,b)
   local l,r=t[1][1],t[2][1]
   local y,h=t[1][2],(t[3][2]-t[1][2])/16
   return {{l,y+a*h},{r,y+a*h},{r,y+b*h},{l,y+b*h}}
  end
  quad(b.wv,b.wi,{{x,.05,z},{x+16,.05,z},{x+16,.05,z+2},{x,.05,z+2}},strip(uv,7,9))
  quad(b.wv,b.wi,{{x,.05,z+2},{x+16,.05,z+2},{x+16,.05,z+16},{x,.05,z+16}},strip(sea,2,16))
 elseif shape.kind=='water' then
  plane(b.wv,b.wi,x,z,uvFor(ts,shape.groundMid or V.require('Gen3Falls').topMid(c)) or uv,.05)
 elseif shape.kind=='interiorFloor' then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
 elseif c.primary=='secret_base' and V.require('Gen3Blocks').secretMound(c) then
  plane(b.v,b.i,x,z,uvFor(ts,0x20A) or uv,c.base or 0)
  V.require('Gen3Blocks').mound(c,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor)
 elseif c.primary=='secret_base' and V.require('Gen3Blocks').secretPit(c) then
  V.require('Gen3Blocks').pit(c,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor)
 elseif (shape.kind=='caveWall' or shape.kind=='rock') and c.blocks then
  M.cliffCount=M.cliffCount+1
  V.require('Gen3Blocks').append(c,cells,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor)
  if not c.stageHidden then V.require('Gen3Flowstone').append(c,cells,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor) end
  if c.roundSea and not c.stageHidden then V.require('Gen3Blocks').seaCorners(c,cells,uvFor,quad,b) end
 elseif shape.kind=='caveWall' and c.mass and (c.mass.blocksOwned or Mass.usable(c.mass,cells)) then -- blocksOwned: the height drawing gives this tile its height; usable reads pixels of a tile that may be animated, so it changes per visit
  local g=Mass.ground(c.mass,cells,c) or shape.ground
  plane(b.v,b.i,x,z,uvFor(ts,g) or uvFor(ts,shape.ground) or uv,c.base or 0)
  if c.mass.owner==c and not c.stageHidden then
   local first=#b.v+1
   Mass.append(c.mass,cells,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,uvFor)
   if c.mass.boulder and #b.v>=first then b.roundV[#b.roundV+1]={c.cx,c.cy,first,#b.v} end
  end
 elseif shape.kind=='caveWall' and c.caveFlat then
  local top=(c.base or 0)+Mass.FACE
  plane(b.v,b.i,x,z,uv,top)
 elseif shape.kind=='caveWall' then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if not c.stageHidden then V.require('Gen3Cave').wall(cells,c,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,uvFor)end
 elseif shape.kind=='rock' then
  plane(b.v,b.i,x,z,shape.wet and uv or uvFor(ts,shape.ground) or uv)
  if not c.stageHidden then V.require('Gen3Cave').rock(c,function(v,t,shade,anchor)quad(anchor and b.pv or b.v,anchor and b.pi or b.i,v,t,shade,anchor)end,uvFor)end
 elseif c.pinnedStone then
  local owner=c.pinnedStone
  plane(b.v,b.i,x,z,uvFor(ts,owner.boulder[3].ground) or uv,c.base)
  if c==owner and not c.stageHidden then
   V.require('Gen3Blocks').stone(c,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,uvFor)
  end
 elseif shape.kind=='cliff' and c.blocks then
  Pieces.railRock(J,c,b,uv)
 elseif shape.kind=='cliff' then
  Walls.cliff(J,c,b,uv)
 elseif c.prop then
  Pieces.underProp(J,c,b,uv)
 elseif shape.kind=='tree' and shape.canopy then
  Pieces.canopyTree(J,c,b,uv)
 elseif shape.kind=='tree' then
  plane(b.v,b.i,x,z,(shape.planeOwn and uv) or uvFor(ts,shape.groundMid or shape.ground) or uv)
  local fv2=def and def.id=='EM_FORTREE_CITY'
  local fortreeOutside=fv2 and not (c.cx>=0 and c.cy>=0 and c.cx<def.midLayout.width and c.cy<def.midLayout.height)
  if shape.root and not c.stageHidden then
   local native=V.require('NativeTreeArt')
   local tx,tz=x+(shape.anchorX or 16),z+(shape.anchorZ or 12)
   local gy=fv2 and (fortreeOutside and 0 or -(c.base or 0)) or 0
   local card=native.gen3(fv2 and {ts=c.ts,pair=c.pair,mid=c.mid,shape=setmetatable({ground=0},{__index=c.shape})} or c)
   if not native.addInstance(card,treeGroups,tx,(fv2 and not fortreeOutside) and 0 or (c.base or 0),tz)then native.appendModel(card,leaf,li,0,tx,gy,tz)end
  end
 elseif column and not column.indoor and VoxelBuildings.enabled then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if c.cy==column.first and not column.stageHidden then
   VoxelBuildings.append(cells,c,function(v,t,shade)quad(b.v,b.i,v,t,shade)end)
  end
 elseif column and column.indoor and c.secondary=='lab' and column.first<=1 then
  plane(b.v,b.i,x,z,uvFor(ts,0x289) or uv)
 elseif column then
  uv=Walls.column(J,c,b,uv)
 elseif c.jumpSlope then plane(b.v,b.i,x,z,uv)
 elseif shape.kind=='sign' or shape.kind=='fence' or shape.kind=='ledge' or shape.kind=='flowers' or shape.kind=='shrub' or shape.kind=='grass' or shape.kind=='awning' then
  local gu=uvFor(ts,shape.ground) or uv
  if not (shape.kind=='ledge' and Outdoor.ledgeFloor(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,gu)) then plane(b.v,b.i,x,z,gu) end
  local plant=shape.kind=='flowers' or shape.kind=='shrub' or shape.kind=='grass'
  local first=#b.v+1
  if not c.stageHidden then Outdoor.append(c,function(vertices,tex,shade,anchor)quad(plant and b.pv or b.v,plant and b.pi or b.i,vertices,tex,shade,anchor)end,uvFor,cells,function(v,t,shade)quad(leaf,li,v,t,shade,{0,0,0})end)end
  if shape.kind=='awning' and #b.v>=first then b.canopyV[#b.canopyV+1]={c.cx,c.cy,first,#b.v} end -- a roof on posts, see Gen3CamClear
 elseif c.object or c.objectTop then
  local o=c.object or c.objectTop
  if c.flagSea then plane(b.wv,b.wi,x,z,uvFor(ts,0x170),.05)
  elseif shape.whiteRail then
   plane(b.v,b.i,x,z,uv)
   if not c.stageHidden then V.require('Gen3Fence').white(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,cells) end
  elseif o.water then plane(b.wv,b.wi,x,z,uvFor(ts,o.ground) or uv,.05)
  else plane(b.v,b.i,x,z,uvFor(ts,c.objGround or o.ground) or uv) end
  if c.objectOwner and not c.stageHidden and not (o.merged and c.mass and Mass.usable(c.mass,cells)) then Standing.append(o,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,function(v,t,shade)quad(leaf,li,v,t,shade,{0,0,0})end) end
 else
  if shape.planks and deckLow[c] then c.riverLevel=deckLow[c][1] end
  if shape.planks then V.require('Gen3Fence').extrude(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,1,shape.planks)
  elseif not flight then
   local drop=V.require('Gen3Fortree').bridgeDrop(c) -- a rope bridge's planks are real boxes; its leaf layer hangs below
   if drop then b.skipOver[#b.skipOver+1]=#b.v end
   plane(b.v,b.i,x,z,(shape.groundMid and uvFor(ts,shape.groundMid)) or uvFor(ts,V.require('Gen3Blocks').rimTop(c,cells)) or (shape.exitRock and V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor,true)) or uv,drop or nil) end
  if shape.longBush and not c.stageHidden then V.require('Gen3Fortree').longBush(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
  if c.floorDetail and not c.stageHidden then Reef.appendDetail(c,cells,uv,function(v,t,sh)quad(b.v,b.i,v,t,sh)end) end
  if shape.underWater then plane(b.wv,b.wi,x,z,uvFor(ts,shape.underWater) or uv,.05+(c.riverLevel or 0)-(c.base or 0)) end
 end
 return uv
end

-- Everything of one cell: the piece, what lies over and under it, its height and its open sides.
local function cell(J,c,batches)
 local cells,def,leaf,setBack,regions,M=J.cells,J.def,J.leaf,J.setBack,J.regions,J.scene
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local b=batches[c.pair]
 if not b then b={pair=c.nativePair,secondary=c.secondary,v={},i={},rv={},ri={},pv={},pi={},wv={},wi={},roofMids={},skipOver={},underSkip={},deckV={},roundV={},canopyV={},camSkipV={},cv={},ci={}};batches[c.pair]=b end
 local uv=V.require('Gen3Parapet').floorUV(c,uvFor) or uvFor(ts,c.mid)
 if not c.blocks and not (c.column and c.column.indoor) and V.require('Gen3Blocks').DOOR_BEHAVIOR[c.behavior or -1] and uv then local u=uv;local function at(a,b)local function m(j)return u[1][j]*(1-a)*(1-b)+u[2][j]*a*(1-b)+u[3][j]*a*b+u[4][j]*(1-a)*b end;return {m(1),m(2)} end;uv={at(.3,.3),at(.7,.3),at(.7,.7),at(.3,.7)} end -- a cave threshold: the dark middle of its tile, not the grey step and pale foot row
 local ledgeUV=c.floor and (c.floor.ledge or c.floor.bareDrop) and not c.boundary and V.require('Gen3Blocks').ledgeFaceUV(c,cells,uvFor) or nil
 if ledgeUV and c.floor.ledge then uv=ledgeUV end
 -- A rock cell under a building keeps the building's picture on its over layer. The model
 -- already shows that picture, so the rock is drawn with its bottom layer only.
 local underRoof=c.bldModel and (c.mass or shape.kind=='cliff' or shape.kind=='rock') and #b.v
 if c.mass and not c.blocks and not c.blocksSkip and not c.stageHidden and Mass.usable(c.mass,cells,c) then
  local first=#b.v+1
  Mass.append(c.mass,cells,function(v,t,shade)quad(b.v,b.i,v,t,shade)end,uvFor,c)
  if c.mass.boulder and #b.v>=first then b.roundV[#b.roundV+1]={c.cx,c.cy,first,#b.v} end -- a round rock, see Gen3CamClear
 end
 local starts={#b.v,#b.rv,#b.pv,#b.wv,#leaf}
 if c.mid==0x0A7 and not c.stageHidden then V.require('Gen3Blocks').doorRoof(c,cells,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor) end
 Quads.cell=c
 if c.wallArt and not c.stageHidden then -- wall art on the room's back face; u0/u1 trim the tile's frame post beside a stair doorway
  local w=c.wallArt;local t=uvFor(ts,w.mid or c.mid);local ua,ub=w.u0 or 0,w.u1 or 1
  if w.v0 then local v=t[1][2]+(t[4][2]-t[1][2])*w.v0;t={{t[1][1],v},{t[2][1],v},t[3],t[4]} end
  if ua>0 or ub<1 then local l,r=t[1][1]+(t[2][1]-t[1][1])*ua,t[1][1]+(t[2][1]-t[1][1])*ub;t={{l,t[1][2]},{r,t[2][2]},{r,t[3][2]},{l,t[4][2]}} end
  quad(b.v,b.i,{{x,w.top,w.front},{x+16,w.top,w.front},{x+16,w.low,w.front},{x,w.low,w.front}},t)
  if w.back then -- a body behind the face: a cap, and a side at each end
   local function px(f,g)local p={t[1][1]+(t[2][1]-t[1][1])*f,t[1][2]+(t[4][2]-t[1][2])*g};return {p,p,p,p}end
   if w.top==32 then quad(b.v,b.i,{{x,32,w.back},{x+16,32,w.back},{x+16,32,w.front},{x,32,w.front}},px(.5,.12)) end
   if w.side~=0 then local e=w.side<0 and x or x+16;quad(b.v,b.i,{{e,w.top,w.back},{e,w.top,w.front},{e,w.low,w.front},{e,w.low,w.back}},px(w.side<0 and .3 or .7,.6),.75) end
  end
 end
 local flight=flightAxis(c,cells)
 if c.mass and c.mass.shore and Mass.usable(c.mass,cells) then
  shape={kind='cliff'}
  plane(b.wv,b.wi,x,z,uvFor(ts,c.mass.shore),.05)
 else uv=piece(J,c,b,uv,flight) end
 if shape.underGrass then
  local bank=cells[c.cx..':'..(c.cy+(c.mid>=0x218 and 1 or -1))]
  if bank then plane(b.v,b.i,x,z,uvFor(ts,bank.collision==7 and bank.shape.kind=='flat' and bank.mid or 0x001),(bank.base or 0)-(c.base or 0)) end
 end
 local base=c.flagSea and 0 or c.base or 0
 if shape.kind=='cliff' or shape.kind=='caveWall' then base=0 end
 if shape.level then base=shape.level end
 -- Over-player art is in the 3D model: do not also paint it flat on the ground.
 local Cable=V.require('Gen3CableCar')
 if underRoof then for q=underRoof,#b.v-4,4 do b.skipOver[#b.skipOver+1]=q end end
 if Cable.skipsOver(c) then for q=starts[1],#b.v-4,4 do b.skipOver[#b.skipOver+1]=q end end
 if shape.ashTop then b.skipOver[#b.skipOver+1]=starts[1] end
 if shape.lampTop and V.require('Gen3Lamp').isTop(c,cells) then b.skipOver[#b.skipOver+1]=starts[1] end
 if Cable.owns(M.sceneDef and M.sceneDef.id,c) then Cable.append(M.sceneDef.id,c,function(p,t,s)quad(b.v,b.i,p,t,s)end,uvFor,regions[1].floorField) end
 local walkCanopy=not c.stageHidden and Canopy.applies(c)
 if (c.object or c.objectTop or c.treeOwned or (shape.kind=='tree' and not shape.canopy) or walkCanopy) and #b.v>=starts[1]+4 then
  local v1,v2,v3,v4=b.v[starts[1]+1],b.v[starts[1]+2],b.v[starts[1]+3],b.v[starts[1]+4]
  if v1[2]==v2[2] and v2[2]==v3[2] and v3[2]==v4[2] and math.abs(v3[1]-v1[1])==16 and math.abs(v3[3]-v1[3])==16 then
   b.skipOver[#b.skipOver+1]=starts[1]
  end
 end
 if setBack and shape.kind~='deckFace' and shape.kind~='deckBack' and shape.kind~='deckEdge' and shape.kind~='deckHead' and shape.kind~='deckRamp' and not c.stageHidden then Decks.skirt(def,c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 if c.pair=='general__fortree' and not c.stageHidden then V.require('Gen3Fortree').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,def and def.id=='EM_FORTREE_CITY') end
 local sl=c.slope
 if sl and base==c.base and shape.kind~='masonry' then
  local function off(px,pz)
   local u,w=math.max(0,math.min(1,(px-x)/16)),math.max(0,math.min(1,(pz-z)/16))
   return (sl[1]*(1-u)+sl[2]*u)*(1-w)+(sl[4]*(1-u)+sl[3]*u)*w
  end
  for k=starts[1]+1,#b.v do local v=b.v[k];v[2]=v[2]+off(v[1],v[3]) end
  for k=starts[3]+1,#b.pv do local v=b.pv[k]
   if v[7] and v[9] and v[9]~=0 then local o=off(v[7],v[8]);v[2]=v[2]+o;v[9]=v[9]+o
   else v[2]=v[2]+off(v[1],v[3]) end
  end
 end
 Elevation.lift(b.v,starts[1],base,setBack);Elevation.lift(b.rv,starts[2],base,setBack)
 if walkCanopy then local cs=#b.cv;Canopy.append(c,function(v,t,shade)quad(b.cv,b.ci,v,t,shade)end,uvFor,cells);Elevation.lift(b.cv,cs,base,setBack) end
 Elevation.lift(b.pv,starts[3],base,setBack);Elevation.lift(b.wv,starts[4],base,setBack)
 Elevation.lift(leaf,starts[5],base,setBack)
 if flight then flightTreads(c,flight,cells,b,uv) end
 if shape.kind=='water' and not shape.cyclingRoad then
  for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and (n.shape.kind=='water' or n.shape.seaRock) and (n.base or 0)<base then
    local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
    local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
    local lo,hi=(n.base or 0)+.05,base+.05
    local y=lo
    if d[2]==1 and V.require('Gen3Falls').sheet(c,cells,x,z+16,lo,hi,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) then y=hi end
    while y<hi-.01 do
     local yt=math.min(hi,y+16)
     quad(b.v,b.i,{{ax,y,az},{bx,y,bz},{bx,yt,bz},{ax,yt,az}},uv,.78)
     y=yt
    end
   end
  end
 end
 if c.towerEdge then V.require('Gen3Masonry').outer(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor,base) end
 if not setBack and shape.kind~='rail' and shape.kind~='octaHall' and shape.kind~='masonry' and (shape.kind~='cliff' or c.pinnedStone) and shape.kind~='caveWall' and shape.kind~='water' and shape.kind~='pier' and not c.stairs and shape.kind~='steps' and not shape.cyclingRoad and not flight and not (shape.kind=='ledge' and not c.jumpSlope and Outdoor.ownsFaces(c)) then
  Walls.sides(J,c,b,uv,base,ledgeUV)
 end
end

-- The top wall of a laboratory runs on over the open cells of its first row.
local function labWall(cells,batches)
 local labWall={}
 for _,c in pairs(cells)do if c.secondary=='lab' and c.cy==0 and c.mid~=0 then
  local b=batches[c.pair];local uv=uvFor(c.ts,0x69)
  if uv and not labWall[c.cx] then
   labWall[c.cx]=true;local x=c.cx*16
   quad(b.v,b.i,{{x,32,32},{x+16,32,32},{x+16,16,32},{x,16,32}},uv)
   local u,t=(uv[1][1]+uv[2][1])*.5,uv[1][2]+(uv[3][2]-uv[1][2])*.8
   quad(b.v,b.i,{{x,16,32},{x+16,16,32},{x+16,0,32},{x,0,32}},swatch(c.ts,u,t))
  end
 end end
end

local function furniture(props,batches,setBack)
 local propMemo={}
 local function memoFor(p)
  for _,m in ipairs(propMemo[p.recipe] or {})do if m.ts==p.ts and m.pair==p.pair then
   local same=true
   for k,sig in pairs(m.reads)do
    local tx,ty=k:match('^(-?%d+):(-?%d+)$')
    if Furniture.sig(p,tonumber(tx),tonumber(ty))~=sig then same=false;break end
   end
   if same then return m end
  end end
 end
 for _,p in ipairs(props)do if not p.stageHidden then
  local b=batches[p.pair]
  local start,plantStart=#b.v,#b.pv
  local cutout=p.recipe.cutout
  local tv,ti=cutout and b.pv or b.v,cutout and b.pi or b.i
  local memo=p.recipe.kind=='pixel' and memoFor(p)
  if memo then
   local dx,dz=(p.cx-memo.cx)*16,(p.cy-memo.cy)*16
   local q=memo.quads
   for j=1,#q,4 do
    Budget.tick()
    local base,n=#tv,#ti
    for k=0,3 do local r=q[j+k];tv[base+k+1]={r[1]+dx,r[2],r[3]+dz,r[4],r[5],r[6]} end
    ti[n+1],ti[n+2],ti[n+3],ti[n+4],ti[n+5],ti[n+6]=base+1,base+2,base+3,base+1,base+3,base+4
   end
  else
   local rec=p.recipe.kind=='pixel' and {} or nil
   p.reads=rec and {} or nil
   Furniture.append(p,function(vertices,uv,shade,anchor)
    quad(tv,ti,vertices,uv,shade,anchor)
    if rec and (anchor or #vertices~=4) then rec=nil end -- (a swaying card is not copied)
    if rec then
     local s=shade or 1
     for k=1,4 do local a,t=vertices[k],uv[k];rec[#rec+1]={a[1],a[2],a[3],t[1],t[2],s} end
    end
   end,uvFor)
   if rec then
    local l=propMemo[p.recipe] or {};propMemo[p.recipe]=l
    if #l<8 then l[#l+1]={ts=p.ts,pair=p.pair,cx=p.cx,cy=p.cy,quads=rec,reads=p.reads} end
    p.reads=nil
   end
  end
  Elevation.lift(b.v,start,p.groundHeight or 0,setBack);Elevation.lift(b.pv,plantStart,p.groundHeight or 0,setBack)
 end end
end

-- The meshes of one tileset, and its solid tops for the camera arm.
local function meshes(cache,b)
 local part={pair=b.pair,secondary=b.secondary,roofMids=b.roofMids}
 cache.parts[#cache.parts+1]=part
 local function upload(name,vertices,indices,format)
  if #vertices==0 then return end
  local mesh,err=R.newMesh(vertices,indices,format)
  assert(mesh,('field mesh %s/%s (%d vertices): %s'):format(b.pair,name,#vertices,tostring(err or 'unavailable')))
  part[name]=mesh
  Budget.check()
 end
 local camSkip=b.deckV
 if #b.camSkipV>0 then camSkip={};for _,r in ipairs(b.deckV)do camSkip[#camSkip+1]=r end;for _,r in ipairs(b.camSkipV)do camSkip[#camSkip+1]=r end end
 CamClear.addQuads(cache.solid,b.v,b.i,camSkip,Budget.check,b.roundV,b.canopyV)
 CamClear.addQuads(cache.solid,b.rv,b.ri,nil,Budget.check)
 CamClear.addQuads(cache.solid,b.cv,b.ci,nil,Budget.check)
 if #b.underSkip>0 then
  local skip={};for _,base in ipairs(b.underSkip)do skip[base]=true end
  local keep={}
  for k=1,#b.i,6 do
   local first=math.min(b.i[k],b.i[k+1],b.i[k+2],b.i[k+3],b.i[k+4],b.i[k+5])-1
   if not skip[first] then for j=0,5 do keep[#keep+1]=b.i[k+j] end end
   if k%3000==1 then Budget.check() end
  end
  upload('under',b.v,keep);part.underIdx=keep
 else upload('under',b.v,b.i);part.underIdx=b.i end
 if #b.deckV>0 then part.deckV=b.deckV end
 upload('roof',b.rv,b.ri)
 upload('canopy',b.cv,b.ci)
 if (#b.skipOver>0 or #b.underSkip>0) and #b.v>0 then
  local skip={}
  for _,base in ipairs(b.skipOver)do skip[base]=true end
  local keep={}
  local n=#b.i
  for k=1,n,6 do
   local first=math.min(b.i[k],b.i[k+1],b.i[k+2],b.i[k+3],b.i[k+4],b.i[k+5])-1
   if not skip[first] then for j=0,5 do keep[#keep+1]=b.i[k+j] end end
   if k%3000==1 then Budget.check() end
  end
  upload('over',b.v,keep);part.overIdx=keep
 end
 upload('plants',b.pv,b.pi,R.TREE_FORMAT)
 part.waters={};local levels={}
 for j=1,#b.wv,4 do
  local q1,q3=b.wv[j],b.wv[j+2]
  local mx,mz=(q1[1]+q3[1])/2,(q1[3]+q3[3])/2
  for k=0,3 do local v=b.wv[j+k]
   v[1]=v[1]+(v[1]>mx and WATER_LAP or v[1]<mx and -WATER_LAP or 0)
   v[3]=v[3]+(v[3]>mz and WATER_LAP or v[3]<mz and -WATER_LAP or 0)
  end
  local h=b.wv[j][2];local group=levels[h]
  if not group then group={v={},i={}};levels[h]=group end
  local base=#group.v
  for k=0,3 do group.v[#group.v+1]=b.wv[j+k]end
  for _,k in ipairs({1,2,3,1,3,4})do group.i[#group.i+1]=base+k end
 end
 for h,g in pairs(levels)do
  local mesh=assert(R.newMesh(g.v,g.i));part.waters[#part.waters+1]={mesh=mesh,height=h};Budget.check()
 end
end

-- Builds the map of a request (Gen3Scene: request) into `scene`. Runs in slices: Budget.tick and Budget.check stop it and go on later.
-- near = the reach of the first area; stats = the counters of the stream (build time, time per kind of cell).
function M.build(req,scene,previous,near,stats)
 local cam,replay,def,regions=req.cam,req.replay,req.def,req.regions
 local x0,z0,x1,z1=req.x0,req.z0,req.x1,req.z1
 M.firstArea=near~=nil and req.budget~=nil and req.radius==near and not cam.battle and not replay and not req.upgrade
 scene.firstAreaBuilt=M.firstArea
 V.require('Gen3Objects').newBuild();V.require('Gen3Mass').newBuild();V.require('Gen3Terrain').newBuild();V.require('Gen3Planter').newBuild();V.require('Gen3ObliqueWall').newBuild()
 local marks={};scene.buildTimes=marks
 scene.solid=CamClear.new() -- (solid tops for the camera arm, see Gen3CamClear)
 local function mark(name)marks[#marks+1]=name..' '..math.floor(stats.buildMs or 0);Budget.check()end
 scene.sceneDef=def
 scene.distance={radius=req.radius,full=not req.budget,regions=#regions,bounds={x0,z0,x1,z1}}
 scene.fadeExtent=req.budget or math.max(math.abs(x0*16-req.px),math.abs(x1*16-req.px),math.abs(z0*16-req.pz),math.abs(z1*16-req.pz))
 local J,same=Cells.read(req,scene,previous,mark)
 if same then return same end
 local cells,groups,bldModels,treeGroups=J.cells,J.groups,J.bldModels,J.treeGroups
 scene.cliffCount=0
 local batches,kinds={},stats.kinds
 for _,c in V.require('Gen3Cave').solid,cells do
  Budget.tick()
  local t0,shape=kinds and os.clock(),c.shape
  cell(J,c,batches)
  if kinds then
   local k=(shape and shape.kind or '?')..(c.mass and '+mass' or '')..((c.object or c.objectTop) and '+object' or '')..(c.prop and '+prop' or '')..(c.bldModel and '+bld' or '')
   local e=kinds[k] or {0,0};kinds[k]=e;e[1]=e[1]+os.clock()-t0;e[2]=e[2]+1
  end
 end
 labWall(cells,batches)
 furniture(J.props,batches,J.setBack)
 mark('cellgeo')
 scene.buildingModels={}
 for _,bld in ipairs(bldModels or {})do
  local m=BuildingModels.mesh(bld,cells)
  if m and bld.voxels then CamClear.addModel(scene.solid,bld.voxels.quads,bld.cx*16,bld.groundHeight or 0,(bld.cy+bld.depth)*16,Budget.check)end
  if m and not scene.firstAreaBuilt then m.panes=V.require('GlassMask').building(m,cells,bld)end
  if m then scene.buildingModels[#scene.buildingModels+1]=m end
  Budget.check()
 end
 mark('bldmesh '..#(bldModels or {}))
 for _,b in pairs(batches)do meshes(scene,b)end
 if not replay and not cam.battle and not req.budget and Pairs.outdoor(def) and tonumber(def.mapType)~=5 and not openSky(def) then
  local far=V.require('Gen3FarSea').build(cells,req.game.data.maps,def.id,x0,z0,x1,z1,function(pair,mid)return groups[pair] and uvFor(groups[pair],mid)end,
   function(base)return V.require('Gen3FarLand').near(req.game.data.maps,def.id,x0,z0,x1,z1,base)end)
  if far then for _,k in ipairs({'sea','land'})do far[k]=far[k] and R.newMesh(far[k].v,far[k].i)end end
  scene.farSea=far
 end
 mark('geometry')
 scene.treeInstances={}
 CamClear.addTrees(scene.solid,treeGroups,Budget.check)
 V.require('NativeTreeArt').buildInstances(treeGroups,J.leaf,J.li,scene.treeInstances)
 Budget.check();scene.leaves=R.newMesh(J.leaf,J.li)
 V.require('Gen3Lamp').finish(scene,J.lampNight)
 scene.terrainKey=SceneCache.key(regions,x0,z0,x1,z1,Tiles._pairs,cam)
 return scene
end
return M
