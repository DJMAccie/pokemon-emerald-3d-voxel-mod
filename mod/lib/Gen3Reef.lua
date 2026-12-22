-- Brown coastal ridges in the General tileset. Work in map pixels so a ridge
-- crossing a metatile edge has the same height on both sides of the seam.
local V=...
local M={maps={EM_ROUTE104=true,EM_ROUTE105=true,EM_ROUTE106=true},tiles={}}
for _,id in ipairs({0x172,0x173,0x174,0x175,0x176,0x179,0x17A,0x17B,0x17C,0x17D,0x17E,
 0x180,0x181,0x182,0x184,0x188,0x189,0x18A,0x190,0x191,0x192,0x198,0x199,0x19A})do M.tiles[id]=true end
-- The same grey boulder quadrants are drawn against sea, sand and cliff.
-- Keep each tile's native background at the waterline.
local grey={}
for _,left in ipairs({0x150,0x152,0x154,0x15A,0x162,0x164,0x168})do
 grey[left],grey[left+1]=1,2
end
for _,left in ipairs({0x158,0x15C,0x160,0x16A,0x16C})do
 grey[left],grey[left+1]=3,4
end
local brown={[0x175]=1,[0x176]=2,[0x17D]=3,[0x17E]=4}
local mossdeep={[0x33B]=1,[0x33D]=2,[0x17D]=3,[0x17E]=4}
local white={[0x338]=1,[0x33A]=2,[0x348]=3,[0x34A]=4}
local singleWhite={[0x21A]=true}
-- The red-brown foot of the white crater: a low upright ledge against the cliff, on plain sea.
local foot={[0x2C1]=true,[0x2C8]=true,[0x2C9]=true,[0x2D0]=true,[0x2D1]=true,[0x2D8]=true,[0x2D9]=true}
M.FOOT=6
-- Walkable low-profile 3D floor details (cave craters, seafloor mounds, underwater seabed stones): mid -> base floor mid
local floorDetails={
 general__meteor_falls={[0x23C]=0x201,[0x23D]=0x201,[0x23E]=0x201,[0x23F]=0x201},
 general__pacifidlog={[0x271]=0x279,[0x28B]=0x279},
 general__underwater={[0x250]=0x216,[0x256]=0x216,[0x289]=0x2A9,[0x282]=0x2A9},
 general__lavaridge={[0x2FE]='upper',[0x303]='upper',[0x300]='both',[0x301]='both',[0x302]='both',[0x2FF]='lower'},
}
-- The round steps of Jagged Pass lie over two tiles: from row 8 to row 2 of the tile below, {first,last pixel}.
local ROUND_STEP={upper={[8]={5,10},[9]={4,11},[10]={3,12},[11]={2,13},[12]={2,13},[13]={2,13},[14]={2,13},[15]={2,13}},
 lower={[0]={2,13},[1]={3,12},[2]={4,10}}}
local function roundStep(part)
 local mask={}
 for name,rows in pairs(ROUND_STEP)do if part==name or part=='both' then
  for y,r in pairs(rows)do for x=r[1],r[2] do mask[y*16+x]=true end end
 end end
 return mask
end
function M.join(cells)
 -- The edge of the world cuts through the middle of a boulder: its upper half stands in the border water.
 for _,c in pairs(cells)do
  local q=grey[c.mid] and grey or brown
  local n=c.primary=='general' and not c.boundary and (q[c.mid] or 0)>2 and q[c.mid-8]==q[c.mid]-2 and cells[c.cx..':'..(c.cy-1)]
  if n and n.boundary and n.shape.kind=='water' then
   n.mid,n.pair,n.ts,n.primary,n.secondary,n.boundary=c.mid-8,c.pair,c.ts,c.primary,c.secondary,nil
  end
 end
 for _,c in pairs(cells)do
  -- A corner tile of the rock edge in the shallows that belongs to no 2x2 stack and has no height is just shallow water.
  if c.shoreZero and (c.mid==0x15E or c.mid==0x15F) then
   local side,below=cells[(c.cx+(c.mid==0x15E and 1 or -1))..':'..c.cy],cells[c.cx..':'..(c.cy+1)]
   if side and side.mid~=(c.mid==0x15E and 0x15F or 0x15E) and below and below.mid~=c.mid+0x10 and not (below.mid==0x166 or below.mid==0x167) then
    c.mid=0x19E;c.shape={kind='flat',reviewedSurface=true}
   end
  end
  local fd=not c.boundary and floorDetails[c.pair] and floorDetails[c.pair][c.mid]
  if fd and (c.collision or 0)~=7 then c.floorDetail=fd end
  if c.pair=='general__mossdeep' and foot[c.mid] and not c.boundary then
   c.shape={kind='water',reef=true,foot=true,level=0}
  elseif c.pair=='general__mossdeep' and singleWhite[c.mid] and not c.boundary then
   c.shape={kind='water',reef=true,nativeReefFloor=true,level=0,lowReef=true}
  else
  local quadrants=grey[c.mid] and grey or brown
  if c.pair=='general__mossdeep' and c.mid==0x33B then quadrants=mossdeep
  elseif c.pair=='general__mossdeep' and c.mid==0x338 then quadrants=white end
  if c.primary=='general' and not c.boundary and quadrants[c.mid]==1 then
   local x,y=c.cx,c.cy
   local parts={c,cells[(x+1)..':'..y],cells[x..':'..(y+1)],cells[(x+1)..':'..(y+1)]}
   local complete=true
   for i=2,4 do
    local n=parts[i]
    if not n or n.boundary or (n.pair~=c.pair and not (quadrants==brown and n.primary==c.primary)) or quadrants[n.mid]~=i then complete=false;break end
   end
   if complete then
    c.reefParts=parts
    local zero=quadrants==mossdeep or quadrants==white
    for _,n in ipairs(parts)do n.shape={kind='water',reef=true,nativeReefFloor=true,level=zero and 0 or n.shape.level or 0} end
   end
  end
  end
 end
