-- Native FireRed art in the depth/shadow renderer: which map is built and when, the camera, and the passes of a frame.
local V=...
local R=V.require('Voxel3D')
local Shadow=V.require('ShadowMap')
local Shapes=V.require('Gen3TileShape')
local Pairs=V.require('Gen3Tilesets')
local SpriteAnchor=V.require('Gen3SpriteAnchor')
local Roof=V.require('Gen3RoofDetails')
local Outdoor=V.require('Gen3Outdoor')
local Distance=V.require('RenderDistance')
local DebugWalk=V.require('DebugWalk')
local Boundary=V.require('Gen3Boundary')
local BoundarySelect=V.require('BoundaryScenery')
local SceneCache=V.require('Gen3SceneCache')
local Budget=V.require('BuildBudget')
local SceneStream=V.require('SceneStream')
local Interior=V.require('InteriorDiorama')
local TreeStyle=V.require('TreePresentation')
local Landmarks=V.require('LandmarkModels')
local Legends=V.require('Gen3Legends')
local Bodies=V.require('Gen3FieldModels')
local Decks=V.require('Gen3Decks')
local Map=require('src.core.game3.map')
local Tiles=require('src.core.game3.tileset_native')
local Sprites=require('src.core.game3.ow_sprites')
local Player=require('src.core.game3.player')
local Objects=require('src.core.game3.objects')
local Versions=require('src.import.gba.versions')
local Shown=V.require('Gen3Shown')
local Build=V.require('Gen3BuildScene')
local openSky=V.require('Gen3BuildCells').openSky
local Figures=V.require('Gen3Figures')
local Effects=V.require('Gen3FieldEffects')
local M={}
M.builds=0
local camArm={}
local camRise={}
local camTilt={}
local camCut={}
local camLimit={}
function M.context()return Map.currentDef()end
local cache={}
local savedCanvas,saved=false,false
local AMBIENT={flash_level=true,dust=true,feet_water=true,ripple=true,splash=true,tracks=true,hot_springs=true,emote=true}
function M.nativeEffects(anims)
 for _,a in ipairs(anims or {})do if type(a)~='table' or not AMBIENT[a.kind] then return true end end
 return false
end
function M.nativeRequired(game)
 local def=Map.currentDef()
 if not (def and def.midLayout) then return true end
 local spec=Pairs.resolve(def.midLayout.pair,Versions.TILESET_PAIRS)
 if not Pairs.supports(def,spec) then return true end
 local Shop=require('src.ui.game3.shop_menu')
 local Fx=require('src.core.game3.field_effects')
 local Special=require('src.core.game3.special_field_anim')
 local Warp=require('src.core.game3.warp')
 local escalator=Warp.isEscalatorActive and Warp.isEscalatorActive()
 -- The wipe into a battle is not in this list: it runs over the 3D view.
 return (Special.isActive and Special.isActive() and not (escalator or Special.isEscalatorMoving and Special.isEscalatorMoving())) or M.nativeEffects(Fx._anims)
  or (Shop.isShopCamera and Shop.isShopCamera()) or false
end
local function releaseGeometry(cache)
 for _,part in ipairs(cache.parts or {})do
  if part.under then part.under:release() end
  if part.over then part.over:release() end
  if part.canopy then part.canopy:release() end
  if part.roof then part.roof:release() end
  if part.plants then part.plants:release() end
  if part.water then part.water:release() end
  for _,water in ipairs(part.waters or {})do water.mesh:release()end
 end
 for _,bld in ipairs(cache.buildingModels or {})do
  if bld.mesh then bld.mesh:release()end;if bld.image then bld.image:release()end
  if bld.imageData and bld.imageData.release then bld.imageData:release()end
 end
 for _,batch in ipairs(cache.treeInstances or {})do batch:release()end
 if cache.leaves then cache.leaves:release() end
 for _,k in ipairs({'sea','land'})do if cache.farSea and cache.farSea[k] then cache.farSea[k]:release() end end
 V.require('Gen3Lamp').release(cache)
end
local stream=SceneStream.new(releaseGeometry,3)
stream.keepStale=true
M.streaming=stream.stats
-- The engine keeps few tilesets resident: a re-decoded pair must not restart a build.
local tileMemo,tileOwner={},nil
local function tileIdentity(regions)
 if tileOwner~=Tiles._pairs then tileMemo,tileOwner={},Tiles._pairs end
 local tiles,memo={},{}
 for _,r in ipairs(regions)do
  local pair=r.def.midLayout.pair
  if pair then
   local ts=tileMemo[pair]
   if not (ts and ts.imageData) then ts=Tiles._pairs[pair] end
   tiles[pair],memo[pair]=ts,ts
  end
 end
 tileMemo=memo
 return tiles
end
local TILE_WAIT=180
M.TILE_PATIENCE=8
M.TILE_PATIENCE_NEIGHBOUR=2
local tileWait,frames=0,0
local tilesetWaiting={}
local function tilesetsReady(req)
 local ready,decoded=true,false
 for i,r in ipairs(req.regions)do
  local pair=r.def.midLayout.pair
  local reach=i==1 or not req.x0 or (r.x<=req.x1+1 and r.x+r.w>=req.x0-1 and r.y<=req.z1+1 and r.y+r.h>=req.z0-1)
  if pair and reach and not req.tiles[pair]then
   ready=false
   local since=tilesetWaiting[pair] or frames;tilesetWaiting[pair]=since
   local patience=i==1 and 0 or M.TILE_PATIENCE_NEIGHBOUR
   if frames-since>=patience and not decoded then decoded=true;Tiles.get(pair)
   else Tiles.prefetch(pair,0)end
  end
 end
 if ready then tilesetWaiting={}end
 return ready
