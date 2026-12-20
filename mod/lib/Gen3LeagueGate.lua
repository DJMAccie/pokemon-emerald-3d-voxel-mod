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
 if c.mid==M.FOOT then return M.GROUND end
 return c.mid
end

local function gate(c,cells)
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

-- `roof`, when given, is called once: all quads after it are the roof, all before it the posts.
function M.append(c,cells,solid,over,uvFor,roof)
 local xr=gate(c,cells);if not xr then return end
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
