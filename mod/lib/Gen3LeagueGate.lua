-- Ever Grande's two gates on the way up to the Pokemon League, built as real gates you walk through
local M={}

M.ROOF={}
for mid=0x248,0x25F do M.ROOF[mid]=true end
M.POST_W,M.POST_E,M.FOOT=0x260,0x264,0x26C
M.GROUND=0x001 -- the grass round the posts' feet
M.POST_H=58 -- post top / roof underside: the walking camera's lens (48 over the ground) passes below it
M.ROOF_H=M.POST_H+8 -- roof top
M.ROOF_D=38 -- roof depth (its top rows 0..37)
M.POST_D=32.05

function M.overArt(mid)return M.ROOF[mid] or mid==M.POST_W or mid==M.POST_E end
function M.ground(c)
 if c.shape.frontierArch then return 0x05E end
 if c.mid==M.FOOT then return M.GROUND end
 return c.mid
end

local function gate(c,cells)
 if c.shape.frontierArch then
  local n=cells[(c.cx+4)..":"..c.cy]
  return c.mid==0x226 and n and n.mid==0x226 and c.cx+4 or nil
 end
 if c.mid~=M.FOOT then return end
 local n=cells[c.cx..':'..(c.cy-1)]
 if not (n and n.mid==M.POST_W) then return end
 for k=2,10 do
  local e=cells[(c.cx+k)..':'..c.cy]
  local en=cells[(c.cx+k)..':'..(c.cy-1)]
  if e and e.mid==M.FOOT and en and en.mid==M.POST_E then return c.cx+k end
 end
end
function M.owns(c,cells)return gate(c,cells)~=nil end

