-- Reviewed General outdoor metatiles
local V=...
local M={}
M.LONG_H=14 -- long grass blade height (px)
M.SOLID_PLANTS=false
local Mask=V and V.require("SceneryMask") or assert(loadfile("lib/SceneryMask.lua"))()
local plants={[4]=1,[5]=1,[0xD]=1,[0x160]=1,[0x168]=1,[0x304]=0x2E5,[0x30C]=0x2E9}
local registered={}
local images={}
function M.registerPlant(pair,mid,ground)
 local t=registered[pair];if not t then t={};registered[pair]=t end
 if t[mid]~=ground then
  t[mid]=ground
  local old=images[pair];if old then old.image:release();images[pair]=nil end
 end
end
local tuftInfo,tufts
local function sub(uv,l,t,r,b)
 local function p(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
 return {p(l,t),p(r,t),p(r,b),p(l,b)}
end
local function pixel(ts,x,y)
 local r,g,b,a=ts.imageData:getPixel(x,y)
 if ts.overImageData then local rr,gg,bb,aa=ts.overImageData:getPixel(x,y)
  r,g,b,a=rr*aa+r*(1-aa),gg*aa+g*(1-aa),bb*aa+b*(1-aa),aa+a*(1-aa)
 end
 return r,g,b,a
end
local function colorKey(r,g,b)return math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)end
function M.mask(ts,mid,ground)
 local floor={}
 local any=false
 for _,g in ipairs(type(ground)=='table' and ground or {ground})do
  local slot=ts.midToSlot[g]
  if slot then
   any=true
   for y=0,15 do for x=0,15 do
    floor[colorKey(pixel(ts,slot%ts.cols*16+x,math.floor(slot/ts.cols)*16+y))]=true
   end end
  end
 end
 if not any then return end
 local at=ts.midToSlot[mid];if not at then return end
 return Mask.mask(16,function(x,y)
  local r,g,b,a=pixel(ts,at%ts.cols*16+x,math.floor(at/ts.cols)*16+y)
  return a==0 or floor[colorKey(r,g,b)]
 end)
