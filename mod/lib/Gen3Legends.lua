-- Real models share the field camera and depth buffer. The event or wild row still owns all gameplay.
local V=...
local R,Shadow,Mat=V.require('Voxel3D'),V.require('ShadowMap'),V.require('Mat4')
local Pixels,Palette=V.require('Gen3FieldPixels'),V.require('BodyPalette')
local Field=V.require('Gen3FieldModels')
local M={}
-- Emerald's resolved object graphics IDs include the still, sleeping and side-view story poses.
local events={
 [41]=384,[187]=380,[188]=381,[197]=382,[198]=383,[200]=377,[201]=378,[202]=379,
 [205]=382,[206]=383,[207]=384,[221]=382,[222]=383,[229]=151,[232]=386,[237]=249,[238]=250,
}
-- Longest dimension of the initial pose in world units (16 per tile), then clearance above ground.
-- Keep wings, long tails and swimmers in proportion, even when the feet move during the idle clip.
local size={
 [144]={68,7},[145]={52,9},[146]={76,7},[150]={44,0},[151]={29,16},
 [243]={51,0},[244]={55,0},[245]={46,0},[249]={83,.4},[250]={76,5},[251]={23,10},
 [377]={45,0},[378]={48,2},[379]={45,0},[380]={50,10},[381]={54,10},
 [382]={81,-3},[383]={76,0},[384]={79,12},[385]={23,12},[386]={46,0},
}
local yaw={down=0,left=-math.pi/2,up=math.pi,right=math.pi/2}
local light={ambient={.48,.48,.48},diffuse={.7,.7,.7}}
local actors,clock,frame={},0,0

local function release(a)
 if a.instance then pcall(a.instance.release,a.instance);a.instance=nil end
end
function M.release()
 for row,a in pairs(actors)do release(a);actors[row]=nil end
 Field.release()
end
function M.update(dt)
 clock=clock+math.max(0,dt or 0)
end

local function load(a,api)
 local i,err=api.newInstance(a.dex,a.variant,{
  textureFilter='nearest',anisotropy=4,flipY=false,anchorTravel=true,fieldShadow=true})
 if not i then return false,err end
 a.instance=i
 i:playContext('idle',true)
 i:update(0)
 local b=i:bounds()
 local span=math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)
 if not (span>0 and span<math.huge) then return false,'bad bounds' end
 local k=size[a.dex][1]/span
 -- Keep the root at the event tile for long-tailed models. Rayquaza coils off-centre.
 local cx,cz=0,0
 if a.dex==384 then cx,cz=(b.minX+b.maxX)/2,(b.minZ+b.maxZ)/2 end
 a.localPose=Mat.mul(Mat.scale(k,k,k),Mat.translate(-cx,-b.minY,-cz))
 a.width=(b.maxX-b.minX)*k
 a.height=(b.maxY-b.minY)*k
 a.last=clock
 if a.sleeping then
  -- The local Hoenn packs need a slow breathing loop when they have no sleep clip.
  a.resting=not i:playContext('sleep',true)
  i:update(0)
 end
 return true
end
local function failed(a)
 release(a)
 a.retry=clock+2
 local status=V.mod.exports.status
 a.importState=status and status().state
