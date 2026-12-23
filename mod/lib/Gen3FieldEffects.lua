-- The small effects of the field on cards in the 3D world: dust, emotes, doors that open, the balls of the healing machine.
local V=...
local R=V.require('Voxel3D')
local Mat=V.require('Mat4')
local Elevation=V.require('Gen3Elevation')
local Decks=V.require('Gen3Decks')
local Shown=V.require('Gen3Shown')
local groundAt=Shown.groundAt
local quad=V.require('Gen3Quads').quad
local M={}
local dustMesh,dustImage
-- The dust under a flying Pokemon that another mod draws.
function M.rideDust(game,cam)
 local exports=game and game.mods and game.mods.exports
 local ride=exports and exports.DRAMATIC_SKY_RIDE
 if not (ride and type(ride.groundParticles)=='function')then return end
 local ok,particles=pcall(ride.groundParticles)
 if not ok or type(particles)~='table' or #particles==0 then return end
 if not dustMesh then
  local v,i={},{}
  quad(v,i,{{-1,2,0},{1,2,0},{1,0,0},{-1,0,0}},{{0,0},{1,0},{1,1},{0,1}})
  dustMesh=R.newMesh(v,i)
  local data=love.image.newImageData(1,1);data:setPixel(0,0,.72,.62,.43,1)
  dustImage=love.graphics.newImage(data)
 end
 if not dustMesh then return end
 for _,p in ipairs(particles)do
  if type(p.x)=='number' and type(p.z)=='number' then
   local t=math.max(0,math.min(1,(tonumber(p.age)or 0)/math.max(.001,tonumber(p.life)or .4)))
   local model=Mat.mul(Mat.translate(p.x,groundAt(p.x,p.z)+.3+t*3,p.z),
    Mat.mul(Mat.rotateY(cam.level>=6 and -cam.yaw or 0),Mat.scale(1-t,1-t,1)))
   R.draw(dustMesh,dustImage,model)
  end
 end
end
local effectCanvases,effectMeshes={},{}
function M.draw(draw,cam)
 local g=love.graphics
 local function effect(name,w,h,paint,verts,base)
  local c=effectCanvases[name]
  if not c then c=g.newCanvas(w,h);c:setFilter('nearest','nearest');effectCanvases[name]=c end
  g.push('all');g.setCanvas(c);g.origin();g.setShader();g.setScissor();g.setDepthMode();g.setBlendMode('alpha');g.clear(0,0,0,0);g.setColor(1,1,1,1)
  local ok,err=pcall(paint);g.pop();if not ok then error(err,0)end
  local v,i={},{};quad(v,i,verts,{{0,0},{1,0},{1,1},{0,1}})
  Elevation.lift(v,0,base or 0)
  local mesh=effectMeshes[name] -- one for each effect: no pass keeps it, so new corners are all it takes
  if mesh then mesh:setVertices(v)else mesh=R.newMesh(v,i);effectMeshes[name]=mesh end
  draw(mesh,c)
 end
 local fx=require('src.core.game3.field_effects')
 for i,a in ipairs(fx._anims or {})do if a.kind=='dust' then
  local x,z=a.cx*16,a.cy*16
  local yaw=cam and cam.level>=6 and cam.yaw or 0
  local dx,dz=8*math.cos(yaw),8*math.sin(yaw)
  effect('landing-dust-'..i,16,8,function()fx.drawFront(x,z+8,nil)end,
   {{x+8-dx,8,z+16-dz},{x+8+dx,8,z+16+dz},{x+8+dx,0,z+16+dz},{x+8-dx,0,z+16-dz}},groundAt(x+8,z+16-.001))
 end end
 for i,a in ipairs(fx._anims or {})do if a.kind=='emote' then
  local sheet=fx._sheets and fx._sheets[a.sheet or 'emoticons']
  local q=sheet and sheet.quads and sheet.quads[a.frame]
  local t=a.targetObj
  if q and t then
   local x=t.px or (t.cellX and t.cellX*16) or (t.x and t.x*16) or 0
   local z=t.py or (t.cellY and t.cellY*16) or (t.y and t.y*16) or 0
   local yaw=cam and cam.level>=6 and cam.yaw or 0
   local dx,dz=8*math.cos(yaw),8*math.sin(yaw)
   local lift=24-(a.yOffset or 0)
   local ground=groundAt(x+8,z+16-.001)
   local back=(Shown.scene.sceneDef and Decks.MAPS[Shown.scene.sceneDef.id or '']) and ground or 0
   local zz=z+15+back
   effect('emote-'..i,16,16,function()g.draw(sheet.image,q,0,0)end,
    {{x+8-dx,lift+16,zz-dz},{x+8+dx,lift+16,zz+dz},{x+8+dx,lift,zz+dz},{x+8-dx,lift,zz-dz}},ground)
  end
 end end
 local doors=require('src.core.game3.doors');local a=doors._activeAnim
 if a then
  local x,z=a.x*16,a.y*16+16.15
  effect('door',32,48,function()doors.draw(x,a.y*16-32,32,48)end,
   {{x,48,z},{x+32,48,z},{x+32,0,z},{x,0,z}},groundAt(x+8,z))
 end
 local heal=require('src.core.game3.pokecenter_heal')
 if heal.isActive()then
  local prop,screen
  for _,c in pairs(Shown.scene.cells or {})do if c.prop then
   if c.prop.recipe.name=='center_healer'then prop=c.prop end
   if c.prop.recipe.name=='center_screen'then screen=c.prop end
  end end
  if prop then
   local x,z,h=prop.cx*16,prop.cy*16,prop.recipe.h+.18+(prop.groundHeight or 0)
   effect('heal-balls',32,24,function()g.translate(-80,-28);heal.drawBalls()end,
    {{x+3,h,z+12},{x+29,h,z+12},{x+29,h,z+28},{x+3,h,z+28}})
   if screen then
    local sx,sz=screen.cx*16,screen.cy*16+(screen.recipe.frontOffset or 32.2)+.04
    effect('heal-monitor',32,16,function()g.translate(-112,-16);heal.drawMonitor()end,
     {{sx+2,28,sz},{sx+30,28,sz},{sx+30,12,sz},{sx+2,12,sz}},screen.groundHeight or 0)
   end
  end
 end
end
function M.release()
 if dustMesh then dustMesh:release();dustMesh=nil end
 if dustImage then dustImage:release();dustImage=nil end
 for _,c in pairs(effectCanvases)do c:release()end;effectCanvases={}
 for _,m in pairs(effectMeshes)do m:release()end;effectMeshes={}
end
return M
