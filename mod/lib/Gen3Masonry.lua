-- The brick walls of the Sky Pillar rooms: straight, two courses high, the art drawn once over the whole front.
-- A door is a real opening in the wall: frame and lintel stay in the front, behind it a dark recess (with steps when it leads up).
local M={}
local PAIR='general__pacifidlog'
local UPPER={[0x227]=1,[0x23B]=1,[0x23C]=1,[0x23D]=1,[0x26D]=1,[0x26E]=1}
local LOWER={[0x22F]=1,[0x243]=1,[0x245]=1,[0x26A]=1,[0x26B]=1}
local DOOR={[0x244]='up',[0x24C]='level'}
local FLIGHT={[0x29D]=1,[0x29E]=1}
local EDGE,OUTER,SKY=0x25B,0x2A2,0x2C1 -- a tower top in the open sky: light rim on the south edge, plain wall below it, sky picture round it
local DROP=20*16 -- the outer wall goes down out of sight
local LINTEL,BRICK,BRICKLOW=0x23C,0x227,0x22F
local OPEN=11     -- art row where the opening starts below the lintel
local TALL=32
local function at(cells,x,y)return cells[x..':'..y] end
local function part(c) -- 'upper','lower','door' or nil
 if c.pair~=PAIR then return end
 return UPPER[c.mid] and 'upper' or LOWER[c.mid] and 'lower' or DOOR[c.mid] and 'door'
end
-- the floor in front of the wall
local function foot(cells,c,p)
 local s=at(cells,c.cx,c.cy+(p=='upper' and 2 or 1))
 return s and not part(s) and s.base
end
local function top(cells,c,p) -- the height of the wall top above this cell
 if p~='door' then return c.base end
 local u=at(cells,c.cx,c.cy-1)
 return u and part(u)=='upper' and u.base
end
-- A tower top: the rim row keeps its rim, the outer wall hangs down from all outer edges, its picture and the sky picture hold no ground.
local function tower(cells)
 local rim=false
 for _,c in pairs(cells)do if c.pair==PAIR and c.mid==EDGE then rim=true;break end end
 if not rim then return end
 for _,c in pairs(cells)do if c.pair==PAIR then
  if c.mid==OUTER or c.mid==SKY then c.air=true;c.shape={kind='flat'};c.collision=0;c.noFurniture=true;c.blocks=nil
  elseif c.mid==EDGE then c.shape={kind='masonry'};c.masonry={p='rim',low=c.base or 0,high=c.base or 0};c.noFurniture=true;c.blocks=nil end
 end end
 for _,c in pairs(cells)do if c.pair==PAIR and not c.air then
  local e
  for i,d in ipairs({{-1,0},{1,0},{0,-1}})do
   local n=at(cells,c.cx+d[1],c.cy+d[2])
   if not n or n.air then e=e or {};e[i]=true end
  end
  c.towerEdge=e
 end end
end
-- The outer wall below a floor cell on the edge; T = height of its top.
function M.outer(c,quad,uvFor,T)
 local uv=uvFor(c.ts,OUTER)
 if not uv then return end
 local x,z=c.cx*16,c.cy*16
 local d=c.mid==EDGE and 8 or 16
 if c.towerEdge[1] then quad({{x,T,z},{x,T,z+d},{x,-DROP,z+d},{x,-DROP,z}},uv,.8) end
 if c.towerEdge[2] then quad({{x+16,T,z+d},{x+16,T,z},{x+16,-DROP,z},{x+16,-DROP,z+d}},uv,.8) end
 if c.towerEdge[3] then quad({{x+16,T,z},{x,T,z},{x,-DROP,z},{x+16,-DROP,z}},uv,.7) end