end
-- Sample the water around the entire boulder, including across region seams.
function M.settle(cells)
 for _,c in pairs(cells)do
  local s=c.shape
  if s and s.reef then
   if c.reefParts then
    local x,y=c.cx,c.cy
    local level
    for i=0,1 do
     for _,k in ipairs({(x+i)..':'..(y-1),(x+i)..':'..(y+2),(x-1)..':'..(y+i),(x+2)..':'..(y+i)})do
      local n=cells[k];local a=n and n.shape
      if a and a.kind=='water' and not a.reef and not a.cyclingRoad and not (n.floor and n.floor.waterfall) and n.base then
       level=math.min(level or n.base,n.base)
      end
     end
    end
    level=level or s.level
    for _,n in ipairs(c.reefParts)do
     if n.shape.nativeReefFloor then n.shape.level=level;n.base=level;n.floorHigh=nil end
    end
   elseif not s.nativeReefFloor then c.base=s.level;c.floorHigh=nil end
  end
 end
end
-- The 16x16 stone spans four inner quadrants. Its highlights share colours with the sea.
local greyRows={0x0F00,0x1FC0,0x3FE0,0x3FF8,0x7FFC,0x7FFE,0xFFFE,0xFFFF,0x7FFE,0xFFFF,0x7FFE,0x7FFE,0x3FFC,0x1FF8,0x0FF0,0x0180}
local function artwork(c)
 local q=grey[c.mid]
 local ts=c.ts
 ts.reefArt=ts.reefArt or {}
 if ts.reefArt[c.mid] then return ts.reefArt[c.mid] end
 local slot=ts.midToSlot[c.mid]
 local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
 local pixels={}
 for y=0,15 do for x=0,15 do
  local r,g,b,a=ts.imageData:getPixel(ox+x,oy+y)
  if (brown[c.mid] or c.pair=='general__mossdeep' and (mossdeep[c.mid] or white[c.mid] or singleWhite[c.mid] or foot[c.mid])) and ts.overImageData then
   local rr,gg,bb,aa=ts.overImageData:getPixel(ox+x,oy+y)
   if aa>.5 then r,g,b,a=rr,gg,bb,aa end
  end
  if q then
   local u,v=x+(q%2==0 and 8 or -8),y+(q>2 and 8 or -8)
   if u>=0 and u<16 and greyRows[v+1] and math.floor(greyRows[v+1]/2^u)%2==1 then pixels[y*16+x]=r end
  elseif a>.5 and r>=b+(c.shape.foot and .06 or 0) then pixels[y*16+x]=r end
 end end
 ts.reefArt[c.mid]=pixels
 return pixels
end
function M.append(c,cells,uv,emit)
 local art=artwork(c)
 local function pixel(x,y)
  if x>=0 and x<16 and y>=0 and y<16 then return art[y*16+x] end
  local n=cells[(c.cx+math.floor(x/16))..':'..(c.cy+math.floor(y/16))]
  if n and n.shape.reef then return artwork(n)[y%16*16+x%16] end
  if c.shape.foot and n and (n.base or 0)>0 then return 1 end
 end
 local scale=(c.shape and c.shape.lowReef) and .9 or 1.85
 local raw={}
 local function rawH(x,y)
  local key=(y+3)*22+(x+3)
  local v=raw[key];if v then return v end
  local r=pixel(x,y)
  if not r then raw[key]=0;return 0 end
  local depth=1
  while depth<8 and pixel(x-depth,y) and pixel(x+depth,y) and pixel(x,y-depth) and pixel(x,y+depth) do depth=depth+1 end
  v=math.sqrt(depth)*2.8*scale*(.75+.45*r);raw[key]=v;return v
 end
 local smooth={}
 local function smoothH(x,y)
  local key=(y+2)*20+(x+2)
  local v=smooth[key];if v then return v end
  local c0=rawH(x,y)
  if c0==0 then smooth[key]=0;return 0 end
  local sum,wsum=c0*4,4
  for _,d in ipairs({{-1,0,2},{1,0,2},{0,-1,2},{0,1,2},{-1,-1,1},{1,-1,1},{-1,1,1},{1,1,1}})do
   local h=rawH(x+d[1],y+d[2])
   if h>0 then sum=sum+h*d[3];wsum=wsum+d[3] end
  end
  v=(sum/wsum)*(wsum/16)^.25;smooth[key]=v;return v
 end
 local function cornerH(vx,vz)
  local sum,n=0,0
  if c.shape.foot then
   for _,d in ipairs({{-1,-1},{0,-1},{-1,0},{0,0}})do if not pixel(vx+d[1],vz+d[2]) then return M.FOOT-2 end end
   return M.FOOT
  end
  for _,d in ipairs({{-1,-1},{0,-1},{-1,0},{0,0}})do
   local h=smoothH(vx+d[1],vz+d[2])
   if h>0 then sum=sum+h;n=n+1 end
  end
  return n==4 and sum/4 or 0 -- the skin comes down to the water at the edge of the drawing: no wall there
 end
 for y=0,15 do for x=0,15 do if art[y*16+x] then
  local h00,h10,h11,h01=cornerH(x,y),cornerH(x+1,y),cornerH(x+1,y+1),cornerH(x,y+1)
  local X,Z=c.cx*16+x,c.cy*16+y
  local t={uv[1][1]+(uv[2][1]-uv[1][1])*(x+.5)/16,uv[1][2]+(uv[4][2]-uv[1][2])*(y+.5)/16}
  local tex={t,t,t,t}
  if h00+h10+h11+h01>0 then emit({{X,h00,Z},{X+1,h10,Z},{X+1,h11,Z+1},{X,h01,Z+1}},tex,1) end
 end end end
