-- The player, the people, the items and the Pokemon of a map: one list for each frame, drawn by the shadow, colour, water and mirror passes.
local V=...
local R=V.require('Voxel3D')
local Shadow=V.require('ShadowMap')
local Mat=V.require('Mat4')
local Furniture=V.require('Gen3Furniture')
local SpriteAnchor=V.require('Gen3SpriteAnchor')
local Landmarks=V.require('LandmarkModels')
local Legends=V.require('Gen3Legends')
local Bodies=V.require('Gen3FieldModels')
local RockSprites=V.require('Gen3RockSprites')
local Decks=V.require('Gen3Decks')
local Map=require('src.core.game3.map')
local Sprites=require('src.core.game3.ow_sprites')
local Player=require('src.core.game3.player')
local Objects=require('src.core.game3.objects')
local Shown=V.require('Gen3Shown')
local groundAt=Shown.groundAt
local quad=V.require('Gen3Quads').quad
-- Modules that need this one, or that load late: the first use keeps them, V.require is not called per figure or mesh.
local late=setmetatable({},{__index=function(t,name)local m=V.require(name);t[name]=m;return m end})
local reflectPlane
local M={}
M.ACTOR_DEPTH=2
M.ACTOR_LEAN=.55
M.FLAT_GFX={[141]=true}
-- [sprite] = {of = its picture, [mirrored] = {[frame] = mesh}}: the cards, the lying ones and the stacks. The sprite itself is
-- the key: the text of its address goes to another sprite once this one is gone.
local function weak()return setmetatable({},{__mode='k'})end
local cards,flats,stacks=weak(),weak(),weak()
local function meshesOf(list,spr,mirror)
 local own=list[spr]
 if not own or own.of~=spr.image then own={of=spr.image,[true]={},[false]={}};list[spr]=own end
 return own[mirror and true or false]