end
local function prepare(row,dex,gid,api,position,map)
 local x,ground,z,lift=position(row,gid)
 if not x then return end
 local variant=row.shiny and 'shiny' or 'normal'
 local sleeping=gid==205 or gid==206
 local a=actors[row]
 if not a or a.dex~=dex or a.variant~=variant or a.sleeping~=sleeping then
  if a then release(a)end
  a={dex=dex,variant=variant,sleeping=sleeping}
  actors[row]=a
 end
 a.frame=frame
 a.cast,a.drawn=false,false
 if not a.instance then
  if a.retry and clock<a.retry then
   local status=V.mod.exports.status
   if not status or a.importState==status().state then return end
  end
  local ok,loaded=pcall(load,a,api)
  if not ok or not loaded then failed(a);return end
 elseif clock>a.last then
  local dt=math.min(clock-a.last,.1)*(a.resting and .18 or 1)
  local ok,playing,err=pcall(a.instance.update,a.instance,dt,{
   callbackFrame=math.floor(clock*30),species=dex,dynamicObjectEnabled=true,dynamicObjectUpdateEnabled=true})
  if not ok or (not playing and err)then failed(a);return end
  a.last=clock
 end
 local turn=yaw[row.facing] or 0
 if gid==237 or gid==238 then turn=turn-.24 end
 if gid==221 then turn=yaw.left elseif gid==222 then turn=yaw.right end
 a.x,a.ground,a.z=x,ground,z
 a.lift=(lift or 0)+size[dex][2]
 -- During the confrontation the third actor hovers above the opponents in the lake.
 if gid==207 and map=='EM_SOOTOPOLIS_CITY' then a.lift=a.lift+24 end
 local base=Mat.mul(Mat.translate(x,ground+a.lift,z),Mat.rotateY(turn))
 a.model=Mat.mul(base,a.localPose)
end

-- Snapshot visible events once. Neither reflections nor shadows advance time or own a second model.
function M.prepare(map,rows,graphics,position)
 frame=frame+1
 local e=V.mod and V.mod.exports
 local api=e and e.models
 if rows and api and (api.apiVersion or 0)>=2 and map and map:sub(1,3)=='EM_' then
  local enabled
  for _,row in ipairs(rows)do
   if not (row.mon or row.hidden or row.invisible or row.visible==false)then
    local gid=tonumber(graphics(row))
    local dex=row.legendDex or (not row.species and events[gid])
    if size[dex]then
     if enabled==nil then enabled=not e.modelsEnabled or e.modelsEnabled()end
     if enabled then prepare(row,dex,gid,api,position,map)end
    end
   end
  end
 end
 for row,a in pairs(actors)do
  if a.frame~=frame then release(a);actors[row]=nil end
 end
end
-- Raise the orbit camera only when a body crosses the sightline to the player's head.
-- Use the resting pose, so flapping wings never make the camera bounce. A body that only a far higher
-- eye could look over does not move the camera: the player shows through it instead (M.veil).
M.LIFT_MAX=48
function M.eyeHeight(ex,ez,tx,ty,tz,eye,cap)
 local dx,dz=ex-tx,ez-tz
 local len=math.sqrt(dx*dx+dz*dz)
 if len<1 then return eye end
 dx,dz=dx/len,dz/len
 local need=eye
 for _,a in pairs(actors)do if a.instance then
  local x,z=a.x-tx,a.z-tz
  local along,side=x*dx+z*dz,math.abs(x*dz-z*dx)
  local radius=math.max(7,math.min(19,a.width*.27))
  if along>0 and along<len+radius and side<radius then
   local t=math.max(.12,math.min(1,(along-radius*.7)/len))
   local top=a.ground+a.lift+a.height+3
   local base=a.ground+a.lift
   if ty+(eye-ty)*t>base-5 then
    local want=ty+(top-ty)/t
    local rise=(math.min(cap,want)-eye)*math.max(0,math.min(1,(eye+M.LIFT_MAX+16-want)/16))
    local weight=math.min(1,along/8,(len+radius-along)/radius,2*(1-side/radius))
    need=math.max(need,eye+rise*weight)
   end
  end
 end end
 return need
