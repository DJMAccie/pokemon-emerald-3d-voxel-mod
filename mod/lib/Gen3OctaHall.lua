-- The League champion's room: an eight-sided glass hall with a raised eight-sided platform, built whole from one cell
local M={}
-- All points are map pixels; y is relative to the platform (D above the hall's floor).
local D=48
local TOP={{64,48},{144,48},{144,65},{176,97},{176,128},{144,160},{64,160},{32,128},{32,97},{64,65}}
local HALL={{48,208},{8,168},{8,96},{56,48},{152,48},{200,96},{200,168},{160,208}} -- clockwise from the front left corner; the front stays open
local WALL={0x2EA,0x2F2,0x2FA,0x302} -- one wall column, top to bottom
local DOOR={[5]={0x2EA,0x31D,0x325},[6]={0x2EB,0x31E,0x326},[7]={0x2EA,0x31F,0x327}}
local TOPH,LOWRIM=60,-36
-- the platform's sides, top to bottom: navy in front, olive over teal elsewhere {y1,y0,tile,x0,y0,x1,y1}
local FRONT={{0,-6,0x322,0,10,16,16},{-6,-22,0x332,0,0,16,16},{-22,-38,0x332,0,0,16,16},{-38,-48,0x332,0,0,16,10}}
local SIDE={{0,-16,0x329,0,0,16,16},{-16,-32,0x339,5,0,16,11},{-32,-48,0x339,5,0,16,11}}
local FLOOR,PIT,CAP,EDGE=0x313,0x2EC,0x2EA,0x304
M.KIND={kind='octaHall',noFurniture=true}
function M.shape(cx,cy) -- the two flights and the landing keep their own tiles
 if cx>=5 and cx<=7 and (cy<=4 and cy>=3 or cy>=10) then return end
 return M.KIND
end
-- what a sightline meets in this cell: the high wall outside the hall's outline; the floor, the pit and the front rim are low
function M.tall(cx,cy)
 local x,z=cx*16+8,cy*16+8
 for i=2,#HALL-2 do
  local a,b=HALL[i],HALL[i+1]
  if (b[1]-a[1])*(z-a[2])-(b[2]-a[2])*(x-a[1])<=0 then return TOPH end
 end
end
local function sub(uv,x0,y0,x1,y1)
 local l,t,r,b=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
 local function at(x,y)return {l+(r-l)*x/16,t+(b-t)*y/16} end
 return {at(x0,y0),at(x1,y0),at(x1,y1),at(x0,y1)}
end
-- the part of polygon p on the inner side of the line a-b
local function cut(p,a,b)
 local out={}
 local function side(q)return (b[1]-a[1])*(q[2]-a[2])-(b[2]-a[2])*(q[1]-a[1]) end
 for i=1,#p do
  local q,r=p[i],p[i%#p+1];local s,t=side(q),side(r)
  if s>=0 then out[#out+1]=q end
  if (s>=0)~=(t>=0) then local k=s/(s-t);out[#out+1]={q[1]+(r[1]-q[1])*k,q[2]+(r[2]-q[2])*k} end
 end
 return out
end
-- a level shape of tiles, cut to the polygon (which may be drawn as several convex parts)
local function level(parts,y,midAt,shade,quad,uv)
 for _,poly in ipairs(parts)do
  for cy=3,12 do for cx=0,12 do
   local x,z=cx*16,cy*16;local p={{x,z},{x+16,z},{x+16,z+16},{x,z+16}}
   for i=1,#poly do p=cut(p,poly[i],poly[i%#poly+1]);if #p<3 then break end end
   local t=#p>2 and uv(midAt(cx,cy))
   if t then for i=2,#p-1,2 do
    local pts,tex={},{}
    for _,q in ipairs({p[1],p[i],p[i+1],p[i+2] or p[i+1]})do
     pts[#pts+1]={q[1],y,q[2]};tex[#tex+1]=sub(t,q[1]-x,q[2]-z,16,16)[1]
    end
    quad(pts,tex,shade)
   end end
  end end
 end
end
function M.append(c,cells,quad,uvFor)
 local function uv(mid)return uvFor(c.ts,mid) end
 local function strip(a,b,y1,y0,tex,shade)quad({{a[1],y1,a[2]},{b[1],y1,b[2]},{b[1],y0,b[2]},{a[1],y0,a[2]}},tex,shade)end
 local function along(a,b,f) -- columns of about 16 px from a to b
  local n=math.floor(math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2)/16+.5)
  local function at(i)return {a[1]+(b[1]-a[1])*i/n,a[2]+(b[2]-a[2])*i/n} end
  for i=1,n do f(at(i-1),at(i)) end
 end
 level({{{64,48},{144,48},{144,66},{64,66}},{{64,65},{144,65},{176,97},{176,128},{144,160},{64,160},{32,128},{32,97}}},0,function()return FLOOR end,1,quad,uv)
 local w=sub(uv(PIT),12,4,13,5)[1]
 for i=2,#HALL-1,2 do
  local p={};for k,q in ipairs({HALL[1],HALL[i],HALL[i+1],HALL[i+2] or HALL[i+1]})do p[k]={q[1],-D,q[2]} end
  quad(p,{w,w,w,w},1)
 end
 for i=2,#TOP do
  local a,b=TOP[i%#TOP+1],TOP[i] -- seen from outside the platform
  local front=a[2]==160 and b[2]==160;local shade=front and 1 or a[1]==b[1] and .8 or .9
  along(a,b,function(p,q)for _,t in ipairs(front and FRONT or SIDE)do strip(p,q,t[1],t[2],sub(uv(t[3]),t[4],t[5],t[6],t[7]),shade) end end)
  if i>2 and i<#TOP then -- the light edge on top
   local function inner(p)return {104+(p[1]-104)*.93,.15,112+(p[2]-112)*.93} end
   local e=sub(uv(front and 0x322 or EDGE),0,front and 10 or 0,front and 16 or 6,16)
   quad({{a[1],.15,a[2]},{b[1],.15,b[2]},inner(b),inner(a)},front and {e[4],e[3],e[2],e[1]} or {e[1],e[4],e[3],e[2]},1)
  end
 end
 local cap=sub(uv(CAP),0,0,16,4)
 for i=1,#HALL-1 do
  local a,b=HALL[i],HALL[i+1];local low=i==1 or i==#HALL-1
  local back=a[2]==b[2];local shade=back and 1 or a[1]==b[1] and .78 or .9
  local top=low and LOWRIM or TOPH
  along(a,b,function(p,q)
   local door=back and DOOR[math.floor((p[1]+q[1])/32)] or WALL
   if not low then
    strip(p,q,TOPH,48,sub(uv(WALL[1]),0,4,16,16),shade)
    local x=door==DOOR[5] and 0 or door==DOOR[7] and 15 -- the frame's outer corner has an empty pixel: the outline beside it goes on
    if x then local e=x==0 and 1 or 14;strip({p[1]+x,p[2]+.05},{p[1]+x+1,q[2]+.05},24,23,sub(uv(door[3]),e,8,e+1,9),shade)end
    for r=2,4 do if door[r] or r<4 then strip(p,q,64-(r-1)*16,48-(r-1)*16,uv(door[r]),shade) elseif r==4 then strip(p,q,16,0,uv(WALL[4]),shade) end end
    for r=0,2 do strip(p,q,-r*16,-r*16-16,uv(WALL[4]),shade) end
   else strip(p,q,top,-D,sub(uv(WALL[4]),0,4,16,16),shade) end
   local dx,dz=q[2]-p[2],p[1]-q[1];local n=4/math.sqrt(dx*dx+dz*dz) -- outward
   quad({{p[1]+dx*n,top,p[2]+dz*n},{q[1]+dx*n,top,q[2]+dz*n},{q[1],top,q[2]},{p[1],top,p[2]}},cap,1)
   strip({q[1]+dx*n,q[2]+dz*n},{p[1]+dx*n,p[2]+dz*n},top,top-4,cap,.7)
  end)
 end
end
return M
