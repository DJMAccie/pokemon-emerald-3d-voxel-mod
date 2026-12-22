-- Rock masses rebuilt from their own drawing, one art pixel = one voxel
local V=...
local Budget=V.require('BuildBudget')
local Objects=V.require('Gen3Objects')
local M={}

M.FACE=16
M.SHEER=.72 -- share of dark pixels that makes a tile pure face
M.TALL=96
M.MINTALL=24
M.CAP=12
M.WALLY=.35
M.enabled=true
M.GROVES=false
M.THIN_WIDTH=3
M.THIN_FILL=.3
M.LEAN=.55 -- share of the view-line lean kept by a tall rock
M.LEAN_BIG=.3
M.BIG_FROM=24
M.LEAN_FROM=12 -- rock height (rows) from which it applies
M.PILLAR_MIN=60
M.PILLAR_W=40 -- widest free-standing rock pillar (pixels)
M.PILLAR_H=80
M.SEAM=24
M.LIDMAX=48
M.APRON=64
M.JOIN=2
M.DOME=true
M.BULGE=.9 -- body depth as a share of a row's half-width
M.SOLID_STONES=true -- see solidSet
M.LONE_SEA_ROCK={[0x150]=true,[0x151]=true,[0x158]=true,[0x159]=true,[0x152]=true,[0x153]=true,[0x15A]=true,[0x15B]=true,[0x175]=true,[0x176]=true,[0x17D]=true,[0x17E]=true}
M.STONE_LEAN=0
M.SEA_DEPTH=1.3 -- the same for a boulder in the sea
M.DEPTH=.6
M.FOOT=3 -- rows over which a flat-cut boulder closes at its foot
M.STAND=.88 -- width of a rock's foot as a share of its widest ring
local E=.03

local function key(x,y)return x..':'..y end
function M.isFoam(r,g,b)
 local mx,mn=math.max(r,g,b)*255,math.min(r,g,b)*255
 return (mx-mn)<40 and (r*255)<=(b*255)+10 and (r+g+b)/3*255>150
end
local function lum(r,g,b)return .299*r+.587*g+.114*b end

local function pixel(ts,x,y)
 local r,g,b,a=ts.imageData:getPixel(x,y)
 if ts.overImageData then local rr,gg,bb,aa=ts.overImageData:getPixel(x,y)
  if aa>0 then r,g,b,a=rr*aa+r*(1-aa),gg*aa+g*(1-aa),bb*aa+b*(1-aa),math.max(a,aa) end
 end
 return r,g,b,a
end
local function origin(ts,mid)
 local slot=ts.midToSlot[mid];if not slot then return end
 return slot%ts.cols*16,math.floor(slot/ts.cols)*16
end
local colourMemo=setmetatable({},{__mode='k'})
function M.newBuild()colourMemo=setmetatable({},{__mode='k'})end
local coloursRaw
local function colours(ts,mid)
 local byTs=colourMemo[ts];if not byTs then byTs={};colourMemo[ts]=byTs end
 local e=byTs[mid]
 if not e then e={coloursRaw(ts,mid)};byTs[mid]=e end
 return e[1],e[2]
end
coloursRaw=function(ts,mid)
 local ox,oy=origin(ts,mid);if not ox then return end
 local set,blue,n={},0,0
 for y=0,15 do for x=0,15 do
  local r,g,b=pixel(ts,ox+x,oy+y)
  set[math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)]=true
  n=n+1;if b>r*1.3 and b>=g then blue=blue+1 end
 end end
 return set,blue/n>.6
end

local function solidKind(c)
 local k=c and c.shape and c.shape.kind
 return k=='cliff' or k=='caveWall'
end
M.caves=false
M.RIM=3
M.WATER_EDGE={[0x164]=true,[0x16C]=true}
local function mine(c)
 if c.pinnedStone then return false end
 local s=c.shape
 if not (s and c.ts and c.ts.imageData and c.ts.midToSlot[c.mid]) then return false end
 if M.caves and c.prop then return false end
 if s.kind=='caveWall' then return M.caves and (M.caveAll or c.rim==true) end
 if M.WATER_EDGE[c.mid] and (V.require('Gen3Rock').mapId or '')=='EM_SLATEPORT_CITY' then return false end
 return s.kind=='cliff' and (M.outdoor or M.caves) and not s.seaRock and (M.GROVES or not s.grove)
end
local function markRim(cells)
 for _,c in pairs(cells)do
  if c.shape and c.shape.kind=='caveWall' then
   local near=false
   for dy=-M.RIM,M.RIM do for dx=-M.RIM,M.RIM do
    local n=cells[key(c.cx+dx,c.cy+dy)]
    if n and not solidKind(n) and not n.boundary then near=true;break end
   end if near then break end end
   c.rim=near;c.caveFlat=M.caves and not M.caveAll and not near
  end
 end
end

local function sameMass(a,b)
 if (a.shape.kind=='caveWall')~=(b.shape.kind=='caveWall') then return false end
 if a.shape.sea or b.shape.sea then return true end
 return (a.shape.bank or false)==(b.shape.bank or false)
end
local function seaObject(c)
 local o=c.object or c.objectTop
 return o and o.water and c.ts and c.ts.imageData and c.ts.midToSlot[c.mid] and true or false
end
-- The ends of a rock in the general art: 15E/15F are the west and east end of its cap row, 166/167 of a middle
-- row, 16E/16F of its foot row. Nothing of a rock lies beyond its own ends. So a rock tile west of a west end, east
-- of an east end or north of a cap is another rock that stands against it: two boulders side by side are two
-- boulders, not one wide rock.
M.ROCK_END={[0x15E]=-1,[0x166]=-1,[0x16E]=-1,[0x15F]=1,[0x167]=1,[0x16F]=1}
M.ROCK_CAP={[0x15E]=true,[0x15F]=true}
local function beyondEnd(a,b)
 if not (a.mid<0x200 and (a.primary or 'general')=='general') then return false end
 local dx,dy=b.cx-a.cx,b.cy-a.cy
 return (dy==0 and M.ROCK_END[a.mid]==dx) or (dy==-1 and M.ROCK_CAP[a.mid]) or false
