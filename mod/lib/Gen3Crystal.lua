-- Crystals that grow out of a cave wall. The tile draws a bunch of blue or red stones on the rock; the wall itself wears plain
-- rock (Gen3Blocks.DRY_FACE), and the drawn pixels of the stones stand out of it, thickest in the middle of each bunch.
local M={}
-- tile id = the side the wall faces: 1 east, 2 west
M.TILES={general__cave={[0x31F]=1,[0x34D]=1,[0x326]=2,[0x348]=2,[0x34E]=2}}
M.THICK=3
function M.side(c)return (M.TILES[c.pair or ''] or {})[c.mid] end
local function crystal(r,g,b)
 return (b>.9 and b-r>.3) or (r>.6 and r-g>.24 and r-b>.2) or (r>.97 and g>.97 and b>.97)
end
local function depths(ts,mid)
 ts.crystalDepth=ts.crystalDepth or {}
 local D=ts.crystalDepth[mid]
 if D then return D end
 D={}
 local slot=ts.midToSlot[mid];local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 for y=0,15 do for x=0,15 do if crystal(ts.imageData:getPixel(gx+x,gy+y)) then D[y*16+x]=1 end end end
 for d=2,M.THICK do
  local up={}
  for k,v in pairs(D)do
   local x=k%16
   if v==d-1 and x>0 and x<15 and (D[k-1] or 0)>=d-1 and (D[k+1] or 0)>=d-1 and (D[k-16] or 0)>=d-1 and (D[k+16] or 0)>=d-1 then up[#up+1]=k end
  end
  for _,k in ipairs(up)do D[k]=d end
 end
 ts.crystalDepth[mid]=D
 return D
end
-- drops[i] = the height at the foot of side i of this cell, or nil
function M.append(c,drops,emit,uvFor)
 local i=M.side(c)
 if not i or not (c.ts and c.ts.imageData and c.ts.midToSlot and c.ts.midToSlot[c.mid]) then return end
 if not drops[i] then i=drops[3] and 3 or drops[3-i] and 3-i or drops[4] and 4 end
 if not i then return end
 local uv=uvFor(c.ts,c.mid);if not uv then return end
 local x,z,foot=c.cx*16,c.cy*16,drops[i]
 -- a = along the wall from left to right as you look at it, o = out of the wall
 local function at(a,y,o)
  if i==1 then return {x+16+o,y,z+16-a} elseif i==2 then return {x-o,y,z+a} elseif i==3 then return {x+a,y,z+16+o} end
  return {x+16-a,y,z-o}
 end
 local D=depths(c.ts,c.mid)
 local du,dv=(uv[2][1]-uv[1][1])/16,(uv[4][2]-uv[1][2])/16
 for py=0,15 do for px=0,15 do
  local d=D[py*16+px]
  if d then
   local u0,u1,v0,v1=uv[1][1]+(px+.2)*du,uv[1][1]+(px+.8)*du,uv[1][2]+(py+.2)*dv,uv[1][2]+(py+.8)*dv
   local t={{u0,v0},{u1,v0},{u1,v1},{u0,v1}}
   local y1=foot+16-py;local y0=y1-1
   emit({at(px,y1,d),at(px+1,y1,d),at(px+1,y0,d),at(px,y0,d)},t,1)
   local function step(n,a0,ya,a1,yb,s)
    if n<d then emit({at(a0,ya,n),at(a1,yb,n),at(a1,yb,d),at(a0,ya,d)},t,s) end
   end
   -- the wall leans back, so a stone at the edge starts a little inside it
   local function near(k,inside)return inside and D[k] or -3 end
   step(near(py*16+px-1,px>0),px,y1,px,y0,.8)
   step(near(py*16+px+1,px<15),px+1,y1,px+1,y0,.8)
   step(near(py*16-16+px,py>0),px,y1,px+1,y1,1)
   step(near(py*16+16+px,py<15),px,y0,px+1,y0,.65)
  end
 end end
end
return M
