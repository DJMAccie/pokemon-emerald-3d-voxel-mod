-- Pieces of a map that fill one cell: steps, stands, rails, boats, piers, trees. J = the job (Gen3BuildCells), c = the cell, b = its batch.
local V=...
local Furniture=V.require('Gen3Furniture')
local Stairs=V.require('Gen3Stairs')
local Quads=V.require('Gen3Quads')
local quad,uvFor,plane=Quads.quad,Quads.uvFor,Quads.plane
local swatch=Quads.swatch
local isDeck=V.require('Gen3BuildCells').isDeck
local M={}
local RAIL_EDGE={[0x316]=true,[0x31E]=true,[0x321]=true,[0x315]=true,[0x320]=true,[0x322]=true}
local RAIL_POSTS={[0x315]=true,[0x316]=true,[0x31E]=true}
local RAIL_ROCK={[0x312]=true,[0x314]=true}
local PIER_THICK=3
local CANOPY_HEIGHT=32

-- Stairs, steps and ladders that are a piece of their own.
function M.steps(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 if shape.kind=='ladder' and not shape.down then
  -- floor under a ladder: the floor tile beside it (a fixed mid is water in some cave tilesets)
  local g
  for _,d in ipairs({{0,1},{0,-1},{-1,0},{1,0}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.ts and n.mid and n.shape and n.shape.kind~='ladder' and n.shape.kind~='water' and not n.blocks
     and (c.pair~='general__navel_rock' or (n.collision~=7 and n.shape.kind=='flat' and n.base==c.base)) then g=n;break end
  end
  plane(b.v,b.i,x,z,(g and uvFor(g.ts,g.mid)) or uvFor(ts,shape.ground) or uv)
 end
 if shape.kind=='steps' and shape.down then
  local hi,lo=cells[c.cx..':'..(c.cy-1)],cells[c.cx..':'..(c.cy+1)]
  local top,bot=(hi and hi.base) or 16,(lo and lo.base) or 0
  local b0=c.base or 0
  local function px(a,q)return {uv[1][1]+(uv[3][1]-uv[1][1])*a/16,uv[1][2]+(uv[3][2]-uv[1][2])*q/16}end
  local function sub(y0,y1)return {px(0,y0),px(16,y0),px(16,y1),px(0,y1)}end
  for n=0,3 do
   local h=top-(top-bot)*n/4-b0
   local low=bot-b0
   local zz=n*4
   local a,d=z+zz,z+zz+4
   local p=px(8,zz+2);local pu={p,p,p,p}
   quad(b.v,b.i,{{x,h,a},{x+16,h,a},{x+16,h,d},{x,h,d}},sub(zz,zz+4),1)
   quad(b.v,b.i,{{x,low,d},{x+16,low,d},{x+16,h,d},{x,h,d}},pu,.85)
   quad(b.v,b.i,{{x,low,a},{x,low,d},{x,h,d},{x,h,a}},pu,.72)
   quad(b.v,b.i,{{x+16,low,d},{x+16,low,a},{x+16,h,a},{x+16,h,d}},pu,.8)
  end
  for _,dx in ipairs({-1,1})do
   local n=cells[(c.cx+dx)..':'..c.cy]
   local nuv=n and n.collision==7 and not (n.shape and n.shape.kind=='steps') and uvFor(n.ts,n.mid)
   if nuv then
    local q={nuv[1][1]+(nuv[3][1]-nuv[1][1])*.5,nuv[1][2]+(nuv[3][2]-nuv[1][2])*.8};local t={q,q,q,q}
    local x0,x1,y0,y1,z0,z1=x+dx*16+.5,x+dx*16+15.5,bot-b0,top-b0-.5,z+.5,z+15.5
    quad(b.v,b.i,{{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},t,.85)
    quad(b.v,b.i,{{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},t,.95)
    local xe=dx<0 and x1 or x0
    quad(b.v,b.i,{{xe,y1,z0},{xe,y1,z1},{xe,y0,z1},{xe,y0,z0}},t,.75)
   end
  end
 else
 Stairs.append(c,function(p,t,shade)quad(b.v,b.i,p,t,shade)end,uvFor)
 end
end

-- A stand with goods: a box with its picture on the top and the front.
function M.stand(J,c,b,uv)
 local ts,x,shape=c.ts,c.cx*16,c.shape
 local cells=J.cells
 local st=shape.stand
 local function sub(y0,y1)
  local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
  return {{L,T+(B-T)*y0/16},{R,T+(B-T)*y0/16},{R,T+(B-T)*y1/16},{L,T+(B-T)*y1/16}}
 end
 local F=(st.board+1)*16
 if c.cy==st.board then
  quad(b.v,b.i,{{x,st.h0,F},{x+16,st.h0,F},{x+16,0,F},{x,0,F}},uv,.9)
 elseif c.cy<st.board then
  local k=st.board-c.cy
  local tread=16-st.riser
  local hb=st.h0+(k-1)*st.riser
  local zr=F-(k-1)*tread
  quad(b.v,b.i,{{x,hb+st.riser,zr},{x+16,hb+st.riser,zr},{x+16,hb,zr},{x,hb,zr}},sub(tread,16),.84)
  quad(b.v,b.i,{{x,hb+st.riser,zr-tread},{x+16,hb+st.riser,zr-tread},{x+16,hb+st.riser,zr},{x,hb+st.riser,zr}},sub(0,tread),1)
  local up=cells[c.cx..':'..(c.cy-1)]
  if not (up and up.shape and up.shape.kind=='stand') then
   local zb=zr-tread;local top=hb+st.riser
   local sw=swatch(ts,uv[1][1]+(uv[2][1]-uv[1][1])*.5,uv[1][2]+(uv[3][2]-uv[1][2])*.1)
   quad(b.v,b.i,{{x+16,top,zb},{x,top,zb},{x,0,zb},{x+16,0,zb}},sw,.6)
  end
 end
end

-- The rails of the Battle Frontier.
function M.rail(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 local B=c.base or 0
 local function sub(t,l,tp,r,bt)
  local function p(px,py)return {t[1][1]+(t[2][1]-t[1][1])*px/16,t[1][2]+(t[3][2]-t[1][2])*py/16}end
  return {p(l,tp),p(r,tp),p(r,bt),p(l,bt)}
 end
 local low
 for _,d in ipairs({{0,1},{0,-1},{1,0},{-1,0},{0,2},{0,-2}})do
  local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
  if n and n.mid==0x001 and (n.collision or 0)==0 then low=math.min(low or 1e9,n.base or 0) end
 end
 low=(low or 0)-B
 quad(b.v,b.i,{{x,low,z},{x+16,low,z},{x+16,low,z+16},{x,low,z+16}},uvFor(ts,0x001) or uv,1)
 for _,d in ipairs({{-1,0},{1,0},{0,-1},{0,1}})do
  local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
  if n and not (n.shape and n.shape.kind=='rail') then
   local nb=(n.base or 0)-B
   local t=uvFor(n.ts,n.mid)
   if t and nb>low+.5 then
    local ax,az=x+(d[1]>0 and 16 or 0),z+(d[2]>0 and 16 or 0)
    local bx,bz=ax+(d[1]==0 and 16 or 0),az+(d[2]==0 and 16 or 0)
    local y=low
    while y<nb do
     local h=math.min(16,nb-y)
     local v0=t[3][2]-(t[3][2]-t[1][2])*h/16
     quad(b.v,b.i,{{ax,y,az},{bx,y,bz},{bx,y+h,bz},{ax,y+h,az}},{{t[1][1],t[3][2]},{t[2][1],t[3][2]},{t[2][1],v0},{t[1][1],v0}},.78)
     y=y+h
    end
   end
  end
 end
 if shape.top and not c.stageHidden then
  local below=cells[c.cx..':'..(c.cy+1)]
  local bt=below and RAIL_EDGE[below.mid] and uvFor(below.ts,below.mid)
  local edge=sub(uv,1,11,15,12)
  quad(b.v,b.i,{{x,0,z+11},{x+16,0,z+11},{x+16,0,z+16},{x,0,z+16}},sub(uv,0,11,16,16),1)
  quad(b.v,b.i,{{x,0,z+16},{x+16,0,z+16},{x+16,-3,z+16},{x,-3,z+16}},bt and sub(bt,0,0,16,3) or edge,.92)
  quad(b.v,b.i,{{x+16,0,z+11},{x,0,z+11},{x,-3,z+11},{x+16,-3,z+11}},edge,.7)
  quad(b.v,b.i,{{x,-3,z+16},{x+16,-3,z+16},{x+16,-3,z+11},{x,-3,z+11}},edge,.55)
  for _,dx in ipairs({-1,1})do
   local n=cells[(c.cx+dx)..':'..c.cy]
   if not (n and ((n.shape and n.shape.kind=='rail' and n.shape.top) or RAIL_ROCK[n.mid])) then
    local sx=dx<0 and x or x+16
    if dx<0 then quad(b.v,b.i,{{sx,0,z+11},{sx,0,z+16},{sx,-3,z+16},{sx,-3,z+11}},edge,.76)
    else quad(b.v,b.i,{{sx,0,z+16},{sx,0,z+11},{sx,-3,z+11},{sx,-3,z+16}},edge,.82) end
   end
  end
  if below and RAIL_POSTS[below.mid] and bt then
   for _,col in ipairs({3,11})do
    local t=sub(bt,col,5,col+1,6)
    local a,e,za,zb=x+col,x+col+2,z+13,z+15
    quad(b.v,b.i,{{a,-3,zb},{e,-3,zb},{e,low,zb},{a,low,zb}},t,.9)
    quad(b.v,b.i,{{e,-3,za},{a,-3,za},{a,low,za},{e,low,za}},t,.62)
    quad(b.v,b.i,{{a,-3,za},{a,-3,zb},{a,low,zb},{a,low,za}},t,.74)
    quad(b.v,b.i,{{e,-3,zb},{e,-3,za},{e,low,za},{e,low,zb}},t,.8)
   end
  end
 end
end

-- Rock from the height drawing; a rail that runs over it stands on top.
function M.railRock(J,c,b,uv)
 local x,z=c.cx*16,c.cy*16
 local cells=J.cells
 local M=J.scene
 M.cliffCount=M.cliffCount+1
 V.require('Gen3Blocks').append(c,cells,function(v,t,sh)quad(b.v,b.i,v,t,sh)end,uvFor)
 if c.roundSea and not c.stageHidden then V.require('Gen3Blocks').seaCorners(c,cells,uvFor,quad,b) end
 if RAIL_ROCK[c.mid] and c.pair=='general__lilycove' and not c.stageHidden then -- the end of the bike rail lies on the rock wall
  local under=cells[c.cx..':'..(c.cy+1)]
  local bu=under and RAIL_EDGE[under.mid] and uvFor(under.ts,under.mid) or uv
  local function part(t,tp,bt)
   local h=(t[3][2]-t[1][2])/16
   return {{t[1][1],t[1][2]+h*tp},{t[2][1],t[1][2]+h*tp},{t[2][1],t[1][2]+h*bt},{t[1][1],t[1][2]+h*bt}}
  end
  local T=(c.base or 0)+.6;local L=T-3.6
  local side=bu~=uv and part(bu,0,3) or part(uv,11,12)
  quad(b.v,b.i,{{x,T,z+11},{x+16,T,z+11},{x+16,T,z+16},{x,T,z+16}},part(uv,11,16),1)
  quad(b.v,b.i,{{x,T,z+16},{x+16,T,z+16},{x+16,L,z+16},{x,L,z+16}},side,.92)
  quad(b.v,b.i,{{x+16,T,z+11},{x,T,z+11},{x,L,z+11},{x+16,L,z+11}},side,.7)
  quad(b.v,b.i,{{x,T,z+11},{x,T,z+16},{x,L,z+16},{x,L,z+11}},side,.76)
  quad(b.v,b.i,{{x+16,T,z+16},{x+16,T,z+11},{x+16,L,z+11},{x+16,L,z+16}},side,.82)
  quad(b.v,b.i,{{x,L,z+16},{x+16,L,z+16},{x+16,L,z+11},{x,L,z+11}},side,.55)
 end
end

function M.obliqueWall(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 do
  local g=shape.ground
  local vg=shape.ob and not shape.onFloor and shape.ob.voidGround
  if vg then local n=cells[c.cx..':'..(c.cy-1)]
   if not n or ((n.collision or 0)~=0 and n.shape.kind=='obwall') then g=vg end end
  if shape.overArt then b.skipOver[#b.skipOver+1]=#b.v;plane(b.v,b.i,x,z,uv)
  else plane(b.v,b.i,x,z,uvFor(ts,g) or uv) end
 end
 if not c.stageHidden then
  local over=shape.overArt
  V.require('Gen3ObliqueWall').append(c,cells,function(p,t,sh)local k=#b.v;quad(b.v,b.i,p,t,sh);if over then b.underSkip[#b.underSkip+1]=k end end,uvFor)
 end
end

function M.boat(J,c,b,uv)
 local ts,x,z=c.ts,c.cx*16,c.cy*16
 local cells=J.cells
 local Boat=V.require('Gen3Boat')
 if c.boatSea==nil then
  local group,stack,sea={},{c},nil;local seen={[c]=true}
  while #stack>0 do
   local a=table.remove(stack);group[#group+1]=a
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
    if n and n.shape and not seen[n] then
     if n.shape.kind=='boat' then seen[n]=true;stack[#stack+1]=n
     elseif n.shape.kind=='water' then sea=math.min(sea or (n.base or 0),n.base or 0) end
    end
   end
  end
  for _,a in ipairs(group)do a.boatSea=sea or 0;if #group>=4 then a.base=a.boatSea;a.floorHigh=nil end end
 end
 local cb=0
 plane(b.wv,b.wi,x,z,uvFor(ts,Boat.SEA) or uv,.05-cb)
 if not c.stageHidden then Boat.append(c,cells,function(p,t,sh)for _,q in ipairs(p)do q[2]=q[2]-cb end;quad(b.v,b.i,p,t,sh)end,uvFor) end
end

-- A tile that comes out of the ground with its own outline: planters, curbs.
function M.extrude(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
 local Planter=V.require('Gen3Planter')
 if not c.stageHidden and Planter.owns(c) then
  if shape.smallPlanter then
   Planter.append(c,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,function(p,t,sh)quad(b.cv,b.ci,p,t,sh)end,uvFor,cells)
  else
   Planter.append(c,function(p,t,sh)b.skipOver[#b.skipOver+1]=#b.v;quad(b.v,b.i,p,t,sh)end,
    function(p,t,sh)b.underSkip[#b.underSkip+1]=#b.v;quad(b.v,b.i,p,t,sh)end,uvFor,cells)
  end
 elseif shape.pikeTail then if not c.stageHidden then V.require('Gen3PikeTail').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor) end
 elseif not c.stageHidden and shape.dock then V.require('Gen3DryDock').append(c,cells,function(p,t,sh)quad(b.v,b.i,p,t,sh)end,uvFor)
 elseif not c.stageHidden then
  local sp=shape.sidePx and uvFor(ts,shape.sidePx[1])
  local st=sp and (function()local u,v=sp[1][1]+(sp[2][1]-sp[1][1])*(shape.sidePx[2]+.5)/16,sp[1][2]+(sp[3][2]-sp[1][2])*(shape.sidePx[3]+.5)/16;return {{u,v},{u,v},{u,v},{u,v}} end)()
  V.require('Gen3Fence').extrude(c,cells,function(p,t,sh)
   if st and not (p[1][2]==p[2][2] and p[2][2]==p[3][2]) then t=st end
   quad(b.v,b.i,p,t,sh)end,uvFor,shape.h or 6,shape.light,shape.cool,shape.maskGround)
 end
end

-- The boards between the rafts of Pacifidlog.
function M.raftStep(J,c,b,uv)
 local ts,x,z=c.ts,c.cx*16,c.cy*16
 plane(b.wv,b.wi,x,z,uvFor(ts,0x170),.05)
 local function board(row)
  local l,r=uv[1][1],uv[2][1]
  local t,h=uv[1][2],(uv[3][2]-uv[1][2])/16
  return {{l,t+h*row},{r,t+h*row},{r,t+h*(row+4)},{l,t+h*(row+4)}}
 end
 local side=board(12)
 for k=0,2 do
  local h=8-2*k
  local a,bz=z+k*16/3,z+(k+1)*16/3
  quad(b.v,b.i,{{x,h,a},{x+16,h,a},{x+16,h,bz},{x,h,bz}},board(k*4),1)
  quad(b.v,b.i,{{x,h,bz},{x+16,h,bz},{x+16,k==2 and 0 or h-2,bz},{x,k==2 and 0 or h-2,bz}},side,.86)
  for _,u in ipairs({x,x+16})do
   quad(b.v,b.i,{{u,h,a},{u,h,bz},{u,0,bz},{u,0,a}},side,.74)
  end
 end
end

-- Two bound logs that float.
function M.logs(J,c,b,uv)
 local x,z,shape=c.cx*16,c.cy*16,c.shape
 -- Keep the wake on the water and bend just the bound logs over it.
 local H=shape.h
 plane(b.wv,b.wi,x,z,uv,.05-H)
 local across=c.mid==0x250 or c.mid==0x251
 local first,last=0,16
 if c.mid==0x258 then first=1 elseif c.mid==0x260 then last=14 end
 local function point(u,v,h)
  local i,j=across and u or v,across and v or u
  return {x+i,h-H,z+j},{uv[1][1]+(uv[2][1]-uv[1][1])*i/16,uv[1][2]+(uv[3][2]-uv[1][2])*j/16}
 end
 local function strip(a,b0,p,q,h,g,shade)
  local A,U=point(a,p,h);local B,V=point(b0,p,h);local C,W=point(b0,q,g);local D,T=point(a,q,g)
  if across then quad(b.v,b.i,{A,B,C,D},{U,V,W,T},shade)
  else quad(b.v,b.i,{D,C,B,A},{T,W,V,U},shade) end
 end
 for i=0,1 do
  local p=across and 3+i*8 or 2+i*8
  local w=across and 3 or 4
  strip(first,last,p,p+1,0,H,.72)
  strip(first,last,p+1,p+w-1,H,H,1)
  strip(first,last,p+w-1,p+w,H,0,.84)
  for _,u in ipairs({first,last})do
   local tip=u==first and u+.05 or u-.05
   local A,U=point(tip,p,0);local B,V=point(tip,p+1,H);local C,W=point(tip,p+w-1,H);local D,T=point(tip,p+w,0)
   quad(b.v,b.i,{A,B,C,D},{U,V,W,T},.64)
  end
 end
end

-- Piers and jetties: the deck, its edge, its posts and the water under it.
function M.pier(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells=J.cells
 local H=shape.rustBridge and 0 or (shape.h or 16)-(c.base or 0)
 if shape.rustBridge then
  local wuv=uvFor(ts,shape.water or 0x170) or uv
  for _,d in ipairs({{0,1},{0,-1},{1,0},{-1,0}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   if n and n.shape and n.shape.kind=='water' and n.mid>=0x208 and n.mid<=0x20F then wuv=uvFor(n.ts,n.mid) or wuv;break end
  end
  plane(b.wv,b.wi,x,z,wuv,.05-(shape.h or 3))
 elseif shape.lowPier then plane(b.wv,b.wi,x,z,uv,.05-(c.base or 0))
 elseif shape.land then plane(b.v,b.i,x,z,uv,H-.3)
  -- The bank runs on behind the dock: rock from the deck down to the sea on the side of the boards.
  for d=-1,1,2 do
   local n=cells[(c.cx+d)..':'..c.cy];local ns=n and n.shape
   if ns and (ns.kind=='water' or ns.kind=='pier' and not ns.land) then
    local e,low=d<0 and x or x+16,-(c.base or 0)
    quad(b.v,b.i,{{e-d,H-.3,z},{e-d,H-.3,z+16},{e,low,z+16},{e,low,z}},uvFor(ts,0x0A9) or uv,.72)
   end
  end
 else plane(b.wv,b.wi,x,z,uvFor(ts,shape.water or 0x170) or uv,.05-(c.base or 0)) end
 local slot=ts.midToSlot[c.mid]
 if slot and ts.imageData and not c.stageHidden then
  local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
  local wood,joint={}, {}
  for py=0,15 do for px=0,15 do
   local r,g,bl=ts.imageData:getPixel(ox+px,oy+py)
   if shape.rustBridge then
    if c.mid==0x344 then wood[py*16+px]=px%8<6 and py>=1
    elseif c.mid==0x34C then wood[py*16+px]=px%8<6 and py<=14
    else wood[py*16+px]=py%8<6 end
   elseif shape.stage then
    wood[py*16+px]=py<8 and (c.mid==0x36A or (c.mid==0x369 and px>=13) or (c.mid==0x36B and px<=2))
   elseif shape.lowPier then
    -- Six-pixel boards with two-pixel seams. Leave the beach and painted shadow at sea level.
    wood[py*16+px]=px%8<6 and ((c.mid<0x230 and py>=2) or (c.mid>=0x230 and py<8))
   else wood[py*16+px]=not (bl>r+.08 and bl>g) end
  end end
  for py=0,15 do for px=0,15 do
   if not wood[py*16+px] then
    if shape.rustBridge then
     if c.mid==0x344 and py>=5 and py<=11 then joint[py*16+px]=px-(px%8)+2
     elseif c.mid==0x34C and py>=9 and py<=12 then joint[py*16+px]=px-(px%8)+2
     elseif (c.mid==0x34E or c.mid==0x346 or c.mid==0x34F or c.mid==0x347) and py%8>=6 and px>=2 and px<=13 then joint[py*16+px]=px end
    else
     local l,rr
     for k=1,2 do if px-k>=0 and wood[py*16+px-k] then l=px-k;break end end
     for k=1,2 do if px+k<=15 and wood[py*16+px+k] then rr=px+k;break end end
     if l and rr and rr-l<=3 then joint[py*16+px]=l end
    end
   end
  end end
  local function deckCell(dx,dz)
   local n=cells[(c.cx+dx)..':'..(c.cy+dz)]
   return n and n.shape and (n.shape.kind=='pier' or (n.shape.land==true)) or (n and (n.collision or 0)==0 and n.shape and n.shape.kind=='flat' and math.abs((n.base or 0)-(c.base or 0)-H)<2)
  end
  local function on(px,py)
   if px<0 then return deckCell(-1,0) and (not shape.rustBridge or wood[py*16] or (c.mid==0x344 or c.mid==0x34C)) end
   if px>15 then return deckCell(1,0) and (not shape.rustBridge or wood[py*16+15] or (c.mid==0x344 or c.mid==0x34C)) end
   if py<0 then return deckCell(0,-1) and (not shape.rustBridge or wood[px]) end
   if py>15 then return deckCell(0,1) and (not shape.rustBridge or wood[15*16+px]) end
   return wood[py*16+px] or joint[py*16+px]~=nil
  end
  local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
  local function span(a,e,r0,r1)return {{L+(R-L)*a/16,T+(B-T)*r0/16},{L+(R-L)*e/16,T+(B-T)*r0/16},{L+(R-L)*e/16,T+(B-T)*r1/16},{L+(R-L)*a/16,T+(B-T)*r1/16}} end
  local function tex(px,py)local u,v=L+(R-L)*(px+.5)/16,T+(B-T)*(py+.5)/16;return {{u,v},{u,v},{u,v},{u,v}} end
  local y1,y0=H,H-PIER_THICK
  for py=0,15 do for px=0,15 do
   local l=joint[py*16+px]
   if l then
    local sy=shape.rustBridge and (c.mid==0x34E or c.mid==0x34F or c.mid==0x346 or c.mid==0x347) and (py-(py%8)+2) or py
    quad(b.v,b.i,{{x+px,y1-1,z+py},{x+px+1,y1-1,z+py},{x+px+1,y1-1,z+py+1},{x+px,y1-1,z+py+1}},tex(l,sy),.42)
    quad(b.v,b.i,{{x+px,y0,z+py+1},{x+px+1,y0,z+py+1},{x+px+1,y0,z+py},{x+px,y0,z+py}},tex(l,sy),.5)
   end
  end end
  for py=0,15 do
   local px=0
   while px<16 do
    if wood[py*16+px] then
     local e=px;while e<15 and wood[py*16+e+1] do e=e+1 end
     quad(b.v,b.i,{{x+px,y1,z+py},{x+e+1,y1,z+py},{x+e+1,y1,z+py+1},{x+px,y1,z+py+1}},span(px,e+1,py,py+1),1)
     quad(b.v,b.i,{{x+px,y0,z+py+1},{x+e+1,y0,z+py+1},{x+e+1,y0,z+py},{x+px,y0,z+py}},tex(px,py),.5)
     local jl,jr=px>0 and joint[py*16+px-1],e<15 and joint[py*16+e+1]
     if not on(px-1,py) then quad(b.v,b.i,{{x+px,y1,z+py},{x+px,y1,z+py+1},{x+px,jl and y1-1 or y0,z+py+1},{x+px,jl and y1-1 or y0,z+py}},tex(px,py),.72) end
     if not on(e+1,py) then quad(b.v,b.i,{{x+e+1,y1,z+py+1},{x+e+1,y1,z+py},{x+e+1,jr and y1-1 or y0,z+py},{x+e+1,jr and y1-1 or y0,z+py+1}},tex(e,py),.8) end
     for k=px,e do
      if not on(k,py+1) then quad(b.v,b.i,{{x+k,y1,z+py+1},{x+k+1,y1,z+py+1},{x+k+1,y0,z+py+1},{x+k,y0,z+py+1}},tex(k,py),.85) end
      if not on(k,py-1) then quad(b.v,b.i,{{x+k+1,y1,z+py},{x+k,y1,z+py},{x+k,y0,z+py},{x+k+1,y0,z+py}},tex(k,py),.62) end
     end
     px=e+1
    else px=px+1 end
   end
  end
  if shape.post then
   local puv=uvFor(ts,shape.post[1])
   if puv then
    local u,v=puv[1][1]+(puv[3][1]-puv[1][1])*(shape.post[2]+.5)/16,puv[1][2]+(puv[3][2]-puv[1][2])*(shape.post[3]+.5)/16
    local t={{u,v},{u,v},{u,v},{u,v}}
    local low=-(c.base or 0)
    for _,pxl in ipairs(shape.posts or {9})do if wood[11*16+pxl+1] then
     local x0,x1,z0,z1=x+pxl,x+pxl+3,z+10,z+13
     quad(b.v,b.i,{{x0,y0,z1},{x1,y0,z1},{x1,low,z1},{x0,low,z1}},t,.9)
     quad(b.v,b.i,{{x1,y0,z0},{x0,y0,z0},{x0,low,z0},{x1,low,z0}},t,.6)
     quad(b.v,b.i,{{x0,y0,z0},{x0,y0,z1},{x0,low,z1},{x0,low,z0}},t,.7)
     quad(b.v,b.i,{{x1,y0,z1},{x1,y0,z0},{x1,low,z0},{x1,low,z1}},t,.8)
    end end
   end
  end
 end
end

-- What hangs from a ceiling or an edge.
function M.hang(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local M=J.scene
 local ez=shape.edge*16
 if shape.rail then
  plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv)
  if not c.stageHidden then
   quad(b.v,b.i,{{x,16,ez},{x+16,16,ez},{x+16,0,ez},{x,0,ez}},uv,.9)
   quad(b.v,b.i,{{x+16,16,ez-.6},{x,16,ez-.6},{x,0,ez-.6},{x+16,0,ez-.6}},uv,.7)
  end
 elseif not c.stageHidden then
  local d=c.cy-shape.edge
  quad(b.v,b.i,{{x,-d*16,ez},{x+16,-d*16,ez},{x+16,-(d+1)*16,ez},{x,-(d+1)*16,ez}},uv,.86)
  local sd=M.sceneDef
  if c.cx==0 and sd and sd.midLayout then
   local W=sd.midLayout.width*16
   local left,right,mid=uvFor(ts,0x2EC),uvFor(ts,0x2EE),uvFor(ts,0x2ED)
   local y0,y1=-(d+1)*16,-d*16
   for zz=0,ez-16,16 do
    if left then quad(b.v,b.i,{{0,y1,zz},{0,y1,zz+16},{0,y0,zz+16},{0,y0,zz}},left,.72) end
    if right then quad(b.v,b.i,{{W,y1,zz+16},{W,y1,zz},{W,y0,zz},{W,y0,zz+16}},right,.76) end
   end
   if mid then for xx=0,W-16,16 do quad(b.v,b.i,{{xx+16,y1,0},{xx,y1,0},{xx,y0,0},{xx+16,y0,0}},mid,.62) end end
  end
 end
end

-- The floor under a piece of furniture.
function M.underProp(J,c,b,uv)
 local ts,x,z=c.ts,c.cx*16,c.cy*16
 local cells=J.cells
 if not c.prop.recipe.noGround then
  local r=c.prop.recipe;local floorMid=Furniture.floor(c.prop)
  local raisedWater=c.primary=='general' and (c.base or 0)>=8 and floorMid==0x19E
  if (r.floorFrom=='neighbour' or raisedWater) and r.pixelGround then
   local ok={};for _,m in ipairs(r.pixelGround)do ok[m]=true end
   local ds={{0,1},{-1,0},{1,0},{0,-1},{0,2},{-2,0},{2,0},{0,-2}}
   local found
   for pass=1,2 do
    for _,d in ipairs(ds)do
     local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
     if n and not n.prop and ok[n.mid] and (pass==2 or math.abs((n.base or 0)-(c.base or 0))<8) then floorMid=n.mid;found=true;break end
    end
    if found then break end
   end
  end
  plane(b.v,b.i,x,z,uvFor(ts,floorMid) or uvFor(ts,1) or uv)
 end
end

-- A tree with a crown that is built, not a card (Fortree).
function M.canopyTree(J,c,b,uv)
 local ts,x,z,shape=c.ts,c.cx*16,c.cy*16,c.shape
 local cells,def,leaf,li,treeGroups=J.cells,J.def,J.leaf,J.li,J.treeGroups
 local CANOPY_TREES=true
 local CANOPY_LOG=false
 if c.canopyBottom==nil then
  local group,seen,queue,head={}, {[c]=true},{c},1
  local low,lowBlocked
  while queue[head]do local a=queue[head];head=head+1;group[#group+1]=a
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
    if n and not seen[n] then
     if n.shape and n.shape.canopy then seen[n]=true;queue[#queue+1]=n
     elseif (n.collision or 0)==0 and n.base and not (n.shape and n.shape.cyclingRoad=='deck') then low=math.min(low or n.base,n.base)
     elseif a.shape.fortree and n.base and not n.bldModel then lowBlocked=math.min(lowBlocked or n.base,n.base) end
    end
   end
  end
  if lowBlocked and low then low=math.min(low,lowBlocked) end
  if not low then for _,a in ipairs(group)do low=math.min(low or (a.base or 0),a.base or 0)end end
  table.sort(group,function(a,b)if a.cy~=b.cy then return a.cy<b.cy end return a.cx<b.cx end)
  local inside=function(a)return a.cx>=0 and a.cy>=0 and def and def.midLayout and a.cx<def.midLayout.width and a.cy<def.midLayout.height end
  local fortreeMap=(def and def.id)=='EM_FORTREE_CITY'
  local function fortreeWood(a)return a.shape.fortree or (fortreeMap and inside(a)) end
  local near,q,qh={}, {},1
  for _,a in ipairs(group)do
   local f
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
    if n and not (n.shape and n.shape.canopy) and (n.collision or 0)==0 and n.base and not (n.shape and n.shape.cyclingRoad=='deck') then f=math.min(f or n.base,n.base) end
   end
   if f then near[a]=f;q[#q+1]=a end
  end
  while q[qh]do local a=q[qh];qh=qh+1
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
    if n and seen[n] and near[n]==nil then near[n]=near[a];q[#q+1]=n end
   end
  end
  local lowIn
  for _,a in ipairs(group)do if fortreeWood(a) and inside(a) then
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local n=cells[(a.cx+d[1])..':'..(a.cy+d[2])]
    if n and inside(n) and not (n.shape and n.shape.canopy) and n.base then
     if (n.collision or 0)==0 and not (n.shape and n.shape.cyclingRoad=='deck') then lowIn=math.min(lowIn or n.base,n.base)
     elseif a.shape.fortree and not n.bldModel then lowIn=math.min(lowIn or n.base,n.base) end -- (as lowBlocked above)
    end
   end
  end end
  for _,a in ipairs(group)do
   if def.id=='EM_ROUTE119' then a.canopyBottom=a.base or 0
   elseif fortreeWood(a) or (fortreeMap and a.boundary) then a.canopyBottom=lowIn or low
   elseif a.hmap then a.canopyBottom=a.base or 0
   else a.canopyBottom=near[a] or low end
  end
 end
 local fv2=def and def.id=='EM_FORTREE_CITY'
 local treeY=c.canopyBottom
 if fv2 then treeY=isDeck(c) and (c.base or 0) or c.canopyBottom end
 local lift=treeY-(c.base or 0) -- vertices are lifted by c.base later
 local H=CANOPY_HEIGHT+lift
 local art=uvFor(ts,shape.topMid or c.mid) or uvFor(ts,c.mid) or uv
 plane(b.v,b.i,x,z,uvFor(ts,shape.ground) or uv,lift)
 local card
 local outside=(shape.palmCrown or ((c.mid==0x241 or c.mid==0x25C) and (cells[c.cx..':'..(c.cy-1)] or {}).shape and cells[c.cx..':'..(c.cy-1)].shape.palmCrown))
 if CANOPY_TREES and (def.id=='EM_ROUTE119' or fv2 or (not shape.fortree and (def and def.id)~='EM_FORTREE_CITY')) and not outside and not c.stageHidden then
  local top=(c.cx+c.cy)%2==0 and 0x00E or 0x00F
  local big=not fv2 and ts.midToSlot[0x1CE] and ts.midToSlot[0x1CF] and ts.midToSlot[0x1D4] and ts.midToSlot[0x1D5] and ts.midToSlot[0x1DC] and ts.midToSlot[0x1DD]
  local bigX
  if big then
   local function can(dx,dy)local n=cells[(c.cx+dx)..':'..(c.cy+dy)];return n and n.shape and n.shape.canopy and not n.shape.palmCrown end
   local k=0;while can(-k-1,0) and k<512 do k=k+1 end
   local rowHere=c.cy%2==0 or not can(0,-1)
   if rowHere and k%2==0 then bigX=can(1,0) and 16 or 8 end
   ts.canopyTreeCards=ts.canopyTreeCards or {}
   card=ts.canopyTreeCards.big
   if card==nil then
    card=V.require('NativeTreeArt').gen3({ts=ts,mid=0x1DC,shape={art={{0x1CE,0x1CF},{0x1D4,0x1D5},{0x1DC,0x1DD}},artTipRows=1,ground=shape.ground}})
    ts.canopyTreeCards.big=card
   end
   if not card then big=nil end
  end
  if big then
   if bigX then
    local seed=c.cx*73+c.cy*139
    local tx,tz=x+bigX+seed%5-2,z+11+math.floor(seed/7)%5-2
    if not V.require('NativeTreeArt').addInstance(card,treeGroups,tx,treeY,tz) then
     V.require('NativeTreeArt').appendModel(card,leaf,li,0,tx,lift,tz)
    end
   end
   card=nil;outside=true
  elseif ts.midToSlot[top] and ts.midToSlot[top+8] then
   ts.canopyTreeCards=ts.canopyTreeCards or {}
   local ck=fv2 and 'fv2'..top or top
   card=ts.canopyTreeCards[ck]
   if card==nil then
    card=V.require('NativeTreeArt').gen3({ts=ts,mid=top,shape={art={{top},{top+8}},ground=fv2 and 0 or shape.ground}})
    ts.canopyTreeCards[ck]=card
   end
  end
 end
 if card then
  local seed=c.cx*73+c.cy*139
  local tx,tz=x+8+seed%7-3,z+11+math.floor(seed/7)%5-2
  for _,rz in ipairs({tz})do
   if not V.require('NativeTreeArt').addInstance(card,treeGroups,tx,treeY,rz) then
    V.require('NativeTreeArt').appendModel(card,leaf,li,0,tx,lift,rz)
   end
  end
 elseif not outside then
  quad(b.v,b.i,{{x,H,z},{x+16,H,z},{x+16,H,z+16},{x,H,z+16}},art,1)
 end
 if CANOPY_LOG then print('canopy',c.cx,c.cy,card and 'tree' or 'box') end
 if (card or outside) and not fv2 then
  local g=uvFor(ts,shape.ground) or uv
  for _,d in ipairs({{0,1,.82},{0,-1,.62},{-1,0,.7},{1,0,.7}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   local nb=n and n.shape and n.shape.canopy and n.canopyBottom
   local nk=n and n.shape and n.shape.kind
   if not nb and n and (nk=='water' or nk=='grass' or nk=='tree' or (nk=='flat' or nk=='flowers' or nk=='sand') and (n.collision or 0)==0) and not (n.mass or n.bldModel or n.civic or n.column) then
    nb=n.base or 0
   end
   if nb and nb<treeY then
    local x0,z0,x1,z1
    if d[2]==1 then x0,z0,x1,z1=x,z+16,x+16,z+16 elseif d[2]==-1 then x0,z0,x1,z1=x+16,z,x,z
    elseif d[1]==-1 then x0,z0,x1,z1=x,z,x,z+16 else x0,z0,x1,z1=x+16,z+16,x+16,z end
    local yb=nb-(c.base or 0)
    while yb<lift-.01 do
     local yt=math.min(lift,yb+16)
     quad(b.v,b.i,{{x0,yt,z0},{x1,yt,z1},{x1,yb,z1},{x0,yb,z0}},g,d[3])
     yb=yt
    end
   end
  end
 end
 do
  local g=uvFor(ts,shape.ground) or uv
  for _,d in ipairs({{0,1,.82},{0,-1,.62},{-1,0,.7},{1,0,.7}})do
   local n=cells[(c.cx+d[1])..':'..(c.cy+d[2])]
   local nk=n and n.shape and n.shape.kind
   if n and not (n.shape and n.shape.canopy) and (nk=='flat' or nk=='grass' or nk=='flowers' or nk=='sand') and not (n.mass or n.bldModel or n.civic or n.column)
     and (n.base or 0)>treeY+.01 and not n.shape.cyclingRoad and not V.require('Gen3Fortree').isDeck(n) then -- no wall under a treetop deck or rope bridge
    local x0,z0,x1,z1
    if d[2]==1 then x0,z0,x1,z1=x+16,z+16,x,z+16 elseif d[2]==-1 then x0,z0,x1,z1=x,z,x+16,z
    elseif d[1]==-1 then x0,z0,x1,z1=x,z+16,x,z else x0,z0,x1,z1=x+16,z,x+16,z+16 end
    local yb,top=lift,(n.base or 0)-(c.base or 0)
    while yb<top-.01 do
     local yt=math.min(top,yb+16)
     quad(b.v,b.i,{{x0,yt,z0},{x1,yt,z1},{x1,yb,z1},{x0,yb,z0}},g,d[3])
     yb=yt
    end
   end
  end
 end
 local function open(dx,dz)
  if card then return false end
  local n=cells[(c.cx+dx)..':'..(c.cy+dz)]
  return not (n and n.shape and n.shape.canopy and n.canopyBottom==c.canopyBottom)
 end
 for y0=lift,(outside and lift-16 or H-16),16 do
  local y1=y0+16
  if open(0,1) then quad(b.v,b.i,{{x,y1,z+16},{x+16,y1,z+16},{x+16,y0,z+16},{x,y0,z+16}},{art[1],art[2],art[3],art[4]},.82) end
  if open(0,-1) then quad(b.v,b.i,{{x+16,y1,z},{x,y1,z},{x,y0,z},{x+16,y0,z}},{art[1],art[2],art[3],art[4]},.62) end
  if open(-1,0) then quad(b.v,b.i,{{x,y1,z},{x,y1,z+16},{x,y0,z+16},{x,y0,z}},{art[1],art[2],art[3],art[4]},.7) end
  if open(1,0) then quad(b.v,b.i,{{x+16,y1,z+16},{x+16,y1,z},{x+16,y0,z},{x+16,y0,z+16}},{art[1],art[2],art[3],art[4]},.7) end
 end
end
return M