end
function M.settle(cells)
 tower(cells);M.mouths(cells)
 local found={}
 for _,c in pairs(cells)do
  local p=part(c)
  if p and c.base and not c.prop then
   local low,high=foot(cells,c,p),top(cells,c,p)
   if low and high and math.abs(high-low-TALL)<.5 then found[c]={p=p,low=low,high=high} end
  elseif c.pair==PAIR and FLIGHT[c.mid] and c.base then
   local a,z=c.cy,c.cy
   while FLIGHT[(at(cells,c.cx,a-1) or {}).mid] do a=a-1 end
   while FLIGHT[(at(cells,c.cx,z+1) or {}).mid] do z=z+1 end
   local hi,lo=at(cells,c.cx,a-1),at(cells,c.cx,z+1)
   if hi and lo and hi.base and lo.base and hi.base-lo.base>8 then found[c]={p='flight',low=lo.base,high=hi.base,a=a,z=z} end
  end
 end
 for c,m in pairs(found)do
  c.shape={kind='masonry',ground=c.shape and c.shape.ground};c.masonry=m;c.noFurniture=true;c.blocks=nil
 end
end
local function sub(uv,x0,y0,x1,y1)
 local l,t,r,b=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
 local function a(x,y)return {l+(r-l)*x/16,t+(b-t)*y/16} end
 return {a(x0,y0),a(x1,y0),a(x1,y1),a(x0,y1)}
