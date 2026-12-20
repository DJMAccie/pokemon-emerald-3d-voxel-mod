local M={}
-- Corrugated house roofs: the upper two art rows are a roof, not another storey.
local profiles={general__petalburg={
 [0x26D]={wall=24,rise=18,rows=35,eave=2},
},general__mossdeep={
 [0x295]={wall=28,rise=16,rows=32,window=40,span=16},
 [0x361]={wall=28,rise=16,rows=32,window=48,span=16},
 [0x371]={wall=80,window=8,span=48},
}}
-- Restore both pitches from the next two tile columns before replacing the cast-in vent.
local function vent(q)
 local out={}
 local function put(...)
  for i=1,select('#',...) do out[#out+1]=select(i,...) end
 end
 for i=1,#q,10 do
  local f,a,b,h,t,z,w,u,v,s=unpack(q,i,i+9)
  if h<29 or b<16 or a>48 then
   put(f,a,b,h,t,z,w,u,v,s)
  elseif f<=3 then
   if a<16 then put(f,a,16,h,t,z,w,u,v,s) end
   if b>48 then put(f,48,b,h,t,z,w,u,v,s) end
  end
  if h>=29 and f<=3 and a<80 and b>48 then
   put(f,math.max(a,48)-32,math.min(b,80)-32,h,t,z,w,u,v,s)
  end
 end
 -- Concentric voxel disks. Only expose the boundary faces of each course.
 local function inside(x,z,r)return (x+.5)^2+(z+.5)^2<=r*r end
 for x=-12,11 do for z=-12,11 do
  local a,b=x+32,z-25
  local function ring(r,lo,hi,u,v,inner)
   if inside(x,z,r)~=inner then
    if inside(x+1,z,r)==inner then put(4,a+1,a+1,lo,hi,b,b+1,u,v,0) end
    if inside(x-1,z,r)==inner then put(5,a,a,lo,hi,b,b+1,u,v,0) end
    if inside(x,z+1,r)==inner then put(1,a,a+1,lo,hi,b+1,b+1,u,v,0) end
    if inside(x,z-1,r)==inner then put(2,a,a+1,lo,hi,b,b,u,v,0) end
   end
  end
  if inside(x,z,12) then
   ring(11,34,48,30,7,false)
   ring(12,48,51,28,4,false)
   ring(7,42,51,28,12,true)
   if inside(x,z,7) then put(3,a,a+1,42,42,b,b+1,28,12,42)
   else put(3,a,a+1,51,51,b,b+1,28,4,0) end
   if not inside(x,z,11) then put(3,a,a+1,48,48,b,b+1,28,7,0) end
  end
 end end
 return out
end
local panels={
 b023_mauvillecity_house2={64,48,18},
 x_route118_pinkhouse={64,48,18},
 b117_route109_seashorehouse={80,48,17,sea=true},
 b118_route110_trickhouseentrance={80,96,26,tier=true},
}
-- East-west ridges. The raised middle bay has its own strip of exposed wall.
local function panelRoof(q,p)
 local width,depth,rise=unpack(p)
 local out={}
 local function face(...)
  for i=1,select('#',...) do out[#out+1]=select(i,...) end
 end
 for i=1,#q,10 do
  if q[i+3]<24 then
   face(q[i],q[i+1],q[i+2],q[i+3],math.min(24,q[i+4]),unpack(q,i+5,i+9))
  end
 end
 local half=depth/2+2
 local function height(d)
  if d<0 then return 24 end
  return 28+math.floor(rise*(d+.5)/half+.5)
 end
 for z=-depth-2,1 do
  local d=math.min(1-z,z+depth+2)
  local h=height(d)
  local crest=half-1-d
  for x=-1,width do
   local u=math.max(0,math.min(width-1,x))
   local raised=p.tier and x>=16 and x<64
   local top=h+(raised and 12 or 0)
   local offset=p.tier and not raised and 16 or 0
   local v=offset+math.floor(37+(raised and 16 or 0)-(24+(raised and 16 or 0))*d/(half-3))
   local shade=0
   if p.sea then
    -- The export omits the pale segmented cap. Lighten the tile's grey edging.
    v=math.max(0,20-d)
    if crest<4 then
     u,v=1,4
     shade=(crest==3 or x%8==4) and 78 or (crest==2 and 110 or 136)
    end
   elseif crest<3 then
    v=offset+9+2*crest
   end
   face(3,x,x+1,top,top,z,z+1,u,v,shade)
   for dir=-1,1,2 do
    local nextZ=z+dir
    local nh=height(math.min(1-nextZ,nextZ+depth+2))
    if nh<h then
     local f,edge=dir==1 and 1 or 2,math.max(z,nextZ)
     if d==0 then
      if raised then
       face(f,x,x+1,24,32,edge,edge,x,58,0)
       face(f,x,x+1,32,top-4,edge,edge,x,63,0)
      end
      face(f,x,x+1,top-4,top-2,edge,edge,x<0 and 0 or math.min(width-1,x),p.sea and 21 or offset+(raised and 53 or 37),0)
      face(f,x,x+1,top-2,top,edge,edge,u,v,0)
     else
      face(f,x,x+1,top-h+nh,top,edge,edge,u,v,shade)
     end
    end
   end
  end
  if d<2 then face(3,0,width,24,24,z,z+1,0,0,0) end
  for f=4,5 do
   local x=f==4 and width+1 or -1
   local wall=f==4 and width or 0
   local u=p.tier and 21 or p.sea and 10 or 3
   local v=p.tier and 58 or p.sea and 25 or 42
   face(f,wall,wall,24,h-3,z,z+1,u,v,0)
   face(f,x,x,h-3,h,z,z+1,0,p.sea and 21 or 38,0)
   face(3,math.min(wall,x),math.max(wall,x),h-3,h-3,z,z+1,0,0,0)
   if p.tier then
    local mid=f==4 and 64 or 16
    face(f,mid,mid,h,h+9,z,z+1,21,58,0)
    face(f,mid,mid,h+9,h+12,z,z+1,16,54,0)
   end
  end
 end
 return out
end
function M.build(m)
 if panels[m.name] then return panelRoof(m.quads,panels[m.name]) end
 if m.name=='birch_lab' then return vent(m.quads) end
 local family=profiles[m.pair]
 local p=family and m.tiles and m.tiles[2] and family[m.tiles[2][3]]
 if not p then return m.quads end
 local out,q={},m.quads
 local width=(m.x1-m.x0+1)*16
 local back,siding=0,{[4]={},[5]={}}
 for i=1,#q,10 do if q[i]==2 then back=math.min(back,q[i+5]) end end
 local function put(f,x0,x1,h0,h1,z0,z1,px,py,shade)
  for _,v in ipairs({f,x0,x1,h0,h1,z0,z1,px,py,shade or 0})do out[#out+1]=v end
 end
 for i=1,#q,10 do
  local f,x0,x1,h0,h1,z0,z1,px,py,shade=unpack(q,i,i+9)
  if not p.rise or h0<p.wall then
   if p.rise then h1=math.min(h1,p.wall) end
   if p.eave and siding[f] and h0==p.wall-1 then
    for z=z0,z1-1 do siding[f][z]=i end
   end
   if p.window and f==2 and h1<=p.wall then
    for x=x0,x1-1 do for h=h0,h1-1 do
     put(f,x,x+1,h,h+1,z0,z1,p.window+x%p.span,(m.y1-m.y0+1)*16-1-h)
    end end
   else put(f,x0,x1,h0,h1,z0,z1,px,py,shade) end
  end
 end
 if not p.rise then return out end
 local e=p.eave or 0
 local front=e
 back=back-e
 local function height(z)return p.wall+2*e+math.floor(p.rise*math.min(front-z,z-back)/((front-back)/2)+.5) end
 for z=back,front-1 do
  local h=height(z+.5)
  local depth=math.min(front-z-1,z-back)
  local py=math.max(0,p.rows-1-(h-p.wall)-depth)
  if p.eave then
   -- Keep the gold ridge across the crest and mirror the clay courses below it.
   py=depth<19 and 33-depth or (z<(back+front)/2 and depth-18 or 32-depth)
  end
  for x=0,width+e-1 do put(3,x,x+1,h,h,z,z+1,math.min(x,width-1),py) end
  for _,f in ipairs({4,5})do
   local x=f==4 and width+e or 0
   if p.eave then
    -- Continue the last siding course up to the underside of the overhang.
    local i=siding[f][z]
    if i then put(f,q[i+1],q[i+1],p.wall,h-3,z,z+1,q[i+7],q[i+8]) end
    put(f,x,x,h-3,h,z,z+1,1,35)
    local edge=f==4 and width or 0
    put(3,edge,edge+e,h-3,h-3,z,z+1,1,35)
   else
    for y=p.wall,h-1 do put(f,x,x,y,y+1,z,z+1,f==4 and width-1 or 0,p.rows-1-(y-p.wall)) end
   end
  end
  if p.eave and depth<e then put(3,e,width,p.wall,p.wall,z,z+1,1,35) end
  for _,d in ipairs({-1,1})do
   local nh=(z+d<back or z+d>=front) and p.wall or height(z+d+.5)
   if h>nh then for x=0,width+e-1 do
    local edge=d==1 and z+1 or z
    local u=math.min(x,width-1)
    if p.eave and depth==0 then
     for y=nh,h-1 do put(d==1 and 1 or 2,x,x+1,y,y+1,edge,edge,u,math.min(35,33+h-1-y)) end
    else put(d==1 and 1 or 2,x,x+1,nh,h,edge,edge,u,py) end
   end end
  end
 end
 return out
end
return M
