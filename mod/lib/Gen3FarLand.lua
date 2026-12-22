-- The maps past the streamed cells, as they are: one coarse body per map, a box per cell at the height of the drawing, in the colours of
-- its own tiles (4 x 4 points per cell). Built while you play, the nearest first; the sea of Gen3FarSea lies between them.
local V=...
local Budget=V.require('BuildBudget')
local Elevation=V.require('Gen3Elevation')
local Levels=V.require('TerrainLevels')
local Mat4=V.require('Mat4')
local Voxel3D=V.require('Voxel3D')
local M={}
M.REACH=240     -- cells past the streamed rectangle
M.LIFT=1.5      -- a beach at sea level lies above the far sea
M.UP={tree=22,roof=30,awning=30,wall=30} -- what stands on the ground: the foot of a wood, a house
M.CROWN={up=20,cells=2,inset=5} -- a crown on every 2 x 2 cells of wood
M.RUN=16        -- the longest quad in cells: the haze is worked out per corner
M.DOTS=4        -- points per cell in the picture of a map
M.SLICE=.002    -- seconds per frame
local floor,min,max=math.floor,math.min,math.max
local FACE=Voxel3D.FACE_SHADE or {[1]=.84,[2]=.72,[3]=1,[5]=.9,[6]=.68}

-- Per cell, row by row: the top (false = open sea) and the ground below it; one cell of rock for the colour of the cliffs; the sea level
function M.grid(field,L)
 local w,h=field.width,field.height
 local low=1e9
 for _,c in pairs(field.cells)do if c.kind=='water' then low=min(low,c.height or 0)end end
 local top,ground,trees,face,leaf={},{},{},nil,nil
 local count,most,mostLeaf={},0,0 -- the commonest tile of the cliffs, and of the trees
 for y=0,h-1 do Budget.check();for x=0,w-1 do
  local c=field.cells[Levels.key(x,y)];local i=y*w+x+1
  if not c or c.kind=='water' and (c.height or 0)<=low then top[i]=false
  else
   ground[i]=max(c.height or 0,c.high or 0)
   top[i]=ground[i]+(M.UP[c.kind] or 0)
   if c.cls=='MASS' or c.cls=='FACE' or c.kind=='cliff' then
    local mid=L:midAt(x,y) or 0;local n=(count[mid] or 0)+1;count[mid]=n
    if n>most then most,face=n,i-1 end
   elseif c.kind=='tree' then
    trees[i]=true
    local mid=L:midAt(x,y) or 0;local n=(count[mid] or 0)+1;count[mid]=n
    if n>mostLeaf then mostLeaf,leaf=n,i-1 end
   end
  end
 end end
 return top,ground,{face=face,leaf=leaf,trees=trees},low<1e9 and low or nil
