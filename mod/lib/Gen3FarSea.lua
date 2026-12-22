-- What lies past the streamed cells beside open sea: a few flat quads at the height of the sea on the rim, sea, wood or rock as the world fill has it
local V=...
local Budget=V.require('BuildBudget')
local M={}
M.RINGS={{32,2},{256,8},{1024,32}} -- cells past the streamed rectangle, and how closely each ring follows the coast
M.REACH=1024
M.OCEAN=6 -- map type of the sea routes
local floor,min,max=math.floor,math.min,math.max
local function sizeOf(e)
 local L=e.def and e.def.midLayout
 return e.w or L and L.width or e.def and e.def.width or 0,e.h or L and L.height or e.def and e.def.height or 0
end
-- The height, tileset and share of the sea on the rim of the streamed rectangle
local function rim(cells,x0,z0,x1,z1)
 local count,best={},nil
 local function look(x,z)
  local c=cells[x..':'..z]
  if c and c.shape and c.shape.kind=='water' and c.primary=='general' then
   local k=c.base or 0;local e=count[k]
   if not e then e={n=0,base=k,pair=c.pair};count[k]=e end
   e.n=e.n+1
   if not best or e.n>best.n or e.n==best.n and k<best.base then best=e end
  end
 end
 for x=x0,x1 do look(x,z0);look(x,z1)end
 for z=z0+1,z1-1 do look(x0,z);look(x1,z)end
 return best
end
-- An island that no road joins (Battle Frontier) with open sea on its four sides: from the sea routes the game shows no land there
local function lone(F,G,id,x,z,w,h)
 if not (F.place and F.place[id]) then return false end
 for _,p in ipairs({{x-1,z+floor(h/2)},{x+w,z+floor(h/2)},{x+floor(w/2),z-1},{x+floor(w/2),z+h}})do
  local _,mid=G.fillAt(F,p[1],p[2]);if mid~=nil and mid~=G.SEA_MID then return false end
 end
 return true
end
-- quads {x0,z0,x1,z1,kind} in scene cells of all that lies outside x0..x1,z0..z1 (cells, last one included)
function M.rects(maps,id,x0,z0,x1,z1)
 local G=V.require('Gen3FlyGround');local F=G.fill();if not F then return end
 local origins=G.origins(maps);local o=origins[id];if not o or o.overlay then return end
 x1,z1=x1+1,z1+1
 local X0,Z0,X1,Z1=x0-M.REACH,z0-M.REACH,x1+M.REACH,z1+M.REACH
 local lands={}
 for mapId,e in pairs(origins)do
  if not e.overlay then
   local w,h=sizeOf(e);local x,z=e.ox-o.ox,e.oy-o.oy
   if x<X1 and z<Z1 and x+w>X0 and z+h>Z0 then
    lands[#lands+1]={x,z,x+w,z+h,sea=e.def and tonumber(e.def.mapType)==M.OCEAN or lone(F,G,mapId,e.ox,e.oy,w,h)}
   end
  end
 end
 local function kind(x,z)
  for _,l in ipairs(lands)do if x>=l[1] and z>=l[2] and x<l[3] and z<l[4] then return l.sea and 'sea' or 'wood' end end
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
 return out
end
-- {pair,y,verts,index,fog}: fog = the rectangle the picture fades to, wider only on the sides where the sea runs on
function M.build(cells,maps,id,x0,z0,x1,z1,uvFor)
 local s=rim(cells,x0,z0,x1,z1);if not s then return end
 local tile={sea=uvFor(s.pair,0x170),wood=uvFor(s.pair,0x001),rock=uvFor(s.pair,0x071)};if not tile.sea then return end
 local rects=M.rects(maps,id,x0,z0,x1,z1);if not rects then return end
 local v,i={},{};local y=s.base+.05
 local side={0,0,0,0} -- the cells of open sea along west, north, east and south
 for _,r in ipairs(rects)do
  local b=#v
  local uv=tile[r[5]] or tile.sea;local light=r[5]=='wood' and .7 or 1
  local u=uv[1][1]+(uv[2][1]-uv[1][1])*.25;local t=uv[1][2]+(uv[3][2]-uv[1][2])*.25 -- one flat colour
  for n,c in ipairs({{1,2},{3,2},{3,4},{1,4}})do v[b+n]={r[c[1]]*16,y,r[c[2]]*16,u,t,light}end
  for _,k in ipairs({1,2,3,1,3,4})do i[#i+1]=b+k end
  if r[5]=='sea' then
  local dz=max(0,min(r[4],z1+1)-max(r[2],z0));local dx=max(0,min(r[3],x1+1)-max(r[1],x0))
  if r[3]==x0 then side[1]=side[1]+dz end
  if r[4]==z0 then side[2]=side[2]+dx end
  if r[1]==x1+1 then side[3]=side[3]+dz end
  if r[2]==z1+1 then side[4]=side[4]+dx end
  end
 end
 if side[1]+side[2]+side[3]+side[4]==0 then return end
 local far=M.REACH
 local fog={x0*16,z0*16,(x1+1)*16,(z1+1)*16}
 if side[1]>0 then fog[1]=fog[1]-far*16 end
 if side[2]>0 then fog[2]=fog[2]-far*16 end
 if side[3]>0 then fog[3]=fog[3]+far*16 end
 if side[4]>0 then fog[4]=fog[4]+far*16 end
 return {pair=s.pair,height=y,v=v,i=i,fog=fog,quads=#rects}
end
return M