-- Build the whole arch on the line through its two solid feet.
local function frontier(c,solid,over,uvFor,roof)
 local X,Z=c.cx*16+40,c.cy*16+8
 local function point(x,y,z)return {X+x,y,Z+z} end
 local function tex(mid,x,y)
  local t=uvFor(c.ts,mid)
  return {t[1][1]+(t[2][1]-t[1][1])*x/16,t[1][2]+(t[3][2]-t[1][2])*y/16}
 end
 local function stone(x,y)
  local t=tex(0x226,x+.5,y+.5)
  return {t,t,t,t}
 end
 local ink,blue,light,white=stone(6,15),stone(6,11),stone(4,2),stone(1,5)
 local function tier(x,y,h,r,cut,t)
  local a=r-cut
  local p={{-a,-r},{a,-r},{r,-a},{r,a},{a,r},{-a,r},{-r,a},{-r,-a}}
  for i,v in ipairs(p)do
   local w=p[i%8+1]
   local function at(q,b)return point(x+q[1],b,q[2])end
   solid({at(v,y),at(w,y),at(w,y+h),at(v,y+h)},t,({.72,.8,.86,.96,1,.91,.78,.68})[i])
   for _,b in ipairs({y,y+h})do
    local m=point(x,b,0)
    solid({m,at(v,b),at(w,b),m},t,b==y and .62 or 1)
   end
  end
 end
 local function block(l,r,y,h,d,t)
  local function face(z)return {point(l,y,z),point(r,y,z),point(r,h,z),point(l,h,z)}end
  local a,b=face(d),face(-d)
  solid(a,t,1);solid(b,t,.82)
  for i=1,4 do local j=i%4+1
   solid({a[i],b[i],b[j],a[j]},t,({.6,.88,1,.75})[i])
  end
 end
 for _,x in ipairs({-32,32})do
  for _,s in ipairs({{0,1,8,1,ink},{1,6,8,1,blue},{7,1,8,1,ink},{8,2,7,1,light},
   {10,4,6,1,blue},{14,1,6,1,ink},{15,1,6,1,white},{25,1,6,2,ink},
   {26,2,7,2,light},{28,1,8,1,ink},{29,6,8,1,blue},{35,1,8,1,ink}})do tier(x,unpack(s)) end
  for i=0,23 do
   local a,b=i*math.pi/12,(i+1)*math.pi/12
   local function flute(t,y)return point(x+4.25*math.cos(t),y,4.25*math.sin(t))end
   for _,y in ipairs({16,25})do
    local m=point(x,y,0)
    solid({m,flute(a,y),flute(b,y),m},ink,.8)
   end
   solid({flute(a,16),flute(b,16),flute(b,25),flute(a,25)},i%2==0 and stone(7,0) or ink,.9)
  end
  block(x-8,x+8,36,49,8,blue)
 end
 roof()
 local function band(a,b,r,s,h,k,d,t)
  local function at(angle,R,H,z)return point(R*math.cos(angle),49+H*math.sin(angle),z)end
  local function face(z)return {at(a,r,h,z),at(b,r,h,z),at(b,s,k,z),at(a,s,k,z)}end
  local f,g=face(d),face(-d)
  solid(f,t,1);solid(g,t,.8)
  for i=1,4 do local j=i%4+1
   solid({f[i],g[i],g[j],f[j]},t,i==1 and .57 or i==3 and .94 or .74)
  end
 end
 for i=0,15 do
  local a,b=i*math.pi/16,(i+1)*math.pi/16
  band(a,b,24,25,7,8,8,ink)
  band(a,b,25,40,8,16,8,blue)
 end
 -- Stepped ashlar with projecting pale faces and dark mortar.
 for _,side in ipairs({-1,1})do
  for i,s in ipairs({{63,70},{61,69},{58,66},{52,63},{42,55}})do
   local x=(i*8-4)*side
   block(x-4,x+4,s[1],s[2],9,ink)
   block(x-3.55,x+3.55,s[1]+.65,s[2]-.65,9.5,white)
   block(x-3.6,x+3.6,s[2]-.7,s[2]+.12,9.6,light)
  end
 end
 -- Follow the outline of the original crest on both faces.
 local widths={2,4,5,6,7,7,7,8,8,9,9,10,11,11,12,12,12,11,11,10,9,8}
 for y,w in ipairs(widths)do
  local row=y+9
  for _,z in ipairs({10,-10})do
   for tx=-1,1 do
    local l,r=math.max(-w,tx*16-8),math.min(w,tx*16+8)
    if l<r then
     local function uv(x,v)return tex((row<16 and 0x23D or 0x20C)+tx,x-tx*16+8,row%16+v)end
     over({point(l,74-y,z),point(r,74-y,z),point(r,73-y,z),point(l,73-y,z)},
      {uv(l,0),uv(r,0),uv(r,1),uv(l,1)},1)
    end
   end
  end
  for _,step in ipairs({-1,1})do
   local n=widths[y+step] or 0
   if w>n then
    local h=(step<0 and 74 or 73)-y
    for _,side in ipairs({-1,1})do
     local a,b=side*n,side*w
     solid({point(a,h,-10),point(b,h,-10),point(b,h,10),point(a,h,10)},ink,.86)
    end
   end
  end
  for _,x in ipairs({-w,w})do
   solid({point(x,74-y,-10),point(x,74-y,10),point(x,73-y,10),point(x,73-y,-10)},ink,.86)
  end
 end
end

