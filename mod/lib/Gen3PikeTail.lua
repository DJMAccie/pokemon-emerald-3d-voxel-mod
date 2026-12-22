-- Battle Pike: the blade of Seviper's tail behind the building model. The model starts at row 19 with the thick
-- root; the art draws the blade on the two rows above it. Each art column is a round slice lying on the ground:
-- its rows are half depth, half height, so the view from the south shows the art's own pixels.
local M={}
M.PAIR='general__battle_frontier_outside_west'
M.TEMPLATE={{0x3C5,0x3BD,0x3BE,0x3BF},{0x3F8,0x001,0x3B5,0x3B6},{0x017,0x001,0x3B0,0x3B7}}
M.GROUND={0x001,0x3F8,0x204}
M.UNDER={[0x3C5]=0x204,[0x3BD]=0x204,[0x3BE]=0x204,[0x3BF]=0x001,[0x3B5]=0x001,[0x3B6]=0x001} -- 204: the paving under crown tile 3F8
M.ROUND=.45 -- height of a slice's shoulder against its crown
M.SKIP={[0x017]=true,[0x001]=true,[0x3F8]=true} -- plain tiles of the block: no tail on them
local W,H=64,48

function M.shape(mid)
 local g=M.UNDER[mid]
 return g and {kind='extrude',h=1,ground=g,pikeTail=true,reviewedSurface=true,noFurniture=true} or nil
end

local function key(r,g,b)return math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)end

local function template(ts,uvFor)
 if ts.pikeTail~=nil then return ts.pikeTail or nil end
 ts.pikeTail=false
 if not ts.imageData then return end
 local ground={}
 for _,mid in ipairs(M.GROUND)do
  local sl=ts.midToSlot[mid]
  if sl then for y=0,15 do for x=0,15 do local r,g,b=ts.imageData:getPixel(sl%ts.cols*16+x,math.floor(sl/ts.cols)*16+y);ground[key(r,g,b)]=true end end end
 end
 local col,uv={}, {}
 for py=0,H-1 do for px=0,W-1 do
  local mid=M.TEMPLATE[math.floor(py/16)+1][math.floor(px/16)+1]
  if not M.SKIP[mid] then
   local sl=ts.midToSlot[mid];local t=sl and uvFor(ts,mid)
   if not t then return end
   local X,Y=sl%ts.cols*16+px%16,math.floor(sl/ts.cols)*16+py%16
   local r,g,b=ts.imageData:getPixel(X,Y)
   if ts.overImageData then local rr,gg,bb,aa=ts.overImageData:getPixel(X,Y);if aa>.5 then r,g,b=rr,gg,bb end end
   local k=key(r,g,b)
   if not ground[k] then
    local u=t[1][1]+(t[2][1]-t[1][1])*(px%16+.5)/16
    local v=t[1][2]+(t[3][2]-t[1][2])*(py%16+.5)/16
    col[py*W+px]=true;uv[py*W+px]={{u,v},{u,v},{u,v},{u,v}}
   end
  end
 end end
 -- the longest unbroken run of every column is the blade; stray pixels beside it are ground speckles
 local T={uv=uv,first={},last={}}
 for px=0,W-1 do
  local s,best
  for py=0,H do
   if py<H and col[py*W+px] then s=s or py
   elseif s then if not best or py-s>best[2]-best[1]+1 then best={s,py-1} end;s=nil end
  end
  if best then T.first[px],T.last[px]=best[1],best[2] end
 end
 ts.pikeTail=T
 return T
end
M.template=template

function M.append(c,cells,quad,uvFor)
 if c.mid~=M.TEMPLATE[1][1] or c.pair~=M.PAIR then return end
 local T=template(c.ts,uvFor);if not T then return end
 local X0,Z0=c.cx*16,c.cy*16
 local hs={}
 for px=0,W-1 do
  local a,b=T.first[px],T.last[px]
  local p={}
  if a then
   local n=b-a+1
   local hi=math.max(1,math.floor(n/2+.5));local d=math.max(1,n-hi)
   for i=0,d-1 do
    local t=(i+.5)/d*2-1
    p[b+1-d+i]=math.max(1,math.floor(hi*(M.ROUND+(1-M.ROUND)*math.sqrt(1-t*t))+.5))
   end
  end
  hs[px]=p
 end
 local function tex(px,row)
  local a,b=T.first[px],T.last[px]
  return T.uv[math.max(a,math.min(b,row))*W+px]
 end
 for px=0,W-1 do for z,h in pairs(hs[px])do
  local x,zz=X0+px,Z0+z
  quad({{x,h,zz},{x+1,h,zz},{x+1,h,zz+1},{x,h,zz+1}},tex(px,z-h),1)
  local s,n=hs[px][z+1] or 0,hs[px][z-1] or 0
  for y=s,h-1 do quad({{x,y+1,zz+1},{x+1,y+1,zz+1},{x+1,y,zz+1},{x,y,zz+1}},tex(px,z-y),.88) end
  for y=n,h-1 do quad({{x+1,y+1,zz},{x,y+1,zz},{x,y,zz},{x+1,y,zz}},tex(px,z-h+(h-y)),.7) end
  local w,e=hs[px-1] and hs[px-1][z] or 0,hs[px+1] and hs[px+1][z] or 0
  for y=w,h-1 do quad({{x,y+1,zz},{x,y+1,zz+1},{x,y,zz+1},{x,y,zz}},tex(px,z-y),.78) end
  for y=e,h-1 do quad({{x+1,y+1,zz+1},{x+1,y+1,zz},{x+1,y,zz},{x+1,y,zz+1}},tex(px,z-y),.82) end
 end end
end
return M
