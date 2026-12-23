-- First half of building a map: one cell for each tile, with its shape, its height and what stands on it. No meshes yet.
local V=...
local Shapes=V.require('Gen3TileShape')
local Pairs=V.require('Gen3Tilesets')
local Furniture=V.require('Gen3Furniture')
local Stairs=V.require('Gen3Stairs')
local Outdoor=V.require('Gen3Outdoor')
local Mass=V.require('Gen3Mass')
local Elevation=V.require('Gen3Elevation')
local BattleClear=V.require('Gen3BattleClear')
local DebugWalk=V.require('DebugWalk')
local Boundary=V.require('Gen3Boundary')
local SceneCache=V.require('Gen3SceneCache')
local Budget=V.require('BuildBudget')
local Forest=V.require('Gen3Forest')
local Interior=V.require('InteriorDiorama')
local Standing=V.require('Gen3Objects')
local Decks=V.require('Gen3Decks')
local BuildingModels=V.require('BuildingModels')
local Map=require('src.core.game3.map')
local Tiles=require('src.core.game3.tileset_native')
local Versions=require('src.import.gba.versions')
local VOID_BY_MAP=V.require('InteriorDiorama').VOID_BY_MAP
local Reef=V.require('Gen3Reef')
local SHAPE_BY_MAP=V.require('Gen3ShapesByMap').shapes
local quad=V.require('Gen3Quads').quad
local M={}
local SEA_LEVEL_MAPS={EM_SLATEPORT_CITY=true}
local CROWN={edges=.45,own={[0x026]=true,[0x027]=true}} -- own: the general tileset's secret-base tree (Routes 110-121) stands as its own tree, never a forest crown edge
local QUARTER={[0x175]={1,0x176,1,0x17D},[0x176]={-1,0x175,1,0x17E},[0x17D]={1,0x17E,-1,0x175,0x33B},[0x17E]={-1,0x17D,-1,0x176,0x33D}}
local DECK_FAMILY={general__fortree={[0x210]=1,[0x211]=1,[0x212]=1,[0x213]=1,[0x214]=1,[0x215]=1,[0x216]=1,[0x217]=1,[0x218]=1,[0x219]=1,[0x21A]=1,[0x21B]=1,[0x21C]=1,[0x21D]=1,
 [0x256]=1}}
local function isDeck(c)
 if c.shape and (c.shape.underWater or c.shape.underGrass) then return true end
 if not c.floor then return false end
 if c.floor.layer==15 and (c.collision==0 or (c.collision or 0)>7) then return true end -- cave bridges carry a map-specific collision code (Victory Road: 43), never 1..7
 if c.collision~=0 then return false end
 local fam=DECK_FAMILY[c.pair];return fam and fam[c.mid] or false
end
-- The ground under a bridge: the level beside it, shared by all its rows. {height, cell it comes from}
local function underBridges(cells,def)
 local low,ring={},{}
 if def and def.id=='EM_FORTREE_CITY' then return low end -- rope bridges: Gen3Fortree
 local function beside(c,f)for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])];if n then f(n)end end end
 for _,c in pairs(cells)do if isDeck(c) and not (c.shape and c.shape.cyclingRoad) then
  local e
  local s=c.shape or {}
  local bank=s.underGrass and cells[c.cx..':'..(c.cy+(c.mid>=0x218 and 1 or -1))]
  if bank then e={bank.base or 0,bank}
  else beside(c,function(n)
   local water=n.shape and n.shape.kind=='water'
   if (water or not s.underWater and n.collision~=7) and not (isDeck(n) or n.stairs or n.boundary) and (n.base or 0)<(c.base or 0)-.25 and (not e or (n.base or 0)<e[1]) then e={n.base or 0,n} end
  end) end
  if e then ring[c]=e end
 end end
 while next(ring)do
  local nxt={}
  for c,e in pairs(ring)do low[c]=e end
  for c,e in pairs(ring)do beside(c,function(n)if isDeck(n) and not low[n] and (not nxt[n] or e[1]<nxt[n][1]) then nxt[n]=e end end)end
  ring=nxt
 end
 return low
end
local shiftedLathes=setmetatable({},{__mode='k'})
local function shiftedLathe(o,dx,dy)
 local by=shiftedLathes[o];if not by then by={};shiftedLathes[o]=by end
 local k=dx..':'..dy
 if not by[k] then
  local l={};for key,v in pairs(o.lathe)do l[key]=v end
  l.x0,l.x1,l.y0,l.y1=o.lathe.x0+dx,o.lathe.x1+dx,o.lathe.y0+dy,o.lathe.y1+dy
  local sh={};for key,v in pairs(o)do sh[key]=v end
  sh.lathe=l;by[k]=sh
 end
 return by[k]
end
M.OPEN_SKY={EM_LILYCOVE_CITY_DEPARTMENT_STORE_ROOFTOP=true,EM_TRAINER_HILL_ROOF=true,EM_BIRTH_ISLAND_HARBOR=true,EM_NAVEL_ROCK_HARBOR=true,
 EM_FARAWAY_ISLAND_INTERIOR=true,EM_NAVEL_ROCK_TOP=true}