-- `roof`, when given, is called once: all quads after it are the roof, all before it the posts.
function M.append(c,cells,solid,over,uvFor,roof)
 local xr=gate(c,cells);if not xr then return end
 if c.shape.frontierArch then return frontier(c,solid,over,uvFor,roof) end
 local xl,yf=c.cx,c.cy
 local W=(xr-xl+1)*16
 local X0,Z0=xl*16,(yf-4)*16 -- the drawing's origin (roof's top row)
 local zf=(yf+1)*16 -- the posts' front
 local function art(sx,sy,sw,sh,a,b,cc,d,shade)
  local function point(u,v)
   local q={};for k=1,3 do q[k]=(a[k]*(1-u)+b[k]*u)*(1-v)+(d[k]*(1-u)+cc[k]*u)*v end;return q
  end
  for ty=math.floor(sy/16),math.ceil((sy+sh)/16)-1 do for tx=math.floor(sx/16),math.ceil((sx+sw)/16)-1 do
   local l,t=math.max(sx,tx*16),math.max(sy,ty*16)
   local r,bt=math.min(sx+sw,(tx+1)*16),math.min(sy+sh,(ty+1)*16)
   local n=cells[(xl+tx)..':'..(yf-4+ty)]
   local uv=n and uvFor(n.ts,n.mid)
   if uv and r>l and bt>t then
    local function tex(px,py)return {uv[1][1]+(uv[2][1]-uv[1][1])*(px-tx*16)/16,uv[1][2]+(uv[3][2]-uv[1][2])*(py-ty*16)/16}end
    local pts={point((l-sx)/sw,(t-sy)/sh),point((r-sx)/sw,(t-sy)/sh),point((r-sx)/sw,(bt-sy)/sh),point((l-sx)/sw,(bt-sy)/sh)}
    ;(M.overArt(n.mid) and over or solid)(pts,{tex(l,t),tex(r,t),tex(r,bt),tex(l,bt)},shade)
   end
  end end
 end
 local PH,RH,RD,PD=M.POST_H,M.ROOF_H,M.ROOF_D,M.POST_D
 for _,sx in ipairs({1,W-15})do
  local a,b=X0+sx-1.05,X0+sx+15.05
  local function course(row,h,y)
   art(sx,row,14,h,{a,y,zf},{b,y,zf},{b,y-h,zf},{a,y-h,zf},.86)
   art(sx,row,14,h,{b,y,zf-PD},{a,y,zf-PD},{a,y-h,zf-PD},{b,y-h,zf-PD},.62)
   for i=0,24,8 do
    local z=zf-i*PD/32
    art(sx+3,row,8,h,{a,y,z-PD/4},{a,y,z},{a,y-h,z},{a,y-h,z-PD/4},.72)
    art(sx+3,row,8,h,{b,y,z},{b,y,z-PD/4},{b,y-h,z-PD/4},{b,y-h,z},.76)
   end
  end
  -- Repeat complete courses between the head and the foot.
  for y=PH,35,-8 do course(48,8,y) end
  course(46,34,34)
 end
 if roof then roof()end
 local x0,x1,zb=X0,X0+W,zf-RD
 -- The orange centre rises above the wings. Leave the post bearings level.
 local profile={{0,0,0},{9,0,0},{15,6,0},{16,6,0},{22,6,6},
  {W-22,6,6},{W-16,6,0},{W-15,6,0},{W-9,0,0},{W,0,0}}
 for k=2,#profile do
  local l,r=profile[k-1],profile[k]
  local u,w=l[1],r[1]-l[1]
  local a,b=x0+u,x0+r[1]
  local t,v=RH+l[2],RH+r[2]
  local h,j=PH+l[3],PH+r[3]
  local row=(u<16 or u>=W-16) and 8 or 0
  art(u,row,w,8,{a,t,zb},{b,v,zb},{b,v,zb+8},{a,t,zb+8},1)
  art(u,8,w,RD-8,{a,t,zb+8},{b,v,zb+8},{b,v,zf},{a,t,zf},1)
  art(u,RD,w,8,{a,t,zf},{b,v,zf},{b,j,zf},{a,h,zf},.86)
  art(W-r[1],RD,w,8,{b,v,zb},{a,t,zb},{a,h,zb},{b,j,zb},.62)
  art(u,RD+6,w,1,{a,h,zf},{b,j,zf},{b,j,zb},{a,h,zb},.55)
 end
 for d=0,RD-1,8 do
  local z=zf-d
  local w=math.min(8,RD-d)
  art(1,RD,w,8,{x0,RH,z-w},{x0,RH,z},{x0,PH,z},{x0,PH,z-w},.72)
  art(W-9,RD,w,8,{x1,RH,z},{x1,RH,z-w},{x1,PH,z-w},{x1,PH,z},.76)
 end
end
return M
