-- Fortree City's treetop walks, built as real wood
local M={}

M.DECK={[0x256]=true,[0x24E]=true,[0x23B]=true,[0x23C]=true,[0x23D]=true,[0x23E]=true,[0x23F]=true}
M.BRIDGE={[0x256]=true,[0x24E]=true}
M.RUNG,M.RAIL_TOP,M.RAIL_FOOT=0x24D,0x245,0x261
M.SLAB=3 -- deck thickness (px)
M.POST=4 -- post size (px)
M.PLANK_H=2.5 -- bridge plank thickness (px)
M.ROPE=2 -- bridge rope section (px)
M.DROP=M.PLANK_H+M.ROPE -- the leaf layer hangs this far under a bridge's walking surface
M.WALL=0x235 -- the hut's wall art: the posts' brown
M.HUT_MID=0x235
M.TRUNK=0x241
M.TRUNK_W=14 -- palm trunk width (px)
M.TRUNK_ART,M.TRUNK_R0,M.TRUNK_ROWS=10,3,10 -- the trunk art used: 10 columns wide, rows 3-12, repeated
M.UNDER=66 -- the crown's rim hangs from here (px above the ground)
M.RISE=20 -- the crown's height over the rim
M.SHELL=8 -- crown thickness
M.CROWN_RX,M.CROWN_RZ=42,28 -- crown half-size (px)
M.COL,M.STEP=2,4 -- crown column size and layer height (px)
M.GROUND=0x001 -- the grass tile: the floor under the treetop cells (huts, decks, bridges)

local function tex(uv,px,py)
 return {uv[1][1]+(uv[2][1]-uv[1][1])*px/16,uv[1][2]+(uv[3][2]-uv[1][2])*py/16}
end
local function up(uv,px0,py0,px1,py1)
 return {tex(uv,px0,py0),tex(uv,px1,py0),tex(uv,px1,py1),tex(uv,px0,py1)}
end

-- Height over the city's own ground: seen from the next route the whole city lies higher or lower.
local function level(c)return (c.base or 0)-(c.floorOffset or 0)end
local function hutDeck(c)
 local b=c.bldModel
 if b and b.name=='fortree_treehouse' then
  return level(c)==32 or (c.cy>b.cy and math.abs(c.cx-b.cx-2)<=1)
 end
 return level(c)==32 and (c.mid==0x233 or c.mid==0x237)
end
local function isDeck(n)return n and n.pair=='general__fortree' and (hutDeck(n) or (level(n)==32 and (n.collision or 0)==0 and M.DECK[n.mid])) or false end
M.isDeck=isDeck
local function isBridge(n)return n and n.pair=='general__fortree' and level(n)==32 and (n.collision or 0)==0 and M.BRIDGE[n.mid] or false end

local function slab(c,cells,emit,uvFor)
 local uv=uvFor(c.ts,hutDeck(c) and 0x23E or c.mid);if not uv then return end
 local X,Z=c.cx*16,c.cy*16
 local S=M.SLAB
 local edge=up(uv,0,16-S,16,16)
 local function open(dx,dz)local n=cells[(c.cx+dx)..':'..(c.cy+dz)];return not isDeck(n) or isBridge(n)end -- a bridge hangs on the deck's end
 if open(0,-1)then emit({{X+16,0,Z},{X,0,Z},{X,-S,Z},{X+16,-S,Z}},edge,.62)end
 if open(0,1)then emit({{X,0,Z+16},{X+16,0,Z+16},{X+16,-S,Z+16},{X,-S,Z+16}},edge,.82)end
 if open(-1,0)then emit({{X,0,Z},{X,0,Z+16},{X,-S,Z+16},{X,-S,Z}},edge,.7)end
 if open(1,0)then emit({{X+16,0,Z+16},{X+16,0,Z},{X+16,-S,Z},{X+16,-S,Z+16}},edge,.7)end
 emit({{X,-S,Z},{X+16,-S,Z},{X+16,-S,Z+16},{X,-S,Z+16}},up(uv,0,0,16,16),.45)