end
M.NEAR=14
M.RISE_TARGET=4 -- overworld: the camera rises until it sees this point of the player (units over the feet)
M.RISE_CAP=200 -- overworld: the eye never climbs higher than this over the ground
M.RISE_CAP_PIT=280 -- under water: right behind the south rim of a deep pit only a steep look shows the swimmer
M.PIT_EYE=130 -- under water: the eye stays this close over the feet and shortens its arm for a steeper look
M.RISE_UP=240 -- overworld: the fastest the camera rises or comes down (units per second)
M.TILT_SPEED=math.rad(72) -- cave levels 2-5: the fastest the tilt changes
-- A test shot shows where the camera ends up: the next frame takes the rise and the arm at once.
function M.camSettle()camRise.y=nil;camTilt.y=nil;camArm.arm=nil;camLimit.rise=nil end
M.SHORT_ARM_LIFT_DEG=6 -- overworld: extra down-tilt for an arm 35 units short, so a closer player stays in frame
M.RISE_LIFT_DEG=6 -- a high lens shows the feet too
M.NEAR_NORTH=8
M.NEAR_TALL={side=3,south=12}
M.NEAR_STREAM=jit and jit.status and jit.status() and .005 or .010 -- a phone has no JIT: the same work takes longer there
M.STREAM=.008
M.STAND_IN=8 -- a kept scene of the same map shows while the new one builds only if it reaches this many cells past the player
M.DEBUG_REACH=32
M.DEBUG_PAD=16
M.DEBUG_COLD=.120
local function walkGate(cam)
 return DebugWalk.on() and not (cam and (cam.battle or cam.replay))
end
local function directNeighbours()
 local ids={}
 for _,n in ipairs(Map.neighborList or {})do if n.map then ids[n.map]=true end end
 for _,n in pairs(Map.neighbors or {})do if n.map then ids[n.map]=true end end
 return ids