end
local function twoRocks(p,n)return beyondEnd(p,n) or beyondEnd(n,p) end
M.SPLIT_GENERAL={EM_ROUTE112=true}
M.SPLIT_BOX={EM_SKY_PILLAR_OUTSIDE={14,9,21,13}}
local function inBox(c,B)return c.cx>=B[1] and c.cx<=B[3] and c.cy>=B[2] and c.cy<=B[4] end
M.STACK=40
M.SEA_MASS_MAX=12 -- a sea boulder is small; a bigger merged mass (a coast ridge seen from the next map) splits again or it becomes one huge disc
local function flood(cells,c,seen,merge)
 local visited,members,stack={[c]=true},{}, {c}
 local bank,sea,cross=false,false,false
 while #stack>0 do
  local p=table.remove(stack);members[#members+1]=p
  if p.shape.bank then bank=true end
  if p.shape.sea then sea=true end
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[key(p.cx+d[1],p.cy+d[2])]
   if n and not visited[n] and not seen[n] and n.pair==c.pair then
    local take=false
    local split=M.SPLIT_GENERAL[V.require('Gen3Rock').mapId or ''] and ((p.mid>=0x068 and p.mid<=0x0BF)~=(n.mid>=0x068 and n.mid<=0x0BF))
    local B=M.SPLIT_BOX[V.require('Gen3Rock').mapId or '']
    if B and inBox(p,B)~=inBox(n,B) then split=true end
    if split or (p.looseStone or false)~=(n.looseStone or false) or p.ownRock~=n.ownRock or twoRocks(p,n) then
    elseif mine(n) then
     if merge then take=(not mine(p)) or sameMass(p,n)
      if take and M.LONE_SEA_ROCK[n.mid] and not M.LONE_SEA_ROCK[c.mid] and not (c.shape.sea or c.shape.bank) then take=false end
      if take and M.LONE_SEA_ROCK[c.mid] and not M.LONE_SEA_ROCK[n.mid] and not (n.shape.sea or n.shape.bank) then take=false end
     else take=mine(p) and (n.shape.kind=='caveWall')==(c.shape.kind=='caveWall') and (n.shape.bank or false)==(c.shape.bank or false) and (n.shape.sea or false)==(c.shape.sea or false) end
     if take and merge and ((n.shape.sea or false)~=(p.shape.sea or false) or (n.shape.bank or false)~=(p.shape.bank or false)) then cross=true end
    elseif merge and seaObject(n) and not (M.LONE_SEA_ROCK[n.mid] and n.shape.kind~='cliff') then take=true;sea=true;cross=true end
    if take then visited[n]=true;stack[#stack+1]=n end
   end
  end
 end
 return members,bank,sea,cross
end
-- Complete sea-rock motifs include water corners and sometimes a walkable centre.
local motifs={
 [0x33B]={
  {{0x33B,0x33C,0x33D},{0x17A,0x71,0x17C},{0x182,0x79,0x184}},
  {{0x33B,0x33C,0x33C,0x33D},{0x17A,0x71,0x71,0x17C},{0x182,0x79,0x79,0x184}},
  {{0x33B,0x33C,0x33D},{0x17D,0x89,0x17C},{0,0x17D,0x17E}}},
 [0x15E]={
  {{0x15E,0x15F},{0x16E,0x16F}},
  {{0x15E,0x15F},{0x166,0x167},{0x16E,0x16F}},
  {{0x15E,0x157,0x15F},{0x166,0xDF,0xBF,0x15F},{0x16E,0x79,0x79,0x16F}}},
 [0x172]={
  {{0,0x172,0x174},{0x172,0xB4,0x17C},{0x182,0x79,0x184}},
  {{0x172,0x174,0},{0x17A,0xB4,0x174},{0x182,0x79,0x184}}},
 [0x175]={}
}
-- Both sea cap pairs frame the same one- or two-cell enclosed rock centre.
for _,left in ipairs({0x172,0x175})do
 local right=left==0x172 and 0x174 or 0x176
 local list=motifs[left]
 list[#list+1]={{left,0x17B,right},{0x17A,0x71,0x17C},{0x182,0x79,0x184}}
 list[#list+1]={{left,0x17B,0x17B,right},{0x17A,0x71,0x71,0x17C},{0x182,0x79,0x79,0x184}}
 list[#list+1]={{left,0x17B,right},{0x17A,0x71,0x17C},{0x17A,0x71,0x17C},{0x182,0x79,0x184}}
end
local function motif(cells,c,rows,seen)
 local x,y=c.cx-(rows[1][1]==0 and 1 or 0),c.cy
 -- Only loose east flanks need joining. Keep pinned coastal ridges in the cliff mesh.
 if c.mid==0x33B and rows[2][2]==0x71 then
  local east=cells[key(x+#rows[2]-1,y+1)]
  if c.pair~='general__mossdeep' or not (east and east.shape and east.shape.seaRock) then return end
 end
 local members,water={},nil
 for j,row in ipairs(rows)do for i,id in ipairs(row)do if id~=0 then
  local m=cells[key(x+i-1,y+j-1)]
  if not m or seen[m] or m.mid~=id or m.ts~=c.ts or m.boundary or not m.ts.midToSlot[id] then return end
  members[#members+1]=m
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[key(m.cx+d[1],m.cy+d[2])]
   if n and n.ts==m.ts and (n.base or 0)==0 then
    if n.mid==0x19E or n.mid==0x1AE then water=0x19E
    elseif n.mid==0x170 and not water then water=n.mid end
   end
  end
 end end end
 if not water or not c.ts.midToSlot[water] then return end
 local mass={members=members,x0=x,y0=y,x1=x+#rows[#rows]-1,y1=y+#rows-1,ts=c.ts,owner=c,
  enclosed=rows[2][2]==0x71 and rows[2][1]==0x17A,propRock=true,boulder=true,shore=water,groundMid=water,groundWater=true,foot=0}
 local B=V.require('Gen3Blocks')
 for _,m in ipairs(members)do
  seen[m]=true;m.mass=mass
  if m.blocks then m.blocks=nil;B.count=B.count-1 end
 end
 return mass
end
function M.prepare(cells,outdoor)
 local list={}
 if not M.enabled then return list end
 M.outdoor=outdoor
 do local Rock=V.require('Gen3Rock');M.caves=Rock.CAVES[Rock.mapId or ''] and true or false;M.caveAll=M.caves end
 markRim(cells)
 local seen={}
 -- Flood in map order: pairs() order changes per load and changes the result.
 local order={}
 for _,c in pairs(cells)do
  if outdoor and motifs[c.mid] and (c.primary or 'general')=='general' and c.ts and c.ts.imageData then
   for _,rows in ipairs(motifs[c.mid])do
    local mass=motif(cells,c,rows,seen)
    if mass then list[#list+1]=mass;break end
   end
  end
 end
 for _,c in pairs(cells)do if not seen[c] and mine(c) then order[#order+1]=c end end
 table.sort(order,function(a,b)if a.cy~=b.cy then return a.cy<b.cy end return a.cx<b.cx end)
 do
  local size,done={}, {}
  for _,c in ipairs(order)do if not done[c] then
   local members=flood(cells,c,done,false)
   for _,m in ipairs(members)do done[m]=true;size[m]=#members end;Budget.check()
  end end
  for i,c in ipairs(order)do c.massOrder=i end
  table.sort(order,function(a,b)
   local sa,sb=size[a] or 0,size[b] or 0
   if sa~=sb then return sa>sb end
   return a.massOrder<b.massOrder end)
 end
 for _,c in ipairs(order)do
  if not seen[c] then
   local members,bank,sea,cross=flood(cells,c,seen,true)
   if cross and (#members>M.STACK or (sea and #members>M.SEA_MASS_MAX)) then members,bank,sea=flood(cells,c,seen,false) end
   for _,m in ipairs(members)do seen[m]=true end;Budget.check()
   if sea and cross then
    local inside={}
    for _,m in ipairs(members)do inside[m]=true end
    for _=1,3 do
     local add={}
     for _,m in ipairs(members)do
      for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
       local n=cells[key(m.cx+d[1],m.cy+d[2])]
       if n and not inside[n] and n.pair==c.pair and n.shape and n.shape.kind=='flat' and n.ts and n.ts.midToSlot[n.mid] then
        local around=0
        for _,e in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do if inside[cells[key(n.cx+e[1],n.cy+e[2])] or false] then around=around+1 end end
        if around>=3 then add[n]=true end
       end
      end
     end
     local any=false
     for n in pairs(add)do inside[n]=true;members[#members+1]=n;any=true end
     if not any then break end
    end
   end
   local x0,y0,x1,y1=c.cx,c.cy,c.cx,c.cy
   for _,m in ipairs(members)do x0=math.min(x0,m.cx);y0=math.min(y0,m.cy);x1=math.max(x1,m.cx);y1=math.max(y1,m.cy) end
   local mass={members=members,x0=x0,y0=y0,x1=x1,y1=y1,ts=c.ts,owner=c,boulder=c.looseStone,bank=bank,seaBoulders=sea,mapId=V.require('Gen3Rock').mapId}
   for _,m in ipairs(members)do
    m.mass=mass
    local o=m.object or m.objectTop
    if o and o.water and seaObject(m) then o.merged=true end
   end
   list[#list+1]=mass
  end
 end
 return list
end

local function seaGround(mass,cells)
 if mass.sea~=nil then return mass.sea end
 mass.sea=false
 if not cells then return false end
 for _,c in ipairs(mass.members)do
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[key(c.cx+d[1],c.cy+d[2])]
   if n and n.mass~=mass and n.shape and n.shape.kind=='water' and n.ts==c.ts then mass.sea=n.mid;return n.mid end
  end
 end
 return false
end
local function picture(mass,cells)
 local W,H=(mass.x1-mass.x0+1)*16,(mass.y1-mass.y0+1)*16
 local pic={}
 local lums={}
 for _,c in ipairs(mass.members)do
  local mask=mass.masks and mass.masks[c]
  if not mask and not mass.masks then
   local g=c.shape.ground or 1
   if type(g)=='table' then g=g[1] or 1 end
   local sea=mass.seaBoulders and seaGround(mass,cells)
   if sea then g=sea end
   local grounds={g};if g~=1 then grounds[#grounds+1]=1 end
   if cells and not sea and mass.boulder then
    if not mass.groundTiles then
     mass.groundTiles={}
     for _,m in ipairs(mass.members)do for _,dd in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1}})do
      local n=cells[key(m.cx+dd[1],m.cy+dd[2])]
      if n and n.mass~=mass and n.ts==m.ts and (n.collision or 0)==0 and n.shape and n.shape.kind=='flat' then mass.groundTiles[n.mid]=true end
     end end
    end
    local voted=M.ground(mass,cells)
    if voted and voted~=g then table.insert(grounds,1,voted) end
   end
   local byColour
   local set,water=colours(c.ts,g)
   if water then byColour=set end
   mask=Objects.cut(c.ts,c.mid,grounds,c.looseStone or nil,byColour)
  end
  local ox,oy=origin(c.ts,c.mid)
  if mask then
   for ly=0,15 do for lx=0,15 do
    if mask[ly*16+lx] then
     local r,g,b,a=pixel(c.ts,ox+lx,oy+ly)
     -- The neutral grey outline of an olive boulder is its ground shadow.
     if mass.object and c.pair=='general__fallarbor' and (c.mid==0x238 or c.mid==0x23A or c.mid==0x248 or c.mid==0x24A) and r==g and b>r then a=0 end
     if c.pair=='general__fortree' and c.mid>=0x230 and c.mid<=0x242 and math.abs(r-g)<.02 and b>r then a=0 end
     if a>.5 then
      local X,Y=(c.cx-mass.x0)*16+lx,(c.cy-mass.y0)*16+ly
      if mass.seaBoulders and M.isFoam(r,g,b) then
       mass.foam=mass.foam or {}
       mass.foam[#mass.foam+1]={X,Y,c,lx,ly}
      else
       pic[Y*W+X]={r,g,b,c,lx,ly}
       lums[#lums+1]=lum(r,g,b)
      end
     end
    end
   end end
  end
 end
 mass.W,mass.H,mass.pic=W,H,pic
 local n=#lums
 if n==0 then return false end
 if mass.object or mass.seaBoulders then return true end
 table.sort(lums)
 local best,cut=-1,lums[math.floor(n/2)+1]
 local total=0;for _,v in ipairs(lums)do total=total+v end
 local sumB,wB=0,0
 for i=1,n-1 do
  sumB=sumB+lums[i];wB=i
  if lums[i+1]>lums[i] then
   local wF=n-wB;local mB=sumB/wB;local mF=(total-sumB)/wF
   local between=wB*wF*(mB-mF)^2
   if between>best then best=between;cut=(lums[i]+lums[i+1])/2 end
  end
 end
 local dark,all={}, {}
 for _,p in pairs(pic)do
  local c=p[4];all[c]=(all[c] or 0)+1
  if lum(p[1],p[2],p[3])<cut then dark[c]=(dark[c] or 0)+1 end
 end
 local sheer,cellsN=0,0
 mass.sheer={}
 for c,k in pairs(all)do
  cellsN=cellsN+1
  if k>=160 and (dark[c] or 0)/k>=M.SHEER then sheer=sheer+1;mass.sheer[c]=true end
 end
 mass.wally=cellsN>0 and sheer/cellsN>=M.WALLY
 return true
end

local function foot(mass,cells)
 local low=math.huge
 for _,c in ipairs(mass.members)do
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[key(c.cx+d[1],c.cy+d[2])]
   if n and n.mass~=mass and n.shape and n.shape.kind~='water' then low=math.min(low,n.floorHigh or n.base or 0) end
  end
 end
 return low==math.huge and 0 or low
end

local function sub(uv,l,t,r,b)
 local function p(x,y)return {uv[1][1]+(uv[2][1]-uv[1][1])*x/16,uv[1][2]+(uv[3][2]-uv[1][2])*y/16}end
 return {p(l,t),p(r,t),p(r,b),p(l,b)}
end

local D4={{1,0},{-1,0},{0,1},{0,-1}}
local function components(pic,W,H,gap)
 gap=gap or 1
 local seen,comps={}, {}
 for k in pairs(pic)do
  if not seen[k] then
   local list,stack={}, {k};seen[k]=true
   while #stack>0 do
    local q=table.remove(stack);list[#list+1]=q
    local x,y=q%W,math.floor(q/W)
    if gap<=1 then
     for i=1,4 do local d=D4[i]
      local nx,ny=x+d[1],y+d[2]
      if nx>=0 and ny>=0 and nx<W and ny<H then
       local nk=ny*W+nx
       if pic[nk] and not seen[nk] then seen[nk]=true;stack[#stack+1]=nk end
      end
     end
    else
     for dy=-gap,gap do for dx=-gap,gap do
      local nx,ny=x+dx,y+dy
      if (dx~=0 or dy~=0) and nx>=0 and ny>=0 and nx<W and ny<H then
       local nk=ny*W+nx
       if pic[nk] and not seen[nk] then seen[nk]=true;stack[#stack+1]=nk end
      end
     end end
    end
   end
   comps[#comps+1]=list
  end
 end
 return comps
end
local function roundish(list,W,loose)
 local x0,x1,y0,y1=1e9,-1,1e9,-1
 local rowW={}
 for _,k in ipairs(list)do
  local x,y=k%W,math.floor(k/W)
  if x<x0 then x0=x end;if x>x1 then x1=x end;if y<y0 then y0=y end;if y>y1 then y1=y end
  rowW[y]=(rowW[y] or 0)+1
 end
 local w,h=x1-x0+1,y1-y0+1
 if w<6 or h<5 then return false end
 local fill=#list/(w*h)
 if fill<(loose and .5 or .55) or fill>(loose and .95 or .9) then return false end
 if w/h>2.8 or h/w>2.2 then return false end
 local top=rowW[y0] or 0
 local widest=0;for _,v in pairs(rowW)do if v>widest then widest=v end end
 return top<=.75*widest
end
local function extractDomes(mass,cells)
 mass.domes={}
 if not M.DOME then return end
 local W,H,pic=mass.W,mass.H,mass.pic
 local comps=components(pic,W,H,mass.seaBoulders and M.JOIN or 1)
 local pillar=false
 local big,main=0,nil
 for _,l in ipairs(comps)do if #l>=M.PILLAR_MIN then big=big+1;main=l end end
 if not (mass.object or mass.seaBoulders) and mass.wally==false and big==1 then
  local lx,hx,ly,hy=1e9,-1,1e9,-1
  for _,k in ipairs(main)do local x,y=k%W,math.floor(k/W);if x<lx then lx=x end;if x>hx then hx=x end;if y<ly then ly=y end;if y>hy then hy=y end end
  pillar=(hx-lx+1)<=M.PILLAR_W and (hy-ly+1)<=M.PILLAR_H
 end
 if not (mass.object or mass.seaBoulders) and mass.members and #mass.members<=2 then
  local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
  for _,m in ipairs(mass.members)do x0,y0,x1,y1=math.min(x0,m.cx),math.min(y0,m.cy),math.max(x1,m.cx),math.max(y1,m.cy) end
  if x1-x0<=1 and y1-y0<=1 then mass.boulder=true end
 end
 if not (mass.object or mass.seaBoulders or pillar or mass.boulder) then return end
 if mass.seaBoulders then
  local out={}
  for _,list in ipairs(comps)do
   local lx,hx,ly,hy=1e9,-1,1e9,-1
   for _,k in ipairs(list)do local x,y=k%W,math.floor(k/W);if x<lx then lx=x end;if x>hx then hx=x end;if y<ly then ly=y end;if y>hy then hy=y end end
   local bw,bh=hx-lx+1,hy-ly+1
   if #list>=10 and bh>=48 then
    local band=32
    local parts={}
    for _,k in ipairs(list)do local y=math.floor(k/W);local i=math.floor((hy-y)/band);parts[i]=parts[i] or {};table.insert(parts[i],k) end
    for _,pl in pairs(parts)do pl.band=true;out[#out+1]=pl end
   else out[#out+1]=list end
  end
  comps=out
 end
 for _,list in ipairs(comps)do
  local bw,bh
  do local lx,hx,ly,hy=1e9,-1,1e9,-1
   for _,k in ipairs(list)do local x,y=k%W,math.floor(k/W);if x<lx then lx=x end;if x>hx then hx=x end;if y<ly then ly=y end;if y>hy then hy=y end end
   bw,bh=hx-lx+1,hy-ly+1 end
  local stoneShaped=bh<=2*bw or list.band
  local rim=mass.seaBoulders and not list.band and bh<=16 and bw>=48
  local thin=false
  if mass.seaBoulders and #list>=10 and not list.band then
   thin=math.min(bw,bh)<=M.THIN_WIDTH or #list/(bw*bh)<M.THIN_FILL
  end
  if rim then
  elseif mass.seaBoulders and thin then
   mass.foam=mass.foam or {}
   for _,k in ipairs(list)do local p=pic[k];mass.foam[#mass.foam+1]={k%W,math.floor(k/W),p[4],p[5],p[6]};pic[k]=nil end
  elseif mass.seaBoulders and #list<10 then
   for _,k in ipairs(list)do pic[k]=nil end
  elseif (mass.seaBoulders and stoneShaped) or (mass.boulder and #list>=10) or roundish(list,W,mass.seaBoulders or pillar) then
   local set,x0,x1,y0,y1={}, 1e9,-1,1e9,-1
   local lo,hi={}, {}
   for _,k in ipairs(list)do
    set[k]=pic[k];pic[k]=nil
    local x,y=k%W,math.floor(k/W)
    if x<x0 then x0=x end;if x>x1 then x1=x end;if y<y0 then y0=y end;if y>y1 then y1=y end
    if not lo[y] or x<lo[y] then lo[y]=x end
    if not hi[y] or x>hi[y] then hi[y]=x end
   end
   if mass.seaBoulders and mass.foam then
    local keep={}
    for _,f in ipairs(mass.foam)do
     local X,Y=f[1],f[2]
     if lo[Y] and X>lo[Y] and X<hi[Y] and not set[Y*W+X] then
      set[Y*W+X]={0,0,0,f[3],f[4],f[5]}
     else keep[#keep+1]=f end
    end
    mass.foam=keep
   end
   if mass.shore and W>32 and not mass.enclosed then
    -- Overlap adjoining crowns by half a tile on each side. A row that lies wholly past the middle of its part is the
    -- side of the next crown: with it the part got a second, cut-off peak.
    local count=math.ceil(W/32)
    for i=1,count do
     local a,b=math.max(x0,math.floor((i-1)*W/count)-8),math.min(x1,math.floor(i*W/count)+7)
     local part,l,h={},H,-1
     for k,p in pairs(set)do
      local x,y=k%W,math.floor(k/W)
      if x>=a and x<=b and lo[y]<=(a+b)/2 and hi[y]>=(a+b)/2 then part[k]=p;l=math.min(l,y);h=math.max(h,y) end
     end
     if h>=l then mass.domes[#mass.domes+1]={set=part,x0=a,x1=b,y0=l,y1=h} end
    end
   else mass.domes[#mass.domes+1]={set=set,x0=x0,x1=x1,y0=y0,y1=y1} end
  end
 end
 -- A boulder is its dome. A loose speck of a few pixels beside it is no rock: as a column it stood up as a thin pole.
 if mass.boulder and #mass.domes>0 then
  for _,list in ipairs(comps)do if #list<10 then for _,k in ipairs(list)do pic[k]=nil end end end
 end
end

local function solidSet(d,W,reject)
 local stone
 stone=function(p)
  if not p then return false end
  local r,g,b=p[1],p[2],p[3]
  if r==0 and g==0 and b==0 then return false end -- foam taken into the face
  if reject and reject[math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)] then return false end
  local mx,mn=math.max(r,g,b),math.min(r,g,b)
  if (r+g+b)/3>.8 and mx-mn<.16 then return false end -- foam white
  if b>r+.18 and b>g+.06 then return false end -- water blue
  return true
 end
 local warm,all=0,0
 for k,p in pairs(d.set)do if stone(p) then all=all+1;if p[1]>p[3]+.08 then warm=warm+1 end end end
 if all>0 and warm>all*.5 then
  local base=stone
  stone=function(p)return base(p) and p[1]>p[3]-.02 end
 end
 local lo,hi={}, {}
 for y=d.y0,d.y1 do for x=d.x0,d.x1 do
  if d.set[y*W+x] then lo[y]=lo[y] and math.min(lo[y],x) or x;hi[y]=hi[y] and math.max(hi[y],x) or x end
 end end
 local slo,shi={}, {}
 for y=d.y0,d.y1 do if lo[y] then
  local a,b,n=0,0,0
  for yy=y-1,y+1 do if lo[yy] then a=a+lo[yy];b=b+hi[yy];n=n+1 end end
  slo[y]=math.floor(math.min(lo[y],a/n)+.5);shi[y]=math.floor(math.max(hi[y],b/n)+.5)
 end end
 local out,any={},false
 for y=d.y0,d.y1 do if slo[y] then
  local row={}
  for x=lo[y],hi[y] do local p=d.set[y*W+x];if stone(p) then row[#row+1]={x,p} end end
  if #row==0 then
   for dy=1,4 do for _,yy in ipairs({y-dy,y+dy})do
    if #row==0 and lo[yy] then for x=lo[yy],hi[yy] do local p=d.set[yy*W+x];if stone(p) then row[#row+1]={x,p} end end end
   end end
  end
  for x=slo[y],shi[y] do
   local best,bd
   for _,q in ipairs(row)do local dd=math.abs(q[1]-x);if not bd or dd<bd then best,bd=q[2],dd end end
   if best then out[y*W+x]=best;any=true end
  end
 end end
 return any and out or nil
end
-- A solid stone as one smooth skin: a ring for each pixel row, and its drawing wrapped round it (front, flank,
-- back, flank), so it is the same rock from every side. Stacked rows showed their ends as bands from the side.
local HALF=math.sqrt(.5)
-- The rows of a rock's drawing are a little uneven: a row that is narrower than the rows round it made a neck under a
-- flat cap, a wider one a brim. So one field of the rings (top to bottom) takes the smallest hull that never bends in.
local function bulge(prof,f)
 local hull={}
 for _,p in ipairs(prof)do
  while #hull>1 do
   local a,b=hull[#hull-1],hull[#hull]
   if (b[f]-a[f])*(a.y-p.y)<=(p[f]-a[f])*(a.y-b.y) then hull[#hull]=nil else break end
  end
  hull[#hull+1]=p
 end
 for i=1,#hull-1 do
  local a,b=hull[i],hull[i+1]
  for _,p in ipairs(prof)do if p.y<a.y and p.y>b.y then p[f]=a[f]+(b[f]-a[f])*(a.y-p.y)/(a.y-b.y) end end
 end
end
local function emitLoft(mass,d,rows,emit,uvOf,base)
 local W=mass.W
 local tall=d.y1-d.y0+1
 local ox,oz=mass.x0*16,mass.y0*16
 local zc=oz+d.y1+1
 if mass.shore then zc=oz+mass.H/2 end
 if mass.seaBoulders then base=base-tall/2 end
 local cx=(d.x0+d.x1+1)/2
 local function span(y)local r=rows[y] and rows[y][1];if r then return (r.l+r.r+1)/2,(r.r-r.l+1)/2 end end
 local function rad(y)local _,v=span(y);return v or 0 end
 local widest=0
 for y=d.y0,d.y1 do widest=math.max(widest,rad(y)) end
 local n=math.max(4,math.min(12,2*math.ceil(HALF*widest/3))) -- segments on each of the four sides (even)
 local ring,prof={},{}
 for k=d.y0,d.y1+1 do
  local ca,ra=span(k-1);local cb,rb=span(k)
  local c,r
  if ca and cb then c,r=(ca+cb)/2,(ra+rb)/2 else c,r=ca or cb,ra or rb end
  local up=d.y1+1-k
  local depth=(rad(k-2)+3*rad(k-1)+3*rad(k)+rad(k+1))/8*M.BULGE
  local t=(k-d.y0)/math.max(1,tall*.35)
  local crown=t>=1 and 1 or math.max(.45,math.sqrt(1-(1-t)*(1-t)))
  local squeeze=math.max(.55,crown)
  if tall>=16 then
   local band=tall*.25
   if k-d.y0<band then local u=1-(k-d.y0)/band;up=up-band*.28*u*u end
  end
  local C,R,D,Y=ox+cx+(c-cx)*squeeze,r*squeeze,depth*crown,base+math.max(0,up)
  if mass.shore and tall>36 then
   if mass.enclosed then D=D*math.min(1,mass.H/W);Y=base+(Y-base)*math.min(1,48/tall) end
   local h=up/tall
   local taper=1-.27*h*h
   C=C+1.6*math.sin(5*h);R=R*taper;D=D*taper
  end
  prof[#prof+1]={k=k,c=C,r=R,d=D,y=Y}
 end
 -- the round lower rows of the drawing are the foot seen from above, not an undercut
 local wr,wd,cs=0,0,{}
 for i,p in ipairs(prof)do
  wr,wd=math.max(wr,p.r),math.max(wd,p.d)
  if p.y<base+tall/2 then p.r,p.d=math.max(p.r,M.STAND*wr),math.max(p.d,M.STAND*wd) end
  local sum,n=0,0;for j=math.max(1,i-5),math.min(#prof,i+5)do sum,n=sum+prof[j].c,n+1 end;cs[i]=sum/n
 end
 for i,p in ipairs(prof)do p.c=cs[i] end
 bulge(prof,'r');bulge(prof,'d')
 for _,p in ipairs(prof)do
  local C,R,D,Y=p.c,p.r,p.d,p.y
  -- The open centre tile supports actors at their feet on the first enclosing ring.
  if mass.enclosed and R>0 and D>0 then
   for _,m in ipairs(mass.members)do
    if m.mid==0x71 and not m.rockSupport and ((m.cx*16+8-C)/R)^2+((m.cy*16+16-zc)/D)^2<=1 then m.rockSupport=Y end
   end
  end
  local g={}
  for side=1,4 do
   local pts={}
   for j=0,n do
    local a=HALF*(2*j/n-1);local b=math.sqrt(1-a*a)
    if side==1 then pts[j]={C+R*a,Y,zc+D*b}
    elseif side==2 then pts[j]={C+R*b,Y,zc-D*a}
    elseif side==3 then pts[j]={C-R*a,Y,zc-D*b}
    else pts[j]={C-R*b,Y,zc+D*a} end
   end
   g[side]=pts
  end
  ring[p.k]=g
 end
 local function mix(p,q,s)return {p[1]+(q[1]-p[1])*s,p[2]+(q[2]-p[2])*s,p[3]+(q[3]-p[3])*s} end
 for y=d.y0,d.y1 do
  local run=rows[y][1]
  local c,r=span(y)
  local top,bottom=ring[y],ring[y+1]
  for side=1,4 do
   local flip=(side==2 or side==4) and -1 or 1
   for j=0,n-1 do
    local a0,a1=HALF*(2*j/n-1),HALF*(2*(j+1)/n-1)
    local u0,u1=c+flip*r*a0,c+flip*r*a1 -- the art columns this piece shows
    local am=(a0+a1)/2
    local facing=side==1 and math.sqrt(1-am*am) or side==2 and -am or side==3 and -math.sqrt(1-am*am) or am
    local shade=.84+.16*facing
    local t0,t1,b0,b1=top[side][j],top[side][j+1],bottom[side][j],bottom[side][j+1]
    local lo,hi=math.min(u0,u1),math.max(u0,u1)
    local x=lo
    repeat
     local px=math.max(run.l,math.min(run.r,math.floor(x+1e-6)))
     local p=d.set[y*W+px]
     local xe=math.min(hi,px+1)
     -- The bright stripe in a tall shore stone is a front highlight, not four stripes round its sides.
     local flank=mass.shore and tall>36 and side~=1
     local tone=flank and math.min(1,.48/math.max(.01,lum(p[1],p[2],p[3]))) or 1
     local last=p
     while xe<hi-1e-6 do -- take the next pixel too while it is the next texel of the same tile
      local q=d.set[y*W+math.floor(xe+1e-6)]
      if q and (not flank or q[1]==p[1] and q[2]==p[2] and q[3]==p[3]) and q[4]==p[4] and q[6]==p[6] and q[5]==last[5]+1 then last=q;xe=math.min(hi,math.floor(xe+1e-6)+1) else break end
     end
     local sa,sb=hi>lo and (x-u0)/(u1-u0) or 0,hi>lo and (xe-u0)/(u1-u0) or 1
     local ta,tb=p[5]+math.max(0,x-px),p[5]+math.min(xe-px,last[5]-p[5]+1)
     emit({mix(t0,t1,sa),mix(t0,t1,sb),mix(b0,b1,sb),mix(b0,b1,sa)},sub(uvOf(p[4]),ta,p[6],tb,p[6]+1),shade*tone)
     x=xe
    until x>=hi-1e-6
   end
  end
 end
 -- the top ring closes in a low point (a flat lid looked sawn off from above)
 local g=ring[d.y0]
 local c=span(d.y0)
 local p=d.set[d.y0*W+math.max(rows[d.y0][1].l,math.min(rows[d.y0][1].r,math.floor(c)))]
 local uv=sub(uvOf(p[4]),p[5]+.25,p[6]+.25,p[5]+.75,p[6]+.75)
 local east,west,south=g[2][n/2],g[4][n/2],g[1][n/2]
 local tip={(east[1]+west[1])/2,east[2]+.3*math.min((east[1]-west[1])/2,south[3]-zc),zc}
 for side=1,4 do for j=0,n-1 do emit({g[side][j],g[side][j+1],tip,tip},uv,1) end end
end
local function emitDome(mass,d,emit,uvOf,base)
 local W=mass.W
 if M.SOLID_STONES and (mass.seaBoulders or mass.boulder) and not d.solid then
  local reject=mass.boulder and not mass.owner.looseStone and mass.groundMid and not mass.groundWater and colours(mass.ts,mass.groundMid) or nil
  if reject and mass.groundTiles then
   local own={};for k in pairs(reject)do own[k]=true end;reject=own -- (colours() is shared: add to a copy)
   for mid in pairs(mass.groundTiles)do for k in pairs(colours(mass.ts,mid) or {})do reject[k]=true end end
  end
  local s=solidSet(d,W,reject)
  if s then d.set=s;d.solid=true
   for k in pairs(s)do local x,y=k%W,math.floor(k/W);d.x0,d.x1,d.y0,d.y1=math.min(d.x0,x),math.max(d.x1,x),math.min(d.y0,y),math.max(d.y1,y) end
  end
 end
 local rows={}
 for y=d.y0,d.y1 do
  local runs,x={}, d.x0
  while x<=d.x1 do
   if d.set[y*W+x] then
    local l=x
    while x<=d.x1 and d.set[y*W+x] do x=x+1 end
    runs[#runs+1]={l=l,r=x-1}
   else x=x+1 end
  end
  rows[y]=runs
 end
 if d.solid then
  local single=true
  for y=d.y0,d.y1 do if #rows[y]~=1 then single=false;break end end
  if single then return emitLoft(mass,d,rows,emit,uvOf,base) end
 end
 local function rowDepth(y,px)
  for _,r in ipairs(rows[y] or {})do
   if px>=r.l and px<=r.r+1 then
    local rad=(r.r-r.l+1)/2
    local t=(px-(r.l+r.r+1)/2)/rad
    local cap=(d.y1-d.y0+1)*(mass.seaBoulders and M.SEA_DEPTH or M.DEPTH)
    if d.solid then cap=1e9 end
    local prof=rad*M.BULGE*math.sqrt(math.max(0,1-t*t))
    return prof<cap and prof or cap,true
   end
  end
  return 0,false
 end
 local cache={}
 local function depth(k,px)
  local key2=k*4096+px
  local v=cache[key2];if v then return v end
  local a=rowDepth(k-1,px);local b=rowDepth(k,px)
  if d.solid then
   local a0,b0=a,b
   a=(rowDepth(k-2,px)+a0*2+b0)/4;b=(rowDepth(k+1,px)+b0*2+a0)/4
  end
  local up=d.y1+1-k
  v=(a+b)/2*math.min(1,up/M.FOOT)
  cache[key2]=v;return v
 end
 local ox,oz=mass.x0*16,mass.y0*16
 local zc=oz+d.y1+1
 if mass.shore then zc=oz+mass.H/2 end
 local tall=d.y1-d.y0+1
 if mass.seaBoulders and d.solid then base=base-tall/2 end
 local lean=tall>=M.BIG_FROM and M.LEAN_BIG or tall>=M.LEAN_FROM and M.LEAN or 1
 if d.solid then lean=math.min(lean,M.STONE_LEAN) end
 local round=d.solid
 local cx=(d.x0+d.x1+1)/2
 local function crown(k)
  local t=(k-d.y0)/math.max(1,tall*.35)
  if t>=1 then return 1 end
  return math.max(.45,math.sqrt(1-(1-t)*(1-t)))
 end
 local function point(px,k,sign)
  local dd=depth(k,px)
  local up=d.y1+1-k
  if round then
   local c=crown(k);dd=dd*c;px=cx+(px-cx)*math.max(.55,c)
   if tall>=16 then
    local topBand=tall*.25
    local dTop=k-d.y0
    if dTop<topBand then
     local u=1-dTop/topBand
     up=up-topBand*.28*u*u
    end
   end
  end
  local y=base+up+sign*dd*lean
  if y<base then y=base end
  return ox+px,y,zc+sign*dd
 end
 for y=d.y0,d.y1 do
  for _,r in ipairs(rows[y])do
   local px=r.l
   while px<=r.r do
    local p=d.set[y*W+px]
    local cell,lx,ly=p[4],p[5],p[6]
    local pe=px+1
    while pe<=r.r and pe-px<4 do
     local q=d.set[y*W+pe]
     if q and q[4]==cell and q[5]==lx+(pe-px) and q[6]==ly then pe=pe+1 else break end
    end
    local uv=sub(uvOf(cell),lx,ly,lx+(pe-px),ly+1)
    for _,sign in ipairs({1,-1})do
     local ax,ay,az=point(px,y,sign);local bx,by,bz=point(pe,y,sign)
     local cx,cy,cz=point(pe,y+1,sign);local dx,dy,dz=point(px,y+1,sign)
     emit({{ax-E*0,ay,az},{bx,by,bz},{cx,cy,cz},{dx,dy,dz}},uv,sign>0 and 1 or .68)
    end
    local open=true
    for q=px,pe-1 do if d.set[(y-1)*W+q] then open=false;break end end
    if open then
     local ax,ay,az=point(px,y,1);local bx,by,bz=point(pe,y,1)
     local cx,cy,cz=point(pe,y,-1);local dx,dy,dz=point(px,y,-1)
     emit({{ax,ay,az},{bx,by,bz},{cx,cy,cz},{dx,dy,dz}},uv,1)
    end
    if d.solid then
     local function cap(x,sh)
      local ax,ay,az=point(x,y,1);local bx,by,bz=point(x,y+1,1)
      local cx2,cy2,cz2=point(x,y+1,-1);local dx,dy,dz=point(x,y,-1)
      emit({{ax,ay,az},{bx,by,bz},{cx2,cy2,cz2},{dx,dy,dz}},uv,sh)
     end
     if px==r.l then cap(px,.8) end
     if pe==r.r+1 then cap(pe,.8) end
     if not open then
      for q=px,pe-1 do if not d.set[(y-1)*W+q] then
       local ax,ay,az=point(q,y,1);local bx,by,bz=point(q+1,y,1)
       local cx2,cy2,cz2=point(q+1,y,-1);local dx,dy,dz=point(q,y,-1)
       emit({{ax,ay,az},{bx,by,bz},{cx2,cy2,cz2},{dx,dy,dz}},uv,1)
      end end
     end
    end
    px=pe
   end
  end
 end
end

local function build(mass,cells)
 if mass.columns~=nil then return mass.columns end
 mass.columns=false
 if not picture(mass,cells) then return false end
 local W,H,pic=mass.W,mass.H,mass.pic
 extractDomes(mass,cells)
 local cols={}
 local low=mass.object or (mass.seaBoulders and mass.sea)
 local function floorFor(X,yb)
  if mass.shore then return 0 end
  local base=mass.foot or 0
  if cells and not mass.object then
   local cx=mass.x0+math.floor(X/16)
   local cy=mass.y0+math.floor(yb/16)
   for k=0,6 do
    local n=cells[key(cx,cy+k)]
    if n and n.mass~=mass and n.shape and n.shape.kind~='water' and n.shape.kind~='cliff' then base=n.floorHigh or n.base or base;break end
    if not n then break end
   end
   local own=cells[key(cx,cy)]
   if own and own.mass==mass and own.base and own.base<base then base=own.base end
  end
  return base
 end
 mass.floorAt=function(d)return floorFor(math.floor((d.x0+d.x1)/2),d.y1) end
 for X=0,W-1 do
  local runs={}
  local y=0
  while y<H do
   if pic[y*W+X] then
    local y0=y
    while y<H and pic[y*W+X] do y=y+1 end
    runs[#runs+1]={y0,y-1}
   else y=y+1 end
  end
  if #runs>0 then
   local list={}
   if not low then runs={{runs[1][1],runs[#runs][2]}} end
   for _,r in ipairs(runs)do
    local ymin,yb=r[1],r[2]
    local Y=yb
    if low then
     local want=math.min(M.FACE,math.max(1,math.floor((yb-ymin+1)/2)))
     while Y>=ymin and (yb-Y)<want and pic[Y*W+X] do Y=Y-1 end
    elseif mass.wally and cells then
     while Y>=ymin and (yb-Y)<M.FACE and pic[Y*W+X] do Y=Y-1 end
     local function wide(c)
      if not mass.sheer[c] then return false end
      local l,r=cells[key(c.cx-1,c.cy)],cells[key(c.cx+1,c.cy)]
      if not (l and r and l.mass==mass and r.mass==mass and mass.sheer[l] and mass.sheer[r]) then return false end
      if not (l.mid==c.mid and r.mid==c.mid) then return false end
      local ll,rr=cells[key(c.cx-2,c.cy)],cells[key(c.cx+2,c.cy)]
      return (ll and ll.mass==mass and mass.sheer[ll]) or (rr and rr.mass==mass and mass.sheer[rr]) or false
     end
     local Y2=Y
     while Y2>=ymin and (yb-Y2)<M.TALL do
      local p=pic[Y2*W+X]
      if p and p[4].mid<0x100 and wide(p[4]) then Y2=Y2-1 else break end
     end
     if Y2<ymin then Y=Y2 end
    else
     while Y>=ymin and (yb-Y)<M.FACE and pic[Y*W+X] do Y=Y-1 end
    end
    local h=yb-Y
    local top={}
    for yy=ymin,Y do if pic[yy*W+X] then top[#top+1]=yy end end
    local cap=nil
    if #top==0 and h>0 then
     if h>M.FACE then cap=M.CAP elseif low then cap=math.max(3,math.min(8,h)) end
    end
    local entry={yb=yb,h=h,ymin=ymin,wallTop=h>0 and Y+1 or nil,top=top,base=floorFor(X,yb),cap=cap,
     back=#top>0 and (top[1]+h) or (cap and (yb+1-cap)) or (yb+1)}
    if cells and not mass.object and h>0 then
     local cx=mass.x0+math.floor(X/16)
     local r=math.floor(((cap and ymin or entry.back)-1)/16)
     for k=0,6 do
      local n=cells[key(cx,mass.y0+r-k)]
      if not n then break end
      if n.mass~=mass then
       local nb=n.floorHigh or n.base
       if nb and nb>entry.base+h and nb-(entry.base+h)<=M.APRON then entry.north=nb end
       if cap and nb and nb>=entry.base+h and (yb+1-ymin)<=M.LIDMAX then entry.cap=yb+1-ymin;entry.back=ymin;entry.lidToFloor=true end
       break
      end
     end
    end
    list[#list+1]=entry
   end
   cols[X]=list
  end
 end
 mass.columns=cols
 mass.tall=0
 for _,list in pairs(cols)do for _,c in ipairs(list)do if c.h>M.FACE then mass.tall=mass.tall+1 end end end
 if cells then mass.foot=mass.foot or foot(mass,cells) end
 return cols
end

function M.ground(mass,cells,cell)
 if mass.seaBoulders and cell then
  mass.cellGround=mass.cellGround or {}
  local g=mass.cellGround[cell]
  if g==nil then
   local wet={}
   for dy=-1,1 do for dx=-1,1 do
    local n=(dx~=0 or dy~=0) and cells[key(cell.cx+dx,cell.cy+dy)]
    if n and n.mass~=mass and n.pair==cell.pair and n.shape and n.shape.kind=='water' and n.ts.midToSlot[n.mid] then
     local w=(dx==0 or dy==0) and 2 or 1
     wet[n.mid]=(wet[n.mid] or 0)+w
    end
   end end
   local best,top
   for mid,v in pairs(wet)do if not top or v>top or (v==top and mid<best) then best,top=mid,v end end
   g=best or false
   mass.cellGround[cell]=g
  end
  if g then return g,true end
  if mass.seaBoulders then
   local m=seaGround(mass,cells)
   if m then return m,true end
  end
 end
 if mass.groundMid~=nil then return mass.groundMid or nil,mass.groundWater end
 local votes,wet,wetTs={}, {}, {}
 for _,c in ipairs(mass.members)do
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
   local n=cells[key(c.cx+d[1],c.cy+d[2])]
   if n and n.mass~=mass and n.pair==c.pair and n.shape and not n.boundary and n.ts.midToSlot[n.mid] then
    if (n.shape.kind=='flat' or n.shape.kind=='grass') and (n.collision==0 or (M.caves and n.collision~=nil and n.collision~=7 and n.collision~=255)) then votes[n.mid]=(votes[n.mid] or 0)+1
    elseif n.shape.kind=='water' then wet[n.mid]=(wet[n.mid] or 0)+1;wetTs[n.mid]=n.ts end
   end
  end
 end
 local function pick(t)local best,top;for mid,v in pairs(t)do if not top or v>top or (v==top and mid<best) then best,top=mid,v end end;return best end
 local land,sea=pick(votes),pick(wet)
 if not land and sea and V.require('Gen3Rock').FLANKRUN[mass.mapId or ''] then
  if M._plainFor~=cells then
   M._plainFor=cells
   local blueOf,count,tsOf={}, {}, {}
   for _,n in pairs(cells)do
    if n.shape and n.shape.kind=='water' and n.ts and n.ts.imageData and n.ts.midToSlot[n.mid] and not n.boundary then
     count[n.mid]=(count[n.mid] or 0)+1;tsOf[n.mid]=n.ts
    end
   end
   local best,bb,bc
   for mid,ts in pairs(tsOf)do
    local slot=ts.midToSlot[mid];local ox,oy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
    local blue=0
    for y=0,15 do for x=0,15 do local r,_,b=ts.imageData:getPixel(ox+x,oy+y);if b>r+.12 then blue=blue+1 end end end
    if not bb or blue>bb or (blue==bb and (count[mid]>bc or (count[mid]==bc and mid<best))) then best,bb,bc=mid,blue,count[mid] end
   end
   M._plain=best
  end
  if M._plain then sea=M._plain end
 end
 mass.groundMid=land or sea or false
 mass.groundWater=(not land and sea) and true or false
 return mass.groundMid or nil,mass.groundWater
end

local DOOR={[0x60]=true,[0x69]=true,[0x6E]=true,[0x6F]=true,[0x8D]=true}
function M.usable(mass,cells,cell)
 if cell and DOOR[cell.behavior or -1] then return true end -- append draws a cave threshold flat, also in low rock
 if V.require('Gen3Rock').handles(mass,cells) then return true end
 local cols=build(mass,cells)
 if cols and mass.boulder and #mass.domes>0 then return true end -- a boulder is its dome: it has no wall columns to be tall enough
 return cols and (not mass.wally or mass.tall>=M.MINTALL) and true or false
end

local function emitMass(mass,emit,uvOf,cell)
 local cols=mass.columns
 local W,H,pic=mass.W,mass.H,mass.pic
 local ox,oz=mass.x0*16,mass.y0*16
 local function owns(X,Y)
  return not cell or (mass.x0+math.floor(X/16)==cell.cx and mass.y0+math.floor(Y/16)==cell.cy)
 end
 for X=0,W-1 do
  for _,col in ipairs(cols[X] or {})do
   if owns(X,col.yb) then
   local x=ox+X
   local h=col.h
   local zf=oz+col.yb+1
   local base=col.base or 0
   if h>0 then
    local Y=col.wallTop
    while Y<=col.yb do
     local p=pic[Y*W+X]
     local Y2=Y
     while Y2<col.yb do
      local n=pic[(Y2+1)*W+X]
      if p and n and n[4]==p[4] and n[6]==pic[Y2*W+X][6]+1 then Y2=Y2+1 else break end
     end
     if p then
      local c,lx=p[4],p[5]
      local lower,upper=base+(col.yb-Y2),base+(col.yb+1-Y)
      local t=sub(uvOf(c),lx,p[6],lx+1,pic[Y2*W+X][6]+1)
      emit({{x-E,upper,zf},{x+1+E,upper,zf},{x+1+E,lower,zf},{x-E,lower,zf}},t,.92)
      if col.cap then
       local zb=zf-col.cap
       emit({{x+1+E,upper,zb},{x-E,upper,zb},{x-E,lower,zb},{x+1+E,lower,zb}},t,.68)
      end
     end
     Y=Y2+1
    end
   end
   if h>0 then
    for _,n in ipairs(cols[X+1] or {})do
     if n.h>0 and n.yb~=col.yb and math.abs(n.yb-col.yb)<=M.SEAM and n.ymin<=col.yb and n.yb>=col.ymin then
      local zn=oz+n.yb+1
      local hi=base+math.min(h,n.h)
      local wp=pic[col.yb*W+X] or pic[col.wallTop*W+X]
      if wp and hi>base then
       local u=sub(uvOf(wp[4]),wp[5],wp[6],wp[5]+1,wp[6]+1)
       local za,zb2=math.min(zf,zn),math.max(zf,zn)
       emit({{x+1,hi,za},{x+1,hi,zb2},{x+1,base,zb2},{x+1,base,za}},u,.8)
       emit({{x+1,hi,zb2},{x+1,hi,za},{x+1,base,za},{x+1,base,zb2}},u,.8)
      end
     end
    end
   end
   if h>0 and #col.top>0 and not col.cap then
    for _,n in ipairs(cols[X+1] or {})do
     if n.h>0 and #n.top>0 and not n.cap and n.back~=col.back and math.abs(n.back-col.back)<=M.SEAM and n.ymin<=col.yb and n.yb>=col.ymin then
      local hi=base+math.min(h,n.h)
      local bp=pic[col.wallTop*W+X]
      if bp and hi>base then
       local u=sub(uvOf(bp[4]),bp[5],bp[6],bp[5]+1,bp[6]+1)
       local za,zb2=oz+math.min(col.back,n.back),oz+math.max(col.back,n.back)
       emit({{x+1,hi,za},{x+1,hi,zb2},{x+1,base,zb2},{x+1,base,za}},u,.7)
       emit({{x+1,hi,zb2},{x+1,hi,za},{x+1,base,za},{x+1,base,zb2}},u,.7)
      end
     end
    end
   end
   local top=col.top
   local i=1
   while i<=#top do
    local Y=top[i]
    local p=pic[Y*W+X]
    local j=i
    while top[j+1]==top[j]+1 do
     local n=pic[top[j+1]*W+X]
     if n and p and n[4]==p[4] and n[6]==pic[top[j]*W+X][6]+1 then j=j+1 else break end
    end
    local Y2=top[j]
    if p then
     local c,lx=p[4],p[5]
     local z0,z1=oz+Y+h,oz+Y2+1+h
     local y=base+h
     emit({{x-E,y,z0},{x+1+E,y,z0},{x+1+E,y,z1},{x-E,y,z1}},sub(uvOf(c),lx,p[6],lx+1,pic[Y2*W+X][6]+1),1)
    end
    i=j+1
   end
   if col.cap then
    local tp=pic[col.wallTop*W+X]
    if tp then
     local t=sub(uvOf(tp[4]),tp[5],tp[6],tp[5]+1,tp[6]+1)
     local y=base+h
     emit({{x-E,y,zf-col.cap},{x+1+E,y,zf-col.cap},{x+1+E,y,zf},{x-E,y,zf}},t,1)
    end
   end
   if col.north and col.wallTop then
    local bp=pic[col.wallTop*W+X]
    if bp then
     local u=sub(uvOf(bp[4]),bp[5],bp[6],bp[5]+1,bp[6]+1)
     local z0=oz+(col.top[1] or col.ymin)
     local zb=oz+col.back
     emit({{x+1+E,col.north,z0},{x-E,col.north,z0},{x-E,base+h,z0},{x+1+E,base+h,z0}},u,.8)
     emit({{x-E,col.north,z0},{x+1+E,col.north,z0},{x+1+E,base+h,z0},{x-E,base+h,z0}},u,.8)
     if zb>z0 then emit({{x-E,base+h,z0},{x+1+E,base+h,z0},{x+1+E,base+h,zb},{x-E,base+h,zb}},u,1) end
    end
   end
   if h>0 and #top>0 and not col.cap then
    local bp=pic[col.wallTop*W+X]
    if bp then
     local u=sub(uvOf(bp[4]),bp[5],bp[6],bp[5]+1,bp[6]+1)
     local zb=oz+col.back
     emit({{x+1+E,base+h,zb},{x-E,base+h,zb},{x-E,base,zb},{x+1+E,base,zb}},u,.6)
    end
   end
   if h>0 and (#top>0 or col.cap) then
    local wp=pic[col.wallTop*W+X]
    if wp then
     local u=sub(uvOf(wp[4]),wp[5],wp[6],wp[5]+1,wp[6]+1)
     for _,s in ipairs({-1,1}) do
      local nh=0
      for _,n in ipairs(cols[X+s] or {})do
       if n.ymin<=col.yb and n.yb>=col.ymin then nh=math.max(nh,n.h) end
      end
      if nh<h then
       local xs=s<0 and x or x+1
       local zb,zfront=oz+col.back,zf
       local lo,hi=base+nh,base+h
       if s<0 then emit({{xs,hi,zb},{xs,hi,zfront},{xs,lo,zfront},{xs,lo,zb}},u,.78)
       else emit({{xs,hi,zfront},{xs,hi,zb},{xs,lo,zb},{xs,lo,zfront}},u,.84) end
      end
     end
    end
   end
   end
  end
 end
 if mass.foam then
  local rows={}
  for _,f in ipairs(mass.foam)do if owns(f[1],f[2]) then local r=rows[f[2]] or {};rows[f[2]]=r;r[#r+1]=f end end
  for Y,list in pairs(rows)do
   table.sort(list,function(a,b)return a[1]<b[1] end)
   local i=1
   while i<=#list do
    local f=list[i];local j=i
    while list[j+1] and list[j+1][1]==list[j][1]+1 and list[j+1][3]==f[3] and list[j+1][4]==list[j][4]+1 do j=j+1 end
    local x0=ox+f[1];local x1=ox+list[j][1]+1
    local z0,z1=oz+Y,oz+Y+1
    local y=(mass.foot or 0)+.12
    emit({{x0,y,z0},{x1,y,z0},{x1,y,z1},{x0,y,z1}},sub(uvOf(f[3]),f[4],f[5],list[j][4]+1,f[5]+1),1)
    i=j+1
   end
  end
 end
 for _,d in ipairs(mass.domes or {})do
  -- Anchor to an occupied pixel: the bottom centre can be outside an L-shaped mass.
  if not d.anchorX then
   local x=d.x0
   while x<=d.x1 and not d.set[d.y1*W+x] do x=x+1 end
   d.anchorX,d.anchorY=x,d.y1
  end
  if owns(d.anchorX,d.anchorY) then
  local base=mass.foot or 0
  if mass.floorAt then base=mass.floorAt(d) end
  emitDome(mass,d,emit,uvOf,base)
  end
 end
 return true
end
-- a doorway in rock is never rock: its own dark tile flat on the ground, so the player walks into it
local function door(emit,uvFor,c)
 local g=uvFor(c.ts,c.mid)
 if not g then return end
 -- the threshold tile's foot rows are a grey step; only its dark middle goes on the floor
 do local u=g;local function at(a,b)local function m(j)return u[1][j]*(1-a)*(1-b)+u[2][j]*a*(1-b)+u[3][j]*a*b+u[4][j]*(1-a)*b end;return {m(1),m(2)} end;g={at(.3,.3),at(.7,.3),at(.7,.7),at(.3,.7)} end
 local f,x,z=(c.floorHigh or c.base or 0)+.02,c.cx*16,c.cy*16
 emit({{x,f,z},{x+16,f,z},{x+16,f,z+16},{x,f,z+16}},g,1)
end
function M.append(mass,cells,emit,uvFor,cell)
 if mass and mass.blocksOwned then return true end
 if cell and DOOR[cell.behavior or -1] then door(emit,uvFor,cell);return true end
 local Rock=V.require('Gen3Rock')
 if Rock.audit and not mass.audited then
  Rock.checkFloat(mass,cells,Rock.handles(mass,cells) and 'Gen3Rock.append' or 'Gen3Mass.emitMass',function(c,e)return M.append(mass,cells,e,uvFor,c)end)
 end
 if Rock.handles(mass,cells) then return Rock.append(mass,cells,emit,uvFor,cell) end
 if not build(mass,cells) then return false end
 if mass.groundMid==nil then M.ground(mass,cells) end -- a boulder's skin leaves out the colours of its ground: know the ground before its first piece is drawn
 mass.uvs=mass.uvs or {}
 local uvs=mass.uvs
 return emitMass(mass,emit,function(c)
  local u=uvs[c];if not u then u=uvFor(c.ts,c.mid);uvs[c]=u end
  return u
 end,cell)
end

function M.appendObject(o,emit)
 if not (M.enabled and o.ts and o.ts.imageData) then return nil end
 if not o.mass then
  local members={};for _,c in ipairs(o.cells)do members[#members+1]=c end
  for _,c in ipairs(o.tops)do members[#members+1]=c end
  o.mass={members=members,x0=o.x0,y0=o.top,x1=o.x1,y1=o.y1,ts=o.ts,object=true,masks=o.masks,foot=0,seaBoulders=o.water and true or nil}
 end
 local mass=o.mass
 if not build(mass,nil) then return nil end
 local ts=o.ts
 local uvs={}
 local n=0
 local function uvOf(c)
  local u=uvs[c]
  if not u then
   local ox,oy=origin(ts,c.mid)
   local w,h=ts.cols*16,ts.rows*16
   u={{ox/w,oy/h},{(ox+16)/w,oy/h},{(ox+16)/w,(oy+16)/h},{ox/w,(oy+16)/h}}
   uvs[c]=u
  end
  return u
 end
 local Rock=V.require('Gen3Rock')
 if Rock.audit and not mass.audited then
  Rock.checkFloat(mass,nil,'Gen3Mass.appendObject',function(_,e)emitMass(mass,e,uvOf,nil)end,function()
   local g=math.huge
   for _,list in pairs(mass.columns or {})do for _,col in ipairs(list)do g=math.min(g,col.base or 0) end end
   return g==math.huge and 0 or g
  end)
 end
 emitMass(mass,function(v,t,shade)n=n+1;emit(v,t,shade)end,uvOf)
 return n
end

return M