end
M.HEDGE_HULL_MIN=100
M.HEDGE_JOIN=6 -- widest gap of ground, in pixels, that is filled between two hedges in one tile
local function solidPlant(c,emit,uv,anchor)
 local ts=c.ts
 local at=ts.midToSlot[c.mid];if not at then return 0 end
 local mask=M.mask(ts,c.mid,c.shape.ground)
 local ox,oy=at%ts.cols*16,math.floor(at/ts.cols)*16
 local tuft=c.shape.kind=='grass'
 local r0min=tuft and 4 or 0
 local g={}
 for r=0,15 do g[r]={};for px=0,15 do
  local _,_,_,a=pixel(ts,ox+px,oy+r)
  g[r][px]=(r>=r0min and a>.5 and (not mask or mask[r*16+px])) and true or false
 end end
 local function on(px,r)
  return px>=0 and px<=15 and r>=r0min and r<=15 and g[r][px]
 end
 local runs,active={},{}
 for px=0,15 do
  local segs,r={},r0min
  while r<=15 do
   if g[r][px] then
    local r1=r
    while r1+1<=15 and g[r1+1][px] do r1=r1+1 end
    segs[#segs+1]={r0=r,r1=r1};r=r1+1
   else r=r+1 end
  end
  local nxt={}
  for _,s in ipairs(segs)do
   local key=s.r0..':'..s.r1
   local run=active[key]
   if run and run.px1==px then run.px1=px+1 else run={px0=px,px1=px+1,r0=s.r0,r1=s.r1};runs[#runs+1]=run end
   nxt[key]=run
  end
  active=nxt
 end
 local x,zc=c.cx*16,c.cy*16+8
 local z0,z1=zc-2,zc+2
 local n=0
 local function quad(p,t,shade)n=n+1;emit(p,t,shade,anchor)end
 for _,run in ipairs(runs)do
  local a,b,t,u=run.px0,run.px1,run.r0,run.r1+1
  local x0,x1=x+a,x+b
  local y0,y1=15-run.r1,16-run.r0
  quad({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},sub(uv,a,t,b,u),1) -- front
  quad({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},sub(uv,b,t,a,u),.72) -- back, mirrored
  quad({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},sub(uv,a+.25,t,a+.75,u),.78) -- left side
  quad({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},sub(uv,b-.75,t,b-.25,u),.9) -- right side
  local px=a
  while px<b do
   if on(px,t-1) then px=px+1 else
    local e=px
    while e<b and not on(e,t-1) do e=e+1 end
    quad({{x+px,y1,z0},{x+e,y1,z0},{x+e,y1,z1},{x+px,y1,z1}},sub(uv,px,t+.25,e,t+.75),1)
    px=e
   end
  end
 end
 return n
end
function M.plant(c,emit,uv,uvFor,cells,emitLeaf)
 local x,z=c.cx*16,c.cy*16
 local style=V.require('TreePresentation').props:get()
 if c.shape.kind=='shrub' and (style=='modeled' or style=='stacked') then
  local mask=M.mask(c.ts,c.mid,c.shape.ground);local slot=c.ts.midToSlot[c.mid]
  if mask and c.shape.hedge then
   local floor,slotG={},c.ts.midToSlot[c.shape.ground]
   local img=c.ts.imageData
   if slotG then for y=0,15 do for x=0,15 do
    local r,g,b=img:getPixel(slotG%c.ts.cols*16+x,math.floor(slotG/c.ts.cols)*16+y);floor[colorKey(r,g,b)]=true
   end end end
   local n,at=0,c.ts.midToSlot[c.mid]
   if at then for y=0,15 do for x=0,15 do
    local r,g,b,a=img:getPixel(at%c.ts.cols*16+x,math.floor(at/c.ts.cols)*16+y)
    if a>.5 and not floor[colorKey(r,g,b)] then n=n+1 end
   end end end
   if n<M.HEDGE_HULL_MIN and V.require('Gen3Canopy').applies(c) then return true end
  end
  if mask and slot then
   local hedge=c.shape.hedge
   local join={}
   if hedge and cells then -- a narrow strip of ground between two hedges (also across a tile edge) is filled: one wall
    local function edgeRun(m,py,fromRight)
     local n=0
     for q=0,15 do
      local px=fromRight and 15-q or q
      if m[py*16+px] then return n end
      n=n+1
     end
     return 16
    end
    for _,side in ipairs({{-1,false},{1,true}})do
     local n=cells[(c.cx+side[1])..':'..c.cy]
     local nm=n and n.pair==c.pair and n.shape and n.shape.hedge and M.mask(n.ts,n.mid,n.shape.ground)
     if nm then for py=0,15 do
      local own,theirs=edgeRun(mask,py,side[2]),edgeRun(nm,py,not side[2])
      if own<16 and theirs<16 and own+theirs<=M.HEDGE_JOIN then
       local dir,first=side[2] and -1 or 1,side[2] and 15-own or own
       local best,lum=first,-1
       for k=0,8 do -- the leaf green of the hedge (the brightest pixel), not the pale rim of the art
        local sx=first+dir*k
        if sx>=0 and sx<=15 and mask[py*16+sx] then
         local r,g,b=pixel(c.ts,slot%c.ts.cols*16+sx,math.floor(slot/c.ts.cols)*16+py)
         if r+g+b>lum then lum,best=r+g+b,sx end
        end
       end
       for q=0,math.min(15,own+3) do local px=side[2] and 15-q or q;join[py*16+px]=best end -- the ground and the pale rim pixel at the edge
      end
     end end
    end
   end
   local function sample(px,py)
    local src=join[py*16+px] or px
    local r,g,b,a=pixel(c.ts,slot%c.ts.cols*16+src,math.floor(slot/c.ts.cols)*16+py)
    local t=sub(uv,src+.5,py+.5,src+.5,py+.5)[1]
    return r,g,b,(mask[py*16+px] or join[py*16+px]) and a or 0,t[1],t[2]
   end
   if style=='stacked' and emitLeaf then -- sprite stack: slices in the tree atlas, drawn in the leaf batch
    local quads=V.require('NativeTreeArt').stackHull(16,16,sample,1,0,hedge and 10 or nil,(not hedge) and 'bush' or nil,nil,nil,nil,hedge)
    if quads then
     for _,q in ipairs(quads)do
      local p,t={},{}
      for k=1,4 do local v=q[k];p[k]={x+8+v[1],v[2],z+8+v[3]};t[k]={v[4],v[5]} end
      emitLeaf(p,t,q.shade)
     end
     return true
    end
   end
   local faces=V.require('VoxelHull').build(16,16,sample,1,0,hedge and 10 or nil,(not hedge) and 'bush' or nil,nil,nil,nil,hedge)
   for _,q in ipairs(faces)do
    local p={};for _,v in ipairs(q)do p[#p+1]={x+8+v[1],v[2],z+8+v[3]}end
    local t={q.u,q.v};emit(p,{t,t,t,t},q.shade)
   end
   return true
  end
 end
 if c.shape.kelp then
  M.registerPlant(c.ts.pair,c.mid,c.shape.ground)
  local function kh(a,b,d)local n=math.sin(a*12.9898+b*78.233+d*37.719)*43758.5453;return n-math.floor(n) end
  local groundUv=uvFor(c.ts,c.shape.ground) or uv
  emit({{x,.025,z},{x+16,.025,z},{x+16,.025,z+16},{x,.025,z+16}},groundUv,1)
  local L,T,R,B=uv[1][1],uv[1][2],uv[3][1],uv[3][2]
  local function kelpUV(u0,u1,v0,v1)
   return {{L+(R-L)*u0,T+(B-T)*v0},{L+(R-L)*u1,T+(B-T)*v0},{L+(R-L)*u1,T+(B-T)*v1},{L+(R-L)*u0,T+(B-T)*v1}}
  end
  for k,p in ipairs({{3.2,3.5},{11.8,4.2},{7.5,8.2},{3.8,12.8},{12.4,12.2}})do
   local seed=c.cx*83+c.cy*149+k*29
   local bx=x+math.max(1.5,math.min(14.5,p[1]+(kh(seed,1,3)-.5)*4.2))
   local bz=z+math.max(1.5,math.min(14.5,p[2]+(kh(seed,2,5)-.5)*4.2))
   local H=8.5+kh(seed,3,7)*7.5
   local an={bx,bz,.001}
   for f=0,1 do
    local a=(kh(seed,f+4,11)+f*.5)*math.pi
    local dx,dz=math.cos(a),math.sin(a)
    local lean=(kh(seed,f+6,13)-.5)*3.4
    local lx,lz=-dz*lean,dx*lean
    local w=2.4+kh(seed,f+8,17)*1.2
    local hm=H*.55
    local u0=(k*3+f*5)%11/16;local u1=math.min(1,u0+5/16)
    local mx,mz=bx+lx*.35,bz+lz*.35
    local tx,tz=bx+lx,bz+lz
    local wt=w*.55
    local sh=.80+kh(seed,f+10,19)*.20
    emit({{mx-dx*w*.85,hm,mz-dz*w*.85},{mx+dx*w*.85,hm,mz+dz*w*.85},{bx+dx*w,0,bz+dz*w},{bx-dx*w,0,bz-dz*w}},kelpUV(u0,u1,.45,1),sh*.88,an)
    emit({{tx-dx*wt,H,tz-dz*wt},{tx+dx*wt,H,tz+dz*wt},{mx+dx*w*.85,hm,mz+dz*w*.85},{mx-dx*w*.85,hm,mz-dz*w*.85}},kelpUV(u0,u1,0,.5),sh,an)
   end
  end
  return true
 end
 if c.shape.kind=='grass' and (c.shape.height or 4)>=8 then
  emit({{x,.025,z},{x+16,.025,z},{x+16,.025,z+16},{x,.025,z+16}},uv,1)
  -- The root tile (the south edge of long grass) is half a tile of grass: its own picture is the
  -- shadow on the ground, the blades come from the long grass tile.
  local foot=c.shape.foot;local buv=foot and uvFor(c.ts,foot) or uv
  local L,T,R,B=buv[1][1],buv[1][2],buv[3][1],buv[3][2]
  for k,o in ipairs({2,6,10,14})do
   for px=0,15 do
    local hash=(c.cx*73+c.cy*151+px*37+k*19)%7
    local h=M.LONG_H-4+hash*.9
    local r0=math.max(0,16-h)
    local u0,u1=L+(R-L)*px/16,L+(R-L)*(px+1)/16
    local v0,v1=T+(B-T)*r0/16,B
    local xa=x+px+(k%2)*.5
    local zo=foot and ({2,6,9.5})[k] or o
    if not foot or k<4 then emit({{xa,h,z+zo},{xa+1,h,z+zo},{xa+1,0,z+zo},{xa,0,z+zo}},{{u0,v0},{u1,v0},{u1,v1},{u0,v1}},.78+.06*k) end
    local hash2=(c.cx*97+c.cy*131+px*43+k*29+53)%7
    local h2=M.LONG_H-4+hash2*.9
    local r2=math.max(0,16-h2)
    local v2=T+(B-T)*r2/16
    local za=z+px+(k%2)*.5
    if not foot or px<10 then emit({{x+o,h2,za},{x+o,h2,za+1},{x+o,0,za+1},{x+o,0,za}},{{u0,v2},{u1,v2},{u1,v1},{u0,v1}},.74+.05*k) end
   end
  end
  return true
 end
 M.registerPlant(c.ts.pair,c.mid,c.shape.ground)
 local h=c.shape.kind=='grass' and (c.shape.height or 4)*1.5 or 16
 local groundUv=((c.shape.ownGround or c.shape.kind=='grass') and uv) or (c.shape.groundMid and uvFor(c.ts,c.shape.groundMid)) or uvFor(c.ts,c.shape.ground) or uv
 local bladeUv=(not c.shape.ownGround and c.shape.groundMid and uvFor(c.ts,0x00D)) or uv
 if M.TUFTS and (c.shape.kind=='flowers' or c.shape.kind=='grass') and c.ts.midToSlot[c.mid] and c.ts.imageData then
  local info=tuftInfo(c.ts,c.mid,c.shape.ground)
  if info and tufts(c,emit,uv,groundUv,info) then return true end
 end
 if M.SOLID_PLANTS and (c.shape.kind=='flowers' or c.shape.kind=='grass') and c.ts.midToSlot[c.mid] then
  if c.shape.kind=='grass' then emit({{x,.025,z},{x+16,.025,z},{x+16,.025,z+16},{x,.025,z+16}},groundUv,1) end
  solidPlant(c,emit,uv,{x+8,z+8,.001})
  return true
 end
 if c.shape.kind=='grass' then
  emit({{x,.025,z},{x+16,.025,z},{x+16,.025,z+16},{x,.025,z+16}},groundUv,1)
  emit({{x+8,h,z},{x+8,h,z+16},{x+8,.001,z+16},{x+8,.001,z}},bladeUv,.92,{x+8,z+8,.001})
 end
 emit({{x,h,z+8},{x+16,h,z+8},{x+16,.001,z+8},{x,.001,z+8}},bladeUv,1,{x+8,z+8,.001})
 return true
end
local function groupAwnings(cells)
 local seen={}
 for _,c in pairs(cells)do
  if c.shape and c.shape.kind=='awning' and not seen[c] then
   local members,stack={}, {c};seen[c]=true
   while #stack>0 do
    local p=table.remove(stack);members[#members+1]=p
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local n=cells[(p.cx+d[1])..':'..(p.cy+d[2])]
     if n and not seen[n] and n.pair==c.pair and n.shape and n.shape.kind=='awning' then seen[n]=true;stack[#stack+1]=n end
    end
   end
   local x0,y0,x1,y1=c.cx,c.cy,c.cx,c.cy
   for _,m in ipairs(members)do x0=math.min(x0,m.cx);y0=math.min(y0,m.cy);x1=math.max(x1,m.cx);y1=math.max(y1,m.cy) end
   local comp={x0=x0*16,z0=y0*16,x1=(x1+1)*16,z1=(y1+1)*16}
   for _,m in ipairs(members)do m.awn=comp end
  end
 end
end
M.SIGN_POST_REPEAT=3
M.RISE=.2 -- height gained per unit of run toward the ridge
-- A ground tile with a line of another colour along one side (shore, path edge) is no floor under a sign.
local edged=setmetatable({},{__mode='k'})
local function hasEdge(ts,mid)
 local t=edged[ts];if not t then t={};edged[ts]=t end
 if t[mid]==nil then
  local slot=ts.midToSlot[mid]
  local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
  local function key(x,y)local r,g,b=pixel(ts,ox+x,oy+y);return r..','..g..','..b end
  local inside,n={},{0,0,0,0}
  for y=3,12 do for x=3,12 do inside[key(x,y)]=true end end
  for i=0,15 do for k,p in ipairs({{i,0},{i,15},{0,i},{15,i}})do if not inside[key(p[1],p[2])] then n[k]=n[k]+1 end end end
  t[mid]=math.max(n[1],n[2],n[3],n[4])>8
 end
 return t[mid]
end
function M.groundProps(cells)
 groupAwnings(cells)
 local function vote(c,pass)
  local votes,best,top={},nil,0
  for dy=-1,1 do for dx=-1,1 do
   local n=(dx~=0 or dy~=0) and cells[(c.cx+dx)..':'..(c.cy+dy)]
   if n and n.pair==c.pair and n.shape and c.ts.midToSlot[n.mid] then
    local mid
    if pass==1 then
     if n.shape.kind=='flat' and n.collision==0 and not n.boundary then mid=n.mid end
    elseif n.shape.grounded then mid=n.shape.ground end
    if mid and c.ts.midToSlot[mid] then
     local v=(votes[mid] or 0)+((dx==0 or dy==0) and 2 or 1)*(hasEdge(c.ts,mid) and .01 or 1)
     votes[mid]=v
     if v>top then top,best=v,mid end
    end
   end
  end end
  return best
 end
 local pending={}
 for _,c in pairs(cells)do
  if c.shape and c.shape.kind=='sign' and c.ts then
   local best=vote(c,1)
   if best then c.shape.ground=best;c.shape.grounded=true else pending[#pending+1]=c end
  end
 end
 for _=1,3 do
  local rest={}
  for _,c in ipairs(pending)do
   local best=vote(c,2)
   if best then c.shape.ground=best;c.shape.grounded=true else rest[#rest+1]=c end
  end
  pending=rest
 end
end
M.LEDGE_EXTRA=3
M.LEDGE_H=10 -- R-40: a level ledge rises this many px to the lip.
M.FACE_MAX=9
M.RUN_F=9
local ledgeSplit=setmetatable({},{__mode='k'})
local function isGreen(ts,ox,oy,x,y)
 local r,g,b,a=pixel(ts,ox+x,oy+y)
 return a<=.5 or (g>r*1.1 and g>b*1.05) or (r==g and g>.65 and g>b*1.15) -- pale ash grass
  or (r>.7 and ts.pair=='general__lavaridge') -- pink floor of the red mountain
end
local function profile(ts,mid)
 local cache=ledgeSplit[ts];if not cache then cache={};ledgeSplit[ts]=cache end
 if cache[mid]~=nil then return cache[mid] or nil end
 local slot=ts.midToSlot[mid];if not slot then cache[mid]=false;return end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local cols,faceCols={}, 0
 for x=0,15 do
  local l=15
  while l>=0 and isGreen(ts,ox,oy,x,l) do l=l-1 end
  if l<0 then cols[x]={none=true}
  else
   local f=l
   while f-1>=0 and not isGreen(ts,ox,oy,x,f-1) and (l-f+1)<M.FACE_MAX do f=f-1 end
   cols[x]={f=f,l=l};faceCols=faceCols+1
  end
 end
 local function mode(key)
  local count,best,bn={},nil,0
  for x=0,15 do local v=cols[x][key];if v then count[v]=(count[v] or 0)+1;if count[v]>bn then best,bn=v,count[v] end end end
  return best
 end
 local mf,ml=mode('f'),mode('l')
 for x=0,15 do local c=cols[x]
  if c.f then
   if mf and math.abs(c.f-mf)<=1 then c.f=mf end
   if ml and math.abs(c.l-ml)<=1 then c.l=ml end
  end
 end
 for x=0,15 do local c=cols[x]
  if c.f and c.l>=14 and c.f>=5 and c.f<=9 then c.tf=c.f;c.f=M.RUN_F;c.l=15 end
 end
 if faceCols<5 then cache[mid]=false;return end
 for x=0,15 do local c=cols[x];if c.f and (c.l-c.f+1)<2 then c.f=nil;c.none=true end end
 cache[mid]=cols;return cols
end
-- The colour of a ledge end: the first rock pixel of the face that is no grey outline.
local function capPixel(c,x0,x1,p)
 local slot=c.ts.midToSlot[c.mid];local ox,oy=slot%c.ts.cols*16,math.floor(slot/c.ts.cols)*16
 for x=x0,x1-1 do
  local r,g,b=pixel(c.ts,ox+x,oy+p.f)
  if r>b*1.05 and not isGreen(c.ts,ox,oy,x,p.f) then return x,p.f end
 end
 return x0,p.f
end
M.SIDE_H=8
local sideBand=setmetatable({},{__mode='k'})
local function sideProfile(ts,mid)
 local cache=sideBand[ts];if not cache then cache={};sideBand[ts]=cache end
 if cache[mid]~=nil then return cache[mid] or nil end
 local slot=ts.midToSlot[mid];if not slot then cache[mid]=false;return end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local x0,x1
 local count={}
 for x=0,15 do
  local n=0
  for y=0,15 do if not isGreen(ts,ox,oy,x,y) then n=n+1 end end
  count[x]=n
  if n>=12 then x0=x0 or x;x1=x+1 elseif n>4 and x0 and not x1 then cache[mid]=false;return end
 end
 -- The slanted north end of a side ledge has the lip of the straight tiles and rises from the ground.
 local tip=x0 and ((x0==8 and x1<15 and count[15]>=8) or (x0>0 and x1==7 and count[0]>=8))
 if tip then x0,x1=x0==8 and 9 or 0,x0==8 and 16 or 7 end
 if not x0 or x1-x0>12 or x1-x0<2 then cache[mid]=false;return end
 local clean,rowMap,least,leastN={}, {},nil,99
 for y=0,15 do
  local n=0;for x=x0,x1-1 do if isGreen(ts,ox,oy,x,y) then n=n+1 end end
  clean[y]=n==0
  if n<leastN then least,leastN=y,n end
 end
 for y=0,15 do
  local best;for d=0,15 do if clean[y-d] then best=y-d;break elseif clean[y+d] then best=y+d;break end end
  rowMap[y]=best or least
 end
 cache[mid]={x0=x0,x1=x1,rowMap=rowMap,tip=tip};return cache[mid]
end
local function sideLedge(c,emit,uv)
 local east=c.behavior==0x38
 if not (east or c.behavior==0x39) then return false end
 local b=sideProfile(c.ts,c.mid);if not b then return false end
 local x,z=c.cx*16,c.cy*16
 local drop=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
 local top=(drop and drop>.5) and 0 or M.SIDE_H
 local foot=(drop and drop>.5) and -drop or 0
 local a,e=x+b.x0,x+b.x1
 if top>0 then
  -- R-40: turf ramps up to the lip; the face drops on the jump side.
  local lip,from=east and e or a,east and x or x+16
  local function high(v)return b.tip and math.max(.01,top*math.min(1,v/8)) or top end
  local w0,w1=lip-x,from-x
  if east then
   if b.x1<16 then emit({{e,.01,z},{x+16,.01,z},{x+16,.01,z+16},{e,.01,z+16}},sub(uv,b.x1,0,16,16),1) end
  elseif b.x0>0 then emit({{x,.01,z},{a,.01,z},{a,.01,z+16},{x,.01,z+16}},sub(uv,0,0,b.x0,16),1) end
  for v=0,8,8 do
   local z0,z1,h0,h1=z+v,z+v+8,high(v),high(v+8)
   if east then emit({{from,.01,z0},{lip,h0,z0},{lip,h1,z1},{from,.01,z1}},sub(uv,w1,v,w0,v+8),1)
   else emit({{lip,h0,z0},{from,.01,z0},{from,.01,z1},{lip,h1,z1}},sub(uv,w0,v,w1,v+8),1) end
  end
  for r=0,15 do
   local cs=sub(uv,b.x0,b.rowMap[r],b.x1,b.rowMap[r]+1)
   local q1,q2,q3,q4={cs[1][1],cs[1][2]},{cs[1][1],cs[4][2]},{cs[2][1],cs[3][2]},{cs[2][1],cs[2][2]}
   local zs,ze,hs,he=z+r,z+r+1,high(r),high(r+1)
   if east then emit({{lip,he,ze},{lip,hs,zs},{lip,0,zs},{lip,0,ze}},{q2,q1,q4,q3},.74)
   else emit({{lip,hs,zs},{lip,he,ze},{lip,0,ze},{lip,0,zs}},{q1,q2,q3,q4},.7) end
  end
  local band=sub(uv,b.x0,0,b.x1,1)
  local hn=high(0)
  if east then
   emit({{from,.01,z+16},{lip,top,z+16},{lip,0,z+16},{from,0,z+16}},band,.84)
   emit({{lip,hn,z},{from,.01,z},{from,0,z},{lip,0,z}},band,.62)
  else
   emit({{lip,top,z+16},{from,.01,z+16},{from,0,z+16},{lip,0,z+16}},band,.84)
   emit({{from,.01,z},{lip,hn,z},{lip,0,z},{from,0,z}},band,.62)
  end
  return true
 end
 if b.x0>0 then emit({{x,.01+(east and 0 or foot),z},{a,.01+(east and 0 or foot),z},{a,.01+(east and 0 or foot),z+16},{x,.01+(east and 0 or foot),z+16}},sub(uv,0,0,b.x0,16),1) end
 if b.x1<16 then emit({{e,.01+(east and foot or 0),z},{x+16,.01+(east and foot or 0),z},{x+16,.01+(east and foot or 0),z+16},{e,.01+(east and foot or 0),z+16}},sub(uv,b.x1,0,16,16),1) end
 emit({{a,top,z},{e,top,z},{e,top,z+16},{a,top,z+16}},sub(uv,b.x0,0,b.x1,16),1)
 local function face(xx,y0,y1,shade,westward)
  if y1-y0<.01 then return end
  for r=0,15 do
   local cs=sub(uv,b.x0,b.rowMap[r],b.x1,b.rowMap[r]+1)
   local q={{cs[1][1],cs[1][2]},{cs[1][1],cs[4][2]},{cs[2][1],cs[3][2]},{cs[2][1],cs[2][2]}}
   local zs,ze=z+r,z+r+1
   if westward then emit({{xx,y1,zs},{xx,y1,ze},{xx,y0,ze},{xx,y0,zs}},{q[1],q[2],q[3],q[4]},shade)
   else emit({{xx,y1,ze},{xx,y1,zs},{xx,y0,zs},{xx,y0,ze}},{q[2],q[1],q[4],q[3]},shade) end
  end
 end
 if east then face(e,foot,top,.74,false);face(a,0,top,.7,true)
 else face(a,foot,top,.7,true);face(e,0,top,.74,false) end
 local band=sub(uv,b.x0,0,b.x1,1)
 emit({{a,top,z+16},{e,top,z+16},{e,math.min(0,foot),z+16},{a,math.min(0,foot),z+16}},band,.84)
 emit({{e,top,z},{a,top,z},{a,math.min(0,foot),z},{e,math.min(0,foot),z}},band,.62)
 return true
end
function M.ownsFaces(c)
 local drop=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
 if not (drop and drop>.5) or c.stageHidden then return false end
 if c.shape and c.shape.side then
  return (c.behavior==0x38 or c.behavior==0x39) and sideProfile(c.ts,c.mid) and true or false
 end
 return profile(c.ts,c.mid) and true or false
end
function M.ledgeFloor(c,emit,ground)
 local drop=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
 if not (drop and drop>.5) or c.stageHidden then return false end
 if c.shape and c.shape.side then
  return (c.behavior==0x38 or c.behavior==0x39) and sideProfile(c.ts,c.mid) and true or false
 end
 local cols=profile(c.ts,c.mid);if not cols then return false end
 local x,z=c.cx*16,c.cy*16
 local x0,d0
 for cx=0,16 do
  local p=cols[cx]
  local d=p and not p.none and p.l+1-math.max(p.f,1) or 0
  if d~=d0 then
   if d0 and d0>0 then emit({{x+x0,0,z},{x+cx,0,z},{x+cx,0,z+d0},{x+x0,0,z+d0}},sub(ground,x0,0,cx,d0),1) end
   x0,d0=cx,d
  end
 end
 return true
end
-- The corner where a side ledge turns into a front ledge: the turf rises to both lips.
local function turnLedge(c,emit,uv)
 local east=c.behavior==0x13E
 if not (east or c.behavior==0x13F) then return false end
 local drop=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
 local b,cols=sideProfile(c.ts,c.mid),profile(c.ts,c.mid)
 if (drop and drop>.5) or not b or not cols then return false end
 local x,z=c.cx*16,c.cy*16
 local S,F=M.SIDE_H,M.LEDGE_H
 local L=0;for u=0,15 do local p=cols[u];if p.l then L=math.max(L,p.l+1) end end
 local function X(u)return x+(east and u or 16-u) end
 local W=east and b.x1 or 16-b.x0 -- lip of the side, counted from the turf side
 local function at(u,v)return {uv[1][1]+(uv[2][1]-uv[1][1])*(east and u or 16-u)/16,uv[1][2]+(uv[3][2]-uv[1][2])*v/16} end
 local function put(p,t,sh)
  if not east then p={p[2],p[1],p[4],p[3]};t={t[2],t[1],t[4],t[3]} end
  emit(p,t,sh)
 end
 -- side slope with the rock band of the art, then the front slope with turf only
 put({{X(0),.01,z},{X(W),S,z},{X(W),F,z+L},{X(W),F,z+L}},{at(0,0),at(W,0),at(W,L),at(W,L)},1)
 put({{X(0),.01,z},{X(0),.01,z},{X(W),F,z+L},{X(0),F,z+L}},{at(0,0),at(0,0),at(7,6),at(0,6)},1)
 if W<16 then put({{X(W),.01,z},{X(16),.01,z},{X(16),.01,z+16},{X(W),.01,z+16}},{at(W,0),at(16,0),at(16,0),at(W,0)},1) end
 if L<16 then put({{X(0),.01,z+L},{X(W),.01,z+L},{X(W),.01,z+16},{X(0),.01,z+16}},{at(0,L),at(W,L),at(W,16),at(0,16)},1) end
 local b0,b1=east and b.x0 or 16-b.x1,W
 for r=0,L-1 do
  local h0,h1=S+(F-S)*r/L,S+(F-S)*(r+1)/L
  local m=b.rowMap[r]
  put({{X(W),h1,z+r+1},{X(W),h0,z+r},{X(W),0,z+r},{X(W),0,z+r+1}},{at(b0,m+1),at(b0,m),at(b1,m),at(b1,m+1)},east and .74 or .7)
 end
 for k=0,W-1 do
  local p=cols[east and k or 15-k]
  if p.f then put({{X(k),F,z+L},{X(k+1),F,z+L},{X(k+1),0,z+L},{X(k),0,z+L}},{at(k,p.f),at(k+1,p.f),at(k+1,p.l+1),at(k,p.l+1)},1) end
 end
 local f=cols[east and 0 or 15];local v=f.f or b.rowMap[0]
 put({{X(0),.01,z},{X(0),F,z+L},{X(0),0,z+L},{X(0),0,z}},{at(b0,v),at(b0+1,v),at(b0+1,v),at(b0,v)},.8)
 put({{X(W),S,z},{X(0),.01,z},{X(0),0,z},{X(W),0,z}},{at(b1,0),at(b0,0),at(b0,1),at(b1,1)},.62)
 return true
end
-- The corner where a south ledge turns into a side ledge: both ramps meet, the higher one wins on the outside of the
-- bend and the lower one on the inside. u runs from the jump side of the side ledge to its foot.
local function cornerLedge(c,emit,uv,uvFor,cells)
 local function at(dx,dy)
  local n=cells[(c.cx+dx)..':'..(c.cy+dy)]
  return n and n.pair==c.pair and n.shape and n.shape.kind=='ledge' and n.base==c.base and not (n.floor and n.floor.ledgeLow) and n
 end
 local side,south,west,inner
 for _,s in ipairs({{0x39,1},{0x38,-1}})do
  local up,down,near,far=at(0,-1),at(0,1),at(s[2],0),at(-s[2],0)
  if up and up.behavior==s[1] and near and near.behavior==0x3B then side,south,west=up,near,s[2]==1
  elseif down and down.behavior==s[1] and far and far.behavior==0x3B then side,south,west,inner=down,far,s[2]==1,true end
 end
 local b=side and sideProfile(c.ts,side.mid);local cols=b and profile(c.ts,south.mid);if not cols then return false end
 local p;for x=0,15 do if cols[x].f then p=cols[x];break end end
 local a,zf=west and b.x0 or 16-b.x1,p.l+1
 local band=west and b.x1 or 16-b.x0
 local lip,grass=math.max(1.5,M.LEDGE_H*zf/16),math.min(p.tf or p.f,6)
 local x,z=c.cx*16,c.cy*16
 local function X(u)return x+(west and u or 16-u)end
 local function h(u,v)
  local s,e=lip*v/zf,M.SIDE_H*(16-u)/(16-a)
  if inner then return v>zf and e or math.min(s,e) end
  return math.max(s,e)
 end
 local function cuts(...)
  local t={};for i=0,16,2 do t[#t+1]=i end
  for _,m in ipairs({...})do if m%2~=0 then t[#t+1]=m end end
  table.sort(t);return t
 end
 local half=zf/2
 local us,vs=cuts(a),cuts(zf,half)
 local function strip(u0,u1)if west then return u0,u1 end;return 16-u1,16-u0 end
 for i=1,#us-1 do for j=1,#vs-1 do
  local u0,u1,v0,v1=us[i],us[i+1],vs[j],vs[j+1]
  local l,r=strip(u0,u1);local hl,hr=west and u0 or u1,west and u1 or u0
  local up
  if inner then up=v1<=zf or u0>=a else up=v1<=zf and u0>=a end
  local rock=not inner and u1<=band
  local t0,t1=v0,v1;if up and not rock and v1<=zf then local o=v0>=half and half or 0;t0,t1=(v0-o)*grass/half,(v1-o)*grass/half end
  local function y(u,v)return up and math.max(.01,h(u,v)) or .01 end
  emit({{x+l,y(hl,v0),z+v0},{x+r,y(hr,v0),z+v0},{x+r,y(hr,v1),z+v1},{x+l,y(hl,v1),z+v1}},sub(uv,l,t0,r,t1),1)
 end end
 local suv,fuv=uvFor(c.ts,side.mid) or uv,uvFor(c.ts,south.mid) or uv
 for r=inner and zf or 0,inner and 15 or zf-1 do
  local cs=sub(suv,b.x0,b.rowMap[r],b.x1,b.rowMap[r]+1)
  local q={{cs[1][1],cs[1][2]},{cs[1][1],cs[4][2]},{cs[2][1],cs[3][2]},{cs[2][1],cs[2][2]}}
  local y0,y1,xx=h(a,r),h(a,r+1),X(a)
  if west then emit({{xx,y0,z+r},{xx,y1,z+r+1},{xx,0,z+r+1},{xx,0,z+r}},q,.7)
  else emit({{xx,y1,z+r+1},{xx,y0,z+r},{xx,0,z+r},{xx,0,z+r+1}},{q[2],q[1],q[4],q[3]},.74) end
 end
 local f0,f1=inner and 0 or a,inner and a or 16
 if f1>f0 then
  local l,r=strip(f0,f1);local hl,hr=west and f0 or f1,west and f1 or f0
  emit({{x+l,h(hl,zf),z+zf},{x+r,h(hr,zf),z+zf},{x+r,0,z+zf},{x+l,0,z+zf}},sub(fuv,l,p.f,r,p.l+1),1)
 end
 return true
end
function M.ledge(c,emit,uv,uvFor,cells)
 if cells and c.base and not (c.floor and c.floor.ledgeLow) and cornerLedge(c,emit,uv,uvFor,cells) then return true end
 if turnLedge(c,emit,uv) then return true end
 if c.shape and c.shape.side then
  if not sideLedge(c,emit,uv) then local x,z=c.cx*16,c.cy*16;emit({{x,.01,z},{x+16,.01,z},{x+16,.01,z+16},{x,.01,z+16}},uv,1) end
  return true
 end
 local cols=profile(c.ts,c.mid);if not cols then return false end
 local x,z=c.cx*16,c.cy*16
 local E=M.LEDGE_EXTRA
 local strips={}
 for cx=0,15 do
  local p=cols[cx]
  local key=p.none and 'none' or (p.f..':'..p.l..':'..(p.tf or p.f))
  local last=strips[#strips]
  if last and last.key==key then last.x1=cx+1 else strips[#strips+1]={key=key,x0=cx,x1=cx+1,p=p} end
 end
 local function band(x0,x1,zz,y0,y1,r0,r1,shade,flip)
  local q=sub(uv,x0,r0,x1,r1)
  if flip then emit({{x+x1,y1,zz},{x+x0,y1,zz},{x+x0,y0,zz},{x+x1,y0,zz}},q,shade)
  else emit({{x+x0,y1,zz},{x+x1,y1,zz},{x+x1,y0,zz},{x+x0,y0,zz}},q,shade) end
 end
 for _,st in ipairs(strips)do
  local p=st.p
  if p.none then
   emit({{x+st.x0,.01,z},{x+st.x1,.01,z},{x+st.x1,.01,z+16},{x+st.x0,.01,z+16}},sub(uv,st.x0,0,st.x1,16),1)
  else
   local rows=p.l-p.f+1
   local H=rows+E
   local zf=z+p.l+1 -- front of the wall
   local zb=zf-math.max(p.f,1) -- back of the top
   local dropF=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
   local gy=(dropF and dropF>.5) and .01-dropF or .01
   if p.l<15 then emit({{x+st.x0,gy,zf},{x+st.x1,gy,zf},{x+st.x1,gy,z+16},{x+st.x0,gy,z+16}},sub(uv,st.x0,p.l+1,st.x1,16),1) end
   local rep=p.f+1
   if rep>p.l then rep=p.l end
   local drop=c.floor and c.floor.ledgeLow and c.base and c.base-c.floor.ledgeLow
   local r0=math.min(p.f+2,p.l)
   local wedge
   if drop and drop>.5 then
    H=0
    local lip=r0-p.f
    if drop>=lip+3 and p.l-r0>=2 then
     band(st.x0,st.x1,zf,-lip,0,math.min(r0+1,p.l-lip+1),math.min(r0+1,p.l-lip+1)+lip,1,false)
     band(st.x0,st.x1,zf,-drop,-drop+1,p.l,p.l+1,.9,false)
     local y=-lip
     while y>-drop+1.01 do
      local h=math.min(p.l-r0,y-(-drop+1))
      band(st.x0,st.x1,zf,y-h,y,r0,r0+h,1,false)
      y=y-h
     end
    else
     band(st.x0,st.x1,zf,-drop,0,r0,p.l+1,1,false)
    end
   else
   -- R-40: one gentle slope to the lip, a short steep face on the jump side.
   wedge=math.max(1.5,M.LEDGE_H*(p.l+1)/16)
   band(st.x0,st.x1,zf,0,wedge,p.f,p.l+1,1,false)
   end
   local tx0,tx1=st.x0,st.x1
   if c.shape and c.shape.right and tx1>8 then tx0,tx1=0,math.min(8,tx1-st.x0)
   elseif c.shape and c.shape.left and tx0<8 then tx0,tx1=math.max(8,16-(tx1-st.x0)),16 end
   if wedge then
    local zm=(z+zf)/2 -- the turf rows twice, or they stretch into streaks
    local turf=sub(uv,tx0,0,tx1,math.min(p.tf or p.f,6))
    emit({{x+st.x0,.01,z},{x+st.x1,.01,z},{x+st.x1,wedge/2,zm},{x+st.x0,wedge/2,zm}},turf,1)
    emit({{x+st.x0,wedge/2,zm},{x+st.x1,wedge/2,zm},{x+st.x1,wedge,zf},{x+st.x0,wedge,zf}},turf,1)
   elseif p.f>0 then emit({{x+st.x0,H,zb},{x+st.x1,H,zb},{x+st.x1,H,zf},{x+st.x0,H,zf}},sub(uv,tx0,0,tx1,math.min(p.tf or p.f,6)),1) end
   local cx,cy=capPixel(c,st.x0,st.x1,p)
   local cap=sub(uv,cx,cy,cx+1,cy+1)
   if wedge then
    emit({{x+st.x0,.01,z},{x+st.x0,wedge,zf},{x+st.x0,0,zf},{x+st.x0,0,z}},cap,.8)
    emit({{x+st.x1,wedge,zf},{x+st.x1,.01,z},{x+st.x1,0,z},{x+st.x1,0,zf}},cap,.9)
   else
    local yb=-drop
    local sideTex=sub(uv,0,r0,16,p.l+1)
    emit({{x+st.x0,H,z},{x+st.x0,H,zf},{x+st.x0,yb,zf},{x+st.x0,yb,z}},sideTex,.8)
    emit({{x+st.x1,H,zf},{x+st.x1,H,z},{x+st.x1,yb,z},{x+st.x1,yb,zf}},sideTex,.9)
    emit({{x+st.x1,H,z},{x+st.x0,H,z},{x+st.x0,yb,z},{x+st.x1,yb,z}},sideTex,.75)
   end
  end
 end
 return true
end
M.TUFTS=true
M.TUFT_H=2
local tuftCache=setmetatable({},{__mode='k'})
local function hsh(a,b,c)local n=math.sin(a*12.9898+b*78.233+c*37.719)*43758.5453;return n-math.floor(n)end
function tuftInfo(ts,mid,ground)
 local cache=tuftCache[ts];if not cache then cache={};tuftCache[ts]=cache end
 local k=mid..':'..tostring(ground)
 if cache[k]~=nil then return cache[k] end
 local mask=M.mask(ts,mid,ground)
 local at=ts.midToSlot[mid]
 if not mask or not at then cache[k]=false;return false end
 local ox,oy=at%ts.cols*16,math.floor(at/ts.cols)*16
 local px,green={}, {}
 for y=0,15 do for x=0,15 do
  if mask[y*16+x] then
   local r,g,b=pixel(ts,ox+x,oy+y)
   px[y*16+x]={r,g,b,.3*r+.59*g+.11*b}
   green[y*16+x]=g>r*1.05 and g>b*1.05 and g-math.min(r,b)>.22 and .3*r+.59*g+.11*b<.66
  end
 end end
 local best,bd
 for y=0,14 do for x=0,15 do
  local a,b=px[y*16+x],px[(y+1)*16+x]
  local steady=x>0 and x<15 and green[y*16+x-1] and green[y*16+x+1] and green[(y+1)*16+x-1] and green[(y+1)*16+x+1]
  if a and b and green[y*16+x] and green[(y+1)*16+x] and a[4]-b[4]>.04 and (steady or not bd or bd<0) then
   if steady then a={a[1],a[2],a[3],a[4]+1} end
   local d=a[4]-b[4];if not bd or d>bd then best,bd={x,y},d end
  end
 end end
 local any
 if not best then for y=0,15 do for x=0,15 do if green[y*16+x] and not any then any={x,y} end end end end
 local seen,flowers={}, {}
 for y=0,15 do for x=0,15 do
  local i=y*16+x
  if px[i] and not green[i] and not seen[i] then
   local stack,n,x0,y0,x1,y1={i},0,x,y,x,y;seen[i]=true
   while #stack>0 do
    local q=table.remove(stack);n=n+1
    local qx,qy=q%16,math.floor(q/16)
    x0,y0,x1,y1=math.min(x0,qx),math.min(y0,qy),math.max(x1,qx),math.max(y1,qy)
    for dy=-1,1 do for dx=-1,1 do
     local nx,ny=qx+dx,qy+dy;local j=ny*16+nx
     if nx>=0 and ny>=0 and nx<16 and ny<16 and px[j] and not green[j] and not seen[j] then seen[j]=true;stack[#stack+1]=j end
    end end
   end
   if n>=6 and x1-x0<10 and y1-y0<10 then flowers[#flowers+1]={math.max(0,x0-1),y0,math.min(16,x1+2),y1+1} end
  end
 end end
 local info={blade=best,plain=any,flowers=flowers}
 if not (best or any) then info=false end
 cache[k]=info;return info
end
local function blades(emit,uv,info,bx,bz,n,H,W,seed)
 local t
 if info.blade then t=sub(uv,info.blade[1]+.2,info.blade[2]+.1,info.blade[1]+.8,info.blade[2]+1.9)
 else t=sub(uv,info.plain[1]+.2,info.plain[2]+.2,info.plain[1]+.8,info.plain[2]+.8) end
 for i=1,n do
  local a=(i+hsh(seed,i,1))*2*math.pi/n
  local dx,dz=math.cos(a),math.sin(a)
  local lean=(i==1 and .4 or 1.4+2.2*hsh(seed,i,2))*H/8
  local h=H*(i==1 and 1.15 or .65+.45*hsh(seed,i,3))
  local w=W*(.8+.4*hsh(seed,i,4))
  local fx,fz=bx+dx*.6,bz+dz*.6
  local tx,tz=fx+dx*lean,fz+dz*lean
  emit({{tx+dz*.25,h,tz-dx*.25},{tx-dz*.25,h,tz+dx*.25},{fx-dz*w/2,.03,fz+dx*w/2},{fx+dz*w/2,.03,fz-dx*w/2}},t,.82+.18*hsh(seed,i,5),{bx,bz,.001})
 end
end
function tufts(c,emit,uv,groundUv,info)
 local x,z=c.cx*16,c.cy*16
 if c.shape.kind=='grass' then
  if (c.shape.height or 4)>=8 then return false end
  emit({{x,.025,z},{x+16,.025,z},{x+16,.025,z+16},{x,.025,z+16}},groundUv,1)
  local H=(c.shape.height or 4)*M.TUFT_H
  for k,p in ipairs({{3,3},{11,4},{7,8.5},{3,13},{12,12.5}})do
   local seed=c.cx*73+c.cy*139+k*17
   blades(emit,uv,info,x+p[1]+3*hsh(seed,1,9)-1.5,z+p[2]+3*hsh(seed,2,9)-1.5,5,H,2.6,seed)
  end
  return true
 end
 if #info.flowers==0 then return false end
 for k,p in ipairs({{4,5},{12,6},{8,12}})do
  blades(emit,uv,info,x+p[1],z+p[2],4,4.5,3.2,c.cx*31+c.cy*57+k*13)
 end
 local stem=info.blade and sub(uv,info.blade[1]+.3,info.blade[2]+1.2,info.blade[1]+.7,info.blade[2]+1.8) or sub(uv,info.plain[1]+.3,info.plain[2]+.3,info.plain[1]+.7,info.plain[2]+.7)
 for k,f in ipairs(info.flowers)do
  local w,d=f[3]-f[1],f[4]-f[2]
  local xc,zc=x+(f[1]+f[3])/2,z+(f[2]+f[4])/2
  local hs=5+2.5*hsh(c.cx,c.cy,k)
  local t=sub(uv,f[1],f[2],f[3],f[4])
  local an={xc,zc,.001}
  emit({{xc-.5,hs,zc},{xc+.5,hs,zc},{xc+.5,.03,zc},{xc-.5,.03,zc}},stem,.8,an)
  emit({{xc,hs,zc-.5},{xc,hs,zc+.5},{xc,.03,zc+.5},{xc,.03,zc-.5}},stem,.7,an)
  emit({{xc-w/2,hs+1.5,zc-d/2},{xc+w/2,hs+1.5,zc-d/2},{xc+w/2,hs-.5,zc+d/2},{xc-w/2,hs-.5,zc+d/2}},t,1,an)
  emit({{xc-w/2,hs+d/2,zc},{xc+w/2,hs+d/2,zc},{xc+w/2,hs-d/2,zc},{xc-w/2,hs-d/2,zc}},t,.95,an)
  emit({{xc,hs+d/2,zc-w/2},{xc,hs+d/2,zc+w/2},{xc,hs-d/2,zc+w/2},{xc,hs-d/2,zc-w/2}},t,.88,an)
 end
 return true
end
function M.append(c,emit,uvFor,cells,emitLeaf)
 local s,x,z=c.shape,c.cx*16,c.cy*16
 local uv=assert(uvFor(c.ts,c.mid))
 local function box(x0,y0,z0,x1,y1,z1,tex,frontTex)
  emit({{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},tex,1)
  emit({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},frontTex or tex,frontTex and 1 or .85)
  emit({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},tex,.72)
  emit({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},tex,.78)
  emit({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},tex,.9)
 end
 if s.kind=='feeder' then
  local dark,metal,lip,pale=sub(uv,5,5,6,6),sub(uv,2,12,3,13),sub(uv,5,10,6,11),sub(uv,4,1,5,2)
  -- Four feet, a dark sole, and the original front panel.
  for _,dx in ipairs({1,11})do for _,dz in ipairs({3,10})do
   box(x+dx,0,z+dz,x+dx+4,1,z+dz+3,dark)
   box(x+dx,1,z+dz,x+dx+4,6,z+dz+3,metal,lip)
  end end
  box(x,6,z+2,x+16,7,z+14,dark)
  box(x,7,z+2,x+16,13,z+14,metal,sub(uv,0,10,16,16))
  -- The white rim surrounds a recessed 8 by 5 tray.
  box(x+4,13,z+5,x+12,13.2,z+10,dark)
  box(x,13,z+2,x+16,16,z+5,pale)
  box(x,13,z+10,x+16,16,z+14,pale,lip)
  for _,dx in ipairs({0,12})do box(x+dx,13,z+5,x+dx+4,16,z+10,pale) end
 elseif s.kind=='sign' then
  local function R(l,t,r,b)return sub(uv,l,t,r,b)end
  local function sbox(x0,y0,z0,x1,y1,z1,front,back,side,top)
   emit({{x0,y1,z1},{x1,y1,z1},{x1,y0,z1},{x0,y0,z1}},front,1) -- south: the drawing
   emit({{x1,y1,z0},{x0,y1,z0},{x0,y0,z0},{x1,y0,z0}},back or front,.72) -- north: same art
   emit({{x0,y1,z0},{x0,y1,z1},{x0,y0,z1},{x0,y0,z0}},side,.78)
   emit({{x1,y1,z1},{x1,y1,z0},{x1,y0,z0},{x1,y0,z1}},side,.9)
   if top then emit({{x0,y1,z0},{x1,y1,z0},{x1,y1,z1},{x0,y1,z1}},top,1) end
  end
  local function stack(x0,x1,z0,z1,y,l,t,r,b,times,side,top)
   for i=0,times-1 do
    local y0=y+i*(b-t+1);local y1=y0+(b-t+1)
    sbox(x0,y0,z0,x1,y1,z1,R(l,t,r,b+1),nil,side,i==times-1 and top or nil)
   end
   return y+times*(b-t+1)
  end
  local mid=c.mid
  local n=M.SIGN_POST_REPEAT
  if s.woodSign then
   local y=stack(x+3,x+12,z+5.5,z+10.5,0,3,13,12,15,1,R(4,14,5,15))
   y=stack(x+6,x+9,z+6.5,z+9.5,y,6,11,9,12,n,R(6,11,7,12))
   sbox(x+0,y,z+6,x+15,y+10,z+10,R(0,1,15,11),nil,R(0,5,1,6),R(2,2,3,3))
  elseif mid==0x131 or s.gymSign then
   local y=stack(x+3,x+14,z+5.5,z+10.5,0,3,12,14,15,1,R(5,13,6,14))
   y=stack(x+5,x+12,z+6,z+10,y,5,11,12,11,n*2,R(6,11,7,12))
   sbox(x+1,y,z+6,x+16,y+11,z+10,R(1,0,16,11),nil,R(1,4,2,5),R(3,0,4,1))
   -- The seven rows above the seam narrow by one pixel on each of the last two rows.
   local cap=mid==0x131 and c.primary=='general' and uvFor(c.ts,0x130)
   if cap then
    local rim=R(1,4,2,5)
    sbox(x+1,y+11,z+6,x+16,y+16,z+10,sub(cap,1,11,16,16),nil,rim,rim)
    sbox(x+2,y+16,z+6,x+15,y+17,z+10,sub(cap,2,10,15,11),nil,rim,rim)
    sbox(x+3,y+17,z+6,x+14,y+18,z+10,sub(cap,3,9,14,10),nil,rim,rim)
   end
  else
   sbox(x+0,0,z+6,x+16,15,z+10,R(0,0,16,15),nil,R(15,6,16,7),R(1,1,2,2))
  end
 elseif s.kind=='fence' then
  local vertical=s.axis and not s.turn
  local post=uvFor(c.ts,s.material or (s.wood and 0xE6 or 0xE7)) or uv
  local face,cap=sub(post,3,6,6,14),sub(post,3,3,6,6)
  local rail=sub(post,3,9,5,11)
  local function stake(px,pz)
   box(px-1.4,0,pz-1.4,px+1.4,10,pz+1.4,face)
   box(px-1.5,10,pz-1.5,px+1.5,10.6,pz+1.5,cap)
  end
  if vertical then
   for _,dz in ipairs(s.stop and {8} or {4,12})do stake(x+s.axis,z+dz)end
   for _,h in ipairs({3,7})do box(x+s.axis-.6,h,z,x+s.axis+.6,h+1,z+(s.stop and 8 or 16),rail)end
  else
   for _,dx in ipairs({4,12})do stake(x+dx,z+8)end
   for _,h in ipairs({3,7})do
    box(x,h,z+7.4,x+16,h+1,z+8.6,rail)
    if s.turn then box(x+s.axis-.6,h,z+(s.turn=='north' and 0 or 8),x+s.axis+.6,h+1,z+(s.turn=='north' and 8 or 16),rail)end
   end
  end
 elseif s.kind=='ledge' then
  if not M.ledge(c,emit,uv,uvFor,cells) then
  emit({{x,.01,z},{x+16,.01,z},{x+16,.01,z+6},{x,.01,z+6}},sub(uv,0,0,16,4),1)
  local RIDGE=5
  local function height(u,v)
   local endScale=(s.left and math.min(1,u/5) or s.right and math.min(1,(16-u)/5) or 1)
   return RIDGE*math.sin(math.min(1,math.max(0,(v-6)/10))*math.pi*.5)*endScale
  end
  for ix=0,3 do for iz=0,3 do
   local a,b=ix*4,(ix+1)*4;local p,q=6+iz*2.5,6+(iz+1)*2.5
   emit({{x+a,height(a,p),z+p},{x+b,height(b,p),z+p},{x+b,height(b,q),z+q},{x+a,height(a,q),z+q}},sub(uv,a,4+(p-6)*.6,b,4+(q-6)*.6),1)
  end end
  for ix=0,3 do local a,b=ix*4,(ix+1)*4
   emit({{x+a,height(a,16),z+16},{x+b,height(b,16),z+16},{x+b,0,z+16},{x+a,0,z+16}},sub(uv,a,10,b,16),.85)
  end
  for _,u in ipairs({0,16})do
   emit({{x+u,0,z+6},{x+u,height(u,16),z+16},{x+u,0,z+16},{x+u,0,z+6}},sub(uv,2,10,5,16),.8)
  end
  end
 elseif s.kind=='awning' then
  local h=s.height or 12
  local a=c.awn
  if a then
   -- Each corner tile includes eight pixels of paving. The last three rows are post art.
   local left,right=a.x0+8,a.x1-8
   local l,r=math.max(x,left),math.min(x+16,right)
   local back=z==a.z0
   local near,far=back and z or z+4,back and z+20 or z+24
   local high,low=h+20*M.RISE,h
   local y0,y1=back and low or high,back and high or low
   local u,v=l-x,r-x
   emit({{l,y0,near},{r,y0,near},{r,y1,far},{l,y1,far}},sub(uv,u,back and 1 or 0,v,back and 16 or 9),1)
   local edge=back and near or far
   emit({{l,h,edge},{r,h,edge},{r,h-3,edge},{l,h-3,edge}},sub(uv,u,back and 1 or 9,v,back and 4 or 13),back and .72 or .88)
   if l==left or r==right then
    local side=l==left and l or r
    local t=sub(uv,l==left and 8 or 7,1,l==left and 9 or 8,2)
    emit({{side,y0,near},{side,y1,far},{side,h-3,far},{side,h-3,near}},t,.78)
    local px=l==left and left+1 or right-4
    local pz=back and near+1 or far-4
    local pole=uvFor(c.ts,0x23D)
    box(px,0,pz,px+3,h+M.RISE,pz+3,pole and sub(pole,9,0,12,12) or t)
   end
  else
   emit({{x,h,z},{x+16,h,z},{x+16,h,z+16},{x,h,z+16}},uv,1)
   emit({{x,h,z+16},{x+16,h,z+16},{x+16,h-3,z+16},{x,h-3,z+16}},sub(uv,0,13,16,16),.82)
   emit({{x+16,h,z},{x,h,z},{x,h-3,z},{x+16,h-3,z}},sub(uv,0,0,16,3),.7)
  end
 elseif s.kind=='flowers' or s.kind=='grass' or s.kind=='shrub' then
  M.plant(c,emit,uv,uvFor,cells,emitLeaf)
 end
end
-- Never ship or read private imported pixels.
local function maskedTile(ts,mid,ground)
 local mask,at=M.mask(ts,mid,ground),ts.midToSlot[mid]
 if not (mask and at)then return end
 local ox,oy=at%ts.cols*16,math.floor(at/ts.cols)*16
 local tile=love.image.newImageData(16,16)
 for y=0,15 do for x=0,15 do
  local r,g,b,a=pixel(ts,ox+x,oy+y)
  tile:setPixel(x,y,r,g,b,mask[y*16+x]and a or 0)
 end end
 return tile,ox,oy
end
-- The banks of the engine's tile animation that move a plant: {bank, its plants, [frame] = their tiles of before}.
local function movingPlants(pair,masks)
 local entry,list=require('src.core.game3.tileset_anim')._pairs[pair],{}
 for _,bank in ipairs(entry and entry.banks or {})do if bank then
  local mids={}
  for _,row in ipairs({bank.row.mids or {},bank.row.overMids or {}})do for _,mid in ipairs(row)do
   if masks[mid]then mids[#mids+1]=mid end
  end end
  if #mids>0 then list[#list+1]={bank=bank,mids=mids,frame=bank.frame,made={}}end
 end end
 return list
end
-- The tileset with only the plants of its plant tiles. The engine pastes each step of the flowers into the pixels of the
-- tileset; the same tiles follow here, in the same picture.
function M.image(ts)
 local own=images[ts.pair]
 if not (own and own.ts==ts)then
  if not ts.imageData then return end
  if own then own.image:release()end
  local masks={}
  for k,v in pairs(plants)do masks[k]=v end
  for mid,ground in pairs(registered[ts.pair] or {})do masks[mid]=ground end
  local data=ts.imageData:clone()
  for mid,ground in pairs(masks)do
   local tile,x,y=maskedTile(ts,mid,ground)
   if tile then data:paste(tile,x,y,0,0,16,16);tile:release()end
  end
  local img=love.graphics.newImage(data);img:setFilter('nearest','nearest');data:release()
  own={ts=ts,image=img,masks=masks,moving=movingPlants(ts.pair,masks)};images[ts.pair]=own
  return img
 end
 for _,m in ipairs(own.moving)do
  local frame=m.bank.frame
  if frame and frame~=m.frame then
   m.frame=frame
   local tiles=m.made[frame]
   if not tiles then
    tiles={};m.made[frame]=tiles
    for _,mid in ipairs(m.mids)do
     local tile,x,y=maskedTile(ts,mid,own.masks[mid])
     if tile then tiles[#tiles+1]={tile,x,y}end
    end
   end
   for _,t in ipairs(tiles)do own.image:replacePixels(t[1],1,1,t[2],t[3])end
  end
 end
 return own.image
end
function M.release()
 for _,p in pairs(images)do p.image:release()end;images={}
end
return M
