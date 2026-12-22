-- What lies past the streamed cells beside open sea: flat quads at the height of the sea on the rim. Land that runs on from the streamed cells
-- is a low bank of wood or rock; land that does not touch them (another island, a far coast) is sea, as the border of the map has it.
local V=...
local Budget=V.require('BuildBudget')
local Collision=require('src.core.game3.collision')
local M={}
M.RINGS={{32,2},{256,8},{1024,32}} -- cells past the streamed rectangle, and how closely each ring follows the coast
M.REACH=1024
M.OCEAN=6 -- map type of the sea routes
local floor,min,max=math.floor,math.min,math.max
local function sizeOf(e)
 local L=e.def and e.def.midLayout
 return e.w or L and L.width or e.def and e.def.width or 0,e.h or L and L.height or e.def and e.def.height or 0
end
-- The lowest sea on the rim of the streamed rectangle (a higher far sea leaves a slit of sky above a lower one)
local function rim(cells,x0,z0,x1,z1)
 local count,total,best={},0,nil
 local function look(x,z)
  local c=cells[x..':'..z]
  if c and c.shape and c.shape.kind=='water' and c.primary=='general' then
   local k=c.base or 0;local e=count[k]
   if not e then e={n=0,base=k,pair=c.pair};count[k]=e end
   e.n,total=e.n+1,total+1
  end
 end
 for x=x0,x1 do look(x,z0);look(x,z1)end
 for z=z0+1,z1-1 do look(x0,z);look(x1,z)end
 for _,e in pairs(count)do if e.n*20>=total and (not best or e.base<best.base) then best=e end end
 return best