end
function M.appendDetail(c,cells,uv,emit)
 local ts=c.ts
 if not (ts and ts.imageData and c.floorDetail) then return end
 ts.detailMask=ts.detailMask or {}
 local mk=c.mid..':'..c.floorDetail
 local mask=ts.detailMask[mk]
 if mask==nil then
  local Cave=V and V.require and V.require('Gen3Cave')
  mask=type(c.floorDetail)=='string' and roundStep(c.floorDetail) or Cave and Cave.positionMask(ts,c.mid,c.floorDetail) or false
  ts.detailMask[mk]=mask
 end
 if not mask then return end
 local function pixel(x,y)
  if x>=0 and x<16 and y>=0 and y<16 then return mask[y*16+x] and 1 or nil end
  local n=cells[(c.cx+math.floor(x/16))..':'..(c.cy+math.floor(y/16))]
  if n and n.floorDetail and n.ts==ts then
   local nm=ts.detailMask[n.mid..':'..n.floorDetail]
   if nm then return nm[y%16*16+x%16] and 1 or nil end
  end
 end
 local raw={}
 local function rawH(x,y)
  local k=(y+3)*22+(x+3);local v=raw[k];if v then return v end
  if not pixel(x,y) then raw[k]=0;return 0 end
  local d=1
  while d<5 and pixel(x-d,y) and pixel(x+d,y) and pixel(x,y-d) and pixel(x,y+d) do d=d+1 end
  v=math.sqrt(d)*1.45;raw[k]=v;return v
 end
 local function smoothH(x,y)
  local c0=rawH(x,y);if c0==0 then return 0 end
  local sum,wsum=c0*4,4
  for _,d in ipairs({{-1,0,2},{1,0,2},{0,-1,2},{0,1,2},{-1,-1,1},{1,-1,1},{-1,1,1},{1,1,1}})do
   local h=rawH(x+d[1],y+d[2]);if h>0 then sum=sum+h*d[3];wsum=wsum+d[3] end
  end
  return (sum/wsum)*(wsum/16)^.35
 end
 local function cornerH(vx,vz)
  local sum,n=0,0
  for _,d in ipairs({{-1,-1},{0,-1},{-1,0},{0,0}})do
   local h=smoothH(vx+d[1],vz+d[2]);if h>0 then sum=sum+h;n=n+1 end
  end
  return n==0 and 0 or sum/(n==1 and 2 or n)
 end
 for y=0,15 do for x=0,15 do if mask[y*16+x] then
  local h00,h10,h11,h01=cornerH(x,y),cornerH(x+1,y),cornerH(x+1,y+1),cornerH(x,y+1)
  local X,Z=c.cx*16+x,c.cy*16+y
  local t={uv[1][1]+(uv[2][1]-uv[1][1])*(x+.5)/16,uv[1][2]+(uv[4][2]-uv[1][2])*(y+.5)/16}
  local tex={t,t,t,t}
  emit({{X,h00,Z},{X+1,h10,Z},{X+1,h11,Z+1},{X,h01,Z+1}},tex,1)
  local function rim(nx,ny,ax,az,ha,bx,bz,hb,shade)
   if not pixel(nx,ny) then emit({{ax,0,az},{bx,0,bz},{bx,hb,bz},{ax,ha,az}},tex,shade) end
  end
  rim(x-1,y,X,Z+1,h01,X,Z,h00,.84)
  rim(x+1,y,X+1,Z,h10,X+1,Z+1,h11,.9)
  rim(x,y-1,X,Z,h00,X+1,Z,h10,.78)
  rim(x,y+1,X+1,Z+1,h11,X,Z+1,h01,.95)
 end end end
end
return M