end
-- The cave mouth under water, wide (three by two tiles) or small (one by two): one portal of rock with a dark hollow in it, no blocks.
local SEA='general__underwater'
local WIDE={art={{0x265,0x266,0x267},{0x26D,0x26E,0x26F}},w=3,L=9,R=38,T=12,cut={{1,5},{3,8}}} -- L,R,T: the opening in the picture; cut: tile and column of the rock on its round corners
local SMALL={art={{0x226},{0x22E}},w=1,L=1,R=15,T=11,cut={{1,12},{1,12}}}
local FOOT={[0x26E]=WIDE,[0x22E]=SMALL}
local ROCKTOP,ROCKSIDE=0x213,0x21E
local HIGH,CUT=32,0 -- px high: the two rock rows of the picture, so the top meets the terrace behind it; CUT: art rows left out
function M.mouths(cells)
 local list
 for _,c in pairs(cells)do if c.pair==SEA and FOOT[c.mid] then list=list or {};list[#list+1]=c end end
 for _,c in ipairs(list or {})do
  local group,F={},FOOT[c.mid]
  for j=1,2 do for i=1,F.w do
   local n=at(cells,c.cx+i-(F.w+1)/2,c.cy+j-2)
   if n and n.pair==SEA and n.mid==F.art[j][i] and not n.prop then group[#group+1]=n end
  end end
  if #group==2*F.w then
   for _,n in ipairs(group)do n.shape={kind='masonry',ground=n.shape and n.shape.ground};n.masonry={p=n==c and 'mouth' or 'part'};n.noFurniture=true;n.blocks=nil end
  end
 end
end
local function mouth(c,quad,uvFor)
 local M=FOOT[c.mid];local W=M.w
 local x,z,F=c.cx*16-(W-1)*8,c.cy*16-16,c.cy*16+16 -- north-west corner, plane of the front
 local lid,rock=uvFor(c.ts,ROCKTOP),uvFor(c.ts,ROCKSIDE)
 local art={};for j=1,2 do art[j]={};for i=1,W do art[j][i]=uvFor(c.ts,M.art[j][i]);if not art[j][i] then return end end end
 if not (lid and rock) then return end
 local R=2 -- the edge of the top is bevelled
 local function lean(y)return y>HIGH-R and y-(HIGH-R) or 0 end
 -- a piece of the picture on the front
 local function front(x0,y0,x1,y1)
  for j=1,2 do for i=1,W do
   local a,b,t,u=math.max(x0,i*16-16),math.min(x1,i*16),math.max(y0,j*16-16),math.min(y1,j*16)
   if a<b and t<u then
    local h1,h0=HIGH+CUT-t,HIGH+CUT-u
    quad({{x+a,h1,F-lean(h1)},{x+b,h1,F-lean(h1)},{x+b,h0,F-lean(h0)},{x+a,h0,F-lean(h0)}},sub(art[j][i],a-i*16+16,t-j*16+16,b-i*16+16,u-j*16+16),.92)
   end
  end end
 end
 local L,Rt,T,B=M.L,M.R,M.T,32
 front(0,CUT,W*16,CUT+R);front(0,CUT+R,W*16,T);front(0,T,L,B);front(Rt,T,W*16,B)
 local dark=sub(art[1][(W+1)/2],7,14,8,15)
 local H=HIGH+CUT-T
 for k,e in ipairs({{L,L+3},{Rt,Rt-3}})do -- round upper corners
  local t=sub(art[1][M.cut[k][1]],M.cut[k][2],11,M.cut[k][2]+3,12)
  local A,P,Q={x+e[1],H,F},{x+e[2],H,F},{x+e[1],H-3,F}
  if k==1 then quad({A,P,Q,Q},t,.92) else quad({P,A,Q,Q},t,.92) end
 end
 local zb=F-22
 quad({{x+L,H,zb},{x+Rt,H,zb},{x+Rt,0,zb},{x+L,0,zb}},dark,.45)
 quad({{x+L,H,zb},{x+L,H,F},{x+L,0,F},{x+L,0,zb}},dark,.8)
 quad({{x+Rt,H,F},{x+Rt,H,zb},{x+Rt,0,zb},{x+Rt,0,F}},dark,.8)
 quad({{x+L,H,F},{x+Rt,H,F},{x+Rt,H,zb},{x+L,H,zb}},dark,.5)
 quad({{x+L,.05,zb},{x+Rt,.05,zb},{x+Rt,.05,F},{x+L,.05,F}},dark,.65)
 -- top, sides and back in plain rock
 for j=0,1 do for i=0,W-1 do
  local a,b=i*16,i*16+16
  local t,u=j*16,j==0 and 16 or 32-R
  quad({{x+a,HIGH,z+t},{x+b,HIGH,z+t},{x+b,HIGH,z+u},{x+a,HIGH,z+u}},sub(lid,a-i*16,t-j*16,b-i*16,u-j*16),1)
 end end
 local function wall(ax,az,bx,bz,nx,nz,sh) -- from a to b, seen from outside; n points in
  local function p(X,Z,y)return {X,y,Z} end
  for _,r in ipairs({{HIGH,HIGH-R,0,R},{HIGH-R,16,R,8},{16,0,0,16}})do
   quad({p(ax,az,r[1]),p(bx,bz,r[1]),p(bx,bz,r[2]),p(ax,az,r[2])},sub(rock,0,r[3],16,r[4]),sh)
  end
 end
 for j=0,1 do
  wall(x,z+j*16,x,z+j*16+16,1,0,.8);wall(x+W*16,z+j*16+16,x+W*16,z+j*16,-1,0,.8)
 end
 for i=0,W-1 do wall(x+i*16+16,z,x+i*16,z,0,1,.7) end
end
function M.append(c,cells,quad,uvFor)
 local m=c.masonry;local p=m.p
 if p=='part' then return elseif p=='mouth' then return mouth(c,quad,uvFor) end
 local b=c.base or 0
 local x,z,T,L=c.cx*16,c.cy*16,m.high-b,m.low-b
 local function uv(mid)return uvFor(c.ts,mid) end
 if c.towerEdge then M.outer(c,quad,uvFor,p=='rim' and 0 or L) end
 if p=='rim' then
  local t,o=uv(c.mid),uv(OUTER)
  if not (t and o) then return end
  quad({{x,0,z},{x+16,0,z},{x+16,0,z+8},{x,0,z+8}},sub(t,0,0,16,8),1)
  quad({{x,0,z+8},{x+16,0,z+8},{x+16,-DROP,z+8},{x,-DROP,z+8}},o,.9)
  return
 end
 if p=='flight' then -- four steps to a cell, over the whole run
  local t=uv(c.mid);if not t then return end
  local n=(m.z-m.a+1)*4;local rise=(m.high-m.low)/n
  for i=0,3 do
   local k=(m.z-c.cy)*4+i -- steps below this one
   local y0,y1,zf=L+k*rise,L+(k+1)*rise,z+16-i*4
   quad({{x,y1,zf},{x+16,y1,zf},{x+16,y0,zf},{x,y0,zf}},sub(t,4,9,16,10),1)
   quad({{x,y1,zf-4},{x+16,y1,zf-4},{x+16,y1,zf},{x,y1,zf}},sub(t,4,8,16,9),1)
  end
  return
 end
 local own,brick,low,lintel=uv(c.mid),uv(BRICK),uv(BRICKLOW),uv(LINTEL)
 if not (own and brick and low and lintel) then return end
 local F=z+(p=='upper' and 32 or 16) -- the plane of the front
 local function front(x0,x1,y1,y0,t,sh,zz)quad({{x+x0,y1,zz or F},{x+x1,y1,zz or F},{x+x1,y0,zz or F},{x+x0,y0,zz or F}},t,sh or 1) end
 local function lid(z0,z1,y,t,sh)quad({{x,y,z0},{x+16,y,z0},{x+16,y,z1},{x,y,z1}},t,sh or 1) end
 local function side(dx,y1,y0,t,sh,z0,z1)
  local X=dx<0 and x or x+16;local a,d=z0 or z,z1 or z+16
  if dx>0 then a,d=d,a end
  quad({{X,y1,a},{X,y1,d},{X,y0,d},{X,y0,a}},t,sh or .8)
 end
 -- the top: the light rim along the front, behind it the floor that goes on, or the brown of the wall
 local n=at(cells,c.cx,c.cy-(p=='upper' and 1 or 2))
 local floor=n and not n.masonry and n.ts and n.base and math.abs(n.base-m.high)<.5 and uvFor(n.ts,n.groundMid or (n.shape and type(n.shape.ground)=='number' and n.shape.kind=='rock' and n.shape.ground) or n.mid)
 local body=floor or sub(low,2,11,3,12)
 if p=='upper' then lid(z,z+16,T,body)
 else
  lid(z,z+10,T,floor and sub(floor,0,0,16,10) or body)
  lid(z+10,z+16,T,sub(brick,0,0,16,6))
 end
 if p=='upper' then
  if c.mid==LINTEL then
   front(0,16,T,T-OPEN,sub(own,0,0,16,OPEN))
   for _,e in ipairs({{0,3},{16,13}})do -- the cut corners of the arch
    local A,B,C={x+e[1],T-OPEN,F},{x+e[2],T-OPEN,F},{x+e[1],T-OPEN-3,F}
    local ta,tb,tc=sub(own,e[1],OPEN,16,16)[1],sub(own,e[2],OPEN,16,16)[1],sub(own,e[1],OPEN+3,16,16)[1]
    if e[1]==0 then quad({A,B,C,C},{ta,tb,tc,tc},1) else quad({B,A,C,C},{tb,ta,tc,tc},1) end
   end
  else front(0,16,T,T-16,own) end
 elseif p=='lower' then front(0,16,L+16,L,own)
 else
  -- the recess, one cell deep
  local dark,jamb=sub(lintel,7,14,8,15),sub(lintel,7,14,8,15)
  local H=T-OPEN
  front(0,16,H,L,dark,.7,z+.05)
  side(-1,H,L,jamb,.95);side(1,H,L,jamb,.95)
  quad({{x,H,z+16},{x+16,H,z+16},{x+16,H,z},{x,H,z}},dark,.6)
  if DOOR[c.mid]=='up' then
   for i=0,3 do
    local y0,y1,zf=L+i*4,L+(i+1)*4,z+16-i*4
    front(0,16,y1,y0,sub(own,8,9,9,10),1,zf)
    lid(zf-4,zf,y1,sub(own,8,7,9,8))
   end
  else
   lid(z,z+12,L+.05,dark,1);lid(z+12,z+16,L+.05,sub(own,0,12,16,16))
  end
 end
 -- outer sides and back
 for _,dx in ipairs({-1,1})do
  local q=at(cells,c.cx+dx,c.cy)
  if not (q and q.masonry and q.masonry.p~='flight') and p~='door' then
   local h=q and not q.masonry and q.base and q.base-b or L
   if h<T-.5 then side(dx,T,T-16,brick);if h<T-16.5 then side(dx,T-16,L,low) end end
  end
 end
 local g=at(cells,c.cx,c.cy-1)
 if p=='upper' and (not g or (g.base or 0)<m.high-.5) then
  quad({{x+16,T,z},{x,T,z},{x,T-16,z},{x+16,T-16,z}},brick,.7)
  quad({{x+16,T-16,z},{x,T-16,z},{x,L,z},{x+16,L,z}},low,.7)
 end
end
return M