end
-- Boxes: tops joined per height, and a side wherever the cell beside it is lower: a crown or a house in its own colour, the ground below it
-- in the colour of the map's rock, course by course. A wood gets a crown per tree. `style`: face, leaf = a cell of rock, of leaves; trees = the cells of wood.
function M.geometry(top,ground,style,w,h,sea)
 local face,leaf,trees=style.face,style.leaf,style.trees or {}
 local v,idx={},{}
 local function quad(sh,u0,v0,u1,v1,u2,v2,u3,v3,...)
  local p={...};local b=#v
  v[b+1]={p[1],p[2],p[3],u0,v0,sh};v[b+2]={p[4],p[5],p[6],u1,v1,sh}
  v[b+3]={p[7],p[8],p[9],u2,v2,sh};v[b+4]={p[10],p[11],p[12],u3,v3,sh}
  for _,k in ipairs({1,2,3,1,3,4})do idx[#idx+1]=b+k end
  Budget.tick()
 end
 local open={}
 for y=0,h-1 do
  local now={};local x=0
  while x<w do
   local t=top[y*w+x+1]
   if not t then x=x+1 else
    local x1=x+1
    while x1<w and x1-x<M.RUN and x1%M.RUN~=0 and top[y*w+x1+1]==t do x1=x1+1 end
    local k=x..':'..x1..':'..t;local q=open[k]
    if q and y-q[2]<M.RUN then q[4]=y+1 else q={x,y,x1,y+1,t};now[#now+1]=q end
    now[k]=q;x=x1
   end
  end
  for k,q in pairs(open)do if type(k)=='string' and now[k]~=q then
   quad(FACE[3],q[1]/w,q[2]/h,q[3]/w,q[2]/h,q[3]/w,q[4]/h,q[1]/w,q[4]/h,q[1]*16,q[5],q[2]*16,q[3]*16,q[5],q[2]*16,q[3]*16,q[5],q[4]*16,q[1]*16,q[5],q[4]*16)
  end end
  open=now
 end
 for k,q in pairs(open)do if type(k)=='string' then
  quad(FACE[3],q[1]/w,q[2]/h,q[3]/w,q[2]/h,q[3]/w,q[4]/h,q[1]/w,q[4]/h,q[1]*16,q[5],q[2]*16,q[3]*16,q[5],q[2]*16,q[3]*16,q[5],q[4]*16,q[1]*16,q[5],q[4]*16)
 end end
 local function at(x,y)if x<0 or y<0 or x>=w or y>=h then return false end return top[y*w+x+1]end
 -- one row (dy) or column (dx) of sides; `a` runs along the edge
 local function sides(dx,dy,shade)
  local n,m=dx==0 and w or h,dx==0 and h or w
  for b=0,m-1 do
   local a=0
   while a<n do
    local function look(i)
     local x,y=dx==0 and i or b,dx==0 and b or i
     local t=at(x,y);if not t then return end
     local o=at(x+dx,y+dy) or sea
     if o>=t then return end
     return t,o,ground[y*w+x+1],trees[y*w+x+1]
    end
    local t,o,g,wood=look(a)
    if not t then a=a+1 else
     local e=a+1
     while e<n and e-a<M.RUN do local t2,o2,g2,wood2=look(e);if t2~=t or o2~=o or g2~=g or wood2~=wood then break end;e=e+1 end
     local c=b+.5
     local s=(dx+dy>0 and b+1 or b)*16
     local function wall(hi,lo,sh,stone)
      if hi<=lo then return end
      local u0,u1,v0,v1=a/w,e/w,c/h,c/h
      if dx~=0 then u0,u1,v0,v1=c/w,c/w,a/h,e/h end
      if stone then local p=stone==leaf and style.shadow or {.4,.4};u0=(stone%w+p[1])/w;v0=(floor(stone/w)+p[2])/h;u1,v1=u0,v0 end
      if dx==0 then quad(sh,u0,v0,u1,v1,u1,v1,u0,v0,a*16,hi,s,e*16,hi,s,e*16,lo,s,a*16,lo,s)
      else quad(sh,u0,v0,u1,v1,u1,v1,u0,v0,s,hi,a*16,s,hi,e*16,s,lo,e*16,s,lo,a*16)end
     end
     local foot=face and max(o,min(g,t)) or o
     wall(t,foot,shade,wood and leaf)
     while foot>o do
      local course=floor((foot-.01)/16);local lo=max(o,course*16)
      wall(foot,lo,shade*(course%2==0 and 1 or .88),face);foot=lo
     end
     a=e
    end
   end
  end
 end
 local C=M.CROWN
 for y0=0,h-1,C.cells do for x0=0,w-1,C.cells do
  local ax,ay,bx,by,g
  for y=y0,min(h,y0+C.cells)-1 do for x=x0,min(w,x0+C.cells)-1 do local i=y*w+x+1
   if trees[i] and top[i] then ax,ay=min(ax or x,x),min(ay or y,y);bx,by=max(bx or x,x+1),max(by or y,y+1);g=max(g or top[i],top[i])end
  end end
  if g then
   local X0,Z0,X1,Z1=ax*16+C.inset,ay*16+C.inset,bx*16-C.inset,by*16-C.inset
   local hi=g+C.up*(.6+.5*((x0*7+y0*13+floor(x0/2)*floor(y0/2)*5)%11/10))
   local u0,v0,u1,v1=(ax+.1)/w,(ay+.1)/h,(bx-.1)/w,(by-.1)/h
   quad(FACE[3],u0,v0,u1,v0,u1,v1,u0,v1,X0,hi,Z0,X1,hi,Z0,X1,hi,Z1,X0,hi,Z1)
   quad(FACE[5],u0,v0,u1,v0,u1,v1,u0,v1,X0,hi,Z1,X1,hi,Z1,X1,g,Z1,X0,g,Z1)
   quad(FACE[6],u0,v0,u1,v0,u1,v1,u0,v1,X0,hi,Z0,X1,hi,Z0,X1,g,Z0,X0,g,Z0)
   quad(FACE[1],u0,v0,u1,v0,u1,v1,u0,v1,X1,hi,Z0,X1,hi,Z1,X1,g,Z1,X1,g,Z0)
   quad(FACE[2],u0,v0,u1,v0,u1,v1,u0,v1,X0,hi,Z0,X0,hi,Z1,X0,g,Z1,X0,g,Z0)
  end
 end end
 sides(1,0,FACE[1]);sides(-1,0,FACE[2]);sides(0,1,FACE[5]);sides(0,-1,FACE[6])
 return v,idx
end
-- The tiles of a map, each brought back to DOTS x DOTS points; and the darkest point of the cell `leaf`, for the shadow under the crowns
local function paint(L,ts,leaf)
 local D=M.DOTS;local step=16/D
 local under,over=ts.imageData,ts.overImageData
 local tiles={}
 local function dots(mid)
  local t=tiles[mid];if t then return t end
  local slot=ts.midToSlot[mid] or ts.midToSlot[0] or 0
  local ox,oy=slot%ts.cols*16,floor(slot/ts.cols)*16
  t={}
  for j=0,D-1 do for i=0,D-1 do
   local r,g,b=0,0,0
   for y=j*step,j*step+step-1 do for x=i*step,i*step+step-1 do
    local pr,pg,pb,pa
    if over then pr,pg,pb,pa=over:getPixel(ox+x,oy+y)end
    if not pa or pa<.5 then pr,pg,pb=under:getPixel(ox+x,oy+y)end
    r,g,b=r+pr,g+pg,b+pb
   end end
   local n=step*step;t[#t+1]={r/n,g/n,b/n}
  end end
  tiles[mid]=t;Budget.check()
  return t
 end
 local w,h=L.width,L.height
 local data=love.image.newImageData(w*D,h*D)
 for y=0,h-1 do for x=0,w-1 do
  local t=dots(L:midAt(x,y) or 0)
  for k=0,D*D-1 do local c=t[k+1];data:setPixel(x*D+k%D,y*D+floor(k/D),c[1],c[2],c[3],1)end
  Budget.tick()
 end end
 local image=love.graphics.newImage(data,{mipmaps=true})
 image:setFilter('linear','nearest');image:setWrap('clamp','clamp')
 data:release()
 local shadow
 if leaf then
  local least=9
  for k,c in ipairs(dots(L:midAt(leaf%w,floor(leaf/w)) or 0))do local l=c[1]+c[2]+c[3];if l<least then least,shadow=l,{((k-1)%D+.5)/D,(floor((k-1)/D)+.5)/D}end end
 end
 return image,shadow
end

local bodies={}  -- layout -> {mesh,image,sea} or {none=true}
local job
local function make(it,ts)
 local L=it.def.midLayout
 local field=Elevation.field(it.def)
 if not field then return {none=true}end
 local top,ground,style,sea=M.grid(field,L)
 local image;image,style.shadow=paint(L,ts,style.leaf)
 local v,i=M.geometry(top,ground,style,field.width,field.height,sea or 0)
 if #v==0 then image:release();return {none=true}end
 return {mesh=Voxel3D.newMesh(v,i),image=image,sea=sea or 0}
end
-- One slice of work for the maps in `list` (nearest first). True while there is work.
function M.work(game,list,seconds)
 local Tiles=require('src.core.game3.tileset_native')
 local Map=require('src.core.game3.map')
 if not job then
  local attached=false -- one layout per frame
  for _,it in ipairs(list or {})do
   if it.def.midLayout or it.failed then elseif attached then return true
   else attached=true;pcall(Map.ensureMidLayout,game,it.id,it.def);it.failed=not it.def.midLayout end
   local L=it.def.midLayout
   if L and not bodies[L] then
    local ts=Tiles._pairs[L.pair]
    if Map.pinnedPairs then Map.pinnedPairs[L.pair]=love.timer.getTime()end
    if not (ts and ts.imageData) then
     it.asked=(it.asked or 0)+1
     if it.asked>600 then bodies[L]={none=true} else pcall(Tiles.prefetch,L.pair,1)end
     return true
    end
    job={L=L,co=coroutine.create(function()return make(it,ts)end)}
    break
   end
  end
 end
 if not job then return false end
 Budget.begin(job.co,seconds or M.SLICE)
 local ok,body=coroutine.resume(job.co)
 Budget.finish()
 if not ok or coroutine.status(job.co)=='dead' then
  if not ok then print('[EM farland] '..tostring(body))end
  bodies[job.L]=ok and body or {none=true};job=nil
 end
 return true
end
function M.of(def)local b=def and def.midLayout and bodies[def.midLayout];return b and b.mesh and b or nil end

-- The maps round the streamed rectangle (cells, last one included), nearest first; `base` = the height of the sea in this scene
function M.near(maps,id,x0,z0,x1,z1,base)
 local G=V.require('Gen3FlyGround')
 local origins=G.origins(maps);local o=origins[id];if not o or o.overlay then return end
 local out={}
 for mapId,e in pairs(origins)do
  local L=e.def and e.def.midLayout
  local w,h=e.w or L and L.width or e.def and e.def.width or 0,e.h or L and L.height or e.def and e.def.height or 0
  if not e.overlay and e.def and w>0 and tonumber(e.def.mapType)~=5 then
   local x,z=e.ox-o.ox,e.oy-o.oy
   local dx,dz=max(x0-(x+w),x-x1-1,0),max(z0-(z+h),z-z1-1,0)
   local inside=x>=x0 and z>=z0 and x+w<=x1+1 and z+h<=z1+1
   if not inside and max(dx,dz)<M.REACH then out[#out+1]={id=mapId,def=e.def,x=x,z=z,w=w,h=h,far=dx+dz,base=base or 0}end
  end
 end
 table.sort(out,function(a,b)if a.far~=b.far then return a.far<b.far end return a.id<b.id end)
 return out
end
-- fog: the haze of the scene; hole: the streamed rectangle in units, where the real cells stand
function M.draw(list,fog,hole)
 local old,detail=Voxel3D.fog,Voxel3D.surfaceDetail
 local f={};for k,v in pairs(fog)do f[k]=v end;f.hole=hole
 Voxel3D.surfaceDetail=false;Voxel3D.glassMaskNow(nil);Voxel3D.setFog(f)
 for _,it in ipairs(list)do
  local b=M.of(it.def)
  if b then Voxel3D.draw(b.mesh,b.image,Mat4.translate(it.x*16,it.base-b.sea+M.LIFT,it.z*16))end
 end
 Voxel3D.surfaceDetail=detail;Voxel3D.setFog(old)
end
function M.release()
 job=nil
 for _,b in pairs(bodies)do if b.mesh then pcall(b.mesh.release,b.mesh);pcall(b.image.release,b.image)end end
 bodies={}
end
return M
