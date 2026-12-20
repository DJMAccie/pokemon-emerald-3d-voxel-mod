-- Walk-under canopies
local M={}

M.HEIGHT=26
M.THICK=2 -- thickness of the slab
M.TILT=math.rad(50)
M.HEIGHT_BY={['building__trainer_hill']=7}
M.MIN_INK=40
M.GREEN=.6 -- share of those that must be foliage-green
M.HEDGE_HEIGHT=13
M.HEDGE_INK=12
M.HEDGE_RIM=3 -- outline pixels of each hedge, next to the gap, that are painted over too
M.HEDGE_JOIN=6 -- widest gap of ground, in pixels, filled between two hedges across a tile edge
M.SKIP={['general__fortree']=true,
 ['general__battle_frontier']=true,['general__battle_palace']=true}

M.ARCH={
 ['general__battle_frontier_outside_east']={[0x263]=true,[0x264]=true,[0x265]=true,[0x268]=true,[0x269]=true,[0x26C]=true,
 [0x270]=true,[0x271]=true,[0x272]=true,[0x273]=true,[0x274]=true,[0x278]=true,[0x279]=true,[0x27B]=true,[0x27C]=true}}
local info=setmetatable({},{__mode='k'})
local function origin(ts,mid)
 local slot=ts.midToSlot[mid];if not slot then return end
 return slot%ts.cols*16,math.floor(slot/ts.cols)*16
end
local function crown(ts,mid,hedge)
 local t=info[ts];if not t then t={};info[ts]=t end
 local ck=hedge and -mid-1 or mid
 if t[ck]~=nil then return t[ck] or nil end
 t[ck]=false
 if not ts.overImageData then return end
 local ox,oy=origin(ts,mid);if not ox then return end
 local set,n,green={},0,0
 for y=0,15 do for x=0,15 do
  local r,g,b,a=ts.overImageData:getPixel(ox+x,oy+y)
  if a>.5 then n=n+1;set[y*16+x]=true;if g>r*1.1 and g>b*1.05 then green=green+1 end end
 end end
 local arch=M.ARCH[ts.pair or ''] and M.ARCH[ts.pair][mid]
 if not arch and (n<(hedge and M.HEDGE_INK or M.MIN_INK) or green/n<M.GREEN) then return end
 if arch and n==0 then return end
 t[ck]=set
 return set
end

function M.applies(c)
 if c.pair=="general__mossdeep" and c.mid==0x0F6 then return false end -- grassy cliff lip, not foliage
 if c.shape and c.shape.hedge and not (c.boundary or c.object or c.objectTop or c.mass or c.civic or c.column or c.prop or c.stairs) then
  return crown(c.ts,c.mid,true)~=nil
 end
 if c.collision~=0 or c.boundary or c.object or c.objectTop or c.treeOwned or c.mass or c.civic or c.column or c.prop or c.stairs then return false end
 if M.SKIP[c.pair] then return false end
 local s=c.shape
 if not s or s.kind=='tree' or s.kind=='cliff' or s.kind=='water' or s.groundMid then return false end
 return crown(c.ts,c.mid)~=nil
end