end
-- How much of the player a legend hides, 0..VEIL: the sightline from the eye to the body or head of the
-- player (feet at x,y,z) passes through a model. It grows and fades with the distance, so nothing pops.
M.VEIL=.6
function M.veil(ex,ey,ez,x,y,z)
 local dx,dz=ex-x,ez-z
 local len=math.sqrt(dx*dx+dz*dz)
 if len<1 then return 0 end
 dx,dz=dx/len,dz/len
 local best=0
 local function unit(v)return math.max(0,math.min(1,v))end
 local bodies={}
 for _,a in pairs(actors)do if a.drawn then bodies[#bodies+1]=a end end
 for _,a in ipairs(Field.list)do if a.drawn and a.large then bodies[#bodies+1]=a end end
 for _,a in ipairs(bodies)do
  local ax,az=a.x-x,a.z-z
  local along,side=ax*dx+az*dz,math.abs(ax*dz-az*dx)
  local radius=math.max(10,a.width*.4)
  if along>0 and along<len then
   local base=a.ground+a.lift
   for _,h in ipairs({8,15})do
    local ray=y+h+(ey-y-h)*math.max(0,along-6)/len
    best=math.max(best,unit(along/8)*unit((radius-side)/8)*unit((base+a.height-ray)/8)*unit((ray-base+8)/8))
   end
  end
 end
 return best*M.VEIL
end
function M.replaced(row,shadow)
 local a=actors[row]
 if not a then return false end
 if shadow then return a.cast end
 return a.drawn
end
function M.drawShadows()
 for _,a in pairs(actors)do if a.instance then
  local ok,cast=pcall(a.instance.drawShadow,a.instance,{
   modelMatrix=Shadow.snug(a.model),lightViewProjection=Shadow.clipVP})
  a.cast=ok and cast
 end end
end
local function options(pass,vp,tint)
 local o={modelMatrix=nil,pass=pass,disableCulling=true,flipWinding=true,skipHandlers=pass=='additive'or nil,
  camera={viewProjection=vp,view=Mat.lookAt(R.eye,R.focus,{0,1,0})},light=light,tint=tint}
 if Shadow.active() then
  o.shadow={map=Shadow.texture(),viewProjection=Shadow.uvVP,bias=Shadow.bias,
   darkness=R.SHADOW_ALPHA,texel={1/Shadow.res,1/Shadow.res}}
 end
 return o
end
local function draw(a,pass,vp,tint)
 local o=options(pass,vp,tint);o.modelMatrix=a.model
 local ok,drawn=pcall(a.instance.draw,a.instance,o)
 if pass=='opaque'then a.drawn=ok and drawn;if not a.drawn then a.broken=true end end
end
function M.draw()
 local list={}
 for _,a in pairs(actors)do if a.instance then
  local palette,gain=Palette.body(a.instance,a.dex,a.variant=='shiny')
  list[#list+1]={actor=a,instance=a.instance,model=a.model,palette=palette,gain=gain,draw=function(vp)draw(a,'opaque',vp)end}
 end end
 if #list==0 and #Field.list==0 then return end
 if not Field.pixels()then Field.render()end
 if #list>0 then
  light.direction=Shadow.sunDir()
  local tint={.5+.5*R.tint[1],.5+.5*R.tint[2],.5+.5*R.tint[3],1}
  if not Pixels.bodies(list,R.tint)then for _,s in ipairs(list)do draw(s.actor,'opaque',R.vp,tint)end end
  for _,s in ipairs(list)do local a=s.actor
   if a.drawn then
    draw(a,'additive',R.vp,tint)
    V.require('ActorContact').draw(a.x,a.z,a.ground,a.lift,a.width)
   elseif a.broken then a.broken=nil;failed(a)end
  end
 end
 Field.contacts()
end
-- Extend the player's sharp band to the head and feet of visible models. A tall
-- bird can reach well into the part of the frame normally treated as scenery.
function M.focusRange()
 local low,high
 for _,a in pairs(actors)do if a.drawn then
  local w,h=R.size()
  local base=a.ground+a.lift
  local x,y=R.project(a.x,base,a.z)
  local _,top=R.project(a.x,base+a.height,a.z)
  if x and top and x>=0 and x<=w and y>0 and top<h then
   low=math.min(low or 1,math.max(0,top/h-.04))
   high=math.max(high or 0,math.min(1,y/h+.02))
  end
 end end
 return low,high
end
return M
