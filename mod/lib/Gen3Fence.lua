-- Little white fences drawn on the ground stand up as fences
local M={}
M.SPECS={
 -- Mt. Chimney's cable car station, Route 112 (general__lavaridge)
 general__lavaridge={ground=0x271,foot=12,shadow={0x296,0,13},
  across={[0x296]=true,[0x293]=true,[0x287]=true,[0x285]=true,[0x294]=true,[0x28E]=true},
  along={[0x28F]=true},cap={0x296,4,3}},
 -- the Battle Frontier's grey stake fence along the west cliff top
 general__battle_frontier_outside_west={ground=0x001,foot=12,shadow={0x149,0,13},
  grounds={0x001,0x204},as={[0x134]=0x149},across={[0x134]=true,[0x149]=true,[0x148]=true,[0x13A]=true,[0x22F]=true},along={[0x142]=true,[0x140]=true}},
 -- the grey stake fences round Route 117's fields (same art)
 general__mauville={ground=0x001,foot=12,shadow={0x149,0,13},
  across={[0x149]=true,[0x148]=true,[0x13A]=true,[0x138]=true,[0x14A]=true},along={[0x142]=true,[0x140]=true,[0x139]=true}},
 general__slateport={ground=0x001,foot=12,shadow={0x149,0,13},
  across={[0x149]=true,[0x148]=true,[0x13A]=true,[0x14A]=true,[0x133]=true,[0x141]=true},along={[0x142]=true}},
 general__island_harbor={foot=15,grounds={0x3A1,0x3A0,0x170,0x189,0x181,0x180,0x19A,0x198},
  across={[0x21F]=true,[0x3C1]=true,[0x3C5]=true,[0x22A]=true,[0x22B]=true,[0x22E]=true,[0x3C2]=true,[0x3C3]=true},along={},
  deep={[0x3C1]={2,7},[0x22A]={2,7},[0x3C5]={8,13},[0x22E]={8,13}}},
 general__rustboro={foot=12,grounds={0x2BB,0x001,0x2EA,0x2E1},ink=.5,
  across={[0x2FC]=true,[0x2A7]=true,[0x2BE]=true,[0x2BF]=true,[0x2B7]=true,[0x2D5]=true,[0x33F]=true,[0x2D7]=true,
   [0x2E9]=true,[0x2E7]=true,[0x2E6]=true,[0x2CD]=true,[0x352]=true,[0x337]=true,[0x33E]=true},
  along={[0x2DE]=true,[0x2DF]=true,[0x2EC]=true,[0x318]=true,[0x319]=true,[0x32C]=true,[0x2DC]=true,
   [0x31A]=true,[0x315]=true,[0x320]=true,[0x31D]=true,[0x2C6]=true,[0x2C7]=true,[0x321]=true,[0x31B]=true,[0x32D]=true},
  flat={[0x2B7]=true,[0x2E7]=true,[0x2E6]=true,[0x337]=true,[0x33E]=true},
  alongPanel=0x2FC},
 -- Lilycove's blue iron fences in front of the houses and the Center
 general__lilycove={ground=0x001,foot=12,shadow={0x251,1,14},
  across={[0x250]=true,[0x251]=true,[0x252]=true,[0x341]=true},along={[0x258]=true,[0x25A]=true},alongPanel=0x251},
}
M.STAKES={ground=0x001,foot=12,shadow={0x149,0,13},as={[0x134]=0x149},
 across={[0x149]=true,[0x148]=true,[0x13A]=true,[0x138]=true,[0x14A]=true,[0x133]=true,[0x141]=true,[0x134]=true},along={[0x142]=true,[0x140]=true,[0x139]=true}}
-- The same stakes on another ground, beside a building or on a ledge: {plain piece, ground}.
local function like(ground,t)local o={};for m,p in pairs(t)do o[m]={p,ground} end;return o end
M.LIKE={general__battle_frontier_outside_east=like(0x121,{[0x324]=0x138,[0x26D]=0x140,[0x322]=0x140,[0x27D]=0x140,[0x3E5]=0x148,
  [0x320]=0x13A,[0x24D]=0x142,[0x255]=0x142,[0x25D]=0x142,[0x3E7]=0x14A}),
 general__mauville=like(0x204,{[0x3B0]=0x140,[0x34E]=0x140,[0x323]=0x132,[0x34D]=0x149})}
M.LIKE.general__battle_frontier_outside_east[0x3D7]={0x142,0x001}
M.LIKE.general__mauville[0x381]={0x140,0x001}
function M.like(pair,mid)local t=M.LIKE[pair or ''];return t and t[mid] end
local function piece(c)local l=M.like(c.pair,c.mid);return l and l[1] or c.mid end
M.POST=3
M.RAIL=1.2
M.RAIL_H=7