-- Each strip folds its own over-layer art around the blocked row of feet.
function M.appendArch(c,emit,uvFor)
 local id=c.mid
 local X,Z=c.cx*16,c.cy*16+8
 local function strip(mid,l,r,section,left,right)
  local uv=uvFor(c.ts,mid);if not uv then return end
  local function tex(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
  local function at(x,p)return {X+x,p[2],Z+p[1]}end
  for i=2,#section do
   local a,b=section[i-1],section[i]
   emit({at(l,a),at(r,a),at(r,b),at(l,b)},{tex(l,a[3]),tex(r,a[3]),tex(r,b[3]),tex(l,b[3])},b[4] or 1)
   if a[2]~=b[2] then
    local function endcap(x,u,v,shade)
     local d,e={0,a[2]},{0,b[2]}
     emit({at(x,d),at(x,a),at(x,b),at(x,e)},{tex(u,a[3]),tex(v,a[3]),tex(v,b[3]),tex(u,b[3])},shade)
    end
    if left then endcap(l,l+.5,l+2,.75) end
    if right then endcap(r,r-.5,r-2,.82) end
   end
  end
 end
 local function box(mid,l,r,top,bottom,d,t,b,ends)
  strip(mid,l,r,{{-d,top,t},{d,top,t+.5},{d,bottom,b,.94},{-d,bottom,b-.5,.56},{-d,top,t,.73}},ends,ends)
 end
 if id==0x268 or id==0x269 or id==0x26C then
  Z=Z+64
  local left,right=id==0x268,id==0x26C
  local eave=left and 0x270 or right and 0x274 or 0x272
  -- Two courses on each pitch, a capped ridge and a closed soffit.
  for _,s in ipairs({-1,1})do
   strip(id,0,16,{{0,74,0},{s*3,74,3},{s*4,71,4},{s*10,66,8},{s*11,64,12},{s*14,62,16}},left,right)
   strip(eave,0,16,{{s*14,62,0},{s*22,55,8},{s*22,51,12,.84},{0,51,11,.55}},left,right)
  end
 elseif id>=0x270 and id<=0x274 then
  Z=Z+48
  box(id,0,16,51,47,5,12,16,id==0x270 or id==0x274)
 elseif id>=0x263 and id<=0x265 then
  Z=Z+32
  box(id,0,16,47,39,4,0,8,false)
 elseif id==0x27B or id==0x27C then
  Z=Z+32
  local l=id==0x27B and 0 or 8
  local p=8-l
  local shaft=id==0x27B and 0x278 or 0x279
  box(id,p,p+8,47,39,4,0,8,false)
  box(id,p,p+8,39,7,3,8,16,false)
  box(id,p,p+8,7,3,4,4,8,false)
  box(id,l,l+8,51,39,6,0,8,true)
  box(shaft,l,l+8,39,7,6,0,16,true)
  box(id,l,l+8,7,3,7,4,8,true)
  box(shaft,l,l+8,3,0,6,13,16,true)
 end
 return true
end

function M.append(c,emit,uvFor,cells)
 if M.ARCH[c.pair or ''] and M.ARCH[c.pair][c.mid] then return M.appendArch(c,emit,uvFor,cells) end
 local hedge=c.shape and c.shape.hedge
 local set=crown(c.ts,c.mid,hedge);if not set then return false end
 local uv=uvFor(c.ts,c.mid);if not uv then return false end
 local x0,z0=c.cx*16,c.cy*16
 local H,T=M.HEIGHT,M.THICK
 if M.HEIGHT_BY[c.pair or ''] then H=M.HEIGHT_BY[c.pair] end
 if hedge then H,T=0,M.HEDGE_HEIGHT end
 local function sub(l,t,r,b)
  local function p(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
  return {p(l,t),p(r,t),p(r,b),p(l,b)}
 end
 local nb={}
 local function neighbour(dx,dy)
  local k=dx..':'..dy
  if nb[k]==nil then
   nb[k]=false
   local n=cells and cells[(c.cx+dx)..':'..(c.cy+dy)]
   if n and n.pair==c.pair and M.applies(n) then nb[k]=crown(n.ts,n.mid,n.shape and n.shape.hedge) or false end
  end
  return nb[k]
 end
 local function has(x,y)
  if x>=0 and y>=0 and x<16 and y<16 then return set[y*16+x] end
  local dx=x<0 and -1 or x>15 and 1 or 0
  local dy=y<0 and -1 or y>15 and 1 or 0
  local ns=neighbour(dx,dy)
  return ns and ns[((y+16)%16)*16+((x+16)%16)]
 end
 local zs=hedge and 0 or (H+T/2)*math.tan(M.TILT)
 -- two hedges a few pixels apart across a tile edge become one wall: the ground and rim between them is
 -- drawn with the hedge's own leaf green
 local fill={}
 if hedge then
  local function run(m,y,fromRight)
   for q=0,15 do if m[y*16+(fromRight and 15-q or q)] then return q end end
   return 16
  end
  for _,side in ipairs({{-1,false},{1,true}})do
   local ns=neighbour(side[1],0)
   if ns then for y=0,15 do
    local own,theirs=run(set,y,side[2]),run(ns,y,not side[2])
    if own<16 and theirs<16 and own+theirs<=M.HEDGE_JOIN then
     local dir,first=side[2] and -1 or 1,side[2] and 15-own or own
     local best,lum=first,-1
     for k=0,M.HEDGE_RIM+5 do
      local sx=first+dir*k
      if sx>=0 and sx<=15 and set[y*16+sx] then
       local r,g,b=c.ts.overImageData:getPixel((c.ts.midToSlot[c.mid]%c.ts.cols)*16+sx,math.floor(c.ts.midToSlot[c.mid]/c.ts.cols)*16+y)
       if r+g+b>lum then lum,best=r+g+b,sx end
      end
     end
     for q=0,math.min(15,own+M.HEDGE_RIM) do fill[y*16+(side[2] and 15-q or q)]=best end
    end
   end end
  end
  local plain=has
  has=function(x,y)return plain(x,y) or (x>=0 and x<16 and y>=0 and y<16 and fill[y*16+x]~=nil) end
 end
 local function S(i,y)return fill[y*16+i] or i end
 for y=0,15 do
  local x=0
  while x<16 do
   if has(x,y) then
    local e=x+1
    if fill[y*16+x] then
     local sx=fill[y*16+x]
     emit({{x0+x,H+T,z0+y+zs},{x0+e,H+T,z0+y+zs},{x0+e,H+T,z0+y+1+zs},{x0+x,H+T,z0+y+1+zs}},sub(sx,y,sx+1,y+1),1)
    else
     while e<16 and has(e,y) and not fill[y*16+e] do e=e+1 end
     emit({{x0+x,H+T,z0+y+zs},{x0+e,H+T,z0+y+zs},{x0+e,H+T,z0+y+1+zs},{x0+x,H+T,z0+y+1+zs}},sub(x,y,e,y+1),1)
    end
    if not hedge then emit({{x0+x,H,z0+y+1+zs},{x0+e,H,z0+y+1+zs},{x0+e,H,z0+y+zs},{x0+x,H,z0+y+zs}},sub(x,y,e,y+1),.58) end
    for i=x,e-1 do
     if not has(i,y-1) then emit({{x0+i+1,H+T,z0+y+zs},{x0+i,H+T,z0+y+zs},{x0+i,H,z0+y+zs},{x0+i+1,H,z0+y+zs}},sub(S(i,y),y,S(i,y)+1,y+1),.55) end
     if not has(i,y+1) then emit({{x0+i,H+T,z0+y+1+zs},{x0+i+1,H+T,z0+y+1+zs},{x0+i+1,H,z0+y+1+zs},{x0+i,H,z0+y+1+zs}},sub(S(i,y),y,S(i,y)+1,y+1),.62) end
    end
    if not has(x-1,y) and not (x==0 and fill[y*16]) then emit({{x0+x,H+T,z0+y+zs},{x0+x,H+T,z0+y+1+zs},{x0+x,H,z0+y+1+zs},{x0+x,H,z0+y+zs}},sub(x,y,x+1,y+1),.78) end
    if not has(e,y) and not (e==16 and fill[y*16+15]) then emit({{x0+e,H+T,z0+y+1+zs},{x0+e,H+T,z0+y+zs},{x0+e,H,z0+y+zs},{x0+e,H,z0+y+1+zs}},sub(e-1,y,e,y+1),.84) end
    x=e
   else x=x+1 end
  end
 end
 return true
end
return M
