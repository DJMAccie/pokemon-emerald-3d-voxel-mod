-- Gen3CamClear
local M={}
M.CELL=8 -- grid size, world units
M.MIN_TOP=8
M.CLEAR=2 -- the eye keeps this far over a top
M.BACK=8
M.STEP=4 -- sampling step along the arm
local CELL,OFF,STRIDE=M.CELL,4096,8192
local floor,ceil=math.floor,math.ceil
local function key(i,j)return (i+OFF)*STRIDE+(j+OFF)end
function M.new()return {top={},crown={},round={},canopy={},under={},n=0}end
local function mark(g,x0,x1,z0,z1,y,crown)
 local i0,i1,j0,j1=floor(x0/CELL),ceil(x1/CELL)-1,floor(z0/CELL),ceil(z1/CELL)-1
 if i1<i0 then i1=i0 end
 if j1<j0 then j1=j0 end
 local top=crown=='round' and g.round or crown and g.crown or g.top
 for i=i0,i1 do for j=j0,j1 do
  local k=key(i,j);local t=top[k]
  if not t then g.n=g.n+1;top[k]=y elseif y>t then top[k]=y end
 end end
end
M.mark=mark
-- `round` lists vertex ranges of round rocks. A round rock is not a wall: it is narrow, the player
-- passes close by it, and a sea full of them would send the camera up and down. See M.rise.
-- `canopy` lists vertex ranges of roofs on posts (a gate, a market awning). The player walks under or
-- beside one: the grid keeps its top and its underside, and M.rise lets the line pass below it.
local function markCanopy(g,x0,x1,z0,z1,top,under)
 local i0,i1,j0,j1=floor(x0/CELL),ceil(x1/CELL)-1,floor(z0/CELL),ceil(z1/CELL)-1
 if i1<i0 then i1=i0 end
 if j1<j0 then j1=j0 end
 for i=i0,i1 do for j=j0,j1 do
  local k=key(i,j)
  if not g.canopy[k] or top>g.canopy[k] then g.canopy[k]=top end
  if not g.under[k] or under<g.under[k] then g.under[k]=under end
 end end
 g.n=g.n+1
end
function M.addQuads(g,v,idx,skip,tick,round,canopy)
 local skipAt,roundAt,canopyAt
 if canopy and #canopy>0 then
  canopyAt={};for _,r in ipairs(canopy)do for n=r[3],r[4]do canopyAt[n]=true end end
 end
 if skip and #skip>0 then
  skipAt={};for _,r in ipairs(skip)do for n=r[3],r[4]do skipAt[n]=true end end
 end
 if round and #round>0 then
  roundAt={};for _,r in ipairs(round)do for n=r[3],r[4]do roundAt[n]=true end end
 end
 for k=1,#idx,6 do
  local ia,ib,ic,id=idx[k],idx[k+1],idx[k+2],idx[k+5]
  if not (skipAt and skipAt[ia]) then
   local a,b,c,d=v[ia],v[ib],v[ic],v[id]
   if a and b and c and d then
    local y=(a[2]+b[2]+c[2]+d[2])*.25
    if y>=M.MIN_TOP or a[2]>=M.MIN_TOP or b[2]>=M.MIN_TOP or c[2]>=M.MIN_TOP or d[2]>=M.MIN_TOP then
     local x0=math.min(a[1],b[1],c[1],d[1]);local x1=math.max(a[1],b[1],c[1],d[1])
     local z0=math.min(a[3],b[3],c[3],d[3]);local z1=math.max(a[3],b[3],c[3],d[3])
     if x1-x0>.01 and z1-z0>.01 then
      if canopyAt and canopyAt[ia] then markCanopy(g,x0,x1,z0,z1,math.max(a[2],b[2],c[2],d[2]),math.min(a[2],b[2],c[2],d[2]))
      else mark(g,x0,x1,z0,z1,y,roundAt and roundAt[ia] and 'round') end
     end
    end
   end
  end
  if tick and k%3000==1 then tick()end
 end
end
function M.addModel(g,quads,ox,oy,oz,tick)
 if type(quads)~='table' then return end
 for i=1,#quads,10 do
  if quads[i]==3 then
   local y=oy+quads[i+3]
   if y>=M.MIN_TOP then mark(g,ox+quads[i+1],ox+quads[i+2],oz+quads[i+5],oz+quads[i+6],y)end
  end
  if tick and i%3000==1 then tick()end
 end
end
-- A crown is round: its full height counts only over the middle
M.CROWN=.3
function M.addTrees(g,groups,tick)
 for _,group in pairs(groups)do
  local c=group.card;local r,h=c.w*M.CROWN,c.h-(c.bottom or 0)
  for _,p in ipairs(group.positions)do mark(g,p[1]-r,p[1]+r,p[3]-r,p[3]+r,p[2]+h,true)end
  if tick then tick()end
 end
end
function M.topAt(g,x,z)
 return g.top[key(floor(x/CELL),floor(z/CELL))] or 0
end
local function crownAt(g,x,z)
 return g.crown[key(floor(x/CELL),floor(z/CELL))] or 0
end
local function roundAt(g,x,z)
 return g.round[key(floor(x/CELL),floor(z/CELL))] or 0
