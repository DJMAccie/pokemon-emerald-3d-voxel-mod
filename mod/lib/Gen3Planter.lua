-- Flower planters
local M={}

local beds={
 general__battle_frontier_outside_west={0x208,0x209,0x20A,0x210,0x211,0x212,0x218,0x219,0x21A},
 general__battle_frontier_outside_east={0x2C8,0x2CB,0x2F7,0x2D0,0x2CC,0x2FF,0x2C9,0x2CD,0x307}}
local function bed(c)
 local ids=beds[c.pair]
 if ids then for i,id in ipairs(ids)do if id==c.mid then return i end end end
end
M.RIM_H=5 -- the kerb
local info=setmetatable({},{__mode='k'})

local function planterMid(c)
 if c.shape and c.shape.smallPlanter then return true end
 return bed(c)~=nil
end
M.owns=function(c)return planterMid(c)end

local function group(c,cells)
 local t=info[cells];if not t then t={};info[cells]=t end
 local key=c.cx..':'..c.cy
 if t[key] then return t[key] end
 local g={cells={},minx=c.cx,maxx=c.cx,miny=c.cy,maxy=c.cy}
 local todo={c}
 local seen={[key]=true}
 while #todo>0 do
  local n=table.remove(todo)
  g.cells[#g.cells+1]=n
  if n.cx<g.minx then g.minx=n.cx end
  if n.cx>g.maxx then g.maxx=n.cx end
  if n.cy<g.miny then g.miny=n.cy end
  if n.cy>g.maxy then g.maxy=n.cy end
  for dy=-1,1 do for dx=-1,1 do
   local k=(n.cx+dx)..':'..(n.cy+dy)
   local m=cells[k]
   if not seen[k] and m and m.ts==c.ts and planterMid(m) then seen[k]=true;todo[#todo+1]=m end
  end end
 end
 for _,n in ipairs(g.cells) do t[n.cx..':'..n.cy]=g end
 return g
end

local classMemo=setmetatable({},{__mode='k'})
function M.newBuild()classMemo=setmetatable({},{__mode='k'})end
local function classed(ts,kind,mid,classify)
 local t=classMemo[ts];if not t then t={};classMemo[ts]=t end
 local k=kind..mid
 local e=t[k]
 if not e then e={};for i=0,255 do e[i]=classify(i%16,math.floor(i/16)) or false end;t[k]=e end
 return e
end
local sampleRaw
local function sample(c,cells,g,x,y)
 local cx,cy=g.minx+math.floor(x/16),g.miny+math.floor(y/16)
 local n=cells[cx..':'..cy]
 if not n or n.ts~=c.ts or not planterMid(n) then return nil end
 local lx,ly=x%16,y%16
 local e=classed(c.ts,'p',n.mid,function(px,py)return sampleRaw(c.ts,n,px,py)end)[ly*16+lx]
 if not e then return nil end
 return {cell=n,h=e[1],over=e[2],lx=lx,ly=ly}
end
sampleRaw=function(ts,n,lx,ly)
 local slot=ts.midToSlot[n.mid];if not slot then return nil end
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local orr,og,ob,oa=0,0,0,0
 if ts.overImageData then orr,og,ob,oa=ts.overImageData:getPixel(ox+lx,oy+ly) end
 local mr,mg,mb,ma=ts.imageData:getPixel(ox+lx,oy+ly)
 local over=oa>.5
 local opaque=over or ma>.5
 if not opaque then return nil end
 local r,gg,b=mr,mg,mb
 if over then r,gg,b=orr,og,ob end
 local green=gg>r*1.1 and gg>b*1.05
 if n.shape and n.shape.smallPlanter then
  -- Two half tiles. 005 ends in a white curb, 006 starts with it, 007 has two pots.
  if (n.mid==0x005 and ly>=8) or (n.mid==0x006 and ly<8) then return {3,over} end
  if lx==0 or lx==15 or ly%8==7 then return nil end
  if green then return {gg>.68 and 9 or 7,over} end
  return {M.RIM_H,over}
 end
 local i=bed(n)
 local dx=i%3==1 and lx or i%3==0 and 15-lx or 16
 local dy=i<=3 and ly or i>=7 and 15-ly or 16
 if dx+dy<9 then return nil end
 if dx<8 or dy<(i>=7 and 12 or 8) then return {7,over} end
 if green then return {7,over} end
 return {r>.8 and 10 or 8,over}
end

function M.append(c,emit,emitOver,uvFor,cells)
 if c.shape and c.shape.woodPlanter then
  local uv=uvFor(c.ts,c.mid);if not uv then return true end
  local function sub(l,t,r,b)
   local function p(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
   return {p(l,t),p(r,t),p(r,b),p(l,b)}
  end
  local wx,wz=c.cx*16,c.cy*16
  -- 2B4 over 2BC is one box two cells long: its bed runs on over both, the drawn front is at the south end.
  local head,tail=c.mid==0x2B4,c.mid==0x2BC
  local z0,z1,H=wz+(tail and 0 or 1),wz+(head and 16 or 15),8
  local rows=head and 16 or 9
  local step=(z1-z0)/rows
  -- Top flowerbed mapped across the wooden trough depth, with petals raised one pixel.
  emit({{wx,H,z0},{wx+16,H,z0},{wx+16,H,z1},{wx,H,z1}},sub(0,0,16,rows),1)
  local slot=c.ts.midToSlot[c.mid]
  if slot and c.ts.imageData then
   local ox,oy=slot%c.ts.cols*16,math.floor(slot/c.ts.cols)*16
   for ly=tail and 0 or 1,head and 15 or 7 do
    local pz0,pz1=z0+ly*step,z0+(ly+1)*step
    for lx=1,14 do
     local r,gg,b,a=c.ts.imageData:getPixel(ox+lx,oy+ly)
     if a>.5 and ((gg>r*1.1 and gg>b*1.05 and gg>.55) or (r>gg*1.3 and r>.6)) then
      local t=sub(lx,ly,lx+1,ly+1)
      local x0,x1=wx+lx,wx+lx+1
      emit({{x0,H+1,pz0},{x1,H+1,pz0},{x1,H+1,pz1},{x0,H+1,pz1}},t,1)
      emit({{x0,H+1,pz1},{x1,H+1,pz1},{x1,H,pz1},{x0,H,pz1}},t,.62)
      emit({{x1,H+1,pz0},{x0,H+1,pz0},{x0,H,pz0},{x1,H,pz0}},t,.55)
      emit({{x0,H+1,pz0},{x0,H+1,pz1},{x0,H,pz1},{x0,H,pz0}},t,.78)
      emit({{x1,H+1,pz1},{x1,H+1,pz0},{x1,H,pz0},{x1,H,pz1}},t,.84)
     end
    end
   end
  end
  if head then uv=uvFor(c.ts,0x2BC) or uv end
  local panel=sub(0,9,16,16)
  if not head then emit({{wx,H,z1},{wx+16,H,z1},{wx+16,0,z1},{wx,0,z1}},panel,.86) end
  if not tail then emit({{wx+16,H,z0},{wx,H,z0},{wx,0,z0},{wx+16,0,z0}},panel,.62) end
  local side=sub(0,9,6,16)
  local l=cells[(c.cx-1)..':'..c.cy]
  if not (l and l.shape and l.shape.woodPlanter) then
   emit({{wx,H,z0},{wx,H,z1},{wx,0,z1},{wx,0,z0}},side,.74)
  end
  local r=cells[(c.cx+1)..':'..c.cy]
  if not (r and r.shape and r.shape.woodPlanter) then
   emit({{wx+16,H,z1},{wx+16,H,z0},{wx+16,0,z0},{wx+16,0,z1}},side,.80)
  end
  return true
 end
 local g=group(c,cells)
 local W,H=(g.maxx-g.minx+1)*16,(g.maxy-g.miny+1)*16
 local ox,oz=g.minx*16,g.miny*16
 local px=g.px
 if not px then px={};g.px=px;g.pxDone={} end
 local done=g.pxDone
 local function at(x,y)
  if x<0 or y<0 or x>=W or y>=H then return nil end
  local b=math.floor(y/16)*4096+math.floor(x/16)
  if not done[b] then
   done[b]=true
   local x0,y0=x-x%16,y-y%16
   for yy=y0,y0+15 do for xx=x0,x0+15 do px[yy*W+xx]=sample(c,cells,g,xx,yy) end end
  end
  return px[y*W+x]
 end
 local function hgt(x,y)local s=at(x,y);return s and s.h or 0 end
 local function sub(uv,l,t,r,b)
  local function p(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
  return {p(l,t),p(r,t),p(r,b),p(l,b)}
 end
 local rim
 if bed(c) then
  local id=beds[c.pair][8]
  local uv=uvFor(c.ts,id)
  local layer=sampleRaw(c.ts,{mid=id,pair=c.pair},8,13)
  rim={tex=sub(uv,8,13,9,14),out=layer[2] and emitOver or emit}
 end
 local cx0,cy0=(c.cx-g.minx)*16,(c.cy-g.miny)*16
 for y=math.max(0,cy0),math.min(H-1,cy0+15) do
  local x=math.max(0,cx0)
  while x<math.min(W,cx0+16) do
   local s=at(x,y)
   if not s or s.cell~=c then x=x+1 else
    local e=x+1
    while e<W and (e%16)~=0 do
     local t=at(e,y)
     if not t or t.cell~=c or t.h~=s.h or t.over~=s.over then break end
     e=e+1
    end
    local uv=uvFor(c.ts,s.cell.mid)
    if uv then
     local out=s.over and emitOver or emit
     local wx,wz=ox+x,oz+y
     local lx,ly=s.lx,s.ly
     out({{wx,s.h,wz},{wx+(e-x),s.h,wz},{wx+(e-x),s.h,wz+1},{wx,s.h,wz+1}},sub(uv,lx,ly,lx+(e-x),ly+1),1)
    end
    for xx=x,e-1 do
     local q=at(xx,y)
     local uvq=uvFor(c.ts,c.mid)
     if uvq then
      local out=q.over and emitOver or emit
      local wx,wz=ox+xx,oz+y
      local t=sub(uvq,q.lx,q.ly,q.lx+1,q.ly+1)
      if rim and q.h==7 then t,out=rim.tex,rim.out end
      local hn=hgt(xx,y-1)
      if hn<q.h then out({{wx+1,q.h,wz},{wx,q.h,wz},{wx,hn,wz},{wx+1,hn,wz}},t,.55) end
      hn=hgt(xx,y+1)
      if hn<q.h then out({{wx,q.h,wz+1},{wx+1,q.h,wz+1},{wx+1,hn,wz+1},{wx,hn,wz+1}},t,.62) end
      hn=hgt(xx-1,y)
      if hn<q.h then out({{wx,q.h,wz},{wx,q.h,wz+1},{wx,hn,wz+1},{wx,hn,wz}},t,.78) end
      hn=hgt(xx+1,y)
      if hn<q.h then out({{wx+1,q.h,wz+1},{wx+1,q.h,wz},{wx+1,hn,wz},{wx+1,hn,wz+1}},t,.84) end
     end
    end
    x=e
   end
  end
 end
 return true
end
return M