end
-- Land that no chain of land joins to land on the rim of the streamed rectangle becomes sea
local function joined(rects,cells,x0,z0,x1,z1)
 local function rimLand(b)
  local n=0
  local function look(x,z)local c=cells[x..':'..z];n=n+(c and c.shape and c.shape.kind~='water' and 1 or -1)end
  local x=b[3]==x0 and x0 or b[1]==x1 and x1-1
  if x then for z=max(b[2],z0),min(b[4],z1)-1 do look(x,z)end end
  local z=b[4]==z0 and z0 or b[2]==z1 and z1-1
  if z then for i=max(b[1],x0),min(b[3],x1)-1 do look(i,z)end end
  return n>0
 end
 local on,todo={},{}
 for _,b in ipairs(rects)do if b[5]~='sea' and rimLand(b) then on[b]=true;todo[#todo+1]=b end end
 while #todo>0 do
  local a=table.remove(todo)
  for _,b in ipairs(rects)do
   if b[5]~='sea' and not on[b] and a[1]<=b[3] and b[1]<=a[3] and a[2]<=b[4] and b[2]<=a[4] then on[b]=true;todo[#todo+1]=b end
  end
  Budget.tick()
 end
 for _,b in ipairs(rects)do if not on[b] then b[5]='sea' end end
end
-- quads {x0,z0,x1,z1,kind} in scene cells of all that lies outside x0..x1,z0..z1 (cells, last one included)
function M.rects(cells,maps,id,x0,z0,x1,z1,covered)
 local G=V.require('Gen3FlyGround');local F=G.fill();if not F then return end
 local origins=G.origins(maps);local o=origins[id];if not o or o.overlay then return end
 x1,z1=x1+1,z1+1
 local X0,Z0,X1,Z1=x0-M.REACH,z0-M.REACH,x1+M.REACH,z1+M.REACH
 local lands={}
 for mapId,e in pairs(origins)do
  if not e.overlay then
   local w,h=sizeOf(e);local x,z=e.ox-o.ox,e.oy-o.oy
   if x<X1 and z<Z1 and x+w>X0 and z+h>Z0 then
    lands[#lands+1]={x,z,x+w,z+h,sea=e.def and tonumber(e.def.mapType)==M.OCEAN,def=e.def,own=covered and covered[mapId]}
   end
  end
 end
 local function kind(x,z)
  for _,l in ipairs(lands)do if x>=l[1] and z>=l[2] and x<l[3] and z<l[4] then
   return (l.sea or Collision.isSurfable(Collision.behaviorOn(l.def,x-l[1],z-l[2]))) and 'sea' or l.own and 'map' or 'wood'
  end end
  local _,mid=G.fillAt(F,o.ox+x,o.oy+z)
  return (mid==nil or mid==G.SEA_MID) and 'sea' or mid==0x071 and 'rock' or 'wood'
 end
 local function block(x,z,x2,z2) -- a block is sea only when all its corners are
  local k=kind(x,z)
  if k=='sea' then k=kind(x2-1,z2-1)end
  if k=='sea' then k=kind(x2-1,z)end
  if k=='sea' then k=kind(x,z2-1)end
  return k
 end
 local out={}
 local function fill(ax,az,bx,bz,step)
  if bx<=ax or bz<=az then return end
  local open={}
  for z=az,bz-1,step do
   local z2=min(bz,z+step);local now={};local from,what=ax,nil
   local function close(x)
    local k=from..':'..x..what;local q=open[k]
    if q then q[4]=z2 else q={from,z,x,z2,what};out[#out+1]=q end
    now[k]=q
   end
   for x=ax,bx-1,step do
    Budget.tick()
    local k=block(x,z,min(bx,x+step),z2)
    if what and k~=what then close(x);from=x end
    what=k
   end
   close(bx)
   open=now
  end
 end
 local function ring(ax,az,bx,bz,Ax,Az,Bx,Bz,step)
  fill(Ax,Az,Bx,az,step);fill(Ax,bz,Bx,Bz,step);fill(Ax,az,ax,bz,step);fill(bx,az,Bx,bz,step)
 end
 local a=0
 for _,g in ipairs(M.RINGS)do local b=g[1]
  ring(x0-a,z0-a,x1+a,z1+a,x0-b,z0-b,x1+b,z1+b,g[2]);a=b
 end
 joined(out,cells,x0,z0,x1,z1)
 return out
end
-- {pair,height,sea and land as {v,i},fog}: fog = the rectangle the picture fades to, wider only on the sides where the sea runs on
M.BANK={wood=22,rock=16} -- the far land of the border stands this far above the sea
M.CROWNS={up=20,inset=5,edge=2,near=12,far=72} -- a wood: a crown on every 2 x 2 cells along its edges and close to the window
function M.build(cells,maps,id,x0,z0,x1,z1,uvFor,near)
 local s=rim(cells,x0,z0,x1,z1);if not s then return end
 local tile={sea=uvFor(s.pair,0x170),wood=uvFor(s.pair,0x1D4) or uvFor(s.pair,0x001),rock=uvFor(s.pair,0x071)};if not tile.sea then return end
 local list=near and near(s.base);local covered={};for _,m in ipairs(list or {})do covered[m.id]=true end
 local rects=M.rects(cells,maps,id,x0,z0,x1,z1,covered);if not rects then return end
 local sea,land={v={},i={}},{v={},i={}};local y=s.base+.05
 local side={0,0,0,0} -- the cells of open sea along west, north, east and south
 local function quad(m,uv,light,...)
  local b=#m.v
  local u=uv[1][1]+(uv[2][1]-uv[1][1])*.25;local t=uv[1][2]+(uv[3][2]-uv[1][2])*.25 -- one flat colour
  for n,p in ipairs({...})do m.v[b+n]={p[1]*16,p[2],p[3]*16,u,t,light}end
  for _,k in ipairs({1,2,3,1,3,4})do m.i[#m.i+1]=b+k end
 end
 for _,r in ipairs(rects)do
  local ax,az,bx,bz=r[1],r[2],r[3],r[4]
  if r[5]=='sea' or r[5]=='map' then -- the land of a map stands on this sea as its own body (Gen3FarLand)
   quad(sea,tile.sea,1,{ax,y,az},{bx,y,az},{bx,y,bz},{ax,y,bz})
   local open=r[5]=='sea' and 1 or 0
   local dz=open*max(0,min(bz,z1+1)-max(az,z0));local dx=open*max(0,min(bx,x1+1)-max(ax,x0))
   if bx==x0 then side[1]=side[1]+dz end
   if bz==z0 then side[2]=side[2]+dx end
   if ax==x1+1 then side[3]=side[3]+dz end
   if az==z1+1 then side[4]=side[4]+dx end
  else
   local uv=tile[r[5]] or tile.sea;local h,l=y+(M.BANK[r[5]] or 16),r[5]=='wood' and .8 or 1
   quad(land,uv,l,{ax,h,az},{bx,h,az},{bx,h,bz},{ax,h,bz})
   for n,p in ipairs({{ax,bz,bx,bz},{bx,az,ax,az},{ax,az,ax,bz},{bx,bz,bx,az}})do
    quad(land,uv,l*(n<3 and .6 or .7),{p[1],h,p[2]},{p[3],h,p[4]},{p[3],y,p[4]},{p[1],y,p[2]})
   end
   if r[5]=='wood' then
    local C=M.CROWNS;local n=C.inset/16
    for cz=max(az,z0-C.far),min(bz,z1+1+C.far)-2,2 do for cx=max(ax,x0-C.far),min(bx,x1+1+C.far)-2,2 do
     local edge=min(cx-ax,bx-cx-2,cz-az,bz-cz-2)<C.edge
     if edge or max(x0-cx-2,cx-x1-1,z0-cz-2,cz-z1-1)<C.near then
      local a,b,c,d=cx+n,cz+n,cx+2-n,cz+2-n
      local e=(cx*7+cz*13+floor(cx/2)*floor(cz/2)*5)%11/10 -- no two trees alike: height and light
      local t=h+C.up*(.55+.6*e);local g=.78+.5*((e*7+.3)%1)
      quad(land,uv,1.15*g,{a,t,b},{c,t,b},{c,t,d},{a,t,d})
      quad(land,uv,.95*g,{a,t,d},{c,t,d},{c,h,d},{a,h,d});quad(land,uv,.8*g,{c,t,b},{a,t,b},{a,h,b},{c,h,b})
      quad(land,uv,.87*g,{a,t,b},{a,t,d},{a,h,d},{a,h,b});quad(land,uv,.9*g,{c,t,d},{c,t,b},{c,h,b},{c,h,d})
     end
    end end
   end
  end
 end
 if side[1]+side[2]+side[3]+side[4]==0 then return end
 local far=M.REACH
 local fog={x0*16,z0*16,(x1+1)*16,(z1+1)*16}
 if side[1]>0 then fog[1]=fog[1]-far*16 end
 if side[2]>0 then fog[2]=fog[2]-far*16 end
 if side[3]>0 then fog[3]=fog[3]+far*16 end
 if side[4]>0 then fog[4]=fog[4]+far*16 end
 return {pair=s.pair,height=y,sea=sea,land=#land.i>0 and land or nil,fog=fog,quads=#rects,maps=list}
end
return M
