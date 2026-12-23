-- A generation-neutral water pass using the shared reflection shader
local V=...
local R=V.require('Voxel3D')
local Water=V.require('Water')
local Bounds=V.require('ScreenBounds')
local M={}
local seen={}
local ctx,screen={},{}
-- Keeps the meshes inside the picture in `seen`; returns how many, and the rectangle they cover (-1..1)
local function look(draws)
 local n,x0,y0,x1,y1=0,1,1,-1,-1
 local vp=R.vp
 for _,d in ipairs(draws)do
  local b=vp and not d[3] and Bounds.of(d[1])
  local ax,ay,bx,by=-1,-1,1,1
  if b then ax,ay,bx,by=Bounds.rect(vp,b[1]-1,b[2]-1,b[3]-1,b[4]+1,b[5]+1,b[6]+1)end
  if ax then
   n=n+1;seen[n]=d
   if ax<x0 then x0=ax end;if ay<y0 then y0=ay end
   if bx>x1 then x1=bx end;if by>y1 then y1=by end
  end
 end
 for i=n+1,#seen do seen[i]=nil end
 return n,x0,y0,x1,y1
end
local function calm()for i=1,#seen do local d=seen[i];R.draw(d[1],d[2],d[3])end end
local function paint()
 for i=1,#seen do local d=seen[i];Water.draw(d[1],d[2],d[3])end
 Water.finish()
end
local function context(mirror,depth,cast)
 screen[1],screen[2]=R.size()
 ctx.reflect,ctx.depth,ctx.cast,ctx.vp,ctx.eye=mirror,depth,cast,R.vp,R.eye
 ctx.screen,ctx.cell,ctx.fov,ctx.skyEdge=screen,R.cell,R.fovY,R.skyEdge
 ctx.lookFlat,ctx.descent=R.lookFlat,R.descent
 return ctx
end
function M.draw(draws,cast,planarCast)
 if #draws==0 then return false end
 local n,x0,y0,x1,y1=look(draws)
 if n==0 then return false end
 local reflected=false
 if Water.enabled()then
  local g=love.graphics
  local readable=R.depthReadable()
  local castTex
  if planarCast and Water.CAST_ALPHA>0 and readable then
   castTex=R.beginCast()
   if castTex then
    -- Only water shows the mirrored figures: nothing is drawn beside its rectangle (the waves shift the lookup a little)
    local w,h=R.size()
    local pad=math.ceil(Water.CAST_WOBBLE*math.max(w,h))+2
    local sx,sy=math.max(0,math.floor((x0*.5+.5)*w)-pad),math.max(0,math.floor((y0*.5+.5)*h)-pad)
    local ex,ey=math.min(w,math.ceil((x1*.5+.5)*w)+pad),math.min(h,math.ceil((y1*.5+.5)*h)+pad)
    local a,b,c,d=g.getScissor()
    g.setScissor(sx,sy,math.max(0,ex-sx),math.max(0,ey-sy))
    pcall(planarCast)
    if a then g.setScissor(a,b,c,d)else g.setScissor()end
    R.endCast()
   end
  end
  -- SKY never reads the copied picture: it draws straight into the scene, with the depth buffer in place
  if Water.level()==1 and Water.begin(context(nil,nil,castTex),true)then
   g.setDepthMode('lequal',false)
   paint();R.endWater();reflected=true
  end
  if not reflected and readable then
   local mirror,depth=R.beginWater(cast)
   if mirror and depth and Water.begin(context(mirror,depth,castTex),false)then paint();reflected=true end
   R.endWater()
  end
  if not reflected and Water.begin(context(nil,nil,castTex),true)then
   paint();R.endWater();reflected=true
  end
 end
 if not reflected then
  R.waterCalm=true
  local ok,err=pcall(calm)
  R.waterCalm=nil
  if not ok then error(err,0)end
 end
 return reflected
end
return M
