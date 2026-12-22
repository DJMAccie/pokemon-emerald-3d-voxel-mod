-- BuildingVoxels
local V=...
local Budget=V.require('BuildBudget')
local FlatMesh=V.require('FlatMesh')
local Dome=V.require('BuildingDome')
local M={}
M.REPAINT_GROUND=8
M.REPAINT_SHARE=.05

M.MODELS={'frontier_gate','meteorite_machine','magma_crate','magma_crate_b','magma_crate_c','magma_crate_d','magma_computer','magma_computer_b','magma_computer_c','magma_computer_d','magma_computer_e','magma_drill','magma_drill_b','magma_drill_c','magma_robot','magma_robot_b','magma_robot_c','magma_console','meteor_peak','meteor_ridge','regi_mound_sea','regi_mound_sand','regi_mound_grass','ferry_birth_island','ferry_navel_rock','abandoned_ship_wreck','littleroot_house_brendan','littleroot_house_may','birch_lab','devon_corp','lilycove_museum','weather_institute','fortree_treehouse','sootopolis_cone','sootopolis_box','sootopolis_box2','pacifidlog_hut','pokemon_center','poke_mart'}
M.FAMILY={pokemon_center=true,poke_mart=true,fortree_treehouse=true,sootopolis_cone=true,sootopolis_box=true,sootopolis_box2=true,pacifidlog_hut=true}
for _,n in ipairs({'magma_crate','magma_crate_b','magma_crate_c','magma_crate_d','magma_computer','magma_computer_b','magma_computer_c','magma_computer_d','magma_computer_e','magma_drill','magma_drill_b','magma_drill_c','magma_robot','magma_robot_b','magma_robot_c'})do M.FAMILY[n]=true end
-- Door and window variants of a house share its roof row: match that row only, and take the facade art from the map cells.
M.LOOSE={sootopolis_cone=true,sootopolis_box=true,sootopolis_box2=true}
do
 local ok,idx=pcall(V.data,'buildings/index')
 if ok and type(idx)=='table' then for _,n in ipairs(idx)do M.MODELS[#M.MODELS+1]=n end end
end
-- The export only holds the facade rows; the roof rows above it stay map tiles lying on the ground.
-- rows = extra tile rows above the model (their art becomes the roof on top of the box, no stretch),
-- n = copies of the side walls behind the front slice (back wall ends at the top row), top = height of the roof plane;
-- eave = rows of the facade's top tile that lie on the roof's front edge; behind it the roof art repeats, without its scalloped back row.
M.DEEPEN={b055_lilycovecity_harbor={rows=3,n=5,top=32,eave=8}}
-- Taller than the export: repeat the wall band hB..hA n more times and lift everything above it (gym roofs).
local GYM_RAISE={hB=27,hA=29,n=1}
M.RAISE={b003_petalburgcity_gym=GYM_RAISE,b017_mauvillecity_gym=GYM_RAISE,b024_rustborocity_gym=GYM_RAISE,
 b037_fortreecity_gym=GYM_RAISE,b057_mossdeepcity_gym=GYM_RAISE,b068_sootopoliscity_gym=GYM_RAISE,
 b089_dewfordtown_gym={hB=21,hA=23,n=1},b093_lavaridgetown_gym=GYM_RAISE}
local SHADE={0.90,0.68,1.00,0.84,0.72} -- south, north, top, east, west

local unpack=unpack or table.unpack
local function raise(q,r)
 local out,P,n={},r.hA-r.hB,0
 local function put(i,a,b)
  for j=0,9 do out[n+1+j]=q[i+j] end
  out[n+4]=a;out[n+5]=b;n=n+10
 end
 for i=1,#q,10 do
  local h0,h1=q[i+3],q[i+4]
  if q[i]==3 then put(i,h0>=r.hA and h0+r.n*P or h0,h1>=r.hA and h1+r.n*P or h1)
  elseif h0>=r.hA then put(i,h0+r.n*P,h1+r.n*P)
  elseif h1<=r.hB then put(i,h0,h1)
  else
   if h0<r.hB then put(i,h0,r.hB) end
   local a,b=math.max(h0,r.hB),math.min(h1,r.hA)
   if a<b then for k=0,r.n do put(i,a+k*P,b+k*P) end end
   if h1>r.hA then put(i,r.hA+r.n*P,h1+r.n*P) end
  end
 end
 return out
end

local function deepen(m,d)
 local out,sh,q={},d.rows*16,m.quads
 local wpx=(m.x1-m.x0+1)*16
 local function put(f,xa,xb,h0,h1,za,zb,px,py,shade)
  local n=#out
  out[n+1],out[n+2],out[n+3],out[n+4],out[n+5],out[n+6],out[n+7],out[n+8],out[n+9],out[n+10]=f,xa,xb,h0,h1,za,zb,px,py,shade
 end
 local back0=0
 for i=1,#q,10 do if q[i]==2 then back0=math.min(back0,q[i+5]) end end
 for i=1,#q,10 do
  local f,xa,xb,h0,h1,za,zb,px,py,shade=unpack(q,i,i+9)
  if h0<d.top then
   py=py+sh
   if f==2 then put(f,xa,xb,h0,h1,za-d.n*(-back0),zb-d.n*(-back0),px,py,shade)
   elseif f==1 then put(f,xa,xb,h0,h1,za,zb,px,py,shade)
   elseif f>=4 then
    put(f,xa,xb,h0,h1,za,zb,px,py,shade)
    if za<0 then for r=1,d.n do put(f,xa,xb,h0,h1,za+r*back0,zb+r*back0,px,py,shade) end end
   end
  end
 end
 local zr=back0*(d.n+1)
 local e=d.eave or 0
 for z=zr,-1 do
  local py=z>=-e and sh+e+z or sh-1-(-e-1-z)%(sh-16)
  for x=0,wpx-1 do put(3,x,x+1,d.top,d.top,z,z+1,x,py,0) end
 end
 return out
end

-- Wrap the gym facade's plain panel strip around the walls instead of the export's diagonal dither.
-- The west wall is one plane at x=2. The roof edge on the back repeats the plain part beside the porch.
local function gymPanels(m)
 for _,tile in ipairs(m.tiles or {})do
  if (tile[3]==0x1BA or (m.pair=='general__dewford' and tile[3]==0x22D)) and tile[1]==2 and m.x1-m.x0==5 then
   local q,out,edge=m.quads,{},{}
   for i=1,#q,10 do
    if q[i]==2 and q[i+3]>=26 then for x=math.max(q[i+1],6),math.min(q[i+2],10)-1 do edge[q[i+3]*4+x%4]=i end end
   end
   for i=1,#q,10 do
    local f,x,r,h=q[i],q[i+1],q[i+2],q[i+3]
    local wall=h<26 and (f==2 or ((f==4 or f==5) and (x<8 or x>88)))
    local u,v=q[i+7],q[i+8]
    if wall then u,v=tile[1]*16+6,tile[2]*16+38-h end
    if f==5 or r>2 then
     x=math.max(x,2);r=math.max(r,x)
     local band=f==2 and h>=26
     for a=x,band and r-1 or x do
      local j=band and edge[h*4+a%4]
      if j then u,v=q[j+7],q[j+8] end
      local n=#out
      out[n+1],out[n+2],out[n+3],out[n+4],out[n+5]=f,a,band and a+1 or r,h,q[i+4]
      out[n+6],out[n+7],out[n+8],out[n+9],out[n+10]=q[i+5],q[i+6],u,v,q[i+9]
     end
    end
   end
   m.quads=out
   return
  end
 end
end

local loaded={}
-- Vertex lists are a pool: a build that yields mid-mesh never shares one.
-- Repeat the upper storeys on blind tower backs. Keep the entrance on the front only.
local function tower(m)
 local q,out=m.quads,{}
 local w,h=(m.x1-m.x0+1)*16,(m.y1-m.y0+1)*16
 local function put(f,x,r,y,t,z,b,px,py,shade)
  local n=#out
  out[n+1],out[n+2],out[n+3],out[n+4],out[n+5]=f,x,r,y,t
  out[n+6],out[n+7],out[n+8],out[n+9],out[n+10]=z,b,px,py,shade
 end
 if m.name=='b044_lilycovecity_departmentstore' then
  for i=1,#q,10 do
   local f,x,r,y,t,z,b,u,v=unpack(q,i,i+8)
   if f==1 or f==3 or y<h-80 then put(unpack(q,i,i+9)) end
   if f==1 and y>=h-48 then
    local function windows(a)
     put(2,x,r,a,a+1,-h,-h,u,v,0)
     local l,e=math.max(x,16)-16,math.min(r,w-16)-16
     if l<e then
      put(4,w,w,a,a+1,-e,-l,u,v,0)
      put(5,0,0,a,a+1,-e,-l,u,v,0)
     end
    end
    windows(y)
    if y<h-16 then windows(y-32) end
   end
  end
 else out=q end
 -- Coping follows the rectangular part of the roof, behind the recessed entrance.
 local front=0
 for i=1,#q,10 do if q[i]==1 then front=math.min(front,q[i+5]) end end
 local function rim(x,r,z,b,side)
  put(3,x,r,h+3,h+3,z,b,1,0,100)
  if not side then
   put(1,x,r,h,h+3,b,b,0,0,90)
   put(2,x,r,h,h+3,z,z,0,0,68)
  end
  put(4,r,r,h,h+3,z,b,0,0,84)
  put(5,x,x,h,h+3,z,b,0,0,72)
 end
 rim(0,w,-h,-h+3);rim(0,w,front-3,front)
 rim(0,3,-h+3,front-3,true);rim(w-3,w,-h+3,front-3,true)
 m.quads=out
end

-- Repeat a complete door-free window bay instead of the export's narrow frame fragments.
local bays={
 b023_mauvillecity_house2={32,16,24},b065_mossdeepcity_gamecorner={40,16,28},
 b106_verdanturftown_wandashouse={16,16,24},b107_verdanturftown_friendshipratershouse={32,16,24},
 b108_verdanturftown_house={32,16,24},b134_route121_safarizoneentrance={4,20,32}}
local function windowBays(m,p)
 local q,out=m.quads,{}
 local start,span,top=unpack(p)
 local width,depth=(m.x1-m.x0+1)*16,0
 local art={}
 for i=1,#q,10 do
  if q[i]==2 then depth=math.max(depth,-q[i+5]) end
  if q[i]==1 and q[i+5]==0 and q[i+3]<top then
   for x=q[i+1],q[i+2]-1 do art[q[i+3]*width+x]=i end
  end
 end
 for i=1,#q,10 do
  local f,x,r,h,t,z,b=unpack(q,i,i+6)
  if (f==2 or f==4 or f==5) and h<top then
   local a,e=f==2 and x or z,f==2 and r or b
   local len=f==2 and width or depth
   local pad=len%span/2
   local function source(k)
    local pos=f==2 and k or -1-k
    local u=math.max(0,math.min(len-2*pad-1,pos-pad))%span
    return art[h*width+start+u] or i
   end
   local k=a
   while k<e do
    local j,last=source(k),k+1
    while last<e and source(last)==j do last=last+1 end
    local n=#out
    out[n+1],out[n+2],out[n+3],out[n+4],out[n+5]=f,f==2 and k or x,f==2 and last or r,h,t
    out[n+6],out[n+7],out[n+8],out[n+9],out[n+10]=f==2 and z or k,f==2 and b or last,q[j+7],q[j+8],q[i+9]
    k=last
   end
  else for j=i,i+9 do out[#out+1]=q[j] end end
 end
 m.quads=out
end

-- The back wall of the Battle Palace had the picture of the front porch on it, roof and all. The wall between
-- the two pillars takes the plain bay beside them, with one more pillar in the middle.
local function palaceBack(m)
 local q,out,tone=m.quads,{},{}
 for i=1,#q,10 do
  if q[i]==2 and q[i+5]==-67 and q[i+1]<112 and q[i+2]>48 then
   for x=math.max(48,q[i+1]),math.min(64,q[i+2])-1 do
    for h=q[i+3],q[i+4]-1 do tone[h*64+x]=i end
   end
   if q[i+1]<64 then for j=i,i+9 do out[#out+1]=q[j] end;out[#out-7]=math.min(64,q[i+2]) end
   if q[i+2]>112 then for j=i,i+9 do out[#out+1]=q[j] end;out[#out-8]=112 end
  else for j=i,i+9 do out[#out+1]=q[j] end end
 end
 local function from(x,h)
  if h>=24 then return 60 end -- the edge of the roof
  local k=math.min(x-64,111-x)
  return k<8 and 55-k or k<20 and 49 or x-28
 end
 for h=0,28 do
  local a=64
  while a<112 do
   local i,b=tone[h*64+from(a,h)],a+1
   while b<112 and tone[h*64+from(b,h)]==i do b=b+1 end
   if i then for _,v in ipairs({2,a,b,h,h+1,-67,-67,q[i+7],q[i+8],q[i+9]})do out[#out+1]=v end end
   a=b
  end
 end
 m.quads=out
end

-- The lowest step of the pyramid was modelled together with the fence round it: one box as wide as both. Only the step
-- stays (x0..x1, back to z0, h high; its own clean faces run from i0 to i1); the fence stands on the map (Gen3Fence).
function M.bareStep(q,x0,x1,i0,i1,z0,h)
 local out,side={},{}
 local function put(...)for _,v in ipairs({...})do out[#out+1]=v end end
 for i=1,#q,10 do
  local f,a,b,y0,y1,za,zb,t,u,w=unpack(q,i,i+9)
  local low=y1<=h+2
  if not low then put(f,a,b,y0,y1,za,zb,t,u,w)
  elseif zb<z0 or (za<z0 and f~=3) or b<=i0 and a<i0 or a>=i1 and b>i1 or f==4 and a<=i0 or f==5 and a>=i1 then -- fence
  else
   a,b,za=math.max(a,i0),math.min(b,i1),math.max(za,z0)
   if y1<=h and f<=3 and (f~=3 or y1==h) then
    if f==1 and a==i0 and zb==0 then side[#side+1]={y0,y1,t,u,w} end
    if a==i0 then a=x0 end
    if b==i1 then b=x1 end
   end
   put(f,a,b,y0,y1,za,zb,t,u,w)
  end
 end
 for _,s in ipairs(side)do
  put(5,x0,x0,s[1],s[2],z0,0,s[3],s[4],s[5]);put(4,x1,x1,s[1],s[2],z0,0,s[3],s[4],s[5])
 end
 return out
end

local pool={}
local model
function model(name)
 if loaded[name]==nil then
  local ok,m=pcall(V.data,'buildings/'..name)
  loaded[name]=ok and type(m)=='table' and m or false
  if loaded[name] and m.like then
   local o=model(m.like);m.quads,m.closed=o.quads,o.closed
   local down=16*(m.y1-m.y0-o.y1+o.y0) -- more tile rows at the back: the same drawing, that much lower
   if down>0 then
    local q={};for i,v in ipairs(o.quads)do q[i]=i%10==9 and v+down or v end
    m.quads=q
   end
  end
  local d=loaded[name] and M.DEEPEN[name]
  if d then
   m.quads=deepen(m,d);m.y0=m.y0-d.rows
   local t,w={},m.x1-m.x0+1
   for i,v in ipairs(m.tiles or {})do t[i+d.rows*w]=v end -- the added roof rows take the map's own tiles
   m.tiles=m.tiles and t
  end
  -- The arch is upright in the cliff face. The upper course continues behind it.
  if loaded[name] and name=='x_trainerhill_entrance' then
   local q={}
   local function face(...)
    for _,v in ipairs({...})do q[#q+1]=v end
   end
   local edge={3,1}
   for y=3,31 do
    local z=y>=16 and 0 or 1
    local inset=edge[y-2] or 0
    for x=inset,15-inset do face(1,x,x+1,31-y,32-y,z,z,x,y,0) end
    for _,x in ipairs({inset,16-inset})do face(x<8 and 5 or 4,x,x,31-y,32-y,-16,z,0,y,0) end
   end
   for x=0,15 do
    local h=29
    for _,cut in ipairs(edge)do if x<cut or x>=16-cut then h=h-1 end end
    face(3,x,x+1,h,h,-16,1,x,3,0)
   end
   m.quads=q
  end
  -- Continue the factory's three roof spans and striped walls to the rear terrace, leaving the low rails alone.
  if loaded[name] and name=='b152_battlefrontier_battlepalacelobby' then palaceBack(m) end
  if loaded[name] and name=='x_frontier_factory' then
   local q=m.quads
   for i=1,#q,10 do
    local f,x,z=q[i],q[i+1],q[i+5]
    -- The export omits both touching faces where wall and rail used to meet.
    local west=f==5 and x==9
    if q[i+3]<14 and z==-31 and (west or (f==4 and x==231)) then
     local n=#q
     for j=0,9 do q[n+1+j]=q[i+j] end
     q[n+2],q[n+3]=west and 8 or 232,west and 8 or 232
     q[n+6],q[n+7]=west and -121 or -120,-111
    end
    if (f==4 and x==8) or (f==5 and x==232) then
     if z==-31 then q[i+5]=x==8 and -41 or -40 end
    elseif x>=8 and q[i+2]<=232 and z>=-48 then
     for j=i+5,i+6 do if q[j]<=-27 then q[j]=q[j]-80 end end
    end
   end
  end
  -- Repeat eight-pixel wall bays and roof strips through the unused rear rows.
  if loaded[name] and (name=='x_cyclingroad_north' or name=='x_cyclingroad_south' or name=='x_route111_winstrate'
     or name=='b143_battlefrontier_lounge2' or name=='b157_battlefrontier_lounge5') then
   local q=m.quads
   local extra=32
   for i=1,#q,10 do
    local a,b=q[i+5],q[i+6]
    local function copy(z0,z1)
     local n=#q
     for j=0,9 do q[n+1+j]=q[i+j] end
     q[n+6],q[n+7]=z0,z1
    end
    if b<=-22 then q[i+5],q[i+6]=a-extra,b-extra
    elseif a< -14 then
     if a< -22 then copy(a-extra,-22-extra);q[i+5]=-22 end
     for z=8,extra,8 do copy(math.max(a,-22)-z,math.min(b,-14)-z) end
    end
   end
  end
  -- Carry the hall under both launch towers. Keep the rounded rear corners and the original skyline.
  if loaded[name] and name=='b064_mossdeepcity_spacecenter' then
   local q=m.quads
   for i=1,#q,10 do
    if q[i+3]<80 then
     for j=i+5,i+6 do if q[j]<=-41 then q[j]=q[j]-48 end end
     -- Repeat five bays from the facade on each long side.
     if q[i+3]>=46 and q[i]>=4 and q[i+5]==-89 then q[i+6]=-81 end
     if q[i+3]>=46 and q[i]==1 and q[i+1]<24 and q[i+2]>8 then
      local a,b=math.max(8,q[i+1]),math.min(24,q[i+2])
      for z=-89,-25,16 do for f=4,5 do
       local x=f==4 and 144 or 0
       for _,v in ipairs({f,x,x,q[i+3],q[i+4],z+a,z+b,q[i+7],q[i+8],0})do q[#q+1]=v end
      end end
     end
    elseif q[i]==3 and q[i+3]==80 and q[i+5]<-41 then
     q[i+5],q[i+6]=q[i+5]-48,q[i+6]-48
    end
   end
   local function lid(a,b,z0,z1,u,v)
    for _,x in ipairs({3,a,b,80,80,z0,z1,u,v,0})do q[#q+1]=x end
   end
   lid(0,1,-89,-41,16,1);lid(1,3,-89,-41,63,12)
   lid(3,141,-89,-41,8,98)
   lid(141,143,-89,-41,63,12);lid(143,144,-89,-41,16,1)
   lid(16,56,-95,-89,8,98);lid(86,122,-95,-89,8,98)
  end
  -- Extend the straight course behind the observatory domes, repeating the central roof vents.
  if loaded[name] and name=='weather_institute' then
   local q=m.quads
   for i=1,#q,10 do
    local a,b=q[i+5],q[i+6]
    if q[i]==3 and a==-41 then
     for z=-73,-42 do for x=q[i+1],q[i+2]-1 do
      local n=#q
      for j=0,9 do q[n+1+j]=q[i+j] end
      q[n+2],q[n+3],q[n+6],q[n+7]=x,x+1,z,z+1
      q[n+8],q[n+9]=80+x%8,16+(z+41)%8
     end end
    elseif a<=-41 then q[i+5]=a-32 end
    if b<=-41 then q[i+6]=b-32 end
   end
  end
  -- Repeat two full side bays and the roof above them. The courtyard gets windows, not a second entrance.
  -- The west wall takes the windows of the east wall: the drawing shows only that side.
  if loaded[name] and name=='devon_corp' then
   local q,out={},{}
   for i=1,#m.quads,10 do
    local f,x=m.quads[i],m.quads[i+1]
    if f~=5 or x>1 then for j=i,i+9 do q[#q+1]=m.quads[j] end end
    if f==4 and x==160 then
     for j=i,i+9 do q[#q+1]=m.quads[j] end
     q[#q-9],q[#q-8],q[#q-7]=5,0,0
    end
   end
   local function add(i,a,b,z,w)
    for _,v in ipairs({q[i],a,b,q[i+3],q[i+4],z,w,q[i+7],q[i+8],q[i+9]})do out[#out+1]=v end
   end
   for i=1,#q,10 do
    local f,a,b,z,w=q[i],q[i+1],q[i+2],q[i+5],q[i+6]
    if f==2 and z==-48 and q[i+3]<32 then
     if a<56 then add(i,a,math.min(b,56),-80,-80) end
     if b>104 then add(i,math.max(a,104),b,-80,-80) end
     if a<48 then add(i,a+56,math.min(b,48)+56,-80,-80) end
    elseif f<3 or w<=-36 then
     local d=z<=-36 and 32 or 0
     add(i,a,b,z-d,w-d)
    else
     if z< -36 then add(i,a,b,z-32,-68) end
     add(i,a,b,math.max(z,-36),w)
     if z< -20 then
      for d=16,32,16 do add(i,a,b,math.max(z,-36)-d,math.min(w,-20)-d) end
     end
    end
   end
   m.quads=out
  end
  -- Centre the round eaves on the walls and close the underside across each roof strip.
  if loaded[name] and name=='pacifidlog_hut' then
   local q,out=m.quads,{}
   local function wall(z)
    return z+math.max(-3,math.min(3,z+12))+math.min(0,z+15)*.5-3
   end
   local function roof(z)return 2*z+9 end
   for i=1,#q,10 do
    local depth=q[i+3]>=21 and roof or wall
    q[i+5],q[i+6]=depth(q[i+5]),depth(q[i+6])
    -- The rear has continuous siding between its two corner posts, no door.
    if q[i]==2 and q[i+3]<21 then
     if q[i+1]<5 or q[i+2]>43 then q[i+7],q[i+8]=11,50
     elseif q[i+3]%2==0 then q[i+7],q[i+8]=0,36
     else q[i+7],q[i+8]=20,12 end
    end
    if q[i]~=3 or q[i+3]~=21 then
     for j=i,i+9 do out[#out+1]=q[j] end
    end
    if q[i]==1 and q[i+3]==21 then
     local n,z=#out,q[i+5]
     out[n+1],out[n+2],out[n+3],out[n+4],out[n+5]=3,q[i+1],q[i+2],21,21
     out[n+6],out[n+7],out[n+8],out[n+9],out[n+10]=-30-z,z,q[i+7],q[i+8],60
    end
   end
   m.quads=out
  end
  -- Three-row lounge exports omit the 37D–37F cap. Keep the entrance, add a tile
  -- of wall behind it, and mirror the peach roof trim to restore the missing pair of studs.
  if loaded[name] and m.tiles and #m.tiles==9 and m.tiles[1][3]==0x385
     and m.tiles[2][3]==0x386 and m.tiles[3][3]==0x387 then
   local q,out=m.quads,{}
   local function add(i,a,b)
    local n=#out
    for j=0,9 do out[n+1+j]=q[i+j] end
    out[n+6],out[n+7]=a,b
   end
   local function extend(z)return z<-14 and z-16 or z end
   for i=1,#q,10 do
    local a,b=q[i+5],q[i+6]
    if q[i]~=3 then add(i,extend(a),extend(b))
    elseif a>=-13 then
     add(i,a==-13 and -23 or a,b)
     add(i,-45-b,a==-13 and -23 or -45-a)
    end
   end
   m.quads=out
  end
  if loaded[name] and (name=='b044_lilycovecity_departmentstore' or name=='b078_evergrandecity_pokemonleague') then tower(m) end
  -- Keep facade trim off the plain side and rear plaster.
  if loaded[name] and M.LOOSE[name] then
   local q,cone=m.quads,name=='sootopolis_cone'
   for i=1,#q,10 do
    local f=q[i]
    if (f==2 or ((f==4 or f==5) and q[i+6]<=0) or (cone and f==1 and q[i+6]<0)) and q[i+3]<(cone and 23 or 30) then
     q[i+7],q[i+8]=cone and 15 or 45,cone and 70 or 18
    end
   end
  end
  -- The stripes of the roof slope run on: no pixel of the grey outline or of the band below the gable.
  if loaded[name] and name=='pokemon_center' then
   local q=m.quads
   for i=1,#q,10 do
    if q[i]==3 and q[i+3]>=36 then q[i+8]=q[i+8]>14 and 12 or q[i+8]==5 and 9 or q[i+8] end
   end
  end
  if loaded[name] and name=='x_frontier_pyramid' then m.quads=M.bareStep(m.quads,9,231,16,224,-104,8) end
  if loaded[name] then gymPanels(m);m.quads=V.require('BuildingRoof').build(m) end
  if loaded[name] and bays[name] then windowBays(m,bays[name]) end
 end
 return loaded[name] or nil
end

-- Replace the exported door or diamond with the window from the two actual facade tiles.
local function windowBody(m)
 if m.window then return m.window end
 local q,out=m.quads,{}
 local h=m.name=='soot_cone' and 23 or 30
 for i=1,#q,10 do
  local f,x,r,y,z=q[i],q[i+1],q[i+2],q[i+3],q[i+6]
  local function keep(a,b)
   for j=i,i+9 do out[#out+1]=q[j] end
   out[#out-8],out[#out-7]=a,b
  end
  if m.name=='soot_cone' and (y<h or (f==3 and y==h and z>0)) then
   -- Keep the bevels, replacing the whole entrance and both posts.
   if z<0 or ((f==4 or f==5) and z==0) then keep(x,r) end
  elseif y<h and f==1 and z>=0 and x<32 and r>16 then
   if x<16 then keep(x,16) end
   if r>32 then keep(32,r) end
  elseif not (y<h and z>0 and x>=16 and r<=32) then keep(x,r) end
 end
 if m.name=='soot_cone' then
  for _,x in ipairs({7,32})do
   for _,v in ipairs({1,x,x==7 and 16 or 40,0,h,0,0,15,70,0})do out[#out+1]=v end
  end
 end
 for y=0,h-1 do for x=16,31 do
  for _,v in ipairs({1,x,x+1,y,y+1,0,0,x,77-y,0})do out[#out+1]=v end
 end end
 m.window=setmetatable({quads=out},{__index=m})
 return m.window
end

function M.prepare(cells,def,claim,regions)
 local out,fallback={},{}
 local boundary=V.require("BoundaryScenery")
 local mapId=def and def.id
 local indoorMap=def and tonumber(def.mapType)==8
 for _,name in ipairs(M.MODELS)do
  Budget.check();local m=model(name)
  if indoorMap and not (m and m.indoor and m.map==mapId) then m=nil end
  local anchor=m and m.anchor or {}
  if m and M.FAMILY[name] then
   if M.LOOSE[name] then
    local top=math.huge
    for _,a in ipairs(anchor)do top=math.min(top,a[2])end
    local row={}
    for _,a in ipairs(anchor)do if a[2]==top then row[#row+1]=a end end
    anchor=row
   else
    local lo,hi=math.huge,-math.huge
    for _,a in ipairs(anchor)do lo=math.min(lo,a[1]);hi=math.max(hi,a[1])end
    local inner={}
    for _,a in ipairs(anchor)do if a[1]>lo and a[1]<hi then inner[#inner+1]=a end end
    if #inner>=2 then anchor=inner end
   end
  end
  local function matches(dx,dy,region)
   for _,a in ipairs(anchor)do
    local c=cells[(a[1]+dx)..':'..(a[2]+dy)]
    -- Only a known neighbour layout can verify anchors beyond the scene crop.
    if not c and region and m.tiles and not M.LOOSE[name] then
     local x,y=a[1]+dx-region.x,a[2]+dy-region.y
     local L=region.def.midLayout
     if x<0 or y<0 or x>=region.w or y>=region.h or not L or L:midAt(x,y)~=a[3] then return false end
     c={mid=a[3],pair=L.pair}
    end
    if not (c and c.mid==a[3] and not c.bldModel) then return false end
    local pair=c.pair or (c.ts and c.ts.pair) or ''
    if M.FAMILY[name] then
     if pair:sub(1,9)~='general__' then return false end
     if a[3]>=0x200 and m.pair and pair~=m.pair then return false end
    elseif m.pair and pair~=m.pair then return false end
   end
   return true
  end
  local function place(dx,dy)
   local m,name=m,name
   -- The short facade omits the 344-346 roof. Keep the pitched model across seams.
   if name=='b128_route114_fossilmaniacshouse' then
    local roof=cells[(m.x0+dx)..':'..(m.y0+dy-1)]
    if roof and roof.mid==0x344 then
     name='b101_fallarbortown_cozmoshouse'
     local full=model(name)
     dx,dy=dx+m.x0-full.x0,dy+m.y1-full.y1
     m=full
    end
   end
   local same=true
   if M.LOOSE[name] then
    for _,a in ipairs(m.anchor)do
     local c=cells[(a[1]+dx)..':'..(a[2]+dy)]
     if not (c and c.mid==a[3]) then same=false;break end
    end
   end
   -- Both square facades share the 20D-20F roof. The door determines the mesh and its swatches.
   local body,kind,tiles=m,name,same and m.tiles or nil
   if name=='sootopolis_box2' or name=='sootopolis_cone' then
    local mid=cells[(m.x0+dx+1)..':'..(m.y1+dy)]
    local foot=mid and mid.mid
    if name=='sootopolis_box2' and foot==0x21E then
     kind='sootopolis_box';body=model(kind);tiles=body.tiles
    elseif foot==0x23F or foot==0x21A or foot==0x20C then
     body=windowBody(m)
     tiles={unpack(m.tiles)}
     tiles[11],tiles[14]=nil,nil
    end
   end
   -- Pipes that the art draws above the roof stand on it where the map shows them.
   local pipe=m.stack and cells[(m.x0+dx+2)..':'..(m.y0+dy-1)]
   if pipe and pipe.mid==0x320 then
    if not m.stacked then
     local q={}
     for _,v in ipairs(m.quads)do q[#q+1]=v end
     for _,v in ipairs(m.stack)do q[#q+1]=v end
     m.stacked=setmetatable({quads=q},{__index=m})
    end
    body=m.stacked
    for x=2,3 do
     local c=cells[(m.x0+dx+x)..':'..(m.y0+dy-1)]
     if c then c.mid=0x279 end
    end
   end
   -- A sealed cave has plain rock where its arch opens later.
   if m.closed then
    local c=cells[(m.x0+dx+2)..':'..(m.y1+dy)]
    if c and c.mid~=0x0A7 then
     m.shut=m.shut or setmetatable({quads=m.closed},{__index=m})
     body=m.shut
    end
   end
   local bld=claim(cells,{cx=m.x0+dx,cy=m.y0+dy,width=m.x1-m.x0+1,depth=m.y1-m.y0+1,name=kind,voxels=body,
    tiles=tiles})
   if bld then
    local kept={}
    local from=bld.cy+(m.claimFrom or 0)
    for _,c in ipairs(bld.claimed)do
     -- Art above the footprint is already on the model; restore its actual floor.
     if c.cy<from and c.mid>=0x200 and c.shape and c.shape.kind=='flat' then
      local best,dist
      for dy=-8,8 do for dx=-8,8 do
       local n=cells[(c.cx+dx)..':'..(c.cy+dy)]
       local k=n and n.shape and n.shape.kind
       local d=dx*dx+dy*dy
       if n and n.mid<0x200 and n.base==c.base and (k=='water' or k=='flat') and (not dist or d<dist) then best,dist=n,d end
      end end
      if best then
       c.mid,c.shape=best.mid,best.shape
      end
     end
     if c.cy<from and c.shape and c.shape.kind=='water' then c.roofSea=bld end
     if name=='x_trainerhill_entrance' and c.mid==0x3AD then
      c.civic=nil;c.bldModel=nil;c.mid=0x07C;c.shape={kind='cliff'}
     -- Keep the moat outside the foundation, including the two projecting roof tips.
     elseif (name=='x_frontier_arena' and c.mid==0x2A6) or (name=='x_frontier_factory' and c.mid==0x2DC) then
      c.civic=nil;c.bldModel=nil;c.mid=0x170;c.shape={kind='water',river=true,reviewedSurface=true}
     -- The top of its tower is drawn over the open sea behind it.
     elseif name=='x_frontier_factory' and c.mid>=0x313 and c.mid<=0x317 then
      c.civic=nil;c.bldModel=nil;c.mid=0x189;c.shape={kind='water',level=0,reviewedSurface=true} -- sea level, not the terrace of the tower
     elseif name=='x_frontier_factory' and c.shape.kind=='water' then c.civic=nil;c.bldModel=nil
     elseif V.require('Gen3Fence').like(c.pair,c.mid) then c.civic=nil;c.bldModel=nil -- a stake fence round the building
     elseif (c.shape and c.shape.kind=='tree' and not m.keepTrees) or c.cy<from or (m.claimBlocked and (c.collision or 0)~=7) then c.bldModel=nil;c.civic=nil else kept[#kept+1]=c end
    end
    bld.claimed=kept
    if m.flatten or name=='sootopolis_box2' then -- tiles of the model's own walls that read as rock bands stay flat floor under it
     local flat
     for _,c in ipairs(kept)do if c.shape and c.shape.kind=='flat' then flat=c.shape;break end end
     if flat then for _,c in ipairs(kept)do if c.shape and c.shape.kind=='cliff' then c.shape=flat end end end
    end
    local votes,best,bn,tpl={},nil,0,{}
    local reach=m.own and 4 or 0 -- a machine behind another one takes the floor in front of both
    for x=bld.cx-1,bld.cx+bld.width do for y=bld.cy,bld.cy+bld.depth+reach do
     local n=cells[x..':'..y]
     if n and not n.bldModel and not (m.own and n.mid>=0x358 and n.mid<=0x3A1) and ((n.collision or 0)==0 or m.own and n.collision~=7) and n.shape and n.shape.kind=='flat' then
      votes[n.mid]=(votes[n.mid] or 0)+1;tpl[n.mid]=n
      if votes[n.mid]>bn then best,bn=n.mid,votes[n.mid] end
     end
    end end
    -- The entrance path ends at the facade. Grass continues around both sides.
    if name=="b057_mossdeepcity_gym" and best==0x119 and tpl[0x001] then best=0x001 end
    -- A walkable 207 roof corner can tie with the actual terrace paving.
    if name=='sootopolis_cone' and tpl[0x2D9] then best=0x2D9 end
    if m.own and (best or 0)==0 then best=0x271 end -- no free floor beside it
    -- No walkable ground beside it: the building stands in the rock and the rock top runs on under it.
    if not best then
     for x=bld.cx-1,bld.cx+bld.width do for y=bld.cy-1,bld.cy+bld.depth do
      local n=cells[x..':'..y]
      if n and n.primary=='general' and n.mid==0x071 then best=0x071 end
     end end
    end
    bld.groundMid=best
    -- A crown with its trunk hidden by a roof belongs at shrub height.
    for x=bld.cx,bld.cx+bld.width-1 do
     local c=cells[x..':'..(bld.cy-1)]
     if c and c.secondary=='dewford' and c.mid==0x239 then c.shape={kind='shrub',height=10,ground=0x124,groundMid=0x124} end
    end
    -- Under a mound lies plain ground: its own tiles are no rock of the map any more.
    if m.mound then
     bld.mound={};bld.ownGround=m.own
     for _,c in ipairs(bld.claimed)do c.shape={kind='flat',reviewedSurface=true};bld.mound[#bld.mound+1]=c end
    end
    -- Rock goes on behind the meteorite machine, where its pod is drawn.
    if name=='meteorite_machine' then
     local c=cells[bld.cx..':'..bld.cy];if c then c.mid=0x31C end
    end
    -- The mound on its islet has the sea behind it, where its crown is drawn.
    if name=='regi_mound_sea' then
     for x=bld.cx,bld.cx+bld.width-1 do for y=bld.cy,bld.cy+1 do
      local c=cells[x..':'..y]
      if c and (y==bld.cy or x==bld.cx or x==bld.cx+bld.width-1) then c.mid=0x170;c.shape={kind='water',reviewedSurface=true};c.civic=nil;c.bldModel=nil end
     end end
     local kept={}
     for _,c in ipairs(bld.claimed)do if c.bldModel then kept[#kept+1]=c end end
     bld.claimed=kept
    end
    -- The wreck's cabin roof is drawn over the shallows behind it.
    if name=='abandoned_ship_wreck' then
     for x=bld.cx,bld.cx+bld.width-1 do
      local c=cells[x..':'..bld.cy]
      if c and c.mid>=0x351 and c.mid<=0x354 then c.mid=0x19E end
     end
    end
    -- The emblem's roof peak is drawn over the cliff behind the building.
    if name=='x_frontier_exchange' then
     for x=bld.cx,bld.cx+bld.width-1 do
      local c=cells[x..':'..(bld.cy-1)]
      if c and c.mid>=0x365 and c.mid<=0x367 then c.mid=0x079;c.shape={kind='cliff'} end
     end
    end
    -- The dome's art shares its side tiles with two rows of stakes.
    if name=='x_frontier_dome' then
     for y=bld.cy+2,bld.cy+bld.depth-2 do
      for _,e in ipairs({{bld.cx-1,0x138,0x140},{bld.cx+bld.width-1,0x13A,0x142}})do
       local c=cells[e[1]..':'..y]
       if c then
        c.civic=nil;c.bldModel=nil
        c.mid=y==bld.cy+2 and e[2] or e[3];c.shape={kind='fence',ground=0x001,reviewedSurface=true}
       end
      end
     end
    end
    -- The cliff lip carries one scanline of the tower facade in the flat art.
    if name=='x_trainerhill_tower' then
     for x=bld.cx,bld.cx+bld.width-1 do
      local c=cells[x..':'..(bld.cy+bld.depth)]
      if c and (c.mid==0x3DE or c.mid==0x3DF or (c.mid>=0x3F8 and c.mid<=0x3FA)) then c.mid=0x0BE end
     end
    end
    -- Rows of roof above an exported facade belong on the building, not on the path behind it.
    local caps=({b139_route121_safarizoneentrance=2,b134_route121_safarizoneentrance=3,b117_route109_seashorehouse=1,b065_mossdeepcity_gamecorner=1})[name]
    if caps then
     for y=bld.cy-caps,bld.cy-1 do for x=bld.cx,bld.cx+bld.width-1 do
      local c=cells[x..':'..y]
      if c and not c.bldModel and ((c.mid>=0x2C0 and c.mid<=0x2C2) or (c.mid>=0x328 and c.mid<=0x32A) or (c.mid>=0x330 and c.mid<=0x332) or (c.mid>=0x358 and c.mid<=0x35A)) then
       local mid=name=='b065_mossdeepcity_gamecorner' and 0x119 or name=='b117_route109_seashorehouse' and 0x124 or 0x001
       c.mid,c.shape,c.column=mid,{kind='flat',ground=mid},nil
      end
     end end
    end
    for _,r in ipairs(m.groundRows or {})do -- ledge rows below the model: plain ground instead of a flat yellow plate
     for x=bld.cx,bld.cx+bld.width-1 do
      local c,t=cells[x..':'..(bld.cy+r)],tpl[best]
      if c and t and not c.bldModel then c.mid,c.shape=t.mid,t.shape end
     end
    end
    out[#out+1]=bld
   end
  end
  local foreign = m and not M.FAMILY[name] and m.map ~= mapId
  if (m and M.FAMILY[name] or foreign) and anchor[1] then
   local first,last=anchor[1],anchor[#anchor]
   for _,c in pairs(cells)do
    if not c.bldModel and (c.mid==first[3] or c.mid==last[3]) then
     local a=c.mid==first[3] and first or last
     local dx,dy=c.cx-a[1],c.cy-a[2]
     local r,_,_,inside=boundary.owner(regions or {},c.cx,c.cy)
     if not inside or r.def.id==mapId or (foreign and r.def.id~=m.map) then r=nil end
     -- Sibling houses share anchor art. Give their own translated footprints first claim.
     if r and foreign and (dx~=r.x or dy~=r.y) then
      if matches(dx,dy) then
       fallback[#fallback+1]=function()if matches(dx,dy) then place(dx,dy) end end
      end
     elseif (r or a==first) and matches(dx,dy,r) then place(dx,dy) end
    end
   end
  elseif m and m.map==mapId and matches(0,0) then
   place(0,0)
  end
 end
 for _,try in ipairs(fallback)do try()end
 return out
end

-- Night windows: quads sample shared colour swatches, so the texel mask lights only part of a pane.
-- Unlit bluish quads inside a box of lit quads (same wall plane) get a twin texel that GlassMask lights too.
M.PANE_GAP=2
M.PANE_BOX=24
M.PANE_LUM=55
local function twinPanes(q,repaint,data,glass,iw,ih)
 local planes={}
 local function key(a,h)return (h+64)*8192+a+4096 end
 for i=1,#q,10 do Budget.tick()
  local f=q[i]
  if f~=3 and q[i+4]>q[i+3] then
   local j=repaint[i] or i
   local px,py=q[j+7],q[j+8]
   if px>=0 and py>=0 and px<iw and py<ih then
    local side=f~=1 and f~=2
    local pk=f*8192+(side and q[i+1] or q[i+5])+4096
    local a0,a1=side and q[i+5] or q[i+1],side and q[i+6] or q[i+2]
    if a0>a1 then a0,a1=a1,a0 end
    local P=planes[pk];if not P then P={lit={},list={},rest={}};planes[pk]=P end
    if glass[py*iw+px+1] then
     if a1-a0<=M.PANE_BOX then
      for h=q[i+3],q[i+4]-1 do for a=a0,a1-1 do
       local k=key(a,h)
       if not P.lit[k] then P.lit[k]=true;P.list[#P.list+1]={a,h} end
      end end
     end
    else P.rest[#P.rest+1]={i,a0,a1-1,q[i+3],q[i+4]-1,px,py} end
   end
  end
 end
 local twin,slot,n={},{},0
 local G=M.PANE_GAP+1
 for _,P in pairs(planes)do
  local boxes,seen={},{}
  for _,s in ipairs(P.list)do
   local k0=key(s[1],s[2])
   if not seen[k0] then
    seen[k0]=true
    local queue,head={s},1
    local x0,x1,y0,y1=s[1],s[1],s[2],s[2]
    while head<=#queue do
     local a,h=queue[head][1],queue[head][2];head=head+1
     if a<x0 then x0=a end;if a>x1 then x1=a end;if h<y0 then y0=h end;if h>y1 then y1=h end
     for dh=-G,G do for da=-G,G do
      local k=key(a+da,h+dh)
      if P.lit[k] and not seen[k] then seen[k]=true;queue[#queue+1]={a+da,h+dh} end
     end end
    end
    if #queue>=6 and x1-x0<M.PANE_BOX and y1-y0<M.PANE_BOX then
     local cols,rows={},{}
     for _,c in ipairs(queue)do cols[c[1]]=true;rows[c[2]]=true end
     boxes[#boxes+1]={x0,x1,y0,y1,cols,rows}
    end
   end
  end
  if boxes[1] then
   for _,r in ipairs(P.rest)do Budget.tick()
    for _,b in ipairs(boxes)do
     if r[2]>=b[1] and r[3]<=b[2] and r[4]>=b[3] and r[5]<=b[4] then
      local cr,cg,cb,ca=data:getPixel(r[6],r[7])
      cr,cg,cb=cr*255,cg*255,cb*255
      -- a column or row of the box without any glass is a sash bar: it stays dark
      local col,row=false,false
      for a=r[2],r[3] do if b[5][a] then col=true;break end end
      for h=r[4],r[5] do if b[6][h] then row=true;break end end
      if col and row and ca>.5 and cb>=cg-4 and cb>=cr and .299*cr+.587*cg+.114*cb>=M.PANE_LUM then -- glass shades and reflections
       local t=r[7]*iw+r[6]
       if not slot[t] then slot[t]=n;n=n+1 end
       twin[r[1]]=slot[t]
      end
      break
     end
    end
   end
  end
 end
 return twin,slot,n
end

local SEAM=.01
-- Returns the mesh; with twins also the taller picture (data, image) and the twin texel list for GlassMask.
function M.mesh(bld,data,img,glass)
 local m=bld.voxels
 local iw,ih=data:getDimensions()
 local ox=bld.cx*16
 local oy=bld.groundHeight or 0
 local oz=(bld.cy+bld.depth)*16
 local q=m.quads
 local rs=M.RAISE[m.name]
 if rs then m.tall=m.tall or raise(q,rs);q=m.tall end
 local rp=Dome.MODELS[m.name]
 if rp then m.dome=m.dome or Dome.build(q,rp,data);q=m.dome end
 rp=Dome.THATCH[m.name]
 if rp then m.dome=m.dome or Dome.thatch(q,rp,data);q=m.dome end
 local repaint={}
 do
  local ts=bld.ts
  local ground,any={},false
  local function key(r,g,b)return math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)end
  for _,gm in ipairs({bld.groundMid or false,0x001})do
   local slot=gm and ts and ts.imageData and ts.midToSlot[gm]
   if slot then any=true
    local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
    for y=0,15 do for x=0,15 do local r,g,b=ts.imageData:getPixel(gx+x,gy+y);ground[key(r,g,b)]=true end end
   end
  end
  local function isGround(px,py)
   if px<0 or py<0 or px>=iw or py>=ih then return false end
   local r,g,b,a=data:getPixel(px,py);local k=key(r,g,b);return a>.5 and ground[k] and k
  end
  if any and M.REPAINT_GROUND then
   local walls,bad,tint={},{},{}
   for i=1,#q,10 do local f=q[i];Budget.tick()
    if f~=3 and q[i+4]>q[i+3] then
     local c=isGround(q[i+7],q[i+8])
     if c then bad[#bad+1]=i;tint[i]=c else walls[#walls+1]=i end
    end
   end
   -- a ground colour that covers a real share of the walls is the building's own material (Rustboro brick = its paving)
   local area,total={},0
   local function size(i)local f=q[i];return ((f==1 or f==2) and q[i+2]-q[i+1] or math.abs(q[i+6]-q[i+5]))*(q[i+4]-q[i+3]) end
   for _,i in ipairs(walls)do total=total+size(i) end
   for _,i in ipairs(bad)do local k=tint[i];area[k]=(area[k] or 0)+size(i);total=total+size(i) end
   local leak={}
   for _,i in ipairs(bad)do
    if area[tint[i]]>M.REPAINT_SHARE*total then walls[#walls+1]=i else leak[#leak+1]=i end
   end
   bad=leak
   local bucket={}
   for _,j in ipairs(walls)do Budget.tick()
    local fj=q[j];local sj=fj~=1 and fj~=2
    local pl=sj and q[j+1] or q[j+5]
    for h=q[j+3],q[j+4]-1 do
     local k=(fj*4096+pl+2048)*4096+h+2048
     local b=bucket[k];if not b then b={};bucket[k]=b end;b[#b+1]=j
    end
   end
   for _,i in ipairs(bad)do Budget.tick()
    local f,best,bd=q[i],nil,nil
    local side=f~=1 and f~=2
    local pl=side and q[i+1] or q[i+5]
    for h=q[i+3],q[i+4]-1 do
     for _,j in ipairs(bucket[(f*4096+pl+2048)*4096+h+2048] or {})do
      local d=side and math.abs((q[j+5]+q[j+6])-(q[i+5]+q[i+6])) or math.abs((q[j+1]+q[j+2])-(q[i+1]+q[i+2]))
      if not bd or d<bd or (d==bd and j<best) then best,bd=j,d end
     end
    end
    if best and bd<=M.REPAINT_GROUND*2 then repaint[i]=best end
   end
  end
 end
 local twin,slot,nt={},nil,0
 if glass and next(glass) then twin,slot,nt=twinPanes(q,repaint,data,glass,iw,ih) end
 local ih2=ih+math.ceil(nt/iw)
 local F,nf=table.remove(pool) or {},0
 for i=1,#q,10 do
  local f,x0,x1,h0,h1,z0,z1,px,py=q[i],q[i+1],q[i+2],q[i+3],q[i+4],q[i+5],q[i+6],q[i+7],q[i+8]
  if repaint[i] then px,py=q[repaint[i]+7],q[repaint[i]+8] end
  if twin[i] then px,py=twin[i]%iw,ih+math.floor(twin[i]/iw) end
  local u,v=(px+.5)/iw,(py+.5)/ih2
  local s=SHADE[f] or 1
  if (q[i+9] or 0)>0 then s=q[i+9]/100 end
  local X0,X1,H0,H1,Z0,Z1=ox+x0,ox+x1,oy+h0,oy+h1,oz+z0,oz+z1
  -- Every face is a hair larger than its place: no line of ground shows where a long face meets short ones.
  if x1>x0 then X0,X1=X0-SEAM,X1+SEAM end
  if h1>h0 then H0,H1=H0-SEAM,H1+SEAM end
  if z1>z0 then Z0,Z1=Z0-SEAM,Z1+SEAM end
  local n=nf
  if f==1 or f==2 then
   F[n+1],F[n+2],F[n+3],F[n+4],F[n+5],F[n+6]=X0,H0,Z0,u,v,s
   F[n+7],F[n+8],F[n+9],F[n+10],F[n+11],F[n+12]=X1,H0,Z0,u,v,s
   F[n+13],F[n+14],F[n+15],F[n+16],F[n+17],F[n+18]=X1,H1,Z0,u,v,s
   F[n+19],F[n+20],F[n+21],F[n+22],F[n+23],F[n+24]=X0,H1,Z0,u,v,s
  elseif f==3 then
   F[n+1],F[n+2],F[n+3],F[n+4],F[n+5],F[n+6]=X0,H0,Z1,u,v,s
   F[n+7],F[n+8],F[n+9],F[n+10],F[n+11],F[n+12]=X1,H0,Z1,u,v,s
   F[n+13],F[n+14],F[n+15],F[n+16],F[n+17],F[n+18]=X1,H0,Z0,u,v,s
   F[n+19],F[n+20],F[n+21],F[n+22],F[n+23],F[n+24]=X0,H0,Z0,u,v,s
  else
   F[n+1],F[n+2],F[n+3],F[n+4],F[n+5],F[n+6]=X0,H0,Z0,u,v,s
   F[n+7],F[n+8],F[n+9],F[n+10],F[n+11],F[n+12]=X0,H0,Z1,u,v,s
   F[n+13],F[n+14],F[n+15],F[n+16],F[n+17],F[n+18]=X0,H1,Z1,u,v,s
   F[n+19],F[n+20],F[n+21],F[n+22],F[n+23],F[n+24]=X0,H1,Z0,u,v,s
  end
  nf=n+24
  if i%600==1 then Budget.check() end
 end
 local mesh=nf>0 and FlatMesh.mesh(F,nf) or nil
 pool[#pool+1]=F
 if not mesh or nt==0 then return mesh end
 local data2=love.image.newImageData(iw,ih2)
 data2:paste(data,0,0,0,0,iw,ih)
 local twins={}
 for t,k in pairs(slot)do
  local x,y=k%iw,ih+math.floor(k/iw)
  data2:setPixel(x,y,data:getPixel(t%iw,math.floor(t/iw)))
  twins[#twins+1]=y*iw+x+1
 end
 table.sort(twins)
 local img2=love.graphics.newImage(data2)
 img2:setFilter('nearest','nearest')
 return mesh,data2,img2,twins
end

return M
