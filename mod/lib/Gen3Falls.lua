-- Waterfalls: the drawn rows of a fall stand up as one sheet, lip on top, foam at the foot.
-- The sheet curves out over the lip and hangs a little in front of the rock.
local M={}
local OUT=5 -- px the sheet hangs in front of the edge
local LIP=8 -- px below the top where the curve ends
function M.is(c) return c and c.shape and c.shape.kind=='water' and (c.behavior==0x13 or c.behavior==0x113) or false end
-- The end pieces of the top row carry a corner of the rock bank: on the lip that corner was a loose brown point.
local LIP_END={[0xBB]=0xB3,[0xBC]=0xB3}
local function north(c,cells,n) return cells[c.cx..':'..(c.cy-n)] end
-- The drawn rows of this fall, foot first.
local function rows(c,cells)
 local t,n={},0
 while n<24 do
  local u=north(c,cells,n)
  if not M.is(u) or u.pair~=c.pair or u.base~=c.base then break end
  n=n+1;t[n]=u.mid
 end
 return t
end
-- Seen from above a fall is just the river that runs to the edge.
function M.topMid(c) return M.is(c) and 0x170 or nil end
local function out(d) -- d = px below the top
 if d>=LIP then return OUT end
 local t=1-d/LIP
 return OUT*math.sqrt(math.max(0,1-t*t))
end
-- Draws the south side of fall cell c from height lo to hi. Returns false when c is no fall.
function M.sheet(c,cells,x,z,lo,hi,quad,uvFor)
 if not M.is(c) then return false end
 local t=rows(c,cells)
 local n=math.max(1,math.floor((hi-lo)/16+.5))
 local ch=(hi-lo)/n
 local function open(dx)
  local s=cells[(c.cx+dx)..':'..c.cy]
  return not (M.is(s) and s.base==c.base)
 end
 local west,east=open(-1),open(1)
 for k=1,n do -- k=1 is the foot
  local mid
  if k==n and #t>1 then mid=t[#t]
  elseif k==1 then mid=t[1]
  else mid=t[math.max(1,math.min(#t-1,2+(k-2)%math.max(1,#t-2)))] end
  if mid==0x0BB or mid==0x0BC then mid=0x0B3 end -- the lip without the shore corner
  local uv=uvFor(c.ts,LIP_END[mid] or mid);if not uv then return false end
  local y0=lo+(k-1)*ch
  local parts=k==n and 8 or 1
  for p=0,parts-1 do
   local a,b=p/parts,(p+1)/parts
   local ya,yb=y0+a*ch,y0+b*ch
   local za,zb=z+out(hi-ya),z+out(hi-yb)
   local u0,u1,top,bot=uv[1][1],uv[2][1],uv[1][2],uv[4][2]
   local va,vb=bot+(top-bot)*a,bot+(top-bot)*b
   local shade=.86+.14*math.min(1,math.max(0,1-(hi-yb)/LIP))
   quad({{x,ya,za},{x+16,ya,za},{x+16,yb,zb},{x,yb,zb}},{{u0,va},{u1,va},{u1,vb},{u0,vb}},shade)
   local du=(u1-u0)*OUT/16
   if west then quad({{x,ya,z},{x,ya,za},{x,yb,zb},{x,yb,z}},{{u0,va},{u0+du,va},{u0+du,vb},{u0,vb}},.72) end
   if east then quad({{x+16,ya,za},{x+16,ya,z},{x+16,yb,z},{x+16,yb,zb}},{{u1-du,va},{u1,va},{u1,vb},{u1-du,vb}},.72) end
  end
 end
 return true
end
return M