M.POST_H=11
local postCache=setmetatable({},{__mode='k'})
local function postEnds(ts,mid)
 local cache=postCache[ts];if not cache then cache={};postCache[ts]=cache end
 if cache[mid]~=nil then return cache[mid] end
 local slot=ts.midToSlot[mid]
 if not slot or not ts.imageData then cache[mid]=false;return false end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local function px(x,y)
  local r,g,b=ts.imageData:getPixel(ox+x,oy+y)
  if ts.overImageData then local rr,gg,bb,aa=ts.overImageData:getPixel(ox+x,oy+y);if aa>.5 then return rr,gg,bb end end
  return r,g,b
 end
 local pale={}
 for y=0,15 do for x=0,15 do local r,g,b=px(x,y);pale[y*16+x]=r>.8 and g>.5 and g<.9 and b>.3 and b<.7 and r>g and g>b end end
 local function bark(x,y)local r,g,b=px(x,y);return r>g*1.15 and r>b*1.1 and r<.78 end
 local seen,ends={},{}
 for y=0,15 do for x=0,15 do
  local i=y*16+x
  if pale[i] and not seen[i] then
   local stack,x0,y0,x1,y1,n={i},x,y,x,y,0;seen[i]=true
   while #stack>0 do
    local q=table.remove(stack);n=n+1
    local qx,qy=q%16,math.floor(q/16)
    x0,y0,x1,y1=math.min(x0,qx),math.min(y0,qy),math.max(x1,qx),math.max(y1,qy)
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local nx,ny=qx+d[1],qy+d[2];local j=ny*16+nx
     if nx>=0 and ny>=0 and nx<16 and ny<16 and pale[j] and not seen[j] then seen[j]=true;stack[#stack+1]=j end
    end
   end
   if n>=6 then
    local cx=math.floor((x0+x1)/2);local rows=0
    while y1+1+rows<16 and rows<M.POST_H and bark(cx,y1+1+rows) and bark(x0+1,y1+1+rows) and bark(x1-1,y1+1+rows) do rows=rows+1 end
    ends[#ends+1]={x0,y0,x1+1,y1+1,rows}
   end
  end
 end end
 local best
 for _,e in ipairs(ends)do if not best or e[5]>best[5] then best=e end end
 for _,e in ipairs(ends)do e[6]=(e[5]>=2 and e or best) end
 cache[mid]=#ends>0 and ends or false
 return cache[mid]
end
function M.posts(c,quad,uvFor)
 local ends=postEnds(c.ts,c.mid);local uv=uvFor(c.ts,c.mid)
 if not ends or not uv then return 0 end
 local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
 local function rect(x0,y0,x1,y1)local a,b,cc,d=L+(R-L)*x0/16,T+(B-T)*y0/16,L+(R-L)*x1/16,T+(B-T)*y1/16;return {{a,b},{cc,b},{cc,d},{a,d}} end
 local X,Z=c.cx*16,c.cy*16
 local H=M.POST_H
 for _,e in ipairs(ends)do
  local w,d=e[3]-e[1],e[4]-e[2]
  local x0,x1=X+e[1],X+e[3]
  local zc=Z+(e[2]+e[4])/2
  local z0,z1=zc-w/2,zc+w/2 -- as deep as it is wide
  local zt0,zt1=zc-d/2,zc+d/2
  quad({{x0,H,zt0},{x1,H,zt0},{x1,H,zt1},{x0,H,zt1}},rect(e[1],e[2],e[3],e[4]),1)
  if zt0>z0+.01 then quad({{x0,H,z0},{x1,H,z0},{x1,H,zt0},{x0,H,zt0}},rect(e[1],e[2]+.1,e[3],e[2]+.9),1) end
  if z1>zt1+.01 then quad({{x0,H,zt1},{x1,H,zt1},{x1,H,z1},{x0,H,z1}},rect(e[1],e[4]-.9,e[3],e[4]-.1),1) end
  local s=e[6];local rows=math.max(1,math.min(s[5],H))
  local by=s[4]
  local function side(a,b,shade,u0,u1)
   local yb=H-rows
   quad({{a[1],H,a[2]},{b[1],H,b[2]},{b[1],yb,b[2]},{a[1],yb,a[2]}},rect(u0,by,u1,by+rows),shade)
   if yb>0 then quad({{a[1],yb,a[2]},{b[1],yb,b[2]},{b[1],0,b[2]},{a[1],0,a[2]}},rect(u0,by+rows-.9,u1,by+rows-.1),shade*.92) end
  end
  side({x0,z1},{x1,z1},.92,s[1],s[3])
  side({x1,z0},{x0,z0},.62,s[1],s[3])
  side({x0,z0},{x0,z1},.72,s[1],s[3])
  side({x1,z1},{x1,z0},.8,s[1],s[3])
 end
 return #ends
end
function M.kind(c)
 local like=c and M.like(c.pair,c.mid)
 if c and c.primary=='general' and (like and like[1] or c.mid)==0x132 then return 'corner',M.STAKES end
 if like then return M.STAKES.across[like[1]] and 'across' or 'along',M.STAKES end
 local s=c and M.SPECS[c.pair or '']
 if c and not (s and (s.across[c.mid] or s.along[c.mid])) and (M.STAKES.across[c.mid] or M.STAKES.along[c.mid]) then s=M.STAKES end
 if not s then return end
 if s.across[c.mid] then return 'across',s end
 if s.along[c.mid] then return 'along',s end
end

local function key(r,g,b)return math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)end
local function notFence(ts,s)
 ts.fenceNot=ts.fenceNot or {}
 local t=ts.fenceNot[s]
 if t then return t end
 t={}
 if s.ink then
  setmetatable(t,{__index=function(tt,k)
   local v=(.299*math.floor(k/65536)+.587*(math.floor(k/256)%256)+.114*(k%256))/255>=s.ink
   rawset(tt,k,v);return v
  end})
 end
 local function px(mid,x,y)
  local slot=ts.midToSlot[mid];if not slot then return end
  return ts.imageData:getPixel(slot%ts.cols*16+x,math.floor(slot/ts.cols)*16+y)
 end
 for _,gm in ipairs(s.ink and {} or s.grounds or {s.ground})do
  for y=0,15 do for x=0,15 do local r,g,b=px(gm,x,y);if r then t[key(r,g,b)]=true end end end
 end
 if s.shadow then local r,g,b=px(s.shadow[1],s.shadow[2],s.shadow[3]);if r then t[key(r,g,b)]=true end end
 ts.fenceNot[s]=t
 return t
end

local function lumOf(r,g,b)return .299*r+.587*g+.114*b end
function M.extrude(c,cells,quad,uvFor,h,light,cool,maskGround)
 local ts=c.ts;local slot=ts.midToSlot[c.mid];local uv=uvFor(ts,c.mid)
 if not slot or not uv or not ts.imageData then return end
 local ground={}
 if maskGround and ts.midToSlot[maskGround] then
  local sl=ts.midToSlot[maskGround];local gx,gy=sl%ts.cols*16,math.floor(sl/ts.cols)*16
  for y=0,15 do for x=0,15 do local r,g,b=ts.imageData:getPixel(gx+x,gy+y);ground[key(r,g,b)]=true end end
 elseif not light then
  for dy=-1,1 do for dx=-1,1 do
   local n=cells[(c.cx+dx)..':'..(c.cy+dy)]
   if n and n~=c and (n.collision or 0)==0 and n.ts==ts and ts.midToSlot[n.mid] then
    local sl=ts.midToSlot[n.mid];local ox,oy=sl%ts.cols*16,math.floor(sl/ts.cols)*16
    for y=0,15 do for x=0,15 do local r,g,b=ts.imageData:getPixel(ox+x,oy+y);ground[key(r,g,b)]=true end end
   end
  end end
 end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local mask={}
 for y=0,15 do for x=0,15 do
  local r,g,b=ts.imageData:getPixel(ox+x,oy+y)
  if light then mask[y*16+x]=lumOf(r,g,b)>=light else mask[y*16+x]=not ground[key(r,g,b)] end
  if (cool or c.shape.planks) and r>b+.03 then mask[y*16+x]=false end
 end end
 local function on(x,y)return x>=0 and x<16 and y>=0 and y<16 and mask[y*16+x] end
 local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
 local function px(x,y)local u=L+(R-L)*(x+.5)/16;local v=T+(B-T)*(y+.5)/16;return {{u,v},{u,v},{u,v},{u,v}} end
 local X,Z=c.cx*16,c.cy*16
 -- Narrow bike rails stand on the paired posts drawn in the river shadow.
 if c.shape.planks and c.riverLevel and c.riverLevel<c.base and ts.midToSlot[0x0F5] then
  local t=uvFor(ts,0x0F5)
  local u=t[1][1]+(t[3][1]-t[1][1])*3.5/16
  local v=t[1][2]+(t[3][2]-t[1][2])*5.5/16
  local tex={{u,v},{u,v},{u,v},{u,v}}
  local foot=c.riverLevel-c.base
  local function post(x,z)
   local function side(a,b,d,e,shade)
    quad({{X+a,0,Z+b},{X+d,0,Z+e},{X+d,foot,Z+e},{X+a,foot,Z+b}},tex,shade)
   end
   side(x,z,x+2,z,.7);side(x+2,z,x+2,z+2,.8)
   side(x+2,z+2,x,z+2,1);side(x,z+2,x,z,.85)
  end
  for _,i in ipairs({3,11})do
   if on(i,13) then post(i,13) elseif on(7,i) then post(7,i) end
  end
 end
 for y=0,15 do
  local x=0
  while x<16 do
   if on(x,y) then
    local a=x;while x<16 and on(x,y) do x=x+1 end
    local b=x
    local u0,u1=L+(R-L)*a/16,L+(R-L)*b/16;local v0,v1=T+(B-T)*y/16,T+(B-T)*(y+1)/16
    quad({{X+a,h,Z+y},{X+b,h,Z+y},{X+b,h,Z+y+1},{X+a,h,Z+y+1}},{{u0,v0},{u1,v0},{u1,v1},{u0,v1}},1)
    if c.shape.planks then quad({{X+a,0,Z+y+1},{X+b,0,Z+y+1},{X+b,0,Z+y},{X+a,0,Z+y}},{{u0,v1},{u1,v1},{u1,v0},{u0,v0}},.6) end
    local function body(k,step)
     for i=0,3 do local q=k+i*step
      if q>=a and q<b then local r,g,bb=ts.imageData:getPixel(ox+q,oy+y);if lumOf(r,g,bb)>.42 then return px(q,y) end end
     end
     return px(k,y)
    end
    quad({{X+a,h,Z+y},{X+a,h,Z+y+1},{X+a,0,Z+y+1},{X+a,0,Z+y}},body(a,1),.74)
    quad({{X+b,h,Z+y+1},{X+b,h,Z+y},{X+b,0,Z+y},{X+b,0,Z+y+1}},body(b-1,-1),.8)
    for k=a,b-1 do
     if not on(k,y+1) then
      local by,bl=y,-1
      for yy=y,math.max(0,y-2),-1 do if on(k,yy) then local r,g,b=ts.imageData:getPixel(ox+k,oy+yy);local l=lumOf(r,g,b);if l>bl then bl,by=l,yy end end end
      quad({{X+k,h,Z+y+1},{X+k+1,h,Z+y+1},{X+k+1,0,Z+y+1},{X+k,0,Z+y+1}},px(k,by),.88)
     end
     if not on(k,y-1) then
      local by=y
      for yy=y,math.min(15,y+3) do if on(k,yy) then local r,g,bb=ts.imageData:getPixel(ox+k,oy+yy);if lumOf(r,g,bb)>.42 then by=yy;break end end end
      quad({{X+k+1,h,Z+y},{X+k,h,Z+y},{X+k,0,Z+y},{X+k+1,0,Z+y}},px(k,by),.64)
     end
    end
   else x=x+1 end
  end
 end
end

function M.overInk(c)
 local ts=c.ts;local slot=ts.midToSlot[c.mid]
 if not slot or not ts.overImageData then return false end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local n=0
 for y=0,15,2 do for x=0,15,2 do local _,_,_,a=ts.overImageData:getPixel(ox+x,oy+y);if a>.5 then n=n+1 end end end
 return n>=6
end
-- The pale coping and the shaded stone face are drawn on different tiles.
local function stoneRail(c,quad,uvFor)
 local top,face=uvFor(c.ts,0x232),uvFor(c.ts,0x234)
 if not top or not face then return end
 local function crop(t,l,r,a,b)
  local function at(u,v)return {t[1][1]+(t[3][1]-t[1][1])*u/16,t[1][2]+(t[3][2]-t[1][2])*v/16} end
  return {at(l,a),at(r,a),at(r,b),at(l,b)}
 end
 local x,z,h=c.cx*16,c.cy*16,13
 local lid,wall=crop(top,1,15,0,16),crop(face,0,16,2,15)
 quad({{x,h,z},{x+16,h,z},{x+16,h,z+16},{x,h,z+16}},lid,1)
 quad({{x,h,z+16},{x+16,h,z+16},{x+16,0,z+16},{x,0,z+16}},wall,.88)
 quad({{x+16,h,z},{x,h,z},{x,0,z},{x+16,0,z}},wall,.66)
 quad({{x,h,z},{x,h,z+16},{x,0,z+16},{x,0,z}},wall,.76)
 quad({{x+16,h,z+16},{x+16,h,z},{x+16,0,z},{x+16,0,z+16}},wall,.8)
end
-- The low white rail (white blocks in a grey frame) is one system: the General tileset draws it and
-- several secondaries have copies of their own. Every piece is built from its own drawing.
local function ids(t)local s={};for _,m in ipairs(t)do s[m]=true end;return s end
M.RAIL_H5=5
M.WHITE={general=ids({0x03D,0x03E,0x03F,0x045,0x047,0x04D,0x04E,0x04F,0x055,0x056,0x057,0x05D,0x05F,0x065,0x066,0x067}),
 battle_frontier_outside_west=ids({0x21B,0x21C,0x21D,0x22A,0x22B,0x257,0x25F,0x261,0x262,0x265,0x266,0x267,0x26C,0x26D,0x26F,0x274,0x275}),
 battle_frontier_outside_east=ids({0x398,0x3A0,0x3A1,0x3AF,0x3B1,0x3B3,0x3B7,0x3BB,0x3BC,0x3BF,0x3C0,0x3C1,0x3C2,0x3C3,0x3C7,0x3C8,0x3C9,
  0x3CA,0x3CB,0x3CC,0x3CF,0x3D0,0x3D1,0x3D2,0x3DF}),
 slateport=ids({0x234,0x23C,0x245,0x24D,0x255,0x25D,0x27E,0x2B8,0x2B9,0x2BA,0x2BB,0x2C7,0x2CF,0x2FE,0x2FF}),
 mauville=ids({0x357,0x367}),
 rustboro=ids({0x353,0x354,0x355})}
-- A flag's pole stands on these: the rail is built here, the pole stays with the flag (Gen3Objects).
M.WHITE_POLE={battle_frontier_outside_west=ids({0x3CD,0x3D6,0x3D7,0x3F5,0x3FD}),battle_frontier_outside_east=ids({0x3F9,0x3F5,0x3FD})}
function M.whitePiece(primary,secondary,mid)
 if primary~='general' then return end
 local p=M.WHITE_POLE[secondary];if p and p[mid] then return 'pole' end
 local s=mid<0x200 and M.WHITE.general or M.WHITE[secondary]
 return s and s[mid] and 'rail' or nil
end
local PAVE=0x05E
local whiteCache=setmetatable({},{__mode='k'})
-- top[i]: column its colour comes from; face[i]={first row, last row}; sea[i]; every i=y*16+x
local function whiteCut(ts,mid,pole)
 local cache=whiteCache[ts];if not cache then cache={};whiteCache[ts]=cache end
 if cache[mid] then return cache[mid] end
 local function reader(m)
  local sl=ts.midToSlot[m];if not sl then return end
  local ox,oy=sl%ts.cols*16,math.floor(sl/ts.cols)*16
  return function(x,y)
   if ts.overImageData then local r,g,b,a=ts.overImageData:getPixel(ox+x,oy+y);if a>.5 then return r,g,b end end
   return ts.imageData:getPixel(ox+x,oy+y)
  end
 end
 local px=reader(mid);if not px then return end
 local white,rail,sea,ink={},{},{},{}
 local seaKey={};local sp=reader(0x170)
 if sp then for y=0,15 do for x=0,15 do seaKey[key(sp(x,y))]=true end end end
 for y=0,15 do for x=0,15 do
  local i=y*16+x;local r,g,b=px(x,y);local l=lumOf(r,g,b)
  local flat=math.max(r,g,b)-math.min(r,g,b)<=.04
  white[i]=l>=.97 or nil
  rail[i]=(white[i] or flat and l>.45 and l<.7) and x or nil
  if not rail[i] then
   sea[i]=seaKey[key(r,g,b)] or nil
   if pole and l<.6 then ink[i]=true end
  end
 end end
 -- loose specks and grey art that no white block belongs to are not rail
 local seen={}
 for i=0,255 do if rail[i] and not seen[i] then
  local stack,part,w={i},{},0;seen[i]=true
  while #stack>0 do
   local q=table.remove(stack);part[#part+1]=q;if white[q] then w=w+1 end
   local qx,qy=q%16,math.floor(q/16)
   for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
    local nx,ny=qx+d[1],qy+d[2];local j=ny*16+nx
    if nx>=0 and ny>=0 and nx<16 and ny<16 and rail[j] and not seen[j] then seen[j]=true;stack[#stack+1]=j end
   end
  end
  if w<4 and not pole then for _,q in ipairs(part)do rail[q]=nil end end
 end end
 -- the pole hides a strip of its rail: the rail runs on behind it
 if pole then
  for y=0,15 do
   local a,b
   for x=0,15 do if rail[y*16+x] then a=a or x;b=x end end
   if a and b-a>=5 then
    local n=0;for x=a,b do if rail[y*16+x] then n=n+1 end end
    if n>=4 then for x=a,b do local i=y*16+x
     if not rail[i] and ink[i] then
      for d=1,15 do
       if x+d<=b and rail[i+d]==x+d then rail[i]=x+d;break end
       if x-d>=a and rail[i-d]==x-d then rail[i]=x-d;break end
      end
      ink[i]=nil
     end
    end end
   end
  end
 end
 -- The grey rows under a white block are its south face, not its top.
 local face,ends={},{}
 for x=0,15 do for y=0,15 do
  if rail[y*16+x] and not (y<15 and rail[(y+1)*16+x]) then
   local n,yy=0,y
   while yy>=0 and rail[yy*16+x] and not white[yy*16+(rail[yy*16+x])] do n=n+1;yy=yy-1 end
   if n>=3 and yy>=0 and rail[yy*16+x] then ends[x..':'..y]={math.max(yy+1,y-3),y} else ends[x..':'..y]=false end
  end
 end end
 for _=1,3 do for x=0,15 do for y=0,15 do
  local k=x..':'..y
  if ends[k]==false then
   local e=ends[(x-1)..':'..y] or ends[(x+1)..':'..y]
   if e then
    local ok=true;for yy=e[1],e[2] do if not rail[yy*16+x] then ok=false end end
    if ok then ends[k]=e end
   end
  end
 end end end
 for k,e in pairs(ends)do if e then
  local x=tonumber(k:match('^(%d+)'))
  for yy=e[1],e[2] do face[yy*16+x]=e end
 end end
 local top={}
 for i=0,255 do if rail[i] and not face[i] then top[i]=rail[i] end end
 local out={top=top,face=face,rail=rail,sea=sea,ink=ink,px=px}
 cache[mid]=out;return out
end
function M.offRail(ts,mid,mask)
 local cut=whiteCut(ts,mid,true);if not cut then return mask end
 local out={}
 for k,v in pairs(mask)do
  local r,g,b=cut.px(k%16,math.floor(k/16))
  if lumOf(r,g,b)<.6 and math.max(r,g,b)-math.min(r,g,b)>.04 then out[k]=v end
 end
 return out
end
function M.white(c,quad,uvFor,cells)
 local ts=c.ts;local uv=uvFor(ts,c.mid)
 if not uv or not ts.imageData then return end
 local cut=whiteCut(ts,c.mid,c.shape.whiteRail=='pole');if not cut then return end
 local X,Z,h=c.cx*16,c.cy*16,M.RAIL_H5
 local function rect(t,x0,y0,x1,y1)
  local L,T,R,B=t[1][1],t[1][2],t[3][1],t[3][2]
  local a,b,cc,d=L+(R-L)*x0/16,T+(B-T)*y0/16,L+(R-L)*x1/16,T+(B-T)*y1/16
  return {{a,b},{cc,b},{cc,d},{a,d}}
 end
 local function dot(t,x,y)return rect(t,x+.4,y+.4,x+.6,y+.6) end
 local function near(dx,dy)
  local n=cells and cells[(c.cx+dx)..':'..(c.cy+dy)]
  if n and n.ts==ts and (n.base or 0)==(c.base or 0) then return n end
 end
 local cutOf={}
 local function top(x,y)
  if x>=0 and y>=0 and x<16 and y<16 then return cut.top[y*16+x] end
  local dx,dy=x<0 and -1 or x>15 and 1 or 0,y<0 and -1 or y>15 and 1 or 0
  local k=dx*3+dy
  if cutOf[k]==nil then
   local n=near(dx,dy)
   cutOf[k]=n and n.shape and n.shape.whiteRail and whiteCut(ts,n.mid,n.shape.whiteRail=='pole') or false
  end
  return cutOf[k] and cutOf[k].top[(y%16)*16+x%16]
 end
 local pave=uvFor(ts,PAVE)
 -- ground: the sea at the foot is a paved edge, and where the south face was drawn the ground runs on
 local function floor(x0,x1,y0,y1,t)quad({{X+x0,.05,Z+y0},{X+x1,.05,Z+y0},{X+x1,.05,Z+y1},{X+x0,.05,Z+y1}},t,1) end
 if pave then
  for y=0,15 do
   local x=0
   while x<16 do
    if cut.sea[y*16+x] or cut.ink[y*16+x] then
     local a=x;while x<16 and (cut.sea[y*16+x] or cut.ink[y*16+x]) do x=x+1 end
     floor(a,x,y,y+1,rect(pave,a,y,x,y+1))
    else x=x+1 end
   end
  end
 end
 for x=0,15 do for y=0,15 do
  local f=cut.face[y*16+x]
  if f and f[1]==y then
   local sx,sy,st
   local function try(cutter,xx,yy,t)
    local i=yy*16+xx
    if sx or cutter and (cutter.rail[i] or cutter.sea[i] or cutter.ink[i]) then return end
    sx,sy,st=xx,yy,t
   end
   if f[2]<15 then try(cut,x,f[2]+1,uv)
   else local n=near(0,1);if n and not (n.shape and (n.shape.whiteRail or n.shape.kind=='water')) and (n.collision or 0)==0 then try(nil,x,0,uvFor(ts,n.mid)) end end
   for yy=y-1,0,-1 do try(cut,x,yy,uv) end
   if sx and st then floor(x,x+1,y,f[2]+1,dot(st,sx,sy)) elseif pave then floor(x,x+1,y,f[2]+1,rect(pave,x,y,x+1,f[2]+1)) end
  end
 end end
 -- top: rows with the same span are one quad
 local open={}
 for y=0,16 do
  local now={}
  local x=0
  while y<16 and x<16 do
   local s=cut.top[y*16+x]
   if s==x then
    local a=x;while x<16 and cut.top[y*16+x]==x do x=x+1 end
    local k=a..':'..x;now[k]=open[k] or {a,x,y}
   elseif s then
    quad({{X+x,h,Z+y},{X+x+1,h,Z+y},{X+x+1,h,Z+y+1},{X+x,h,Z+y+1}},dot(uv,s,y),1);x=x+1
   else x=x+1 end
  end
  for k,o in pairs(open)do if not now[k] then
   quad({{X+o[1],h,Z+o[3]},{X+o[2],h,Z+o[3]},{X+o[2],h,Z+y},{X+o[1],h,Z+y}},rect(uv,o[1],o[3],o[2],y),1)
  end end
  open=now
 end
 -- sides: one quad per run of the same colour; the drawn south face stands under its own block
 local function side(dx,dy,shade)
  for line=0,15 do
   local run
   local function close()
    if not run then return end
    local a,b,t=run.a,run.b,dot(uv,run.sx,run.sy)
    if run.f then t=rect(uv,a,run.f[1],b,run.f[2]+1) end
    if dy==1 then quad({{X+a,h,Z+line+1},{X+b,h,Z+line+1},{X+b,0,Z+line+1},{X+a,0,Z+line+1}},t,shade)
    elseif dy==-1 then quad({{X+b,h,Z+line},{X+a,h,Z+line},{X+a,0,Z+line},{X+b,0,Z+line}},t,shade)
    elseif dx==-1 then quad({{X+line,h,Z+a},{X+line,h,Z+b},{X+line,0,Z+b},{X+line,0,Z+a}},t,shade)
    else quad({{X+line+1,h,Z+b},{X+line+1,h,Z+a},{X+line+1,0,Z+a},{X+line+1,0,Z+b}},t,shade) end
    run=nil
   end
   for p=0,15 do
    local x,y=dx==0 and p or line,dx==0 and line or p
    local s=cut.top[y*16+x]
    if s and not top(x+dx,y+dy) then
     local f=dy==1 and y<15 and cut.face[(y+1)*16+x] or nil
     local k=f or key(cut.px(s,y))
     if run and run.k==k then run.b=p+1 else close();run={a=p,b=p+1,k=k,f=f,sx=s,sy=y} end
    else close() end
   end
   close()
  end
 end
 side(0,1,.88);side(0,-1,.66);side(-1,0,.76);side(1,0,.8)
end
-- The middle of a north-south stake run inside its tile.
local function runX(ts,mid,no)
 local slot=ts.midToSlot[mid];if not slot then return end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local a,b
 for x=0,15 do
  local n=0
  for y=0,15 do
   local r,g,bb=ts.imageData:getPixel(ox+x,oy+y)
   if ts.overImageData then local rr,gg,b2,al=ts.overImageData:getPixel(ox+x,oy+y);if al>.5 then r,g,bb=rr,gg,b2 end end
   if not no[key(r,g,bb)] then n=n+1 end
  end
  if n>=10 then a=a or x;b=x end
 end
 return a and (a+b+1)/2
end
-- The wooden railing round the Battle Arena's deck: two rails on short struts between posts with a dark cap. The 2D art
-- shows the south and north sides from the front and the two long sides from above, so all sides use the front's section.
-- post: the side of the tile with a post; row: a run east-west ('front' or 'back'); side: a run north-south.
M.DECKRAIL={general__battle_frontier_outside_east={
 [0x285]={side='W',ground=0x286},[0x295]={side='W',ground=0x286},[0x297]={side='E',ground=0x286},[0x2D2]={side='E',ground=0x286},
 [0x29D]={row='front',post='W',ground=0x29E},[0x2DA]={row='front',post='E',ground=0x29E},
 [0x2D9]={row='front',ground=0x29E},[0x28C]={row='front',ground=0x29E},
 [0x27F]={row='back',post='W',ground=0x071},[0x28F]={row='back',post='E',ground=0x071},[0x28E]={row='back',ground=0x071},
 -- deck boards on which the art shows the upper half of the south railing
 [0x2D1]={ground=0x286},[0x2A7]={ground=0x2AD},[0x2AF]={ground=0x2AD},[0x358]={ground=0x2AD},[0x284]={ground=0x2AD}}}
function M.deckPiece(pair,mid)local t=M.DECKRAIL[pair or ''];return t and t[mid] end
local LINE={front=8,back=12} -- where the run stands inside its tile
local function deckRail(c,quad,uvFor,cells)
 local d=M.deckPiece(c.pair,c.mid);if not d or not (d.row or d.side) then return end
 local ts,X,Z=c.ts,c.cx*16,c.cy*16
 local rail,post=uvFor(ts,0x2D1),uvFor(ts,0x295);if not rail or not post then return end
 local function rect(t,x0,y0,x1,y1)
  local L,T,R,B=t[1][1],t[1][2],t[3][1],t[3][2]
  local a,b,e,f=L+(R-L)*x0/16,T+(B-T)*y0/16,L+(R-L)*x1/16,T+(B-T)*y1/16
  return {{a,b},{e,b},{e,f},{a,f}}
 end
 local function dot(t,x,y)return rect(t,x+.4,y+.4,x+.6,y+.6) end
 local function box(x0,y0,z0,x1,y1,z1,side,top)
  quad({{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},top,1)
  quad({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},side,.92)
  quad({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},side,.7)
  quad({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},side,.78)
  quad({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},side,.84)
 end
 local bar,light,strut=rect(rail,1,8,15,12),dot(rail,8,9),dot(post,3,12)
 -- One stretch of railing; ns: it runs north-south at middle line m, else east-west.
 local function run(ns,m,a,b)
  if b-a<.5 then return end
  local function piece(p,q,w,y0,y1,s,t)
   if ns then box(m-w,y0,p,m+w,y1,q,s,t) else box(p,y0,m-w,q,y1,m+w,s,t) end
  end
  piece(a,b,1.5,12,16,bar,light);piece(a,b,1.5,4,8,bar,light)
  for s=math.floor(a/8)*8+2,b,8 do if s>=a and s+4<=b then piece(s,s+4,1,0,4,rect(post,2,9,6,13),strut) end end
 end
 local function mid(side)return X+(side=='W' and 4 or 12) end
 if d.side then return run(true,mid(d.side),Z,Z+16) end
 local z=Z+LINE[d.row]
 run(false,z,d.post=='W' and X+8 or X,d.post=='E' and X+8 or X+16)
 if not d.post then return end
 local x=mid(d.post)
 box(x-4,0,z-4,x+4,18,z+4,rect(post,0,8,8,16),strut)
 box(x-4.5,18,z-4.5,x+4.5,22,z+4.5,dot(post,1,3),dot(post,1,3))
 box(x-3,22,z-3,x+3,23,z+3,dot(post,3,1),dot(post,3,1))
 local n=cells and cells[c.cx..':'..(c.cy+(d.row=='front' and -1 or 1))]
 local side=n and M.deckPiece(n.pair,n.mid)
 if side and side.side==d.post then
  if d.row=='front' then run(true,x,Z,z-4) else run(true,x,z+4,Z+16) end
 end
end
-- A mooring post: a short round shaft with a wider round head that leans to the east, on the paving of the quay.
M.BOLLARD={general__slateport={[0x32D]={ground=0x202}}}
function M.bollard(pair,mid)local t=M.BOLLARD[pair or ''];return t and t[mid] end
local function bollard(c,quad,uvFor)
 local uv=uvFor(c.ts,c.mid);if not uv then return end
 local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
 local function dot(x,y)local u,v=L+(R-L)*(x+.5)/16,T+(B-T)*(y+.5)/16;return {{u,v},{u,v},{u,v},{u,v}} end
 local X,Z,N=c.cx*16,c.cy*16,12
 local white,blue,shade=dot(3,5),dot(9,4),dot(8,9)
 local function ring(x,z,r)local o={};for i=0,N do local a=i/N*2*math.pi;o[i]={x+r*math.cos(a),z+r*math.sin(a),a} end;return o end
 local function wall(a,b,y0,y1)
  for i=0,N-1 do
   local m=(a[i][3]+a[i+1][3])/2 -- the sun side (south-west) is white, the far side is in the blue shade
   local lit=math.sin(m)*.6-math.cos(m)*.8
   quad({{b[i+1][1],y1,b[i+1][2]},{b[i][1],y1,b[i][2]},{a[i][1],y0,a[i][2]},{a[i+1][1],y0,a[i+1][2]}},lit>.1 and white or lit>-.7 and blue or shade,.86+.1*lit)
  end
 end
 local function lid(a,x,z,y,t)
  for i=0,N-1,2 do local p,q,r=a[i],a[i+1],a[i+2];quad({{x,y,z},{p[1],y,p[2]},{q[1],y,q[2]},{r[1],y,r[2]}},t,1) end
 end
 local x,z=X+6.5,Z+10
 local foot,neck,low,head,top=ring(x,z,4.2),ring(x,z,3.6),ring(x+1.2,z,5.4),ring(x+1.4,z,5.6),ring(x+1.4,z,4)
 wall(foot,neck,0,6);wall(neck,low,6,7.5);wall(low,head,7.5,10.5);wall(head,top,10.5,12);lid(top,x+1.4,z,12,blue)
end
function M.append(c,quad,uvFor,cells)
 if c.shape.bollard then return bollard(c,quad,uvFor) end
 if c.shape.deckRail then return deckRail(c,quad,uvFor,cells) end
 if c.shape.whiteRail then return M.white(c,quad,uvFor,cells) end
 if c.shape.stoneRail then return stoneRail(c,quad,uvFor) end
 local kind,s=M.kind(c);if not kind then return end
 local ts=c.ts
 local art=s.as and s.as[c.mid] or piece(c)
 local slot=ts.midToSlot[art];local uv=uvFor(ts,art)
 if not slot or not uv or not ts.imageData then return end
 local no=notFence(ts,s)
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local function pix(x,y)
  local r,g,b=ts.imageData:getPixel(ox+x,oy+y)
  if ts.overImageData then local rr,gg,bb,aa=ts.overImageData:getPixel(ox+x,oy+y)
   if aa>.5 then return rr,gg,bb end end
  return r,g,b
 end
 local function fence(x,y)
  if x<0 or x>15 or y<0 or y>15 then return false end
  local r,g,b=pix(x,y)
  return not no[key(r,g,b)]
 end
 local function swatch(x,y)
  local u=uv[1][1]+(uv[2][1]-uv[1][1])*(x+.5)/16
  local v=uv[1][2]+(uv[3][2]-uv[1][2])*(y+.5)/16
  return {{u,v},{u,v},{u,v},{u,v}}
 end
 local function box(x0,y0,z0,x1,y1,z1,t)
  quad({{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},t,1)
  quad({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},t,.88)
  quad({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},t,.66)
  quad({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},t,.76)
  quad({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},t,.8)
 end
 local X,Z=c.cx*16,c.cy*16
 if kind=='corner' then
  -- The north rails meet the west run at the white-capped stake; a run that ends here has no west rail.
  local joinsWest=not M.like(c.pair,c.mid) or M.kind(cells and cells[(c.cx-1)..':'..c.cy])
  local rail=swatch(2,8)
  box(X+2,0,Z+10,X+6,M.RAIL_H+2,Z+13,rail)
  box(X+2,M.RAIL_H+2,Z+10,X+6,M.RAIL_H+3,Z+13,swatch(3,1))
  for h=M.RAIL_H-6,M.RAIL_H-2,4 do
   box(X+4-M.RAIL/2,h,Z,X+4+M.RAIL/2,h+2,Z+10,rail)
   if joinsWest then box(X,h,Z+13-M.RAIL,X+2,h+2,Z+13,rail) end
  end
  return
 end
 if kind=='across' then
  local zf=Z+s.foot+1
  -- A north-south run of stakes that meets a row: its rails go on into the row.
  if cells and s.shadow and s.shadow[1]==0x149 then
   for _,dz in ipairs({-1,1})do
    local n=cells[c.cx..':'..(c.cy+dz)]
    local nk=n and n.pair==c.pair and n.base==c.base and M.kind(n)
    local nx=nk=='along' and runX(ts,piece(n),no)
    if nx and not (c.pair=='general__mauville' and c.mid==0x14A) then
     local rail=swatch(2,8)
     for h=M.RAIL_H-6,M.RAIL_H-2,4 do
      if dz<0 then box(X+nx-M.RAIL/2,h,Z,X+nx+M.RAIL/2,h+2,zf-M.POST,rail)
      else box(X+nx-M.RAIL/2,h,zf,X+nx+M.RAIL/2,h+2,Z+16,rail) end
     end
    end
   end
   -- A lone corner post reaches the row east of it.
   local e=(c.mid==0x141 or c.mid==0x133) and cells[(c.cx+1)..':'..c.cy]
   if e and M.kind(e)=='across' then
    for h=M.RAIL_H-6,M.RAIL_H-2,4 do box(X+12,h,zf-M.POST,X+16,h+2,zf-M.POST+M.RAIL,swatch(11,8)) end
   end
  end
  -- The east post of 14A also receives the two north-south rails of 142.
  if c.pair=='general__mauville' and c.mid==0x14A then
   local rail=swatch(11,8)
   for h=M.RAIL_H-6,M.RAIL_H-2,4 do
    box(X+12-M.RAIL/2,h,Z,X+12+M.RAIL/2,h+2,zf-M.POST,rail)
   end
  end
  local flat=s.flat and s.flat[c.mid]
  local bodySw
  do local votes,bn={},0
   for y=0,s.foot do for x=0,15 do if fence(x,y) then
    local r,g,b=pix(x,y)
    if lumOf(r,g,b)>.42 then local k=key(r,g,b);votes[k]=(votes[k] or 0)+1
     if votes[k]>bn then bn=votes[k];bodySw=swatch(x,y) end end
   end end end
  end
  local foot=0
  for y=0,s.foot do for x=0,15 do if fence(x,y) then foot=y;break end end end
  if foot==0 then foot=s.foot end
  for x=0,15 do
   local top
   for y=0,foot do if fence(x,y) then top=top or y end end
   if top then
    local rows=0
    for y=top,foot do if fence(x,y) then rows=rows+1 end end
    local post=rows>=(foot-top+1)-1
    for y=top,foot do if fence(x,y) then
     local h1=foot-y+1
     local d=post and M.POST or M.RAIL
     local dp=s.deep and s.deep[c.mid]
     local deepCol=dp and x>=dp[1] and x<=dp[2]
     if deepCol then
      d=16
      box(X+x,h1-1,zf-d,X+x+1,h1,zf,bodySw or swatch(x,y))
      quad({{X+x,h1,zf+.02},{X+x+1,h1,zf+.02},{X+x+1,h1-1,zf+.02},{X+x,h1-1,zf+.02}},swatch(x,y),.88)
     elseif flat and d==M.RAIL then
      quad({{X+x,h1,zf},{X+x+1,h1,zf},{X+x+1,h1-1,zf},{X+x,h1-1,zf}},swatch(x,y),.88)
      quad({{X+x+1,h1,zf-d},{X+x,h1,zf-d},{X+x,h1-1,zf-d},{X+x+1,h1-1,zf-d}},swatch(x,y),.66)
     else
      box(X+x,h1-1,zf-d,X+x+1,h1,zf,swatch(x,y))
      if y==top then
       local lit
       for yy=top,math.min(foot,top+3) do
        if fence(x,yy) then local r,g,b=pix(x,yy)
         if lumOf(r,g,b)>.42 then lit=swatch(x,yy);break end
        end
       end
       lit=lit or bodySw
       if lit then quad({{X+x,h1+.02,zf-d},{X+x+1,h1+.02,zf-d},{X+x+1,h1+.02,zf},{X+x,h1+.02,zf}},lit,1) end
      end
     end
    end end
   end
  end
 else
  local cols={}
  for x=0,15 do
   local n=0
   for y=0,15 do if fence(x,y) then n=n+1 end end
   if n>=10 then cols[#cols+1]=x end
  end
  if #cols==0 then return end
  local xa,xb=X+cols[1],X+cols[#cols]+1
  local cx=(xa+xb)/2
  local ref=s.alongPanel and ts.midToSlot[s.alongPanel]
  if ref then
   local rox,roy=ref%ts.cols*16,math.floor(ref/ts.cols)*16
   local ruv=uvFor(ts,s.alongPanel)
   local function rfence(x,y)
    x=x%16
    local r,g,b=ts.imageData:getPixel(rox+x,roy+y)
    return not no[key(r,g,b)]
   end
   local function rsw(x,y)
    x=x%16
    local u=ruv[1][1]+(ruv[2][1]-ruv[1][1])*(x+.5)/16
    local v=ruv[1][2]+(ruv[3][2]-ruv[1][2])*(y+.5)/16
    return {{u,v},{u,v},{u,v},{u,v}}
   end
   local onRow={}
   for y=0,15 do for _,x in ipairs(cols)do if fence(x,y) then onRow[y]=true;break end end end
   -- Return the blue panel to the crossbar inside each corner tile.
   local first,last=0,15
   if cells and c.pair=='general__lilycove' then
    local north,south=cells[c.cx..':'..(c.cy-1)],cells[c.cx..':'..(c.cy+1)]
    if north and north.pair==c.pair and s.across[north.mid] then first=s.foot-15 end
    if south and south.pair==c.pair and s.across[south.mid] then last=16+s.foot-M.POST end
   end
   for k=first,last do if k<0 or k>15 or onRow[k] then
    local top,rows
    for y=0,s.foot do if rfence(k,y) then top=top or y end end
    if top then
     rows=0;for y=top,s.foot do if rfence(k,y) then rows=rows+1 end end
     local post=rows>=(s.foot-top+1)-1
     for y=top,s.foot do if rfence(k,y) then
      local h1=s.foot-y+1
      local t=rsw(k,y)
      if post then
       local d=M.POST/2
       box(cx-d,h1-1,Z+k,cx+d,h1,Z+k+1,t)
      else
       local d=M.RAIL/2
       quad({{cx-d,h1,Z+k+1},{cx-d,h1,Z+k},{cx-d,h1-1,Z+k},{cx-d,h1-1,Z+k+1}},t,.76)
       quad({{cx+d,h1,Z+k},{cx+d,h1,Z+k+1},{cx+d,h1-1,Z+k+1},{cx+d,h1-1,Z+k}},t,.8)
       if not (onRow[k-1] and rfence(math.max(0,k-1),y)) then quad({{cx+d,h1,Z+k},{cx-d,h1,Z+k},{cx-d,h1-1,Z+k},{cx+d,h1-1,Z+k}},t,.66) end
       if not (onRow[k+1] and rfence(math.min(15,k+1),y)) then quad({{cx-d,h1,Z+k+1},{cx+d,h1,Z+k+1},{cx+d,h1-1,Z+k+1},{cx-d,h1-1,Z+k+1}},t,.88) end
       if y==top or not rfence(k,y-1) then quad({{cx-d,h1,Z+k},{cx+d,h1,Z+k},{cx+d,h1,Z+k+1},{cx-d,h1,Z+k+1}},t,1) end
      end
     end end
    end
   end end
   return
  end
  local rail=swatch(cols[1],8)
  for y=0,15 do
   local r1,g1,b1=ts.imageData:getPixel(ox+cols[1],oy+y)
   local r2,g2,b2=ts.imageData:getPixel(ox+cols[1],oy+8)
   local capRow=key(r1,g1,b1)~=key(r2,g2,b2)
   if capRow then
    box(cx-M.POST/2,0,Z+y,cx+M.POST/2,M.RAIL_H+3,Z+y+1,swatch(cols[1],y))
   else
    box(cx-M.RAIL/2,M.RAIL_H-2,Z+y,cx+M.RAIL/2,M.RAIL_H,Z+y+1,rail)
    box(cx-M.RAIL/2,M.RAIL_H-6,Z+y,cx+M.RAIL/2,M.RAIL_H-4,Z+y+1,rail)
   end
  end
 end
end
return M