end
-- The tour streams the direct neighbours. A map one step further that lies in the same picture is a region too: without one its cells have no floor field and stand flat at 0.
local function tourWorld(def,world,ids)
 local near,far={}, {}
 for _,e in ipairs(world or {})do if e.def.midLayout then local t=ids[e.id] and near or far;t[#t+1]=e end end
 local L=def.midLayout
 local direct={{x=0,y=0,w=L.width,h=L.height}}
 for _,e in ipairs(near)do local n=e.def.midLayout;direct[#direct+1]={x=e.ox,y=e.oy,w=n.width,h=n.height}end
 local x0,z0,x1,z1=BoundarySelect.bounds(direct,M.DEBUG_PAD)
 for _,e in ipairs(far)do local n=e.def.midLayout
  if e.ox<=x1 and e.oy<=z1 and e.ox+n.width>x0 and e.oy+n.height>z0 then near[#near+1]=e end
 end
 return near,direct
end
local function tourBounds(direct,bx,bz)
 local x0,z0,x1,z1=BoundarySelect.bounds(direct,M.DEBUG_PAD)
 local reach=M.DEBUG_REACH
 if x1-x0>reach*2+6 or z1-z0>reach*2+6 then
  return math.max(x0,bx-reach),math.max(z0,bz-reach),math.min(x1,bx+reach+6),math.min(z1,bz+reach+6)
 end
 return x0,z0,x1,z1
end
-- The cells of the first view around the block of the player. A screen that stands up shows fewer at each side and more behind them.
local standing=false
local function nearBounds(bx,bz,cam)
 local r,north=M.NEAR,(cam and (cam.level or 0)<6) and M.NEAR_NORTH or 0
 local side,south=standing and M.NEAR_TALL.side or 0,standing and M.NEAR_TALL.south or 0
 return bx-r+side,bz-r-north,bx+r+6-side,bz+r+6-north+south
end
local function request(game,cam,near)
 local replay=cam and cam.replay
 local def=replay and replay.def or Map.currentDef();if not def or not def.midLayout then return false end
 local px,pz=replay and replay.frame.x or Player.px or 0,replay and replay.frame.y or Player.py or 0
 local bx,bz=math.floor(px/96)*6,math.floor(pz/96)*6
 local debugWalk=walkGate(cam)
 Distance.forceFull=debugWalk
 local budget=Distance.radius()
 local radius=budget and math.ceil(budget/16)or 64
 if not replay then
  if debugWalk then
   Map.refreshWorld(game,M.DEBUG_REACH,M.DEBUG_REACH,Map.current)
  else
   Map.refreshWorld(game,radius*2+12,radius*2+12,Map.current)
  end
 end
 local regions,direct
 if replay then
  regions={{def=def,x=0,y=0,w=def.midLayout.width,h=def.midLayout.height}}
 elseif debugWalk then
  local world;world,direct=tourWorld(def,Map.world,directNeighbours())
  regions=Boundary.regions(def,world)
 else
  regions=Boundary.regions(def,Map.world)
 end
 if not replay then Boundary.setWorld(game.data.maps) end
 local x0,z0,x1,z1=bx-radius,bz-radius,bx+radius+6,bz+radius+6
 if debugWalk then x0,z0,x1,z1=tourBounds(direct,bx,bz)
 elseif not budget then x0,z0,x1,z1=BoundarySelect.bounds(regions,16)end
 if near and not debugWalk and not replay and near<radius then
  radius=near;budget=near*16
  local a,b,c,d=nearBounds(bx,bz,cam)
  x0,z0,x1,z1=math.max(x0,a),math.max(z0,b),math.min(x1,c),math.min(z1,d)
 end
 local tiles=tileIdentity(regions)
 local context=SceneCache.key(regions,0,0,0,0,tiles,cam)
 local key=SceneCache.key(regions,x0,z0,x1,z1,tiles,cam)
 return {game=game,cam=cam,replay=replay,def=def,regions=regions,key=key,tiles=tiles,
  context=not (replay or cam.battle) and context or nil,
  x0=x0,z0=z0,x1=x1,z1=z1,px=px,pz=pz,radius=radius,budget=budget}
end
-- While the first area around the player is built, some objects are not complete yet (Gen3Objects asks this).
function M.firstArea()return Build.firstArea end
local function build(req,candidate,previous)return Build.build(req,candidate,previous,M.NEAR,stream.stats)end
local function show(scene)cache=scene;Shown.scene=scene end
-- Crossing a map edge must not wait for a cold build: the connected map is built while the player is still near its edge.
M.WARM_REACH=10
M.WARM_REACH_TOUR=14
M.WARM=.003
local Connections=require('src.core.game3.connections')
local aheadMemo={}
local function aheadRequest(game,cam,entry,reach)
 local def=entry.def
 local maps=game.data and game.data.maps
 if not (def.midLayout and maps)then return end
 local tour=walkGate(cam)
 local memo=aheadMemo
 if memo.from~=Map.current or memo.reach~=reach then memo={from=Map.current,reach=reach};aheadMemo=memo end
 local m=memo[entry.id]
 if not m then
  local world=Map.computeWorld(maps,entry.id,Map.WORLD_HOPS,reach,reach,function(id,d)Map.ensureMidLayout(game,id,d)end)
  local list,ids={},{}
  for _,conn in ipairs(Connections.each(def))do
   local d=maps[conn.map];if d then list[#list+1]={dir=conn.dir,map=conn.map,mapId=conn.map,def=d,offset=conn.offset};ids[conn.map]=true end
  end
  local regions={{def=def,x=0,y=0,w=def.midLayout.width,h=def.midLayout.height}}
  local seen,direct=world
  if tour then seen,direct=tourWorld(def,world,ids)end
  for _,e in ipairs(seen)do
   if e.def.midLayout then regions[#regions+1]={def=e.def,x=e.ox,y=e.oy,w=e.def.midLayout.width,h=e.def.midLayout.height}end
  end
  m={world=world,list=list,regions=regions,direct=direct};memo[entry.id]=m
 end
 -- where the player will stand on the other side: the nearest cell of that map
 local rw,rh=def.midLayout.width,def.midLayout.height
 local cx=math.max(entry.ox,math.min(entry.ox+rw-1,math.floor(((Player.px or 0)+8)/16)))
 local cz=math.max(entry.oy,math.min(entry.oy+rh-1,math.floor(((Player.py or 0)+8)/16)))
 local px,pz=(cx-entry.ox)*16,(cz-entry.oy)*16
 local radius,budget,x0,z0,x1,z1=M.NEAR,M.NEAR*16
 if tour then
  radius,budget=64,nil
  x0,z0,x1,z1=tourBounds(m.direct,math.floor(px/96)*6,math.floor(pz/96)*6)
 else
  x0,z0,x1,z1=nearBounds(math.floor(px/96)*6,math.floor(pz/96)*6,cam)
 end
 local tiles=tileIdentity(m.regions)
 local context=SceneCache.key(m.regions,0,0,0,0,tiles,cam)
 local key=SceneCache.key(m.regions,x0,z0,x1,z1,tiles,cam)
 if not (key and context)then return end
 return {game=game,cam=cam,def=def,regions=m.regions,key=key,tiles=tiles,context=context,x0=x0,z0=z0,x1=x1,z1=z1,px=px,pz=pz,
  radius=radius,budget=budget,world=m.world,list=m.list,id=entry.id}
end
local function aheadHooks(r)
 return {
  enter=function(p)
   if not p.adopted then p.saved={Map.world,Map.neighborList,Map.current};Map.world,Map.neighborList,Map.current=r.world,r.list,r.id end
   if p.value.firstAreaBuilt~=nil then Build.firstArea=p.value.firstAreaBuilt end
  end,
  leave=function(p)
   local s=p.saved
   if s then Map.world,Map.neighborList,Map.current=s[1],s[2],s[3];p.saved=nil end
  end}
end
local function warmAhead(game,cam)
 if cam.battle or cam.replay or M.flySlice or not Map.world then return end
 local tour=walkGate(cam)
 local budget=Distance.radius()
 local reach=tour and M.DEBUG_REACH or (budget and math.ceil(budget/16) or 64)*2+12
 local px,pz=math.floor(((Player.px or 0)+8)/16),math.floor(((Player.py or 0)+8)/16)
 local near={}
 for _,e in ipairs(Map.world)do
  local L=e.def.midLayout
  if e.id~=Map.current and L then
   local dx=math.max(e.ox-px,0,px-(e.ox+L.width-1));local dz=math.max(e.oy-pz,0,pz-(e.oy+L.height-1))
   local d=math.max(dx,dz)
   if d<=(tour and M.WARM_REACH_TOUR or M.WARM_REACH) then
    local direct=tour
    for _,n in ipairs(Map.neighborList or {})do if n.map==e.id then direct=true end end
    if direct then near[#near+1]={e=e,d=d}end
   end
  end
 end
 table.sort(near,function(a,b)return a.d<b.d end)
 for _,n in ipairs(near)do
  local req=aheadRequest(game,cam,n.e,reach)
  if req and not stream:has(req.context)then
   local ready=true
   for i,r in ipairs(req.regions)do
    local pair=r.def.midLayout.pair
    local touches=i==1 or (r.x<=req.x1+1 and r.x+r.w>=req.x0-1 and r.y<=req.z1+1 and r.y+r.h>=req.z0-1)
    if pair and touches and not req.tiles[pair]then ready=false;Tiles.prefetch(pair,1)end
   end
   if ready then
    stream:warm(req.key,req.context,function(candidate)return build(req,candidate,nil)end,M.WARM,aheadHooks(req))
    return
   end
  end
 end
end
-- The engine evicts tilesets it does not draw itself: hold those of the shown scene and of a running build.
local function pinTilesets()
 local pins=Map.pinnedPairs;if not pins then return end
 local now=love.timer.getTime()
 local function hold(scene)for pair in pairs(scene and scene.tilesets or {})do pins[pair]=now end end
 hold(stream.active)
 -- The engine animates only the tilesets of its small 2D view: the sea of a neighbour map stood still beside a moving one.
 local anim=require('src.core.game3.tileset_anim');local moving=anim._visible
 if moving then for pair in pairs(stream.active and stream.active.tilesets or {})do if anim._pairs[pair] then moving[pair]=true end end end
 hold(stream.pending and stream.pending.value)
 hold(stream.warming and stream.warming.value)
end
local SCENE_FIELDS={'sceneDef','distance','fadeExtent','fillCounts','forestTrees','stairCount','propCount','cliffCount','objectCount'}
local function prepare(game,vw,vh,cam)
 Budget.collect()
 standing=vh>vw
 local req=request(game,cam);if not req then return false end
 local debugWalk=walkGate(cam)
 stream.capacity=debugWalk and 3 or 4
 -- Cold build is spread over frames; until ready, prepare returns false and the flat map draws.
 local same=stream.active~=nil and req.context~=nil and req.context==stream.context
 local near=not debugWalk and M.NEAR and req.context and not same and not cam.battle
 if near then for _,e in ipairs(stream.kept)do if e.key==req.key and e.context==req.context then near=nil;break end end end
 if near then req=request(game,cam,M.NEAR) or req end
 if same and not near and not debugWalk and stream.active.firstAreaBuilt and not cam.battle then
  req.upgrade=true
 end
 frames=frames+1
 local ready=true
 if req.context and not same then ready=tilesetsReady(req)end
 local scene
 if not ready and tileWait<TILE_WAIT then
  tileWait=tileWait+1
 else
  if ready then tileWait=0 end
  local Fade=require('src.ui.game3.fade')
  local cold=M.flySlice or debugWalk and M.DEBUG_COLD or near and .120 or (Fade.active and (Fade.t or 0)>=8) and .060 or .040
  if not same and not M.flySlice and M.lastFieldCanvas and directNeighbours()[M.lastFieldMap] then cold=.040 end
  if M.flySlice and same and stream.active then
   scene=stream.active
  else
   local slice=(stream.active and stream.active.nearOnly) and M.NEAR_STREAM or M.STREAM
   local bounds=same and stream.active.distance and stream.active.distance.bounds
   if bounds then
    local margin=math.min(req.px/16-bounds[1],bounds[3]-req.px/16,req.pz/16-bounds[2],bounds[4]-req.pz/16)
    if margin<10 and req.key~=stream.key then
     stream:cancelWarm()
     slice=margin<4 and .040 or .012
    end
   end
   scene=stream:update(req.key,req.context,function(candidate,previous)return build(req,candidate,previous)end,slice,cold,
    function()
     local tiles=tileIdentity(req.regions)
     return SceneCache.key(req.regions,0,0,0,0,tiles,req.cam),SceneCache.key(req.regions,req.x0,req.z0,req.x1,req.z1,tiles,req.cam)
    end,
    function(value)
     local b=value.distance and value.distance.bounds
     return not b or math.min(req.px/16-b[1],b[3]-req.px/16,req.pz/16-b[2],b[4]-req.pz/16)>=M.STAND_IN
    end)
  end
 end
 pinTilesets()
 if Tiles._pairs[req.def.midLayout.pair]then Tiles.get(req.def.midLayout.pair)end
 M.prepares=stream.stats.started;M.builds=stream.stats.completed;M.cacheHits=stream.stats.hits
 if not scene then
  show({})
  for _,name in ipairs(SCENE_FIELDS)do M[name]=nil end
  return false
 end
 if near and stream.pending==nil and scene.nearOnly==nil then scene.nearOnly=true end
 if stream.pending==nil and not (near or req.upgrade) then pcall(warmAhead,game,cam)end
 show(scene)
 for _,name in ipairs(SCENE_FIELDS)do M[name]=cache[name]end
 return true
end
-- Modules that need this one, or that load late: the first use keeps them, V.require is not called per figure or mesh.
local late=setmetatable({},{__index=function(t,name)local m=V.require(name);t[name]=m;return m end})
local function panesOf(ts,image)
 if not ts then return nil end
 return late.GlassMask.panes(ts,image)
end
local overInk=setmetatable({},{__mode='k'})
local function ink(ts,mid)
 local t=overInk[ts];if not t then t={};overInk[ts]=t end
 if t[mid]==nil then
  local n=0
  local slot=ts.overImageData and ts.midToSlot and ts.midToSlot[mid]
  if slot then
   local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
   for y=0,15 do for x=0,15 do local _,_,_,a=ts.overImageData:getPixel(ox+x,oy+y);if a>.5 then n=n+1 end end end
  end
  t[mid]=n
 end
 return t[mid]
end
local function eyeUnderCrown()
 local def=M.sceneDef;if not def then return false end
 local Player=require('src.core.game3.player')
 local cx,cy=math.floor(((Player.px or 0)+8)/16),math.floor(((Player.py or 0)+8)/16)
 local ok,mid,pair,isVoid=pcall(Map.worldMidAt,cx,cy,def)
 if ok and mid and not isVoid then local ts=Tiles._pairs[pair];if ts and ink(ts,mid)>=48 then return true end end
 if cache.cells then for dy=-1,1 do for dx=-1,1 do
  local c=cache.cells[(cx+dx)..':'..(cy+dy)];if c and c.shape and c.shape.kind=='tree' then return true end
 end end end
 return false
end
-- One pass over the ground, buildings and trees. One pcall for the whole pass; `lit` = the panes the shader has now.
local lit
-- ts: the tileset of a ground picture. The engine swaps that picture at every step of the water, its outline stays
-- (all 69 Emerald tilesets that move); only the upper picture (flags, steam) can change its outline.
local function paint(draw,mesh,image,panes,ts)
 -- Each mesh sets its own panes, so later sprites never inherit a tileset's windows.
 if draw==R.draw and panes~=lit then R.glassMaskNow(panes);lit=panes end
 if draw==Shadow.still then draw(mesh,image,nil,ts and image==ts.image and ts or nil) else draw(mesh,image)end
end
local function paintTerrain(draw)
 for _,p in ipairs(cache.parts)do
  local ts=Tiles._pairs[p.pair]
  if ts then
   if p.deckV and p.under and p.underIdx then Shown.deckCut(p) end
   paint(draw,p.under,ts.image,panesOf(ts,ts.image),ts)
   if ts.overImage then paint(draw,p.over or p.under,ts.overImage,panesOf(ts,ts.overImage))end
   if p.canopy then paint(draw,p.canopy,ts.overImage or ts.image,nil,ts)end
   if p.plants then paint(draw,p.plants,Outdoor.image(ts) or ts.image,nil,ts)end
   if p.roof then
    local material=Roof.image(ts,p.secondary,Shapes.of,p.roofMids)
    paint(draw,p.roof,material or ts.image,nil,ts)
    if not material and ts.overImage then paint(draw,p.roof,ts.overImage)end
   end
  end
 end
 if cache.buildingModels then for _,bld in ipairs(cache.buildingModels)do paint(draw,bld.mesh,bld.image,bld.panes)end end
 local bark=late.NativeTreeArt.image()
 R.nearCut=draw==R.draw and late.Gen3Integration.level==6 and eyeUnderCrown() and 20 or nil
 paint(draw,cache.leaves,bark)
 if cache.treeInstances then for _,batch in ipairs(cache.treeInstances)do paint(draw,batch,bark)end end
end
local function terrain(draw)
 local previous=R.surfaceDetail
 R.surfaceDetail=TreeStyle.surfaces:get()=='detailed'
 lit=false
 local ok,err=pcall(paintTerrain,draw)
 R.surfaceDetail=previous;R.nearCut=nil
 if not ok then error(err,0)end
 if draw==R.draw and lit then R.glassMaskNow(nil)end
end
local function waterMeshes()
 local out,n={},0
 for _,p in ipairs(cache.parts)do
  local ts=p.waters and Tiles._pairs[p.pair]
  if ts then for _,water in ipairs(p.waters)do
   local row=water.row;if not row then row={water.mesh,nil,nil,water.height};water.row=row end
   row[2],row.ts=ts.image,ts;n=n+1;out[n]=row
  end end
 end
 return out
end
function M.builtBounds()return M.distance and M.distance.bounds or nil end
function M.readyFor(id)return M.sceneDef~=nil and M.sceneDef.id==id end
M.groundAt,M.debugRaw=Shown.groundAt,Shown.debugRaw
function M.restore()
 R.battleOcclusion(nil)
 R.fog=nil
 R.interior=nil
 R.tint={1,1,1}
 Figures.mirror(nil)
 if saved then
  pcall(R.endScene);love.graphics.pop();love.graphics.setCanvas(savedCanvas)
  saved,savedCanvas=false,nil
 end
end
local function presentField(canvas,vw,vh)
 local Renderer=require('src.render.Renderer')
 if Renderer.setWorldOverride and Renderer.frameRects and not require('src.core.game3.display').planesBroken then Renderer:setWorldOverride(canvas) end
 love.graphics.push('all');love.graphics.origin();love.graphics.setShader();love.graphics.setColor(1,1,1,1)
 love.graphics.setBlendMode('alpha','premultiplied');love.graphics.draw(canvas,0,0,0,vw/canvas:getWidth(),vh/canvas:getHeight())
 love.graphics.pop()
end
-- The view behind the player: 62 degrees high. On a phone that stands up that is a narrow strip with the player's feet
-- on the edge, so there it looks further up and down.
function M.fieldOfView(vw,vh)
 return 2*math.atan(math.tan(math.rad(31))*math.max(1,math.min(1.5,.7*vh/vw)))
end

function M.draw(game,vw,vh,cam)
 local Fly=V.require('Gen3FlyOver')
 local flying=Fly.active() and not cam.battle and not cam.replay
 M.flySlice=flying and Fly.slice() or nil
 local built=prepare(game,vw,vh,cam)
 if not built and not flying then
  if M.lastFieldCanvas and not (cam.battle or cam.replay) and directNeighbours()[M.lastFieldMap] then
   presentField(M.lastFieldCanvas,vw,vh)
   return true
  end
  return false
 end
 -- Script camera panning belongs to the flat renderer; it must not move the 3D eye.
 local focus=cam.replay and cam.replay.frame or Player
 local cx,cz=(focus.px or focus.x or 0)+8,(focus.py or focus.y or 0)+8
 if cam.battle and cam.center then cx,cz=cam.center[1],cam.center[2]end
 if flying then cx,cz=Fly.focus()end
 local camBack=0
 if cam.level>=6 and not flying and M.sceneDef and Decks.MAPS[M.sceneDef.id or ''] and not cam.battle then camBack=M.groundAt(cx,cz+8-.001);cz=cz+camBack end
 local width,height=love.graphics.getCanvas():getDimensions()
 local Renderer=require('src.render.Renderer')
 local Display=require('src.core.game3.display')
 local override=Renderer.setWorldOverride and Renderer.frameRects and not Display.planesBroken
 if override then
  local rect=Renderer:frameRects()
  width=math.max(1,math.floor(rect.vuw*rect.dpiX+.5))
  height=math.max(1,math.floor(rect.vuh*rect.dpiY+.5))
 end
 M.renderWidth,M.renderHeight=width,height
 local Options=V.require('Gen3SceneOptions')
 local renderWidth,renderHeight=width,height
 local pixel=cam.battle and Options.battlePixelScale() or 1
 if pixel>1 then renderWidth,renderHeight=math.max(1,math.ceil(width/pixel)),math.max(1,math.ceil(height/pixel)) end
 local PhoneScale=V.require('PhoneScale') -- a phone that is too slow draws the 3D a little smaller; menus and text stay sharp
 if cam.battle then PhoneScale.size(width,height,nil,true)
 else renderWidth,renderHeight=PhoneScale.size(width,height,Map.current,false,flying or cam.replay)end
 if not cam.replay then late.Tries.at(Map.current)end
 local def=M.sceneDef or Map.currentDef()
 if not def then return false end
 local indoor
 if Pairs.outdoor then indoor=not Pairs.outdoor(def)
 else indoor=def.environment=='INDOOR' or def.mapType==8 or def.mapType==4 end
 if openSky(def) then indoor=false end
 local nativeBackground=tonumber(def.mapType)==5 and {.08,.24,.42,1} or def.mapType==4 and {.045,.030,.034,1} or Interior.background
 local background=Options.environment(indoor,indoor and nativeBackground or {.60,.79,.82,1})
 local plate=cam.battle and cam.plate
 Legends.prepare(def.id,built and not (plate or cam.battle or cam.replay) and Objects.forDraw(),Figures.objectGraphics,Figures.legendPosition)
 if plate then background=plate.color end
 local lantern=not cam.battle and not cam.replay and V.require('Gen3Cave').lantern(cx,cz)
 if lantern then background={0,0,0,1} end
 if not indoor and not cam.battle and not R.debugView and tonumber(def.mapType)~=5 then background.outdoors=true end
 local S=V.require('VoxelState')
 S.level=cam.level;S.angle=math.rad(S.ANGLES_DEG[cam.level+1] or 35)
 R.canopyFacing=cam.battle or cam.level>=6
 -- The camera glides (Gen3CamClear.glide). It also asks for the pose one tile ahead of a walking player,
 -- so it starts to move before the rock or roof hides them.
 local Clear=V.require('Gen3CamClear')
 local cut=Clear.cut(camCut,def.id or def,cam.level,cx,cz,cam.yaw or 0)
 local aheadX,aheadZ=0,0
 if Player.moving and not (flying or cam.battle or cam.replay) then
  local mx,mz=(Player.targetX or Player.cellX)*16-(Player.px or 0),(Player.targetY or Player.cellY)*16-(Player.py or 0)
  if math.abs(mx)>.01 then aheadX=mx>0 and 16 or -16 elseif math.abs(mz)>.01 then aheadZ=mz>0 and 16 or -16 end
 end
 if cam.level>=6 then
  local dist=cam.level==6 and 0 or 75
  local dx,dz=math.sin(cam.yaw),-math.cos(cam.yaw)
  local ground=M.groundAt(cx,cz-camBack+8-.001,Player.elevation)
  local ey=48+ground
  if cam.level==6 then
   ey=ground+SpriteAnchor.eyeHeight(Sprites.getDraw(Sprites.playerGraphicsId(game)))+Figures.playerRise()
  end
  local exports=game and game.mods and game.mods.exports
  local ride=exports and exports.DRAMATIC_SKY_RIDE
  if not cam.battle and not cam.replay and ride and type(ride.currentAltitude)=='function' then
   local ok,height=pcall(ride.currentAltitude)
   if ok and type(height)=='number' then ey=ey+math.max(0,math.min(512,height))end
  end
  -- While the Pokemon arrives for Fly the player still stands on the ground: keep the walking camera,
  -- so the camera does not jump when Fly starts.
  local mounting=flying and Fly.state() and Fly.state().phase=='mount'
  local walking=dist>0 and not cam.battle and not cam.replay and (not flying or mounting)
  local tz=mounting and cz or cz-camBack+8 -- the player's feet
  local rise=0
  local pit=tonumber(def.mapType)==5
  local cap=pit and M.RISE_CAP_PIT or M.RISE_CAP
  local focusDistance=cam.level==6 and 24 or 70
  local fy=ey-focusDistance*math.tan(cam.pitch)
  -- A raised eye or a shorter arm tilts down so the player's feet keep the screen height the normal
  -- camera gives them; a shorter arm a little more (a closer sprite is taller).
  local function lookAngle(rise,dist)
   local function feet(d)local ex,ez=cx-dx*d,cz-dz*d;return math.max(1,math.sqrt((cx-ex)^2+(tz-ez)^2))end
   if rise<=.01 and dist>=75 then return math.atan((ey-fy)/(focusDistance+dist))end
   return math.min(1.3,math.atan((ey-fy)/(focusDistance+75))+math.atan((ey+rise-ground)/feet(dist))
     -math.atan(math.max(1,ey-ground)/feet(75))+math.rad(M.SHORT_ARM_LIFT_DEG)*math.max(0,math.min(1,(75-dist)/35))
     +math.rad(M.RISE_LIFT_DEG)*math.min(1,rise/90))
  end
  if dist>0 and not cam.battle and not cam.replay and cache.solid and cache.solid.n>0 then
   if walking then
    -- A roof, wall or crown between the lens and the player: the camera rises and looks down more
    -- steeply until it sees over it (no cut-outs). Only a top the capped eye cannot clear pulls the arm in.
    local need=Clear.rise(cache.solid,cx-dx*dist,cz-dz*dist,cx,ground+M.RISE_TARGET,tz,ey,ground+cap)
    need=Legends.eyeHeight(cx-dx*dist,cz-dz*dist,cx,ground+18,tz,need,ground+cap)
    if aheadX~=0 or aheadZ~=0 then
     local ax,az=cx+aheadX,tz+aheadZ
     need=math.max(need,Clear.rise(cache.solid,ax-dx*dist,cz+aheadZ-dz*dist,ax,ground+M.RISE_TARGET,az,ey,ground+cap))
    end
    -- Over the high rim of a pit the lens comes closer at the same steep look, not up and away.
    local far=need-ground
    if pit and far>M.PIT_EYE then
     local near=math.max(.45,M.PIT_EYE/far)
     dist,need=dist*near,ground+far*near
    end
    M.camNeed=need-ey
    rise=Clear.glide(camRise,need-ey,love.timer.getDelta(),cut,M.RISE_UP)
    dist=Clear.ease(camArm,Clear.arm(cache.solid,cx,cz,dx,dz,ey+math.max(rise,need-ey),dist),love.timer.getDelta(),90,cut)
    rise,dist=Clear.limit(camLimit,rise,dist,love.timer.getDelta(),cut,lookAngle)
   else
    camRise.y=nil;camLimit.rise=nil
    dist=Clear.ease(camArm,dist,love.timer.getDelta(),90,cut) -- in the air: grow back smoothly
   end
  end
  local fx,fz=cx+dx*focusDistance,cz+dz*focusDistance
  if walking and (rise>.01 or dist<75) then fy=ey+rise-(focusDistance+dist)*math.tan(lookAngle(rise,dist))end
  R.camera={eye={cx-dx*dist,ey+rise,cz-dz*dist},focus={fx,fy,fz},fov=M.fieldOfView(vw,vh)}
  if cam.battle then
   local bc={dist=80,height=24,look=36,lookY=-8,fov=38,pitchUnits=40}
   local dist=cam.dist or bc.dist
   local height=(cam.height or bc.height)+((cam.pitch or .38)-.38)*bc.pitchUnits
   local look,lookY=cam.look or bc.look,cam.lookY or bc.lookY
   R.camera={eye={cx-dx*dist,ground+height,cz-dz*dist},focus={cx+dx*look,ground+lookY,cz+dz*look},fov=V.require('Gen3Battle').pictureFov(cam.fov or bc.fov,vw,vh)}
  end
 else
  -- a cave, or a pit in the seabed: its south rim stands between the lens and the swimmer
  local pit=tonumber(def.mapType)==5
  if (pit or indoor and tonumber(def.mapType)==4) and cache.solid and not(flying or cam.battle or cam.replay)then
   local feet=M.groundAt(cx,cz+8-.001,Player.elevation)
   local least=math.rad(pit and 18 or 25)
   local want=Clear.tilt(cache.solid,cx,cz,feet,S.angle,least,200)
   if aheadX~=0 or aheadZ~=0 then
    local ax,az=cx+aheadX,cz+aheadZ
    want=math.min(want,Clear.tilt(cache.solid,ax,az,M.groundAt(ax,az+8-.001,Player.elevation),S.angle,least,200))
   end
   S.angle=S.angle-Clear.glide(camTilt,S.angle-want,love.timer.getDelta(),cut,M.TILT_SPEED)
  end
  R.camera=Interior.camera(Interior.forMap(def,3),S.angle,vw/vh)
  if R.camera then cx,cz=R.camera.focus[1],R.camera.focus[3]end
 end
 if flying then R.camera=Fly.camera(R.camera,cx,cz,M.groundAt(cx,cz-camBack+8-.001,Player.elevation),vw,vh,cam)end
 local atmosphere=V.require("NativeAtmosphere")
 local atmosphereMap=atmosphere.gen3(def,Map.current)
 if atmosphere.kind(atmosphereMap)=="forest" then V.require("DayNight").applyRig(false) end
 R.orbitGround=M.groundAt(cx,cz-camBack+8-.001,Player.elevation)
 R.viewProjection(cx,cz,vw,vh)
 Bodies.begin(background.outdoors)
 if built and not (plate or cam.battle or cam.replay)then Figures.draw(game,cam,Bodies.collect)end
 if flying then Fly.collect(Bodies)end
 savedCanvas=love.graphics.getCanvas();love.graphics.push('all');saved=true
 -- the ground, trees and water stand still: their part of the shadow map is kept until the light or the scene changes
 if not plate and built and Shadow.begin(cx,cz,vw,vh,true) then
  local room=not cam.battle and Interior.forMap(def,3) or nil
  Shadow.roomClip(room and room.bounds)
  terrain(Shadow.still)
  for _,d in ipairs(waterMeshes())do Shadow.still(d[1],d[2],nil,d.ts)end
  local cut=Shown.cutAt
  local ok=Shadow.settle(cut and cut[1]*65536+cut[2])
  if ok and not cam.battle then
   Legends.drawShadows();Bodies.drawShadows()
   Shadow.sprites(true);Figures.draw(game,cam,Shadow.draw);Shadow.sprites(false)
  end
  Shadow.finish()
 end
 local room=not cam.battle and Interior.forMap(def,3) or nil
 Interior.setOpenings(room,cache.openings)
 Interior.configure(room)
 local bounds=built and M.distance.bounds
 local fogBounds=bounds and {bounds[1]*16,bounds[2]*16,(bounds[3]+1)*16,(bounds[4]+1)*16} or nil
 local atmosFog=atmosphere.fog(atmosphereMap)
 local showHorizon=built and not indoor and not cam.battle and not cam.replay and not flying and not R.debugView
  and tonumber(def.mapType)~=5 and tonumber(def.mapType)~=6 and not openSky(def) and not atmosFog and fogBounds~=nil
  and cache.horizon and #cache.horizon>0
 local far=not plate and built and not cam.battle and not flying and cache.farSea
 local farTiles=far and far.sea and Tiles._pairs[far.pair]
 -- where the sea runs on past the streamed cells, the picture fades at the far sea's own rectangle
 R.fog=not indoor and fogBounds and Distance.haze(background,M.fadeExtent,{cx,0,cz},farTiles and far.fog or fogBounds) or nil
 if showHorizon and R.fog and R.fog.bounds then R.fog.horizonActive=true end
 R.fog=atmosFog or R.fog
 if flying then R.fog=Fly.fog(background,R.fog,cx,cz)end
 if lantern then R.fog=lantern end
 R.glassNight=(not indoor) and V.require('DayNight').windowLight() or 0
 R.glassMask=nil
 local begun=R.beginScene(renderWidth,renderHeight,cx,cz,vw,vh,background,'firered')
 R.orbitGround=nil -- only now: beginScene works the camera out again
 if not begun then M.restore();return false end
 R.battleOcclusion(nil)
 if plate then
  if plate.image then R.backdrop(plate.image,plate.offset)end
 else
  Options.underlay(indoor,cx,cz,background)
  Interior.draw(room)
  if built then terrain(R.draw)end
  if farTiles and far.land then R.draw(far.land,farTiles.image)end
  if farTiles and far.maps and R.fog and R.fog.bounds then
   if not stream.pending then V.require('Gen3FarLand').work(game,far.maps)end
   V.require('Gen3FarLand').draw(far.maps,R.fog,fogBounds)
  end
  if showHorizon then
   local w=V.companion and V.companion.atmosphereSnapshot and V.companion:atmosphereSnapshot()
   V.require('Gen3Horizon').draw(cache,fogBounds,background,cx,cz,w and w.haze and w.haze.density or 0)
  end
  if flying then Fly.drawGround(R.draw)end
 end
 local water=not plate and built and waterMeshes()or {}
 if farTiles then
  water[#water+1]={far.sea,farTiles.image,nil,far.height}
 end
 if cam.battle then
  for _,d in ipairs(water)do R.draw(d[1],d[2])end
  if cam.sheet then R.backdrop(cam.sheet,0,true) end
  V.require('Gen3StadiumModels').draw(game,cam,cx,cz,M.groundAt)
 else
  -- The water pass copies this colour and depth. Its sprite callbacks must not draw models again.
  Legends.draw()
  local waterLevels={}
  for _,d in ipairs(water)do local h=d[4];waterLevels[h]=waterLevels[h]or{};local group=waterLevels[h];group[#group+1]=d end
  for h,group in pairs(waterLevels)do
   V.require('WaterSurfacePass').draw(group,function()Figures.draw(game,cam,R.draw)end,function()
    Figures.mirror(h)
    local ok,err=pcall(Figures.draw,game,cam,R.draw)
    Figures.mirror(nil)
    Bodies.reflect(h)
    if not ok then error(err,0)end
   end)
  end
  if built then R.interiorClip(false);Figures.draw(game,cam,R.draw);R.interiorClip(true)end -- a figure on the south row stands half past the room's edge
  -- A wall, a tree, a ledge or a large legend between the lens and the player: the player shows through it.
  if built and cam.level~=6 and Player.isVisible() and not cam.replay and not flying and R.eye then
   local x,z=(Player.px or 0)+(Player.spriteXOffset or 0)+8,(Player.py or 0)+16
   local y,s=M.groundAt(x,z-.001,Player.elevation),camLimit
   local want=math.max(Legends.veil(R.eye[1],R.eye[2],R.eye[3],x,y,z),Clear.hidden(cache.solid,R.eye[1],R.eye[2],R.eye[3],x,y,z) and Legends.VEIL or 0)
   s.veil=s.veil and s.veilKey==cam.level and s.veil+(want-s.veil)*math.min(1,(love.timer.getDelta() or 0)*8) or want
   if math.abs(want-s.veil)<.01 then s.veil=want end
   s.veilKey=cam.level
   if s.veil>0 then
    -- Unlit: in the shade of what hides them a lit sprite reads as a dark rock.
    R.depth('always');R.lighting(false);love.graphics.setColor(1,1,1,s.veil)
    Figures.player(game,cam,R.draw,true)
    love.graphics.setColor(1,1,1,1);R.lighting(true);R.depth()
   end
  end
  if not cam.replay and built then Effects.rideDust(game,cam);Effects.draw(R.draw,cam)end
  if flying then Fly.drawRider(R.draw,cam)end
  if not indoor and built then V.require('Gen3Lamp').draw(cache,R,V.require('DayNight').windowLight()) end
 end
 R.battleOcclusion(nil)
 if not plate and built then atmosphere.draw(atmosphereMap) end
 local canvas=Options.finish(R.endScene(),width,height)
 if pixel>1 then canvas=M.blowUp(canvas,width,height) end
 if flying then Fly.overlay(canvas,width,height,renderWidth,renderHeight)end
 R.fog=nil
 R.tint={1,1,1}
 love.graphics.pop();love.graphics.setCanvas(savedCanvas);saved=false;savedCanvas=nil
 if not (cam.battle or cam.replay or flying) then
  M.lastFieldCanvas,M.lastFieldMap=canvas,Map.current
 else M.lastFieldCanvas=nil end
 presentField(canvas,vw,vh)
 return true
end
-- The low-resolution battle canvas, drawn to full size with nearest filtering (battle pixel filter)
local bigCanvas
function M.blowUp(small,width,height)
 if not (bigCanvas and bigCanvas:getWidth()==width and bigCanvas:getHeight()==height) then
  local ok,c=pcall(love.graphics.newCanvas,width,height)
  if not ok then return small end
  bigCanvas=c
 end
 small:setFilter('nearest','nearest')
 love.graphics.push('all')
 love.graphics.setCanvas(bigCanvas);love.graphics.origin();love.graphics.setShader();love.graphics.setColor(1,1,1,1)
 love.graphics.clear(0,0,0,0);love.graphics.setBlendMode('replace','premultiplied')
 love.graphics.draw(small,0,0,0,width/small:getWidth(),height/small:getHeight())
 love.graphics.pop()
 return bigCanvas
end
function M.invalidate()M.lastFieldCanvas=nil;Legends.release();Boundary.clear();V.require('Gen3Horizon').release();V.require('Gen3FarLand').release();stream:clear();show({})end
function M.release()
 M.lastFieldCanvas=nil
 -- The debug radius override must not outlive the scene that set it.
 Distance.forceFull=false
 Effects.release()
 stream:clear();show({})
 Figures.forget();bigCanvas=nil -- not released: it may be the picture on the screen now
 Landmarks.release()
 Legends.release()
 Roof.release();Outdoor.release()
 R.invalidate();Shadow.invalidate();V.require('GlassMask').invalidate();V.require('Gen3Lamp').invalidate();V.require('Gen3Horizon').release();V.require('Gen3FarLand').release()
 V.require('Gen3SceneOptions').release()
end
return M