end
function M.fastMesh(verts,map)
 if #verts==0 then return nil end
 local ok,mesh=pcall(love.graphics.newMesh,R.FORMAT,#verts,'triangles','static')
 if not ok then return nil end
 if not pcall(mesh.setVertices,mesh,verts) then mesh:release();return nil end
 if map and #map>0 and not pcall(mesh.setVertexMap,mesh,map) then mesh:release();return nil end
 return mesh
end
-- SPRITE STACK option: an overworld Pokemon's frame as a puffy stack of slices (task 48f). The slices live
-- in an atlas of their own, so the caller draws this mesh with monStackImage(); nil = keep the card.
local monAtlas
M.MON_STACK_DEPTH=.6 -- depth of the puff, as a share of the frame width
local function monStackImage()return monAtlas and monAtlas.image()end
local function stackMesh(spr,frame,mirror)
 local data=spr.imageData;local q=spr.quads[frame]
 if not (data and q) then return end
 local own=meshesOf(stacks,spr,mirror)
 local mesh=own[frame]
 if mesh==nil then
  local qx,qy,qw,qh=q:getViewport()
  local N=V.require('NativeTreeArt')
  monAtlas=monAtlas or N.newAtlas(2048) -- the Pokemon's own atlas, so they never crowd out the trees
  local quads=N.stackHullOn(monAtlas,qw,qh,function(px,py)
   local sx=mirror and (qw-1-px) or px
   local ok,r,g,b,a=pcall(data.getPixel,data,qx+sx,qy+py)
   if not ok then return 0,0,0,0,0,0 end
   return r,g,b,a,0,0
  end,1,0,math.max(2,math.floor(qw*M.MON_STACK_DEPTH)),nil,true)
  mesh=false
  if quads then
   local v,i={},{}
   N.appendStack(quads,v,i,0,0,-SpriteAnchor.framePadding(spr,frame),0)
   mesh=R.newMesh(v,i) or false
  end
  own[frame]=mesh
 end
 return mesh or nil
end
local function cardMesh(spr,frame,mirror)
 local q=spr.quads[frame];if not q then return end
 local own=meshesOf(cards,spr,mirror)
 local mesh=own[frame]
 if not mesh then
  local padding=SpriteAnchor.framePadding(spr,frame)
  local qx,qy,qw,qh=q:getViewport();local iw,ih=spr.image:getDimensions()
  local l,r=qx/iw,(qx+qw)/iw;if mirror then l,r=r,l end
  local v,i={},{}
  quad(v,i,{{-qw/2,qh-padding,0},{qw/2,qh-padding,0},{qw/2,-padding,0},{-qw/2,-padding,0}},{{l,qy/ih},{r,qy/ih},{r,(qy+qh)/ih},{l,(qy+qh)/ih}})
  local D=M.ACTOR_DEPTH
  if D>0 and spr.imageData then
   quad(v,i,{{qw/2,qh-padding,-D},{-qw/2,qh-padding,-D},{-qw/2,-padding,-D},{qw/2,-padding,-D}},{{r,qy/ih},{l,qy/ih},{l,(qy+qh)/ih},{r,(qy+qh)/ih}},.9)
   local data=spr.imageData
   local function solid(px,py)
    if px<0 or py<0 or px>=qw or py>=qh then return false end
    local ok,_,_,_,a=pcall(data.getPixel,data,qx+px,qy+py)
    return ok and (a or 0)>.5
   end
   for py=0,qh-1 do for px=0,qw-1 do
    if solid(px,py) then
     local sx=mirror and (qw-1-px) or px
     local x0,x1=-qw/2+sx,-qw/2+sx+1
     local y1,y0=qh-padding-py,qh-padding-py-1
     local u,t=(qx+px+.5)/iw,(qy+py+.5)/ih
     local c={{u,t},{u,t},{u,t},{u,t}}
     if not solid(px-1,py) then local ex=mirror and x1 or x0
      quad(v,i,{{ex,y1,0},{ex,y1,-D},{ex,y0,-D},{ex,y0,0}},c,.8) end
     if not solid(px+1,py) then local ex=mirror and x0 or x1
      quad(v,i,{{ex,y1,-D},{ex,y1,0},{ex,y0,0},{ex,y0,-D}},c,.8) end
     if not solid(px,py-1) then quad(v,i,{{x0,y1,0},{x1,y1,0},{x1,y1,-D},{x0,y1,-D}},c,.95) end
     if not solid(px,py+1) then quad(v,i,{{x0,y0,-D},{x1,y0,-D},{x1,y0,0},{x0,y0,0}},c,.7) end
    end
   end end
  end
  mesh=M.fastMesh(v,i);own[frame]=mesh
 end
 return mesh
end
M.cardMesh=cardMesh
-- The floor under an actor (`deep`: how far down its tile it stands) and how far a deck map moves it back.
local function standing(x,z,deep,elevation)
 local floor=groundAt(x+8,z+deep-.001,elevation)
 local setBack=(Shown.scene.sceneDef and Decks.MAPS[Shown.scene.sceneDef.id or '']) and floor or 0
 local contact=Furniture.cell(Shown.scene.cells,math.floor((x+8)/16),math.floor((z+8)/16))
 if contact and contact.prop then floor=contact.prop.groundHeight or floor end
 if Shown.scene.mounds then -- on a boulder: up to its top, a sprite with its feet over the middle
  local Blocks=late.Gen3Blocks;local up=Blocks.climb(Shown.scene.mounds,x+8,z+8)
  floor=floor+Blocks.MOUND*up;setBack=setBack-(deep-8)*up
 end
 return floor+Furniture.flightHeight(Shown.scene.cells,x+8,z+8),setBack
end
-- A figure = one actor in this frame. The first pass (Bodies.collect) writes the list; the shadow, colour, water and
-- mirror passes share it. Its floor, mesh and matrices are worked out once, for the first pass that sees it.
local figures,figureCount={},0
local riders={{},{}} -- the Pokemon that carries the player, and the player
local shown,contacts={},{}
local reach={} -- [graphics id] = how far its sprite sticks out; nil = never made yet
function M.forget()
 figures,figureCount,riders,shown,contacts,reach={},0,{{},{}},{},{},{}
 for _,list in ipairs({cards,flats,stacks})do for spr,own in pairs(list)do
  for _,side in ipairs({own[true],own[false]})do for _,mesh in pairs(side)do if mesh then mesh:release()end end end
  list[spr]=nil
 end end
 if monAtlas then monAtlas.release();monAtlas=nil end
end
local function fill(f,gid,x,z,facing,phase,flip,who,mon,elevation,frame,bow,upright,depthOffset,lift)
 f.gid,f.x,f.z,f.facing,f.phase,f.flip,f.who,f.mon,f.elevation=gid,x,z,facing,phase,flip,who,mon,elevation
 f.frame,f.bow,f.upright,f.depthOffset,f.lift=frame,bow,upright,depthOffset or 0,lift or 0
 f.eo,f.fieldMove,f.scale,f.pull,f.again,f.running=nil,nil,nil,nil,nil,nil
 f.floor,f.made,f.flat=nil,nil,nil
 return f
end
local function inCell(x,z)return Furniture.cell(Shown.scene.cells,math.floor((x+8)/16),math.floor((z+8)/16))end
-- Mesh, texture and matrices; false = nothing to draw. Sprites.pose reads frame, bow, fieldMove and running from the figure.
local function make(f,cam)
 local gid,x,z=f.gid,f.x,f.z
 local spr=Sprites.getDraw(gid);if not spr then return false end
 local number=tonumber(gid)
 if M.FLAT_GFX[number or -1] then
  local frame=Sprites.pose(spr,'down',0,false,f)
  local q=spr.quads[frame] or spr.quads[0];if not q then return false end
  local own=meshesOf(flats,spr)
  local mesh=own[frame]
  if not mesh then
   local qx,qy,qw,qh=q:getViewport();local iw,ih=spr.image:getDimensions()
   local v,i={},{}
   quad(v,i,{{-qw/2,0,-qh},{qw/2,0,-qh},{qw/2,0,0},{-qw/2,0,0}},{{qx/iw,qy/ih},{(qx+qw)/iw,qy/ih},{(qx+qw)/iw,(qy+qh)/ih},{qx/iw,(qy+qh)/ih}})
   mesh=R.newMesh(v,i);own[frame]=mesh
  end
  local floor=groundAt(x+8,z+16-.001,f.elevation)
  local c=inCell(x,z)
  if c and c.shape and c.shape.kind=='water' then floor=c.base or floor end
  f.flat,f.contact,f.mesh,f.texture=true,false,mesh,spr.image
  f.model,f.caster,f.pullNow=Mat.translate(x+8,floor+.15,z+16),nil,0
  return true
 end
 if M.logActors then
  local k=tostring(gid)..':'..math.floor(x/16)..':'..math.floor(z/16)
  if not M.logActors[k] then M.logActors[k]=true;print('[EM actor]',gid,math.floor(x/16),math.floor(z/16),spr.quads and spr.quads[0] and select(3,spr.quads[0]:getViewport()),spr.quads and spr.quads[0] and select(4,spr.quads[0]:getViewport())) end
 end
 local solid=Landmarks.mesh(gid,spr) or RockSprites.mesh(gid,spr)
 local mesh,texture=solid,spr.image
 local landmark=solid and Landmarks.SCALE[number or 0]
 local grow=landmark
 local size=128
 if not solid then
  local facing=late.Gen3Integration.worldDirection(f.facing,-(cam.level>=6 and cam.yaw or 0))
  local frame,mirror=Sprites.pose(spr,facing,f.phase,f.flip,f)
  local stacked=f.mon and late.NativeTreeArt.stacked() and stackMesh(spr,frame,mirror)
  local from,unit=spr,1
  if stacked then mesh,texture=stacked,monStackImage()
  elseif spr.hd then
   from,unit=spr.hd,spr.hd.unit -- world units per pixel (wilds/lib/gen3/presentation.lua)
   mesh,texture,grow=cardMesh(spr.hd,frame,mirror),spr.hd.image,unit
   if not mesh then return false end
  else mesh=cardMesh(spr,frame,mirror);if not mesh then return false end end
  if f.scale and f.scale~=1 then grow=(grow or 1)*f.scale end
  local q=from.quads[frame]
  if q then local _,_,w,h=q:getViewport();size=(w+h)*(unit or 1)*math.max(1,f.scale or 1)end
 end
 reach[gid]=math.max(size,reach[gid] or 0)
 if not f.floor then f.floor,f.back=standing(x,z,16,f.elevation)end
 local floor,deep=f.floor,z+16+f.back
 local height=floor+f.lift
 f.contact=not f.again and f.depthOffset==0
 f.contactZ,f.rise,f.wide=deep-(landmark and 8 or 0),height-floor,spr.width*(landmark or 1)
 local viewAngle=cam.level>=6 and (cam.pitch or 0) or (late.VoxelState.angle or 0)
 local lean=((f.upright or solid) and 0 or M.ACTOR_LEAN)*viewAngle
 f.mesh,f.texture,f.pullNow=mesh,texture,solid and 0 or (f.pull or 7)
 f.model=Mat.place(x+8,height,deep+f.depthOffset,solid and 0 or (cam.level>=6 and -cam.yaw or 0),-lean,grow)
 f.caster=Shadow.snug(f.model)
 return true
end
-- The planes that shut in what a pass can see: the four sides, and the lens itself. Five times a, b, c, d.
local planes,planeCount={},0
local function look(m)
 planeCount=0
 if not m then return end
 for n=0,4 do
  local row,sign=n<2 and 0 or 4,n%2==0 and 1 or -1
  local a,b,c,d=m[13],m[14],m[15],m[16]
  if n<4 then a,b,c,d=a+sign*m[row+1],b+sign*m[row+2],c+sign*m[row+3],d+sign*m[row+4] end
  local long=math.sqrt(a*a+b*b+c*c)
  if long>1e-9 then -- the lens of the sun has no plane: it is flat
   local at=planeCount*4
   planes[at+1],planes[at+2],planes[at+3],planes[at+4]=a/long,b/long,c/long,d/long
   planeCount=planeCount+1
  end
 end
end
local function inSight(x,y,z,radius)
 for at=0,planeCount*4-4,4 do
  if planes[at+1]*x+planes[at+2]*y+planes[at+3]*z+planes[at+4]<-radius then return false end
 end
 return true
end
local function collect(f)
 local body=Bodies.has(f.gid,f.who,Bodies.collect)
 if body then
  local floor,setBack=standing(f.x,f.z,8,f.elevation)
  Bodies.add(body,f.gid,f.who,f.x+8,floor,f.z+8+setBack+f.depthOffset,f.lift,f.facing,f.scale)
 end
end
local shownCount,contactCount=0,0
-- Takes a figure into this pass, unless a 3D model stands there or nobody can see it.
local function admit(f,cam,draw,always)
 if Bodies.has(f.gid,f.who,draw) then return end
 local far=not always and reach[f.gid]
 if far and f.made==nil then
  if not f.floor then f.floor,f.back=standing(f.x,f.z,16,f.elevation)end
 end
 if far and f.floor then
  local y=f.floor+f.lift
  if reflectPlane then y=2*reflectPlane-y+late.Water.CAST_RAISE end
  if not inSight(f.x+8,y,f.z+16+f.back+f.depthOffset,far+24)then return end
 end
 if f.made==nil then f.made=make(f,cam)end
 if not f.made or f.flat and (draw==Shadow.draw or reflectPlane) then return end
 shownCount=shownCount+1;shown[shownCount]=f
 if f.contact then contactCount=contactCount+1;contacts[contactCount]=f end
end
-- The contact shadows of a pass come first, all in one go: they lie on the ground and write no depth.
local function paintFigures(draw)
 local n,spots=shownCount,contactCount
 shownCount,contactCount=0,0
 if draw==Shadow.draw then
  for i=1,n do local f=shown[i];draw(f.mesh,f.texture,f.caster)end
  return
 end
 if reflectPlane then
  local raise=late.Water.CAST_RAISE
  for i=1,n do
   local f=shown[i];local m=f.model
   draw(f.mesh,f.texture,{m[1],-m[2],m[3],m[4],m[5],-m[6],m[7],2*reflectPlane-m[8]+raise,m[9],-m[10],m[11],m[12],0,0,0,1},f.pullNow,f.caster)
  end
  return
 end
 late.ActorContact.batch(contacts,spots)
 for i=1,n do local f=shown[i];draw(f.mesh,f.texture,f.model,f.pullNow,f.caster)end
end
local function objectGraphics(eo)
 local def=eo.def
 local raw=def and tonumber(def.graphics or def.graphicsId)
 -- A script can change the species after map load (Southern Island). The mod's
 -- package.loaded is separate from the game's, so request the live resolver.
 if def and (def.graphicsVar or raw and raw>=240 and raw<=255)then
  local space=require('src.core.game3.scripting.space')
  return space.resolveObjectGraphicsId(def) or eo.graphicsId or raw
 end
 return eo.graphicsId or (def and (def.graphicsId or def.graphics))
end
local function legendPosition(eo,gid)
 local px,pz=eo.px or eo.cellX*16,eo.py or eo.cellY*16
 local x,z=px+(eo.raiseX or 0)+8,pz+8
 local c=Shown.scene.cells and Shown.scene.cells[math.floor(x/16)..':'..math.floor(z/16)]
 if not c then return end
 local floor=groundAt(x,z+8-.001,eo.elevation)
 local back=Shown.scene.sceneDef and Decks.MAPS[Shown.scene.sceneDef.id or ''] and floor or 0
 if c.prop then floor=c.prop.groundHeight or floor end
 floor=floor+Furniture.flightHeight(Shown.scene.cells,x,z)
 local support,offset=Furniture.support(Shown.scene.cells,gid,px,pz,not eo.moving)
 return x,floor,z+back+(offset or 0),support-(eo.raiseY or 0)
end
-- How far the engine lifts the player above the ground. A jump is already in spriteYOffset; adding
-- jumpSpriteY to it made every hop twice as high (field_view.lua takes the one or the other).
local function playerRise()
 local y=Player.spriteYOffset or 0
 if y==0 and Player.jumpSpriteY then y=Player.jumpSpriteY() or 0 end
 return -y
end
-- The player and the Pokemon that carries them, worked out for each pass: the seat depends on what the pass before drew.
-- `again` draws them a second time: no contact shadow.
local function admitPlayer(game,cam,draw,again)
 -- the player's own Pokemon carries them over the water (Gen3SurfMount)
 local Surf=late.Gen3SurfMount
 local mount,mx,mz,bob,scale,seat,pull,back=Surf.pose(late.Gen3Integration.worldDirection(Player.facing,-(cam.level>=6 and cam.yaw or 0)))
 local phase,flip=Player.walkPhase(),Player.drawFlip()
 if mount and inCell(mx,mz) then
  local f=fill(riders[1],mount,mx,mz,Player.facing,phase,flip,Surf,true,Player.elevation,nil,nil,nil,0,bob)
  f.scale,f.pull,f.again=scale,pull,again
  if draw==Bodies.collect then collect(f) else admit(f,cam,draw,true) end
 end
 local inside,most=Landmarks.inside(Player.px or 0,Player.py or 0) -- still in the back of the moving truck
 local x,z=(Player.px or 0)+(Player.spriteXOffset or 0),Player.py or 0
 if not inCell(x,z) then return end
 local f=fill(riders[2],Sprites.playerGraphicsId(game),x,z,Player.facing,phase,flip,nil,nil,Player.elevation,nil,nil,nil,
  inside or back,(mount and seat or 0)+math.min(playerRise(),most or math.huge))
 f.again,f.fieldMove,f.pull=again,(Player.fieldMoveAnim or 0)>0,inside and 0 or nil
 if draw==Bodies.collect then collect(f) else admit(f,cam,draw,true) end
end
function M.player(game,cam,draw,again)
 shownCount,contactCount=0,0
 admitPlayer(game,cam,draw,again)
 paintFigures(draw)
end
local function newFigure()
 figureCount=figureCount+1
 local f=figures[figureCount];if not f then f={};figures[figureCount]=f end
 return f
end
-- Everybody on this map and on the maps beside it, in the order they are drawn.
local function gather(flying,Fly)
 figureCount=0
 local space=require('src.core.game3.scripting.space')
 for _,eo in ipairs(Objects.forDraw())do if not (flying and eo.mon and Fly.hidesFollowers()) then
  local px,pz=eo.px or eo.cellX*16,eo.py or eo.cellY*16
  local x=px+(eo.raiseX or 0)
  if inCell(x,pz) then
   local gid=objectGraphics(eo)
   local support,depthOffset=Furniture.support(Shown.scene.cells,gid,px,pz,not eo.moving)
   local number=tonumber(gid)
   local f=fill(newFigure(),gid,x,pz,eo.facing or 'down',Objects.walkPhase(eo),eo.stepFlip,eo,eo.mon and true or nil,eo.elevation,
    eo.customFrame,(eo.bowFrames or 0)>0 or eo.raiseHand,number==92 or number==94,depthOffset,support-(eo.raiseY or 0))
   f.eo=eo
   if eo.friend then f.scale,f.pull,f.running,f.depthOffset=eo.scale,eo.pull,eo.running,f.depthOffset+(eo.setBack or 0)end -- Gen3Friends
  end
 end end
 -- Connected maps use the engine's ghost snapshots; never advance those actors here.
 local Ghosts=require('src.core.game3.ghosts')
 for _,entry in ipairs(Map.world or {})do
  if entry.id~=Map.current then
   local live=Ghosts.forDraw(entry.id)
   if live then
    for _,eo in ipairs(live)do
     local x,z=(eo.px or eo.cellX*16)+entry.ox*16,(eo.py or eo.cellY*16)+entry.oy*16
     if inCell(x,z) then
      fill(newFigure(),eo.graphicsId or (eo.def and (eo.def.graphicsId or eo.def.graphics)),x,z,eo.facing or 'down',Objects.walkPhase(eo),eo.stepFlip,eo)
     end
    end
   else
    local event=space and space.bundle and space.bundle.events and space.bundle.events[entry.id]
    local defs=event and (event.objects or event.objectEvents) or entry.def.objects or {}
    local bounds=Objects.layoutBounds(entry.def)
    for _,obj in ipairs(defs)do
     local x,y=tonumber(obj.x) or 0,tonumber(obj.y) or 0
     if inCell((entry.ox+x)*16,(entry.oy+y)*16) and (not bounds or (x>=0 and y>=0 and x<bounds.w and y<bounds.h))
      and (not obj.flag or obj.flag==0 or (space and space.objectVisible and space.objectVisible(obj))) then
      fill(newFigure(),obj.graphicsId or obj.graphics,(entry.ox+x)*16,(entry.oy+y)*16,tostring(obj.facing or 'down'):lower(),0,false,obj)
     end
    end
   end
  end
 end
end
-- The figures of a recorded frame (a battle remembers where everybody stood).
local function gatherReplay(cam)
 figureCount=0
 local frame=cam.replay.frame
 for _,a in ipairs(frame.actors or {})do
  if a.graphicsId and not (a.id==255 and cam.level==6) then
   local z=a.id==255 and frame.y or a.y
   if inCell(a.x,z) then
    local support,offset=Furniture.support(Shown.scene.cells,a.graphicsId,a.x,a.y,(a.walkPhase or 0)==0)
    fill(newFigure(),a.graphicsId,a.x,z,a.facing,a.walkPhase,a.stepFlip,nil,nil,nil,a.frame,a.bow,nil,offset,support+(z-a.y)).fieldMove=a.fieldMove
   end
  end
 end
end
function M.draw(game,cam,draw)
 local Fly=late.Gen3FlyOver
 local flying=not cam.replay and Fly.active()
 local collecting=draw==Bodies.collect
 if cam.replay then gatherReplay(cam) elseif collecting then gather(flying,Fly) end
 local shadow=draw==Shadow.draw
 shownCount,contactCount=0,0
 if not collecting then look(shadow and Shadow.clipVP or not shadow and R.vp or nil)end
 for i=1,figureCount do
  local f=figures[i];local eo=f.eo
  if not eo or not Legends.replaced(eo,shadow) and not Shown.onCutDeck(eo) then
   if collecting then collect(f) else admit(f,cam,draw) end
  end
 end
 if not cam.replay and cam.level~=6 and Player.isVisible() and not (flying and Fly.hidesPlayer()) then admitPlayer(game,cam,draw) end
 if not collecting then paintFigures(draw)end
end
-- Drawing these never advances their timers or script state.
-- The water passes the figures a mirror: h = the height of its surface, nil = no mirror.
function M.mirror(h)reflectPlane=h end
-- The figures of this frame, for the names (Gen3Friends).
function M.count()return figureCount end
function M.get(i)return figures[i]end
M.objectGraphics,M.legendPosition,M.playerRise=objectGraphics,legendPosition,playerRise
return M