-- A map of type "indoor" or "cave" with only open sea (0x170) around it (ship deck, far islands) lies outdoors: the sea runs on under an open sky
local function seaAround(def)
 local b=def and not Pairs.outdoor(def) and def.midLayout and def.midLayout.borderMids
 if not (b and b[1] and tostring(def.midLayout.pair):find('^general__')) then return false end
 for _,m in ipairs(b)do if m~=0x170 then return false end end
 return true
end
local function openSky(def)return def.id and M.OPEN_SKY[def.id] or seaAround(def) end

-- One cell for each tile in the picture: its tile, collision and shape. groups = the tilesets, filled here.
local function readCells(req,groups,counts)
 local replay,def,regions,x0,z0,x1,z1=req.replay,req.def,req.regions,req.x0,req.z0,req.x1,req.z1
 local cells,signature={},{replay and replay.scene.map or Map.current,x0,z0,x1,z1}
 local fillVoid=Pairs.outdoor(def) or seaAround(def) or V.require('Gen3Cave').underwater(def) -- the sea floor runs on past its map too
 for cy=z0,z1 do for cx=x0,x1 do
  Budget.tick()
  local mid,pair,isVoid
  if replay then
   local tile=replay.scene.tiles and replay.scene.tiles[cx..','..cy]
   isVoid=cx<0 or cy<0 or cx>=def.midLayout.width or cy>=def.midLayout.height
   if tile then mid,pair,isVoid=tile[1],tile[2],false
   elseif not isVoid then mid,pair=def.midLayout:midAt(cx,cy),def.midLayout.pair end
  else mid,pair,isVoid=Map.worldMidAt(cx,cy,def)end
  if mid and not isVoid and def.id and VOID_BY_MAP[def.id] and VOID_BY_MAP[def.id][mid] then isVoid=true end
  local fillShape,biome
  if isVoid and fillVoid then
   local m,p,shape,kind=Boundary.resolve(regions,cx,cy)
   if m then mid,pair,fillShape,biome=m,p,shape,kind;counts[kind]=counts[kind]+1 end
  end
  if mid and pair and (fillVoid or not isVoid) then
   local ts=groups[pair]
   if not ts then
    ts=Tiles._pairs[pair] or Tiles.get(pair);groups[pair]=ts
   end
   -- The half cap painted over the rock belongs to the standing 232 rail below.
   if pair=='general__ever_grande' and mid==0x244 then mid=0x079 end
   if ts and ts.midToSlot[mid] then
    local spec=Pairs.resolve(pair,Versions.TILESET_PAIRS)
    local collision,regionId,rx,ry,regionDef
    for _,region in ipairs(regions)do
     local lx,ly=cx-region.x,cy-region.y
     if lx>=0 and ly>=0 and lx<region.w and ly<region.h then collision=region.def.midLayout:collAt(lx,ly);regionId,rx,ry,regionDef=region.def.id,lx,ly,region.def;break end
    end
    local c={mid=mid,behavior=(require('src.core.game3.scripting.interaction_scripts').behaviors[pair] or {})[mid],collision=collision,pair=pair,nativePair=pair,cx=cx,cy=cy,ts=ts,primary=spec.primary,secondary=spec.secondary,
     shape=fillShape or Shapes.of(spec.primary,spec.secondary,mid,
      (require('src.core.game3.scripting.interaction_scripts').behaviors[pair] or {})[mid],collision),boundary=biome}
    V.require('GlassMask').door(ts,c.mid,c.behavior)
    if c.mid==0x201 and spec.secondary=='facility' and def.id and def.id:find('MT_PYRE') and c.shape and c.shape.kind=='roomWall' then c.mid=0x2F7 end
    do local ov=def.id and not isVoid and cx>=0 and cy>=0 and cx<def.midLayout.width and cy<def.midLayout.height and SHAPE_BY_MAP[def.id];local o=ov and ov[mid]
     if type(o)=='function' then o=o(cx,cy,collision) end
     if not o and ov and ov.at then o=ov.at(cx,cy,mid,collision) end
     if o and not (o.kind=='extrude' and (collision or 0)==0) and not (o.kind=='obwall' and (collision or 0)==0 and not o.walkOk) then c.shape=o;c.noFurniture=o.noFurniture end end
    if not (def.id and not isVoid and cx>=0 and cy>=0 and cx<def.midLayout.width and cy<def.midLayout.height) then
     for _,region in ipairs(regions)do
      local lx,ly=cx-region.x,cy-region.y
      if region.def~=def and region.def.id and lx>=0 and ly>=0 and lx<region.w and ly<region.h then
       local rs=SHAPE_BY_MAP[region.def.id];local o=rs and rs[mid]
       if region.def.id=='EM_SLATEPORT_CITY' then
        local market=V.require('Gen3Market').shape(lx,ly,mid)
        if market then c.shape=market;c.noFurniture=true end
       end
       if type(o)=='function' then o=o(lx,ly,collision) end
       if not o and rs and rs.at then o=rs.at(lx,ly,mid,collision) end
       if type(o)=='table' and o.kind=='lathe' and o.lathe and (region.x~=0 or region.y~=0) then c.shape=shiftedLathe(o,region.x,region.y)
       elseif type(o)=='table' and (o.kind=='extrude' and (collision or 0)~=0 or o.kind=='fence') then c.shape=o;c.noFurniture=o.noFurniture end -- planters, curbs and fences of the neighbour map stand too
       break
      end
     end
    end
    if c.primary=='general' and (mid==0x15E or mid==0x15F) and regionId and not c.boundary then
     local p,k=V.require('Gen3PinData').of(regionDef),rx..':'..ry
     c.shoreZero=p and p.cells and not p.arrows[k] and (not p.cells[k] or p[p.cells[k]][3]==0)
    end
    -- Isolated pale sea stacks need the same pinned slopes as the continuous rim.
    local pale=pair=='general__mossdeep' and collision==7 and c.shape.kind=='flat' and
     (mid==0x2AB or mid==0x2AD or mid==0x2B4 or mid==0x2B5 or (mid>=0x338 and mid<=0x34A and mid%8<=2))
    -- One quarter of the round sea rock without the quarter beside it, or without the other row, is the corner of a big rock.
    local quarter=c.shape.seaRock and regionDef and QUARTER[mid]
    if quarter then
     local q,row=quarter,regionDef.midLayout:midAt(rx,ry+quarter[3])
     quarter=regionDef.midLayout:midAt(rx+q[1],ry)~=q[2] or (row~=q[4] and row~=q[5])
    end
    if not c.boundary and regionId and (pale or quarter or (c.shape.seaRock and mid>=0x17A and mid<=0x17E)
     or (pair=='general__rustboro' and (mid==0x175 or mid==0x17A))
     or (c.primary=='general' and mid==0x177)
     or (c.primary=='general' and (mid==0x172 or mid==0x174))
     or (pair=='general__cave' and collision==7 and (mid==0x170 or mid==0x285 or mid==0x286 or mid==0x27D or mid==0x27E) and Pairs.outdoor(regionDef))
     or (pair=='general__mossdeep' and (mid==0x202 or mid==0x203))
     or (pair=='general__mossdeep' and mid>=0x33B and mid<=0x33E)) then
     -- A raised coastal ridge belongs to the cliff mesh before loose rocks are grouped.
     local p=V.require('Gen3PinData').of(regionDef)
     local k=rx..':'..ry
     if p and p.cells and (p.arrows[k] or (p.cells[k] and (quarter or not p.objects[k]) and p[p.cells[k]][3]>0)) then
      c.shape={kind='cliff',coastalRidge=true,terrace=mid==0x170 and p.cells[k] and p[p.cells[k]][3]>=2}
     elseif quarter and p and (mid==0x17D or mid==0x17E) and regionDef.midLayout:midAt(rx+QUARTER[mid][1],ry) then
      -- Without height it is only the painted foot of the cliff corner beside it: open sea, no lump.
      c.mid=0x170;c.shape=Shapes.of(spec.primary,spec.secondary,0x170,(require('src.core.game3.scripting.interaction_scripts').behaviors[pair] or {})[0x170],0)
     end
    elseif not c.boundary and regionId and c.shape.kind=='flat' then c.shape=V.require('Gen3Blocks').drawnEdge(c,regionDef,rx,ry) or c.shape
    end
    -- The walkable inner corner of the white crater shows its shaded side: the terrace top itself is plain white.
    if pair=='general__mossdeep' and mid==0x2A5 and c.shape.kind=='flat' then c.shape={kind='flat',reviewedSurface=true,groundMid=0x2B1} end
    if c.shape and (c.shape.kind=='obwall' or c.shape.kind=='partition' or c.shape.noFurniture) then c.noFurniture=true end
    cells[cx..':'..cy]=c
    signature[#signature+1]=pair..'/'..mid..'/'..tostring(collision)..(biome or '')
   else signature[#signature+1]='?' end
  else signature[#signature+1]='-' end
 end end
 return cells,signature
end

-- A blocked tile full of leaves beside a tree is the edge of its crown: flat ground under it.
local function crownEdges(cells)
 local leafy={}
 for _,c in pairs(cells)do Budget.tick()
  local sh=c.shape
  if sh and (c.collision or 0)~=0 and (sh.kind=='flat' or sh.kind=='wall') and not sh.reviewedSurface and not (c.prop or c.bldModel or c.civic) and c.ts and c.ts.imageData
   and not (c.primary=='general' and CROWN.own[c.mid]) then
   local ts=c.ts;local t=leafy[ts];if not t then t={};leafy[ts]=t end
   local r=t[c.mid]
   if r==nil then
    r=false
    local slot,gs=ts.midToSlot[c.mid],ts.midToSlot[0x001]
    if slot and gs then
     local ground={}
     for y=0,15 do for x=0,15 do local rr,gg,bb=ts.imageData:getPixel(gs%ts.cols*16+x,math.floor(gs/ts.cols)*16+y);ground[math.floor(rr*255)*65536+math.floor(gg*255)*256+math.floor(bb*255)]=true end end
     local n=0
     for y=0,15 do for x=0,15 do
      local px,py=slot%ts.cols*16+x,math.floor(slot/ts.cols)*16+y
      local rr,gg,bb=ts.imageData:getPixel(px,py)
      if ts.overImageData then local r2,g2,b2,a2=ts.overImageData:getPixel(px,py);if a2>.5 then rr,gg,bb=r2,g2,b2 end end
      if gg>rr*1.1 and gg>bb*1.05 and not ground[math.floor(rr*255)*65536+math.floor(gg*255)*256+math.floor(bb*255)] then n=n+1 end
     end end
     r=n>=CROWN.edges*256;Budget.check()
    end
    t[c.mid]=r
   end
   if r then
    for dy=-1,1 do for dx=-1,1 do
     local n=cells[(c.cx+dx)..':'..(c.cy+dy)]
     if n and n~=c and n.shape and n.shape.kind=='tree' then c.shape={kind='flat',reviewedSurface=true,groundMid=0x001,crownEdge=true};c.column=nil;goto done end
    end end
    ::done::
   end
  end
 end
end

local function buildingGround(cells,bldModels)
 -- A tower panel in a building footprint needs the same solid ground
 -- as its neighbours. Outside the model 2A2 is still a cliff.
 for _,bld in ipairs(bldModels)do
  for _,c in ipairs(bld.claimed or {})do
   if (c.pair=='general__pacifidlog' and c.mid==0x2A2) or (bld.name=='weather_institute' and c.mid>=0x200 and c.shape.kind=='cliff')
    or (c.pair=='general__lilycove' and c.mid>=0x350 and c.mid<=0x352 and c.shape.kind=='cliff') then
    c.shape={kind='flat',reviewedSurface=true}
   end
  end
 end
 -- Keep the gate's tiled return and its last window column on the same roof across the seam.
 for _,c in pairs(cells)do
  if c.pair=='general__lilycove' and not c.bldModel then
   local id=c.mid
   local east=(cells[(c.cx+1)..':'..c.cy] or {}).mid
   if id>=0x328 and id<=0x32A then
    c.shape={kind='flat',groundMid=0x001,reviewedSurface=true}
   elseif (id>=0x330 and id<=0x332) or ((id==0x339 or id==0x337 or id==0x31C) and (east==0x330 or east==0x331)) then
    c.shape={kind='flat',gateWing=(id>=0x330 and id<=0x332) and id or 0x331,reviewedSurface=true}
   end
  end
 end
end

-- The stairwells and wells: holes in the floor of a room.
local function openings(cells,props)
 local out={}
 for _,p in ipairs(props)do if p.recipe.noGround and p.recipe.down then
  out[#out+1]={p.cx*16,p.cy*16,(p.cx*16)+p.w,(p.cy*16)+p.d}
 end end
 for _,c in pairs(cells)do if c.shape and c.shape.well then out[#out+1]={c.cx*16,c.cy*16,c.cx*16+16,c.cy*16+16}
 elseif c.stairs and c.stairs.owner==c and c.stairs.r.down then
  local s=c.stairs;out[#out+1]={s.cx*16,s.cy*16,(s.cx+s.width)*16,(s.cy+#s.r.rows)*16}
 end end
 return out
end

-- Wall pieces (cabinet, fridge, counter...) learn where the wall behind them is, so Gen3PixelFurniture can seat them against it.
local function wallPieces(cells,props,def)
 local ip=Interior.forMap(def);local shellZ=ip and ip.bounds and ip.bounds[2]+.12
 for _,p in ipairs(props)do if p.recipe.wallPiece then
  local wz=shellZ
  for x=p.cx,p.cx+math.ceil(p.w/16)-1 do
   for y=p.cy-1,math.max(0,p.cy-4),-1 do
    local col=cells[x..':'..y] and cells[x..':'..y].column
    if col and col.indoor then wz=math.max(wz or -1e9,col.front);break end
   end
  end
  p.wallZ=wz
 end end
end

local function moundGround(cells,bldModels)
 -- The drawn height of a sculpted mound is in its model: the ground below it runs level with its door step.
 for _,bld in ipairs(bldModels)do if bld.mound then
  local x,y=bld.cx+math.floor(bld.width/2),bld.cy+bld.depth
  local step=cells[x..':'..y]
  if bld.ownGround==true then -- a machine stands on its own floor, whatever lies before it; a rock stands on the floor before it
   local foot=cells[x..':'..(y-1)]
   step={base=foot and foot.floor and foot.floor.height or bld.groundHeight};bld.groundHeight=step.base
  end
  for _,c in ipairs(bld.mound)do
   local sea=c.shape.kind=='water'
   local h=sea and 0 or (step and step.base or bld.groundHeight or 0)
   c.base=h;c.floorHigh=nil;c.floor={height=h,cls=sea and 'WATER' or 'PLATEAU',layer=c.floor and c.floor.layer}
  end
 end end
 -- Roof filler is chosen before elevation binding. Sea cannot cover a raised yard.
 for _,c in pairs(cells)do
  if c.roofSea and c.floor and c.floor.height>0 then
   c.mid=c.roofSea.groundMid or 1;c.shape={kind='flat',reviewedSurface=true}
  end
 end
 -- Continue the marked rock band behind the raised roof.
 for _,bld in ipairs(bldModels)do if bld.name=='weather_institute' or bld.name=='b154_battlefrontier_rankinghall' then
  for _,c in ipairs(bld.claimed)do if c.floor and c.floor.dir=='N' then
   c.civic=nil;c.bldModel=nil;if c.mid>=0x200 then c.mid=0x0A9;c.shape={kind='cliff',height=32,ground=1,cap=0x071,side=0x0A9} end
  end end
 end end
end

-- The still water 0x0A1 that runs on past the map edge is one sheet with the sea outside, also where the drawing gives it the height of the rock beside it.
local function stillSheet(cells)
 local sheet={}
 for _,c in pairs(cells)do if c.boundary and c.mid==0x0A1 and c.primary=='general' then sheet[#sheet+1]=c end end
 while #sheet>0 do
  local c=table.remove(sheet)
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.mid==0x0A1 and n.primary=='general' and not n.boundary and (n.base or 0)>(c.base or 0) then
    n.base=c.base;n.heightmapBase=n.hmap and c.base or n.heightmapBase;n.floorHigh=nil;n.heightmapHigh=nil;sheet[#sheet+1]=n
   end
  end
 end
end

-- A shape with a level of its own keeps it; the sea of SEA_LEVEL_MAPS lies at 0 and takes the cliff feet beside it.
local function seaLevel(cells,def)
 for _,c in pairs(cells)do if c.shape and c.shape.level and c.base~=c.shape.level then c.base=c.shape.level;c.floorHigh=nil end end
 if def and SEA_LEVEL_MAPS[def.id] then
  local w,h=def.midLayout.width,def.midLayout.height
  for _,c in pairs(cells)do
   if c.shape and c.shape.kind=='water' and not c.shape.river and (c.base or 0)~=0 then c.base=0;c.floorHigh=nil end
  end
  for _=1,8 do
   local turn={}
   for _,c in pairs(cells)do
    if c.shape and c.shape.kind=='cliff' and (c.mid==0x164 or c.mid==0x16C) and c.cx>=0 and c.cy>=0 and c.cx<w and c.cy<h then
     for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
      local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
      if n and n.shape and n.shape.kind=='water' and not n.shape.river then turn[#turn+1]={c,n};break end
     end
    end
   end
   if #turn==0 then break end
   for _,t in ipairs(turn)do local c,n=t[1],t[2];c.shape=n.shape;c.mid=n.mid;c.base=0;c.floorHigh=nil end
  end
 end
end

-- Each river gets one level: that of its lowest bank. The tiles over it learn it too.
local function riverLevel(cells)
 local seen={}
 for _,c0 in pairs(cells)do if c0.shape and c0.shape.river and not seen[c0] then
  local comp,st,low={},{c0},nil;seen[c0]=true
  while #st>0 do
   local c=table.remove(st);comp[#comp+1]=c
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    if n and n.shape then
     if n.shape.river then if not seen[n] then seen[n]=true;st[#st+1]=n end
     elseif n.shape.underWater then
     elseif (n.collision or 0)==0 or (n.shape.kind=='water' and not n.shape.river and (n.base or 0)==0) then
      low=math.min(low or 1e9,n.base or 0)
     end
    end
   end
  end
  low=low or 0
  for _,c in ipairs(comp)do if c.floor and c.floor.cls=='WATER' and c.base then low=math.min(low,c.base) end end
  for _,c in ipairs(comp)do c.base=low;c.floorHigh=nil end
  for _,c in ipairs(comp)do for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.shape and n.shape.underWater then n.riverLevel=low end
  end end
 end end
 for _=1,4 do Budget.check();for _,c in pairs(cells)do if c.shape and c.shape.underWater and not c.riverLevel then
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.riverLevel then c.riverLevel=n.riverLevel;break end end
 end end end
end

-- Water that is blocked, and a rock in the sea, lie as low as the open water beside them.
local function lowWater(cells)
 do
  local fix={};Budget.check()
  for _,c in pairs(cells)do if c.shape and c.shape.kind=='water' and not c.shape.river and (c.collision or 0)~=0 and (c.base or 0)>0 then
   local low
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    if n and n.shape and n.shape.kind=='water' and (n.collision or 0)==0 then low=math.min(low or 1e9,n.base or 0) end
   end
   if low and low<(c.base or 0) then fix[c]=low end
  end end
  for c,h in pairs(fix)do c.base=h;c.floorHigh=nil end
 end
 do
  local fix={};Budget.check()
  for _,c in pairs(cells)do if c.shape and c.shape.seaRock and (c.base or 0)>0 then
   local low
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}})do
    local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    if n and n.shape and n.shape.kind=='water' then low=math.min(low or 1e9,n.base or 0) end
   end
   if low and low<(c.base or 0) then fix[c]=low end
  end end
  for c,h in pairs(fix)do c.base=h;c.floorHigh=nil end
 end
end

local function doorSteps(cells)
 for _,c in pairs(cells)do
  -- The floor of a cave mouth is the ground in front of it: no step in the door, and room for the rock above it.
  if c.mid==0x0A7 and c.primary=='general' then
   local s=cells[c.cx..':'..(c.cy+1)]
   local step=s and s.shape and s.shape.kind=='flat' and (c.base or 0)-(s.base or 0) or 0
   if step>0 and step<=16 then c.base=s.base or 0;c.floorHigh=nil;if c.hmap then c.heightmapBase=c.base;c.heightmapHigh=nil end end
  end
  if c.mid==0x002 and c.primary=='general' and c.shape and c.shape.kind=='flat' and not c.shape.groundMid then
   local n=cells[c.cx..':'..(c.cy-1)]
   if n and (n.base or 0)<(c.base or 0)-4 then
    local sh={};for k,v in pairs(c.shape)do sh[k]=v end;sh.groundMid=0x001;c.shape=sh
   end
  end
 end
end

-- The parts of one rock in the sea stand at one height.
local function seaObjects(cells)
 do local low={}
  for _,c in pairs(cells)do local o=c.object or c.objectTop
   if o and c.shape and c.shape.seaRock then low[o]=math.min(low[o] or 1e9,c.base or 0) end end
  for _,c in pairs(cells)do local o=c.object or c.objectTop
   if o and low[o] and c.shape and c.shape.seaRock then c.base=low[o];c.floorHigh=nil end end
  -- An object that stands in the sea has the sea as its floor; a drawn height under it made a box in the water.
  for _,c in pairs(cells)do local o=c.object
   if o and o.seaLevel and not c.shape.whiteRail then c.base=o.seaLevel;c.floorHigh=nil
    if c.hmap then c.heightmapBase=o.seaLevel;c.heightmapHigh=nil end end end
 end
end

-- Blocked water takes the level of the lowest water it touches, until nothing changes.
local function fallingWater(cells)
 for _=1,256 do local moved=false;Budget.check()
  for _,c in pairs(cells)do
   if c.shape and c.shape.kind=='water' and (c.collision or 0)~=0 and (c.base or 0)>0 then
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
     if n and n.shape and n.shape.kind=='water' and (n.base or 0)<c.base then c.base=n.base or 0;moved=true end
    end
   end
  end
  if not moved then break end
 end
end

-- The blocked tiles of a cave are its walls; an exit stays open.
local function caveRock(cells,def)
 for _,c in pairs(cells)do
  local k=c.shape and c.shape.kind
  if (k=='flat' or k=='rock') and c.collision==7 and not (c.prop or c.stairs or c.object or c.objectTop or c.civic or c.bldModel or c.column or c.noFurniture)
    and c.cx>=0 and c.cy>=0 and c.cx<def.midLayout.width and c.cy<def.midLayout.height and c.ts and c.ts.midToSlot[c.mid] then
   c.shape={kind='caveWall',height=28,ground=c.shape.ground,cap=c.mid,side=c.mid,fromBlocked=tonumber(def.mapType)~=9}
  end
  if c.collision==7 and (k=='caveWall' or k=='cliff' or k=='flat' or k=='rock') and not c.prop and not V.require('Gen3Blocks').secretRock(c) then
   for dx=-1,1 do
    local m=cells[(c.cx+dx)..':'..(c.cy-1)]
    -- A wall higher than the notch stays closed rock, with the mat on top.
    if m and Elevation.isExit(m) and (c.base or 0)-(m.base or 0)<=Elevation.EXIT_NOTCH and not (m.shape and m.shape.kind=='ladder') then -- a ladder has no mat
     local door=cells[c.cx..':'..(c.cy-1)]
     -- Beside the mat stands raised rock: its art holds a sliver of the light mat, which belongs on the mat only.
     local rock=not (door and Elevation.isExit(door)) and (c.base or 0)>(m.base or 0) and (c.base or 0)-(m.base or 0)<=Elevation.EXIT_NOTCH
     c.shape={kind='flat',reviewedSurface=true,exitRock=rock or nil};c.noFurniture=true;c.blocks=nil;k=nil;break
    end
   end
  end
  if c.prop and (k=='cliff' or k=='caveWall') and c.cx>=0 and c.cy>=0 and c.cx<def.midLayout.width and c.cy<def.midLayout.height then
   c.shape={kind='flat',ground=c.shape.ground,reviewedSurface=true};k=nil
  end
  if (k=='cliff' or k=='caveWall') and c.collision~=nil and c.collision~=7 and c.collision~=255 and not (c.prop or c.stairs)
    and c.cx>=0 and c.cy>=0 and c.cx<def.midLayout.width and c.cy<def.midLayout.height then
   c.shape={kind='flat',reviewedSurface=true}
  end
 end
end

-- A floor whose corners meet floors of another height slopes to them.
local function slopes(cells)
 local SLOPE_KIND={flat=true,grass=true,flowers=true,sand=true}
 local function open(c)
  local f=c and c.floor
  return f and (f.group or f.connector) and c.base and SLOPE_KIND[c.shape and c.shape.kind or ''] and (c.collision or 0)==0
   and not (f.step or c.stairs or c.mass or c.bldModel or c.civic or c.column or c.object or c.objectTop or c.boundary) and c
 end
 for _,c in pairs(cells)do c.slope=nil;if c.floor then c.floor.slope=nil end end
 local corner={}
 local function at(i,j)
  local k=i..':'..j;local h=corner[k]
  if h==nil then
   h=false
   local ka,kb,kd,ke=cells[(i-1)..':'..(j-1)],cells[i..':'..(j-1)],cells[(i-1)..':'..j],cells[i..':'..j]
   local a,b,d,e=open(ka),open(kb),open(kd),open(ke)
   if not (a and b and d and e) then
    local n,sum,g,one,relief,ledgeOnly=0,0,nil,true,false,true
    for _,q in ipairs({{a,ka},{b,kb},{d,kd},{e,ke}})do
     if q[1] then
      n=n+1;sum=sum+q[1].base
      local f=q[1].floor
      if f.relief then relief=true end
      if not f.connector then if g==nil then g=f.group elseif f.group~=g then one=false end end
     elseif not (q[2] and q[2].shape and q[2].shape.kind=='ledge') then ledgeOnly=false end
    end
    if n>=2 and n<4 and one and relief and ledgeOnly and ((a and b) or (d and e) or (a and d) or (b and e)) then h=sum/n end
   end
   if a and b and d and e then
    local g,one=nil,true
    for _,q in ipairs({a,b,d,e})do local f=q.floor
     if not f.connector then if g==nil then g=f.group elseif f.group~=g then one=false end end
    end
    if one and (a.floor.relief or b.floor.relief or d.floor.relief or e.floor.relief) then
     h=(a.base+b.base+d.base+e.base)/4
    end
   end
   corner[k]=h
  end
  return h
 end
 for _,c in pairs(cells)do if open(c) then
  local i,j=c.cx,c.cy
  local nw,ne,se,sw=at(i,j),at(i+1,j),at(i+1,j+1),at(i,j+1)
  if nw or ne or se or sw then
   local s={nw and nw-c.base or 0,ne and ne-c.base or 0,se and se-c.base or 0,sw and sw-c.base or 0}
   if s[1]~=0 or s[2]~=0 or s[3]~=0 or s[4]~=0 then c.slope=s;c.floor.slope=s end
  end
 end end
 for _,c in pairs(cells)do
  local lg=c.floor and c.floor.ledge
  if lg and c.base and (c.collision or 0)==0 and not c.boundary then
   local s={lg[1],lg[2],lg[3],lg[4]};c.slope=s;c.floor.slope=s
  end
 end
end

-- A ledge without a height takes that of the ledge beside it; the jump face slopes.
local function ledges(cells)
 for _=1,2 do
  for _,c in pairs(cells)do
   if c.shape and c.shape.kind=='ledge' and c.floor and not c.floor.ledgeLow and c.base then
    for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
     local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
     if n and n.shape and n.shape.kind=='ledge' and n.floor and n.floor.ledgeLow and math.abs((n.base or 0)-c.base)<=8 then
      c.base=n.base;c.floor.height=n.base;c.floor.ledgeLow=n.floor.ledgeLow;break
     end
    end
   end
  end
 end
 -- Draw the marked jump face on the same incline the player follows.
 for _,c in pairs(cells)do
  local f=c.floor
  if c.shape.kind=='ledge' and f and f.dir=='N' and f.ledgeLow and c.base and f.ledgeLow<c.base then
   local foot=f.ledgeLow-c.base
   c.jumpSlope=true;c.slope={0,0,foot,foot};f.slope=c.slope
  end
 end
end

-- What stands between the lens and the two Pokemon of a battle is left out.
local function battleRoom(cells,props,cam)
 local stageGround=BattleClear.ground(cam,cells)
 for _,p in ipairs(props)do p.stageHidden=BattleClear.hits(cam,p.cx*16,p.cy*16,p.cx*16+p.w,p.cy*16+p.d)end
 for _,c in pairs(cells)do
  Budget.tick()
  local col=c.column;local group=col and col.group
  c.stageHidden=BattleClear.hits(cam,c.cx*16,c.cy*16,c.cx*16+(c.shape.kind=='tree' and 32 or 16),c.cy*16+32)
  if c.stageHidden then BattleClear.lower(c,stageGround,cam)end
  if col then col.stageHidden=group and BattleClear.hits(cam,group.left,group.back,group.right,group.front)or c.stageHidden end
 end
end

-- Reads the map and works out what stands where. Returns the job for the pieces, or the scene that is shown when nothing changed.
function M.read(req,scene,previous,mark)
 local cache,M=scene,scene
 local cam,replay,def,regions=req.cam,req.replay,req.def,req.regions
 local x0,z0,x1,z1=req.x0,req.z0,req.x1,req.z1
 local groups={}
 cache.tilesets=groups
 M.fillCounts={forest=0,water=0,mountain=0,ground=0}
 local cells,signature=readCells(req,groups,M.fillCounts)
 Tiles.get(def.midLayout.pair)
 for pair,ts in pairs(groups)do signature[#signature+1]=pair..tostring(ts) end
 -- ground only, never yaw: see Gen3SceneCache
 if cam and cam.battle then signature[#signature+1]=table.concat({'battle',cam.center[1],cam.center[2]},':')end
 local sig=SceneCache.key(regions,x0,z0,x1,z1,Tiles._pairs,cam) or table.concat(signature,';')
 if scene.firstAreaBuilt then sig=sig..';first' end
 if previous and previous.signature==sig then return nil,previous end
 Budget.check();Reef.join(cells)
 cache.signature=sig;cache.parts={};cache.cells=cells;cache.mounds=V.require('Gen3Blocks').mounds(cells)
 local treeGroups={}
 mark('cells')
 crownEdges(cells)
 local bldModels=BuildingModels.prepare(cells,def,regions);M.buildingCount=#bldModels
 buildingGround(cells,bldModels)
 mark('buildings')
 M.forestTrees=Forest.prepare(cells);Budget.check()
 Elevation.daisPrepare(cells,def)
 Decks.prepare(cells,def);Budget.check()
 local setBack=Decks.MAPS[def.id or ''] and true or false
 M.stairCount=Stairs.prepare(cells)
 Stairs.flatten(cells)
 local props=Furniture.extract(cells);Budget.check()
 cache.openings=openings(cells,props)
 Shapes.layout(cells);Shapes.ownFloor(cells);Budget.check()
 Interior.fitWall(def,cells)
 Interior.paintWall(def,cells);Budget.check()
 wallPieces(cells,props,def)
 Outdoor.groundProps(cells);Budget.check()
 M.bankCount=Standing.bank(cells,Pairs.outdoor(def));Budget.check()
 M.rockJoined=Standing.joinRock(cells,Pairs.outdoor(def));Budget.check()
 mark('prepares')
 M.objectCount=#Standing.prepare(cells,Pairs.outdoor(def));Budget.check()
 V.require('Gen3TreeStamps').claim(cells);Budget.check()
 Elevation.bind(cells,regions);Budget.check()
 V.require('Gen3TreeStamps').foot(cells)
 moundGround(cells,bldModels)
 if not replay and not cam.battle and Pairs.outdoor(def) and tonumber(def.mapType)~=5 and tonumber(def.mapType)~=6 and not openSky(def) and (DebugWalk.on() or not req.budget) then
  V.require('Gen3Horizon').prepare(cache,regions,req.world or Map.world);Budget.check()
 end
 -- PLATEAU RULE: on hand-drawn maps Gen3Blocks builds the rock; hill/rock/mass builders skip it.
 V.require('Gen3Cave').seabed(def,cells)
 M.blocksCount=V.require('Gen3Blocks').prepare(cells,regions,def);Budget.check()
 stillSheet(cells);seaLevel(cells,def);riverLevel(cells);lowWater(cells);doorSteps(cells)
 V.require('Gen3Fortree').prepare(cells)
 if def.id=='EM_ROUTE110' then
  local SEA={[0x150]=true,[0x151]=true,[0x158]=true,[0x159]=true,[0x173]=true}
  for _,c in pairs(cells)do if c.pair=='general__mauville' and (SEA[c.mid] or (c.shape and c.shape.kind=='water' and not c.shape.cyclingRoad and c.cx<7)) then c.base=0;c.floorHigh=nil end end
 end
 mark('objects')
 seaObjects(cells)
 V.require('Gen3CyclingRoad').settle(cells);Budget.check()
 Budget.check();Elevation.daisSettle(cells,def)
 Decks.settle(cells,def);Budget.check()
 fallingWater(cells)
 for _,c in pairs(cells)do -- the rock behind the rim of a secret base is one course high: no pillar on a corner
  if c.primary=='secret_base' and (c.base or 0)>16 and V.require('Gen3Blocks').secretRock(c) then c.base=16;c.floorHigh=nil;if c.hmap then c.heightmapBase=16;c.heightmapHigh=nil end end
 end
 Budget.check();V.require('Gen3Rock').mapId=def and def.id
 V.require('Gen3Rock').cave(def);Budget.check()
 V.require('Gen3Cave').air(cells)
 if V.require('Gen3Rock').CAVES[def.id or ''] then caveRock(cells,def);V.require('Gen3Cave').settle(def,cells)end
 V.require('Gen3Masonry').settle(cells)
 mark('settle')
 local masses=Mass.prepare(cells,Pairs.outdoor(def));Budget.check()
 M.massCount=#masses
 if Decks.MAPS[def.id or ''] then for _,c in pairs(cells)do c.mass=nil end end
 V.require('Gen3Blocks').objectRocks(masses)
 if def and (tonumber(def.mapType)==4 or tonumber(def.mapType)==9) and V.require('Gen3Blocks').pinned(def) then for _,c in pairs(cells)do if c.mass and not c.blocks and not c.looseStone then c.mass.blocksOwned=true end end end
 cache.floorRegions=regions
 slopes(cells);ledges(cells)
 V.require('Gen3Cave').swim(def,cells)
 mark('mass')
 V.require('Gen3Blocks').restoreHeights(cells);Budget.check()
 Reef.settle(cells);Budget.check()
 M.propCount=#props
 battleRoom(cells,props,cam)
 return {req=req,def=def,regions=regions,groups=groups,cells=cells,props=props,bldModels=bldModels,setBack=setBack,scene=scene,
  deckLow=underBridges(cells,def),treeGroups=treeGroups,leaf={},li={},lampNight={lamps={},quad=quad}}
end
M.isDeck,M.openSky=isDeck,openSky
return M