end
function M.arm(g,cx,cz,dx,dz,ey,dist)
 if not g or g.n==0 or dist<=0 then return dist end
 local need=ey-M.CLEAR
 local t=0
 while t<=dist do
  if M.topAt(g,cx-dx*t,cz-dz*t)>need then
   return math.max(0,t-M.BACK)
  end
  t=t+M.STEP
 end
 if M.topAt(g,cx-dx*dist,cz-dz*dist)>need then return math.max(0,dist-M.BACK)end
 return dist
end
-- Eye height that sees the target point (tx,ty,tz) from (ex,ez) over every top between them, never
-- below `ey`, never above `cap`. Tops within M.NEAR_SKIP of the target are the player's own tile.
-- A sloped roof marks its mean height, so the line keeps M.SLACK over every top.
M.NEAR_SKIP=6
M.SLACK=8
M.LOW=10 -- a top this far over the target (a ledge, a rail, a low fence) still leaves the head in view
M.HEAD=14 -- over a crown only the head has to show, or the camera bobs all through a forest
-- Over a round rock only the head has to show too, and the eye goes at most this far up: right behind a
-- tall rock the player stays hidden even from straight above, so a bird's-eye view gains nothing.
M.ROUND_RISE=64
-- A canopy between the lens and the player. The line to the head may pass under it (a gate roof over
-- the path) or over it (a low awning in front). Only a line that cuts through it sends the eye up, and
-- then as for a round rock: until the head shows, at most M.ROUND_RISE.
local function overCanopies(g,tx,ty,tz,vx,vz,L,e,ey)
 local hy=ty+M.HEAD
 for _=1,3 do
  local want=e
  local t=M.NEAR_SKIP
  while t<L do
   local u=t/L
   local k=key(floor((tx+vx*u)/CELL),floor((tz+vz*u)/CELL))
   local top=g.canopy[k]
   if top then
    local h=hy+(e-hy)*u
    if h<top and h>g.under[k]-M.CLEAR then want=math.max(want,math.min(hy+(top-hy)/u,ey+M.ROUND_RISE))end
   end
   t=t+M.STEP
  end
  if want<=e then break end
  e=want
 end
 return e
end
function M.rise(g,ex,ez,tx,ty,tz,ey,cap)
 if not g or g.n==0 then return ey end
 local vx,vz=ex-tx,ez-tz
 local L=math.sqrt(vx*vx+vz*vz)
 if L<1 then return ey end
 local need=ey
 local t=M.NEAR_SKIP
 while t<L do
  local u=t/L
  local x,z=tx+vx*u,tz+vz*u
  local top,crown=M.topAt(g,x,z),crownAt(g,x,z)
  if top>ty+M.LOW then need=math.max(need,ty+(top+M.SLACK-ty)/u)end
  if crown>ty+M.HEAD then need=math.max(need,ty+M.HEAD+(crown-ty-M.HEAD)/u)end
  local round=roundAt(g,x,z)
  if round>ty+M.HEAD then need=math.max(need,math.min(ty+M.HEAD+(round-ty-M.HEAD)/u,ey+M.ROUND_RISE))end
  t=t+M.STEP
 end
 need=math.max(need,math.max(M.topAt(g,ex,ez),crownAt(g,ex,ez),roundAt(g,ex,ez))+M.CLEAR)
 if next(g.canopy) then
  need=overCanopies(g,tx,ty,tz,vx,vz,L,need,ey)
  -- The lens itself stays under a canopy's underside or goes over its top, never inside the roof.
  local k=key(floor(ex/CELL),floor(ez/CELL))
  if g.canopy[k] and need>g.under[k]-M.CLEAR then need=math.max(need,g.canopy[k]+M.CLEAR)end
 end
 return math.min(need,cap or need)
end
-- The fixed cameras look north from `angle` (from straight down). In a cave the rock south of the player
-- can hide them: the angle that sees the feet over every top within `reach`, at least `least`.
function M.tilt(g,x,z,feet,angle,least,reach)
 if not g or g.n==0 then return angle end
 local slope=1/math.tan(math.max(.01,angle))
 for t=M.NEAR_SKIP+M.BACK,reach,M.STEP do
  local top=M.topAt(g,x,z+t)
  if top>feet+M.LOW then slope=math.max(slope,(top+M.CLEAR-feet)/t)end
 end
 return math.max(math.min(angle,least),math.atan(1/slope))
end
-- The rise above the normal eye: goes up fast (`up` per second), comes down slowly (`down`).
function M.lift(state,want,dt,up,down,key)
 if state.key~=key or not state.y then state.key=key;state.y=want;return want end
 if want>state.y then state.y=math.min(want,state.y+up*(dt or 0))
 else state.y=math.max(want,state.y-down*(dt or 0))end
 return state.y
end
-- Shorter arm applies at once (never inside a wall); longer grows back at `rate`.
function M.ease(state,want,dt,rate,key)
 if state.key~=key or not state.arm then state.key=key;state.arm=want;return want end
 if want<state.arm then state.arm=want else state.arm=math.min(want,state.arm+(rate or 90)*(dt or 0))end
 return state.arm
end
return M
