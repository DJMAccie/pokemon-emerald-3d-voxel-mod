-- The yellow flowstone columns of Meteor Falls: round fluted pillars from the lower floor to the upper one,
-- standing in front of the stepped rock. The art of each drawn row wraps around the front half.
local M={}
-- foot tile -> {art half width px, art centre px from the west edge, body radius, foot radius, cells wide, the column tiles}
local SETS={
 ['general__meteor_falls']={
  [0x274]={w=2,mid=10,r=11,foot=14.5,set={[0x264]=1,[0x26C]=1,[0x274]=1}},
  [0x276]={w=2,mid=12,r=12,foot=14.5,set={[0x266]=1,[0x26E]=1,[0x276]=1}},
  [0x25C]={w=1,mid=3.5,cx=9,r=5,foot=7.5,set={[0x24C]=1,[0x254]=1,[0x25C]=1}},
 },
}
local SEG=24
function M.append(c,cells,quad,uvFor,lidMid)
 local def=SETS[c.pair] and SETS[c.pair][c.mid];if not def then return end
 local rows={}
 for n=0,11 do
  local a=cells[c.cx..':'..(c.cy-n)]
  if not a or a.pair~=c.pair or not def.set[a.mid] or (n>0 and a.mid==c.mid) then break end
  rows[#rows+1]=a
 end
 local s=cells[c.cx..':'..(c.cy+1)]
 local lo=s and s.base or (c.base or 16)-16
 if s and s.shape and s.shape.kind=='caveWall' then lo=(c.base or 0)-16 end
 local hi=lo+#rows*16
 local cx,cz=c.cx*16+(def.cx or def.w*8),c.cy*16+9
 local function radius(h)
  local r=def.r
  if h<12 then local t=1-h/12;r=r+(def.foot-def.r)*t*t end
  local d=hi-lo-h
  if d<6 then local t=1-d/6;r=r+(def.w==2 and 1.5 or 1)*t*(1-t)*4-2.5*t*t end
  return r
 end
 local function ring(k,r)
  local a=k/SEG*2*math.pi
  local flute=(k%2==0) and 1 or .93
  return cx+math.sin(a)*r*flute,cz+math.cos(a)*r*flute,math.sin(a)*flute
 end
 for n,row in ipairs(rows) do
  local uv={}
  for i=0,def.w-1 do
   local m=cells[(c.cx+i)..':'..row.cy]
   uv[i]=uvFor(c.ts,m and m.mid)
   if not uv[i] then return end
  end
  for p=0,3 do
   local h0,h1=(n-1)*16+p*4,(n-1)*16+p*4+4
   local r0,r1=radius(h0),radius(h1)
   for k=0,SEG-1 do
    local ax,az,as=ring(k,r0);local bx,bz,bs=ring(k+1,r0)
    local dx,dz=ring(k,r1);local ex,ez=ring(k+1,r1)
    local centre=def.cx or def.w*8
    local pa,pb=centre+as*def.mid,centre+bs*def.mid
    local i=math.max(0,math.min(def.w-1,math.floor((pa+pb)/32)))
    local t=uv[i]
    local function at(px,h)
     local f=math.max(.02,math.min(.98,(px-i*16)/16))
     local g=1-math.max(.01,math.min(.99,(h-(n-1)*16)/16))
     return {t[1][1]+(t[2][1]-t[1][1])*f,t[1][2]+(t[4][2]-t[1][2])*g}
    end
    local a=(k+.5)/SEG*2*math.pi
    local sh=.86+.12*math.cos(a-.6)+((k%2==0) and .03 or -.03)
    quad({{ax,lo+h0,az},{bx,lo+h0,bz},{ex,lo+h1,ez},{dx,lo+h1,dz}},{at(pa,h0),at(pb,h0),at(pb,h1),at(pa,h1)},sh)
   end
  end
 end
 local lid=uvFor(c.ts,lidMid or 0x201)
 if lid then
  local r=radius(hi-lo)
  local function at(x,z) local f,g=.5+(x-cx)/32,.5+(z-cz)/32;return {lid[1][1]+(lid[2][1]-lid[1][1])*f,lid[1][2]+(lid[4][2]-lid[1][2])*g} end
  for k=0,SEG-1,2 do
   local ax,az=ring(k,r);local bx,bz=ring(k+1,r);local dx,dz=ring(k+2,r)
   quad({{cx,hi,cz},{ax,hi,az},{bx,hi,bz},{dx,hi,dz}},{at(cx,cz),at(ax,az),at(bx,bz),at(dx,dz)},1)
  end
 end
end
return M