end

local function texel(uv,px,py)return up(uv,px+.25,py+.25,px+.75,py+.75)end

local function box(emit,x0,x1,y0,y1,z0,z1,top,side,ends)
 emit({{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},top,1)
 emit({{x0,y0,z1},{x1,y0,z1},{x1,y0,z0},{x0,y0,z0}},side,.45)
 emit({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},side,.82)
 emit({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},side,.62)
 if ends~=false then
  emit({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},side,.7)
  emit({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},side,.7)
 end
end

-- A rope bridge cell: two cream planks lashed on two navy ropes (the tile's over art: planks x1-7 and 9-15, ropes at rows 4 and 10).
local function bridge(c,cells,emit,uvFor)
 local uv=uvFor(c.ts,c.mid);if not uv then return end
 local X,Z=c.cx*16,c.cy*16
 local H,R=M.PLANK_H,M.ROPE
 local navy=texel(uv,6,6)
 local function bridgeAt(dx)return isBridge(cells[(c.cx+dx)..':'..c.cy])end
 for _,x in ipairs({1,9})do
  box(emit,X+x,X+x+6,-H,0,Z+1,Z+15,up(uv,x,1,x+6,15),navy)
 end
 for _,zc in ipairs({4.5,10.5})do
  local z0=Z+zc-R/2
  box(emit,X,X+16,-H-R,-H,z0,z0+R,up(uv,0,zc-.5,16,zc+.5),navy,false)
  if not bridgeAt(-1)then emit({{X,-H,z0},{X,-H,z0+R},{X,-H-R,z0+R},{X,-H-R,z0}},navy,.7)end
  if not bridgeAt(1)then emit({{X+16,-H,z0+R},{X+16,-H,z0},{X+16,-H-R,z0},{X+16,-H-R,z0+R}},navy,.7)end
 end
end

-- Gen3BuildScene lowers a bridge cell's leaf layer by this much (nil: not a bridge).
function M.bridgeDrop(c)return isBridge(c)and -M.DROP or nil end

local function column(emit,uv,x0,z0,ya,yb,w)
 w=w or M.POST
 local x1,z1=x0+w,z0+w
 local y=ya
 while y<yb do
  local y1=math.min(y+16,yb);local h=y1-y
  emit({{x0,y1,z1},{x1,y1,z1},{x1,y,z1},{x0,y,z1}},up(uv,4,0,4+w,h),.82)
  emit({{x1,y1,z0},{x0,y1,z0},{x0,y,z0},{x1,y,z0}},up(uv,4,0,4+w,h),.62)
  emit({{x0,y1,z0},{x0,y1,z1},{x0,y,z1},{x0,y,z0}},up(uv,4,0,4+w,h),.7)
  emit({{x1,y1,z1},{x1,y1,z0},{x1,y,z0},{x1,y,z1}},up(uv,4,0,4+w,h),.7)
  y=y1
 end
 emit({{x0,yb,z0},{x1,yb,z0},{x1,yb,z1},{x0,yb,z1}},up(uv,4,0,4+w,w),1)
end

local function posts(c,cells,emit,uvFor)
 local uv=uvFor(c.ts,M.WALL);if not uv then return end
 local X,Z=c.cx*16,c.cy*16
 local S,P=M.SLAB,M.POST
 local function missing(dx,dz)return not isDeck(cells[(c.cx+dx)..':'..(c.cy+dz)])end
 local mw,me,mn,ms=missing(-1,0),missing(1,0),missing(0,-1),missing(0,1)
 local hn=cells[c.cx..':'..(c.cy-1)]
 if hn and hn.mid==M.HUT_MID and level(hn)==32 then
  local ut=uvFor(c.ts,M.TRUNK);if ut then column(emit,ut,X+2,Z+2,-32,-S,12)end
 end
 local bridge=isBridge(c)
 if bridge then
  local along=(isBridge(cells[(c.cx-1)..':'..c.cy])or isBridge(cells[(c.cx+1)..':'..c.cy]))
  local across=(isBridge(cells[c.cx..':'..(c.cy-1)])or isBridge(cells[c.cx..':'..(c.cy+1)]))
  if along and not across and c.cx%4==0 then column(emit,uv,X+6,Z+5.5,-32,-M.DROP-.5)end
  if across and not along and c.cy%4==0 then column(emit,uv,X+6,Z+5.5,-32,-M.DROP-.5)end
  return
 end
 if (mw or me)and(mn or ms)then
  local xs={};if mw then xs[#xs+1]=2 end;if me then xs[#xs+1]=12 end
  local zs={};if mn then zs[#zs+1]=2 end;if ms then zs[#zs+1]=12 end
  for _,ox in ipairs(xs)do for _,oz in ipairs(zs)do column(emit,uv,X+ox,Z+oz,-32,-S)end end
 end
end

local function ladder(c,cells,emit,uvFor)
 local ts=c.ts
 local uvRung=uvFor(ts,M.RUNG);local uvRail=uvFor(ts,M.RAIL_TOP)
 if not(uvRung and uvRail)then return end
 local X=c.cx*16
 local zf=(c.cy+1)*16-3 -- the rails' foot, in front of the foot cell
 local zt=(c.cy-2)*16+3 -- the rails' top, on the deck's south edge
 local function zAt(y)return zf+(zt-zf)*y/32 end
 for _,xr in ipairs({X+3,X+11})do
  for k=0,7 do
   local y0,y1=4*k,4*k+4
   local za,zb=zAt(y0),zAt(y1)
   local r=(4*k)%16
   local uvR=up(uvRail,2,r,4,r+4) -- 2 px wide, 4 rows: the rail's own pixels
   emit({{xr,y1,zb+1},{xr+2,y1,zb+1},{xr+2,y0,za+1},{xr,y0,za+1}},uvR,.82)
   emit({{xr+2,y1,zb-1},{xr,y1,zb-1},{xr,y0,za-1},{xr+2,y0,za-1}},uvR,.62)
   -- The rails have a two-pixel square section. Close the sides all the
   -- way up the slope, with end caps only at the ground and the deck.
   emit({{xr,y1,zb-1},{xr,y1,zb+1},{xr,y0,za+1},{xr,y0,za-1}},uvR,.7)
   emit({{xr+2,y1,zb+1},{xr+2,y1,zb-1},{xr+2,y0,za-1},{xr+2,y0,za+1}},uvR,.7)
  end
  emit({{xr,32,zt-1},{xr+2,32,zt-1},{xr+2,32,zt+1},{xr,32,zt+1}},up(uvRail,2,0,4,2),1)
  emit({{xr,0,zf+1},{xr+2,0,zf+1},{xr+2,0,zf-1},{xr,0,zf-1}},up(uvRail,2,14,4,16),.45)
 end
 for k=0,7 do
  local y0=4*k+2
  local zc=zAt(y0+1)
  local x0,x1=X+4,X+12
  local z0,z1=zc-1,zc+1
  local yb,yt=y0,y0+2
  local uvB=up(uvRung,4,6,12,8) -- 8 px by 2: the rung's own row
  local uvS=up(uvRung,4,6,6,8) -- the rung's end, 2 px by 2
  emit({{x0,yt,z1},{x1,yt,z1},{x1,yb,z1},{x0,yb,z1}},uvB,.82)
  emit({{x1,yt,z0},{x0,yt,z0},{x0,yb,z0},{x1,yb,z0}},uvB,.62)
  emit({{x0,yt,z0},{x1,yt,z0},{x1,yt,z1},{x0,yt,z1}},uvB,1)
  emit({{x0,yb,z1},{x1,yb,z1},{x1,yb,z0},{x0,yb,z0}},uvB,.45)
  emit({{x0,yt,z0},{x0,yt,z1},{x0,yb,z1},{x0,yb,z0}},uvS,.7)
  emit({{x1,yt,z1},{x1,yt,z0},{x1,yb,z0},{x1,yb,z1}},uvS,.7)
 end
end

-- A box of the trunk's own pixels (tile columns 3-13, the bark between the bush edges), scaled to the trunk's width.
local function prism(emit,uv,X,Z,x0,x1,ya,yb,z0,z1)
 local k=M.TRUNK_ART/M.TRUNK_W
 local seg,r0=M.TRUNK_ROWS/k,M.TRUNK_R0
 local function u(v,c)return 8+(v-c)*k end
 local y=ya
 while y<yb do
  local y1=math.min(y+seg,yb);local h=(y1-y)*k
  local ux=up(uv,u(x0,X),r0,u(x1,X),r0+h)
  local uz=up(uv,u(z0,Z),r0,u(z1,Z),r0+h)
  emit({{x0,y1,z1},{x1,y1,z1},{x1,y,z1},{x0,y,z1}},ux,.82)
  emit({{x1,y1,z0},{x0,y1,z0},{x0,y,z0},{x1,y,z0}},ux,.62)
  emit({{x0,y1,z0},{x0,y1,z1},{x0,y,z1},{x0,y,z0}},uz,.7)
  emit({{x1,y1,z1},{x1,y1,z0},{x1,y,z0},{x1,y,z1}},uz,.7)
  y=y1
 end
end

local function palmTrunk(c,emit,uvFor)
 local uv=uvFor(c.ts,M.TRUNK);if not uv then return end
 local b=level(c)
 local X,Z=c.cx*16+8,c.cy*16+8
 local w=M.TRUNK_W/2
 local top=M.UNDER+M.RISE-M.SHELL+2-b
 prism(emit,uv,X,Z,X-w,X+w,-b,top,Z-w+2,Z+w-2)
 prism(emit,uv,X,Z,X-w+1,X+w-1,-b,top,Z-w+1,Z+w-1)
 prism(emit,uv,X,Z,X-w+2,X+w-2,-b,top,Z-w,Z+w)
end

-- The crown: a drooping shell of CS px columns, centred over the trunk. It is painted with the fronds alone (the
-- over layer of the six crown tiles): the top takes art rows 10-24 from the middle to the rim, so all four sides are
-- the front; a side face goes down the art with its height, so no column is one stripe and no trunk or ground pixel gets into the leaves.
local FRONDS={{0x248,0x249,0x24A},{0x250,0x251,0x252}}
local function palmCrown(c,emit,uvFor)
 local b=level(c)
 local RX,RZ,CS,ST=M.CROWN_RX,M.CROWN_RZ,M.COL,M.STEP
 local Xa,Za=c.cx*16+8,(c.cy+1)*16+8
 local nx,nz=2*RX/CS,2*RZ/CS
 local top,bot,col={},{},{}
 for i=0,nx-1 do for j=0,nz-1 do
  local x,z=Xa-RX+(i+.5)*CS,Za-RZ+(j+.5)*CS
  local u,v=(x-Xa)/RX,(z-Za)/RZ
  local r2=u*u+v*v
  if r2<1 then
   local s=math.sqrt(1-r2)
   local t=M.UNDER+math.ceil(s*M.RISE/ST)*ST-(s<.45 and ST or 0)
   local k=i*nz+j
   top[k],bot[k]=t,t-M.SHELL
   col[k]={math.abs(u)>math.abs(v) and v or u,10+math.sqrt(r2)*14}
  end
 end end
 local function frond(u,ay)
  ay=math.floor(math.min(ay,28))
  local ax=math.floor(24+u*math.min(22,13+(ay-9)*1.7))
  local uv=uvFor(c.ts,FRONDS[math.floor(ay/16)+1][math.floor(ax/16)+1])
  return uv and texel(uv,ax%16,ay%16)
 end
 local function side(k,k2,face,sh)
  local t,bo=top[k],bot[k]
  local function quad(y0,y1)
   for y=y0,y1-1,ST do
    local ye=math.min(y+ST,y1)
    local uv=frond(col[k][1],col[k][2]+1+t-ye)
    if uv then face(y,ye,uv,sh) end
   end
  end
  local t2,b2=top[k2],bot[k2]
  if not t2 then quad(bo,t) return end
  if t>t2 then quad(math.max(bo,t2),t) end
  if bo<b2 then quad(bo,math.min(t,b2)) end
 end
 for i=0,nx-1 do for j=0,nz-1 do
  local k=i*nz+j
  local uv=top[k] and frond(col[k][1],col[k][2])
  if uv then
   local x0,z0=Xa-RX+i*CS,Za-RZ+j*CS
   local x1,z1=x0+CS,z0+CS
   emit({{x0,top[k]-b,z0},{x1,top[k]-b,z0},{x1,top[k]-b,z1},{x0,top[k]-b,z1}},uv,1)
   emit({{x0,bot[k]-b,z0},{x1,bot[k]-b,z0},{x1,bot[k]-b,z1},{x0,bot[k]-b,z1}},uv,.45)
   side(k,(j>0 and (k-1)) or -1,function(y0,y1,p,s)emit({{x1,y1-b,z0},{x0,y1-b,z0},{x0,y0-b,z0},{x1,y0-b,z0}},p,s)end,.62)
   side(k,(j<nz-1 and (k+1)) or -1,function(y0,y1,p,s)emit({{x0,y1-b,z1},{x1,y1-b,z1},{x1,y0-b,z1},{x0,y0-b,z1}},p,s)end,.82)
   side(k,(i>0 and (k-nz)) or -1,function(y0,y1,p,s)emit({{x0,y1-b,z0},{x0,y1-b,z1},{x0,y0-b,z1},{x0,y0-b,z0}},p,s)end,.7)
   side(k,(i<nx-1 and (k+nz)) or -1,function(y0,y1,p,s)emit({{x1,y1-b,z1},{x1,y1-b,z0},{x1,y0-b,z0},{x1,y0-b,z1}},p,s)end,.7)
  end
 end end
end

-- The large palm (crown row 0x250-0x252 over the trunk 0x241/0x25C): one model on every map that shows it.
function M.palm(c,cells,emit,uvFor)
 local sh=c.shape
 if sh and sh.palmCrown then
  local l,r=cells[(c.cx-1)..':'..c.cy],cells[(c.cx+1)..':'..c.cy]
  if l and r and l.shape and r.shape and l.shape.palmCrown and r.shape.palmCrown then palmCrown(c,emit,uvFor)end
  return true
 end
 if c.mid==M.TRUNK or c.mid==0x25C then
  local n=cells[c.cx..':'..(c.cy-1)]
  if n and n.shape and n.shape.palmCrown then palmTrunk(c,emit,uvFor)end
  return true
 end
end

-- The long bush: one round-ended dome over the whole run, from its left end. Its picture is 24 rows: the rim in the
-- row above and the body; the top takes rows 9-17 from north to south, a side goes on down with its height.
M.BUSH_H,M.BUSH_RZ=14,9
local BUSH_INSET={12,11,9,6,5,4,2} -- rows 9-15
function M.longBush(c,cells,emit,uvFor)
 if c.shape.longBush~='left' then return end
 local n=1
 repeat
  local e=cells[(c.cx+n)..':'..c.cy];local part=e and e.shape and e.shape.longBush
  if not part or part=='left' then break end
  n=n+1
 until part=='right'
 local W,CS,R=n*16,2,M.BUSH_RZ
 local X,Z=c.cx*16,c.cy*16+8-R
 local nx,nz=W/CS,2*R/CS
 local function art(x,ay)
  ay=math.floor(math.min(ay,29))
  local inset=BUSH_INSET[ay-8] or 1
  local ax=math.floor(math.max(inset,math.min(W-1-inset,x)))
  local col=math.floor(ax/16)
  local k=col==0 and 0 or col==n-1 and 2 or 1
  local uv=uvFor(c.ts,(ay<16 and 0x281 or 0x270)+k)
  return uv and texel(uv,ax%16,ay%16)
 end
 local top={}
 for i=0,nx-1 do for j=0,nz-1 do
  local x,z=(i+.5)*CS,(j+.5)*CS-R
  local dx=math.max(0,R+2-x,x-(W-R-2))/(R+1)
  local r2=dx*dx+(z/R)^2
  if r2<1 then top[i*nz+j]=math.max(4,math.ceil(M.BUSH_H*(1-r2)^.4/2)*2) end
 end end
 for i=0,nx-1 do for j=0,nz-1 do
  local k=i*nz+j;local t=top[k]
  if t then
   local x,row=(i+.5)*CS,9+(j+.5)/nz*8
   local x0,z0=X+i*CS,Z+j*CS;local x1,z1=x0+CS,z0+CS
   emit({{x0,t,z0},{x1,t,z0},{x1,t,z1},{x0,t,z1}},art(x,row),1)
   local function side(k2,face,sh)
    for y=top[k2] or 0,t-1,2 do face(y,y+2,art(x,row+1+(t-y-2)*.85),sh)end
   end
   side(j>0 and k-1 or -1,function(y0,y1,p,s)emit({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},p,s)end,.7)
   side(j<nz-1 and k+1 or -1,function(y0,y1,p,s)emit({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},p,s)end,.9)
   side(i>0 and k-nz or -1,function(y0,y1,p,s)emit({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},p,s)end,.78)
   side(i<nx-1 and k+nz or -1,function(y0,y1,p,s)emit({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},p,s)end,.78)
  end
 end end
end

-- Under a raised cell the scene has no floor: the pale backdrop showed through. Lay the grass at ground level.
local function floor(c,emit,uvFor)
 local uv=uvFor(c.ts,M.GROUND);if not uv then return end
 local X,Z,y=c.cx*16,c.cy*16,-level(c)
 emit({{X,y,Z},{X+16,y,Z},{X+16,y,Z+16},{X,y,Z+16}},uv)
end

-- The ladder is a model of its own: its two tiles are plain grass on the ground, no flight of steps.
function M.prepare(cells)
 for _,c in pairs(cells)do if c.pair=='general__fortree' and c.mid==M.RAIL_FOOT and level(c)==0 then
  local n1,n2=cells[c.cx..':'..(c.cy-1)],cells[c.cx..':'..(c.cy-2)]
  if n1 and n1.mid==M.RUNG and n2 and n2.mid==M.RAIL_TOP then
   c.treeLadder=true
   for _,n in ipairs({n1,n2})do n.mid=M.RAIL_FOOT;n.shape=c.shape;n.base=c.base;n.floorHigh=nil;if n.hmap then n.heightmapBase=c.base;n.heightmapHigh=nil end end
  end
 end end
end
-- own: the city is the map itself. Seen from the next route only its decks, bridges and ladders are built here.
function M.append(c,cells,emit,uvFor,own)
 if c.ts and not own and M.palm(c,cells,emit,uvFor)then return end
 if not c.ts or not (own or isDeck(c) or c.mid==M.RAIL_FOOT) then return end
 if level(c)>0 and ((c.collision or 0)~=0 or isDeck(c))then floor(c,emit,uvFor)end
 if hutDeck(c) then
  local output,dy=emit,32-level(c)
  if dy~=0 then emit=function(p,t,s)for _,v in ipairs(p)do v[2]=v[2]+dy end;output(p,t,s)end end
  local x,z=c.cx*16,c.cy*16
  emit({{x,0,z},{x+16,0,z},{x+16,0,z+16},{x,0,z+16}},uvFor(c.ts,0x23E),1)
 end
 if isDeck(c)then
  if isBridge(c)then bridge(c,cells,emit,uvFor)else slab(c,cells,emit,uvFor)end
  posts(c,cells,emit,uvFor)
  return
 end
 if M.palm(c,cells,emit,uvFor)then return end
 if c.treeLadder then ladder(c,cells,emit,uvFor)end
end

return M
