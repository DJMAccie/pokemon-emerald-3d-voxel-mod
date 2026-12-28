-- Gen3Blocks
local V=...
local Budget=V.require('BuildBudget')
local M={enabled=true,LEAN=.065,FILLET=5,FILLET_CUTS={.4,1,1.8,2.8,4,5},SEAM=.25}
M.UP_FACES=true
M.LID_REACH=3
M.TOP_LUM=.06
M.SHADE={[1]=.83,[2]=.81,[3]=.89,[4]=.77} -- east, west, south, north faces
M.RAMPS=true
M.STEPS=true -- an arrow tile is one step (wall art 1:1) instead of a 45-degree wedge (stretches the art 1.41x; Petya: no stretched tiles)
M.STAIR_SIDES=false
M.count=0
local okP,PinData=pcall(V.require,'Gen3PinData')
if not okP then PinData=nil end
local function key(x,y)return x..':'..y end
local DIRS={{1,0},{-1,0},{0,1},{0,-1}}
local RVS={{2,3},{4,1},{3,4},{1,2}}
local besideHeight

function M.pinned(def)
 local E=V.require('Gen3Elevation')
 return M.enabled and E.BLOCKS_ON and E.PINS_ON and def and def.id and not E.PIN_SKIP[def.id] and PinData and PinData.of(def) and true or false
end

-- The sandy corners around a secret-base ledge belong to its rim, even when pinned as objects.
local function sandEnd(c,cells)
 if c.primary~='general' or c.shape.kind~='cliff' then return end
 if c.mid~=0xA3 and c.mid~=0xAB and c.mid~=0xAC then return end
 local up,side=cells[key(c.cx,c.cy-1)],cells[key(c.cx+1,c.cy)]
 return (c.mid==0xA3 and side and side.mid==0x81) or
        (c.mid==0xAB and ((side and side.mid==0x89) or (up and up.mid==0x89))) or
        (c.mid==0xAC and up and (up.mid==0x82 or up.mid==0x8A))
end
-- A rock tile pinned as a prop ("o<h>") below a ledge and beside its east or west slope is the foot of that ledge, not a loose stone.
local function ledgeEnd(c,cells)
 local up=cells[key(c.cx,c.cy-1)]
 -- 0x0BE is the inner corner of a terrace rim, never a loose stone.
 if sandEnd(c,cells) or c.shape.coastalRidge or c.primary=='general' and c.mid==0x0BE and c.collision==7 then return true end
 if c.ownRock then return end
 if not (c.shape.kind=='cliff' and up and up.shape and up.shape.kind=='cliff' and up.collision==7 and not (up.floor and up.floor.object)) then return end
 for dx=-1,1,2 do
  local n=cells[key(c.cx+dx,c.cy)];local f=n and n.floor
  if f and f.cls=='FACE' and (f.dir=='E' or f.dir=='W') then return true end
 end
end
-- A small rock that the height drawing pins as a prop ("o<h>": its foot row stands on the ground) is one object.
-- The drawing leaves its cap row at that ground height. As blocks those cells are a flat lid painted with rock, and
-- the rock itself stops at the row border. So the cells of such a rock at or below its foot are no blocks: the
-- drawer of the rock takes them and the ground runs on under them. Runs after Gen3Mass.prepare.
M.ROCK_W,M.ROCK_H=2,3 -- the largest loose rock in the art, in tiles
function M.objectRocks(masses)
 for _,mass in ipairs(masses)do
  if mass.x1-mass.x0<M.ROCK_W and mass.y1-mass.y0<M.ROCK_H then
   local foot
   for _,m in ipairs(mass.members)do
    if m.mass==mass and not m.blocks and m.floor and m.floor.object then foot=math.max(foot or -1e9,m.base or 0) end
   end
   if foot and not mass.seaBoulders then mass.propRock=true end -- read by Gen3Rock.handles
   for _,m in ipairs(mass.members)do
    if foot and m.mass==mass and m.blocks and m.shape.kind=='cliff' and (m.base or 0)<=foot+.5 then m.blocks=nil;M.count=M.count-1 end
   end
  end
 end
end
-- Straight cliff edges that the tile tables call floor, and the north rim 0x06C that can be walked on. Where the height
-- drawing has a cliff arrow they are rock: as floor they lie half a course too low (a square pit in the edge).
local EDGE={general__facility={[0x33B]=7,[0x33D]=7},general__fallarbor={[0x23A]=7,[0x242]=7}}
function M.drawnEdge(c,def,x,y)
 local e=EDGE[c.pair];local rim=c.primary=='general' and c.mid==0x06C and c.collision==0
 if not (rim or e and e[c.mid]==c.collision) then return end
 local p=PinData and PinData.of(def);local a=p and p.arrows and p.arrows[x..':'..y]
 return a and not a.stairs and #a.dir==1 and {kind='cliff',height=32,ground=1,cap=c.mid,side=c.mid,rim=rim} or nil
end
-- Secret bases: the rim round the room and the rock behind it are one wall, also beside the exit. Same ids in all six tilesets.
local SECRET_ROCK={}
for _,m in ipairs({0x201,0x202,0x203,0x205,0x207,0x209,0x20B,0x20D,0x20F,0x210,0x211,0x212,0x213})do SECRET_ROCK[m]=true end
function M.secretRock(c)return c.primary=='secret_base' and c.collision==7 and SECRET_ROCK[c.mid] or false end
-- The boulder (a round bush in the tree and shrub bases): one low dome on the floor, its picture laid over it as seen from the front.
local SECRET_MOUND={[0x20E]=true,[0x214]=true}
function M.secretMound(c)return c.primary=='secret_base' and SECRET_MOUND[c.mid] and c.ts and c.ts.midToSlot[c.mid] and not c.prop and true or false end
-- The boulder can be walked on, and the owner of the base stands on it: centre and floor of each one in the scene.
function M.mounds(cells)
 local list
 for _,c in pairs(cells)do
  if c.primary=='secret_base' and M.secretMound(c) then list=list or {};list[#list+1]={c.cx*16+8,c.cy*16+8} end
 end
 return list
end
-- How far (0..1) an actor with its middle at x,z has climbed a boulder.
function M.climb(list,x,z)
 local t=0
 for _,m in ipairs(list)do t=math.max(t,1-math.sqrt((x-m[1])^2+(z-m[2])^2)/14) end
 return t*t*(3-2*t)
end
M.MOUND=8
function M.mound(c,emit,uvFor)
 local uv=uvFor(c.ts,c.mid);if not uv then return end
 local x,z,T=c.cx*16+8,c.cy*16+8.5,c.base or 0
 local rings={{0,M.MOUND},{.4,7.4},{.72,5.7},{.92,3.2},{1,0}} -- share of the radius, height
 local N=16
 local function point(k,i)
  local a=i/N*2*math.pi;local s,q=rings[k][1],rings[k][1]*.9+.1*(1-rings[k][2]/8)
  local sx,sz=math.sin(a),math.cos(a)
  local u,v=8+6.3*q*sx,9.5+(sz>0 and 5.2 or 3.8)*q*sz
  return {x+7*s*sx,T+rings[k][2],z+6.8*s*sz},{uv[1][1]+(uv[2][1]-uv[1][1])*u/16,uv[1][2]+(uv[3][2]-uv[1][2])*v/16}
 end
 for k=1,#rings-1 do for i=0,N-1 do
  local a,ta=point(k,i);local b,tb=point(k,i+1);local d,td=point(k+1,i);local e,te=point(k+1,i+1)
  emit({a,d,e,b},{ta,td,te,tb},({1,.98,.94,.88})[k])
 end end
end
-- The pit of two cells in some bases: the dark pixels of its own picture lie PIT units deep, the ragged floor edge stays up.
M.PIT=10
local SECRET_PIT={[0x222]=true,[0x223]=true}
function M.secretPit(c)return c.primary=='secret_base' and SECRET_PIT[c.mid] and c.ts and c.ts.imageData and c.ts.midToSlot[c.mid] and true or false end
local function pitDark(c,px,py) -- outside this cell: only the other half of the pit is dark
 local ts,slot=c.ts,c.ts.midToSlot[c.mid]
 if px<0 or px>15 then return false end
 if py<0 or py>15 then return (c.mid==0x222 and py>15) or (c.mid==0x223 and py<0) end
 local r,g,b=ts.imageData:getPixel(slot%ts.cols*16+px,math.floor(slot/ts.cols)*16+py)
 return math.max(r,g,b)<.42 and math.max(r,g,b)-math.min(r,g,b)<.06
end
function M.pit(c,emit,uvFor)
 local uv=uvFor(c.ts,c.mid);if not uv then return end
 local x,z,T=c.cx*16,c.cy*16,c.base or 0;local B=T-M.PIT
 local function at(u,v)return {uv[1][1]+(uv[2][1]-uv[1][1])*u/16,uv[1][2]+(uv[3][2]-uv[1][2])*v/16} end
 for py=0,15 do
  local a=0
  while a<16 do
   local dark=pitDark(c,a,py);local e=a+1
   while e<16 and pitDark(c,e,py)==dark do e=e+1 end
   local y=dark and B or T
   emit({{x+a,y,z+py},{x+e,y,z+py},{x+e,y,z+py+1},{x+a,y,z+py+1}},{at(a,py),at(e,py),at(e,py+1),at(a,py+1)},dark and .7 or 1)
   if dark then
    local function side(ax,az,bx,bz,shade)local t=at(a+.5,py+.5);emit({{ax,B,az},{bx,B,bz},{bx,T,bz},{ax,T,az}},{t,t,t,t},shade) end
    if not pitDark(c,a-1,py) then side(x+a,z+py+1,x+a,z+py,.95) end
    if not pitDark(c,e,py) then side(x+e,z+py,x+e,z+py+1,.95) end
    for k=a,e-1 do
     if not pitDark(c,k,py-1) then side(x+k,z+py,x+k+1,z+py,1.1) end
     if not pitDark(c,k,py+1) then side(x+k+1,z+py+1,x+k,z+py+1,.85) end
    end
   end
   a=e
  end
 end
end
-- The white rails of the museum stairs share their tile with the rock beside them: they stay stairs.
local STAIR_RAIL={[0x219]=true,[0x21C]=true,[0x221]=true,[0x224]=true}
function M.prepare(cells,regions,def)
 M.count=0
 local on=M.pinned(def)
 for _,c in pairs(cells)do c.blocks=nil end
 if not on then return 0 end
 M.looseStones(cells);Budget.check()
 -- A blocked tile without a kind of its own (in a cave it becomes cave wall later, Gen3BuildCells; outdoors a grass corner of a cliff).
 -- Where the height drawing pins it as a rock face it is rock like the wall it stands in: left out, it is a pit.
 local cave=V.require('Gen3Rock').isCave(def)
 for _,c in pairs(cells)do
  local s=c.shape
  -- Raised shore caps and ramped water belong to the rock, so their painted foam stays at sea level.
  local coast=c.floor and s and (
   (s.kind=='water' and c.floor.dir and ((c.mid==0x170 and c.pair=='general__mossdeep')
    or (c.mid==0x2CB and c.pair=='general__lilycove' and c.collision==7)))
   or (s.kind=='water' and c.mid==0x242 and c.pair=='general__lilycove' and c.collision==7 and (c.floor.height or 0)>0)
   or (s.kind=='flat' and c.primary=='general' and (c.mid==0x15E or c.mid==0x15F) and c.collision==7 and (c.floor.height or 0)>0))
  if coast then
   c.mid=0x075;s={kind='cliff',cap=0x071,side=0x075};c.shape=s
  end
  -- The arch above a door in the red cliff can be walkable in the map data; it is rock all the same.
  if c.mid==0x256 and c.pair=='general__lavaridge' and s and s.kind=='flat' and c.floor then
   c.mid=0x274;s={kind='cliff',cap=0x271,side=0x274};c.shape=s;c.collision=7
  end
  local face=s and s.kind=='flat' and (cave or c.primary=='general' and not s.reviewedSurface) and c.collision==7 and c.floor and c.floor.cls=='FACE'
   and not (c.prop or c.stairs or c.object or c.objectTop or c.civic or c.bldModel or c.column or c.noFurniture)
   and not (c.pair=='general__lilycove' and STAIR_RAIL[c.mid])
  for dx=-1,1 do -- but a wall tile under a door row stays open floor (Gen3BuildCells), so it is no rock
   local m=face and cells[key(c.cx+dx,c.cy-1)];if m and m.collision==114 then face=false end
  end
  if cave and s and s.kind=='flat' and M.secretRock(c) and not c.prop then face=true end
  if s and (s.kind=='cliff' or s.kind=='caveWall' or s.kind=='rock' or face) and (coast or s.rim or c.collision==nil or c.collision==7) and not s.stones and not s.stoneMask and not s.seaRock and not s.sea and not (c.floor and c.floor.object and not ledgeEnd(c,cells)) and not c.looseStone and c.ts and c.ts.midToSlot[c.mid] then
   local mine=c.boundary and true or false
   if not mine then
    for _,r in ipairs(regions)do
     local lx,ly=c.cx-r.x,c.cy-r.y
     if lx>=0 and ly>=0 and lx<r.w and ly<r.h then mine=M.pinned(r.def);break end
    end
   end
   if mine then c.blocks=true;M.count=M.count+1 end
   -- Outdoors it is drawn as the cliff it is: as floor it had no wall on a side where another block stands lower.
   if mine and face and not cave then c.shape={kind='cliff',height=32,ground=s.ground,cap=c.mid,side=c.mid} end
  end
 end
 for _,c in pairs(cells)do
  local mass=c.mass
  if mass and c.blocks and not mass.blocksMass then
   mass.blocksMass=true
   for _,m in ipairs(mass.members)do
    if not m.blocks then
     if m.shape and m.shape.kind=='cliff' and m.ts and m.ts.midToSlot[m.mid] then m.blocks=true;M.count=M.count+1
     else m.blocksSkip=true;local o=m.object or m.objectTop;if o then o.merged=nil end end
    end
   end
  end
 end
 Budget.check();M.liftSpots(cells);Budget.check()
 M.arrowRamps(cells,regions);Budget.check()
 if M.RAMPS then M.buildRamps(cells);Budget.check() end
 V.require('Gen3Parapet').shoulders(cells) -- the shoulders beside Sootopolis' stair flights slope down with them
 -- Join loose eastern shore strips and projecting end caps to their plateau.
 for _,c in pairs(cells)do
  if c.pair=='general__mossdeep' and (c.mid==0x17C or c.mid==0x176) and c.shape.seaRock and not c.blocks then
   local x,y=c.cx,c.cy
   local w,e=cells[key(x-1,y)],cells[key(x+1,y)]
   local a,b=cells[key(x,y-1)],cells[key(x,y+1)]
   local strip=c.mid==0x17C and w and w.mid==0x071 and ((a and a.mid==c.mid) or (b and b.mid==c.mid))
   local tip=c.mid==0x176 and w and w.mid==0x33C and b and b.mid==0x184
   local high=strip and w.base or tip and b.base
   if high and e and e.shape.kind=='water' and high-e.base==16 then
    c.shape={kind='cliff',coastalRidge=true};c.blocks=true;M.count=M.count+1
    c.ramp={high,e.base,e.base,high,comp={c},slope=true}
   end
  end
 end
 if M.SLOPES then M.buildSlopes(cells);Budget.check() end
 M.lowerArches(cells)
 return M.count
end
-- Loose stones (Petya 2026-11-03): a stone tile from M.STONES, in a group of at most 2x2 on level floor, is no block
-- but a round boulder (Gen3Mass domes). Tiles under 0x200 are listed under the primary tileset, the rest under the secondary.
M.LOOSE=true
local function set(t)local r={};for _,v in ipairs(t)do r[v]=true end;return r end
M.STONES={
 general=set({0x093,0x094,0x09B,0x09C,0x0DF,0x0E0,0x0E1,0x0E2}),
 fallarbor=set({0x219,0x21A,0x223}), -- ash stones (Route 113)
}
function M.isStone(c)
 local t=M.STONES[c.mid<0x200 and (c.primary or 'general') or (c.secondary or '')]
 return t and t[c.mid] or false
end
function M.looseStones(cells)
 if not M.LOOSE then return end
 local function stone(c)local s=c and c.shape
  return s and (s.kind=='cliff' or s.kind=='rock') and (c.collision==nil or c.collision==7) and not s.stoneMask and not s.seaRock and c.ts and c.ts.midToSlot[c.mid] and M.isStone(c) end
 -- A 2x2 boulder on four object pins owns its footprint even beside a higher
 -- terrace or straddling a load boundary (missing cells outside loaded bounds).
 local seen,checked={},{}
 local function boulder(c)
  if not (c.floor and c.floor.object and c.primary=='general' and c.shape and c.shape.kind=='cliff' and c.collision==7 and not c.boundary) then return end
  for _,b in ipairs(PinData and PinData.BOULDERS or {})do for i=1,4 do
   if b[i]==c.mid and (not b.pair or b.pair==c.pair) then
    local ox,oy=c.cx-(i-1)%2,c.cy-(i>2 and 1 or 0)
    local id=key(ox,oy)..':'..b[1]..':'..b[2]
    if not checked[id] then
     checked[id]=true
     local loaded,ok={},true
     for j=1,4 do
      local q=cells[key(ox+(j-1)%2,oy+(j>2 and 1 or 0))]
      if not (c.ts and c.ts.midToSlot[b[j]]) then ok=false
      elseif q then
       ok=ok and q.ts==c.ts and q.mid==b[j] and q.floor and q.floor.object and q.base==c.base and not q.boundary
        and not (q.prop or q.object or q.objectTop) and q.shape and q.shape.kind=='cliff' and q.collision==7
       loaded[#loaded+1]=q
      end
     end
     if ok then return b,ox,oy,loaded end
    end
   end
  end end
 end
 -- Four pinned brown rock tiles are a boulder of their own, also right beside or below a ledge.
 for _,c in pairs(cells)do
  local quad=c.mid==0x083 and c.primary=='general' and {0x084,0x08B,0x08C} or c.mid==0x21B and c.pair=='general__mauville' and {0x21D,0x22B,0x22D}
  if quad then
   local g={c,cells[key(c.cx+1,c.cy)],cells[key(c.cx,c.cy+1)],cells[key(c.cx+1,c.cy+1)]}
   local own=true
   for i=1,4 do local q=g[i];own=own and q and (i==1 or q.mid==quad[i-1]) and q.floor and q.floor.object end
   if own then for i=1,4 do g[i].ownRock=true end end
  end
 end
 for _,c in pairs(cells)do
  -- Only the full desert boulder owns 090/092, also used by terrace corners.
  local quad=c.pair=='general__mauville' and c.mid==0x24B and {0x24C,0x090,0x092}
   or c.pair=='general__fortree' and c.mid==0x230 and {0x232,0x240,0x242}
  if quad and not c.boundary then
   local x,y=c.cx,c.cy
   local e,s,se=cells[key(x+1,y)],cells[key(x,y+1)],cells[key(x+1,y+1)]
   if e and e.mid==quad[1] and s and s.mid==quad[2] and se and se.mid==quad[3]
    and e.base==c.base and s.base==c.base and se.base==c.base and not (c.arrow or e.arrow or s.arrow or se.arrow) then
    for _,q in ipairs({c,e,s,se})do seen[q]=true;q.looseStone=true;q.floorHigh=nil end
   end
  end
  -- The same boulder as 083, its crown drawn with two cliff corners: whatever the drawing says, it stands on the lowest ground round it.
  if c.mid==0x068 and c.primary=='general' and not c.boundary then
   local x,y=c.cx,c.cy
   local g={c,cells[key(x+1,y)],cells[key(x,y+1)],cells[key(x+1,y+1)]}
   if g[2] and g[2].mid==0x06A and g[3] and g[3].mid==0x08B and g[4] and g[4].mid==0x08C then
    local lo
    for i=0,1 do for _,n in ipairs({cells[key(x+i,y-1)] or c,cells[key(x+i,y+2)] or c,cells[key(x-1,y+i)] or c,cells[key(x+2,y+i)] or c})do
     if n~=c and (n.collision or 0)==0 then lo=math.min(lo or n.base,n.base) end end end
    for _,q in ipairs(lo and g or {})do
     local f={};for k,v in pairs(q.floor or {})do f[k]=v end;f.height=f.height and f.height+lo-q.base
     seen[q]=true;q.floor=f;q.base=lo;q.looseStone=true;q.pinnedStone=c;q.floorHigh=nil
    end
    if lo then c.boulder={x,y,PinData.BOULDERS[1]} end
   end
  end
  if not seen[c] then
   local b,ox,oy,loaded=boulder(c)
   if b then
    for _,q in ipairs(loaded)do seen[q]=true;q.looseStone=true;q.pinnedStone=loaded[1];q.floorHigh=nil end
    loaded[1].boulder={ox,oy,b}
   end
  end
 end
 for _,c in pairs(cells)do if not seen[c] and stone(c) then
  local g,stack={},{c};seen[c]=true
  while #stack>0 do
   local q=table.remove(stack);g[#g+1]=q
   for _,d in ipairs(DIRS)do local n=cells[key(q.cx+d[1],q.cy+d[2])]
    if n and not seen[n] and stone(n) then seen[n]=true;stack[#stack+1]=n end end
  end
  local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
  for _,q in ipairs(g)do x0,y0,x1,y1=math.min(x0,q.cx),math.min(y0,q.cy),math.max(x1,q.cx),math.max(y1,q.cy) end
  local ok=x1-x0<=1 and y1-y0<=1
  local lo,hi
  if ok then
   local inside={}
   for _,q in ipairs(g)do inside[q]=true end
   for _,q in ipairs(g)do for _,d in ipairs(DIRS)do local n=cells[key(q.cx+d[1],q.cy+d[2])]
    if n and not inside[n] then
     if n.boundary then ok=false end
     local f=n.base or 0;lo=math.min(lo or f,f);hi=math.max(hi or f,f)
    end end end
   ok=ok and lo~=nil and hi-lo<.25 -- level floor all round (a stone beside a ledge stays a block for now)
  end
  if ok then for _,q in ipairs(g)do
   q.looseStone=true;q.base=lo;q.floorHigh=nil
   if q.shape.kind=='rock' then local s={};for k,v in pairs(q.shape)do s[k]=v end;s.kind='cliff';q.shape=s end
  end end
 end end
end
-- One low, asymmetric stone spanning the four object pins. Its art lies over it once, as seen from
-- above: the crown takes the middle of the four tiles, the belly the dark lower tiles on all sides (the lit
-- peak of the upper tiles made a pale stripe down the back). (A wrap round the belly showed the peak four
-- times and drew a star on the crown.)
local profile={{0,13},{2,14.4},{5,15},{9,14},{13,12.4},{16,10.5},{18.5,7.5},{20,4},{21,0}}
do local len=0 -- [3] = distance from the crown along the surface, 0..1
 for k=#profile,1,-1 do local a,b=profile[k],profile[k+1]
  if b then len=len+math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2) end
  a[3]=len end
 for _,t in ipairs(profile)do t[3]=t[3]/len end
end
-- Art pixels from the middle of the 2x2 art to the foot of the stone: sideways, to the front and to the
-- back. The back is short because the floor behind the peak is in the upper tiles.
local REACH_X,REACH_FRONT,REACH_BACK=12,12,8
function M.stone(c,emit,uvFor)
 local cx,cy,art=unpack(c.boulder)
 local x,z=cx*16+16,cy*16+16
 local phase=(cx*7+cy*11)%13
 local rise=.98+.04*math.cos(phase)
 local function point(i,t)
  local a=i%16*math.pi/8
  local h,r=t[1],t[2]
  local f=r*(.96+.04*math.sin(3*a+phase))
  return {x+f*math.cos(a)+h*.05,c.base+h*rise+(h>0 and .1 or 0)*f*math.sin(a+phase),z+.9*f*math.sin(a)}
 end
 for i=0,15 do
  local quarter=math.floor(i/4) -- 0 south-east, 1 south-west, 2 north-west, 3 north-east
  local east,south=quarter==0 or quarter==3,quarter<2
  local function tex(j,t,south)
   local tile=uvFor(c.ts,art[(south and 3 or 1)+(east and 1 or 0)])
   local a=j*math.pi/8
   local u=math.cos(a)*t[3]*REACH_X+(east and 0 or 16)
   local v=south and math.abs(math.sin(a))*t[3]*REACH_FRONT or 16+math.sin(a)*t[3]*REACH_BACK
   u,v=math.max(.05,math.min(15.95,u)),math.max(.05,math.min(15.95,v))
   return {tile[1][1]+u*(tile[2][1]-tile[1][1])/16,tile[1][2]+v*(tile[3][2]-tile[1][2])/16}
  end
  for k=1,#profile-1 do
   local a,b,low=profile[k],profile[k+1],south or k<6
   emit({point(i,a),point(i+1,a),point(i+1,b),point(i,b)},
    {tex(i,a,low),tex(i+1,a,low),tex(i+1,b,low),tex(i,b,low)},.72+k*.052)
  end
 end
end
-- Drawn arrows (Gen3PinData height maps): each arrow tile is a 45-degree wedge rising toward the arrow; a diagonal is a corner cone.
local HIGH={N={1,2},S={3,4},E={2,3},W={1,4}}
local APEX={NW=1,NE=2,SE=3,SW=4}
-- The end of a rock row is round in the art: a straight ramp with low floor on one side and rock on the other
-- is a corner cone around its high corner on the rock side. Returns that corner or nil.
local SIDE={N={0,-1,{1,2}},S={0,1,{3,4}},E={1,0,{2,3}},W={-1,0,{1,4}}}
local PERP={N={'E','W'},S={'E','W'},E={'N','S'},W={'N','S'}}
local function roundEnd(p,lx,ly,a)
 local function at(s)
  local d=SIDE[s];local k=(lx+d[1])..':'..(ly+d[2])
  local b=p.arrows[k]
  if b then return (b.dir==a.dir and b.lo==a.lo and b.hi==a.hi) and 'rock' or nil end
  local z=p.cells[k];local h=z and p[z][3]
  if not h then return nil end
  if h<=a.lo then return 'low' end
  if h>=a.hi then return 'rock' end
 end
 local s1,s2=PERP[a.dir][1],PERP[a.dir][2]
 local t1,t2=at(s1),at(s2)
 local rock=(t1=='low' and t2=='rock') and s2 or (t2=='low' and t1=='rock') and s1
 if not rock then return nil end
 for _,i in ipairs(HIGH[a.dir])do for _,j in ipairs(SIDE[rock][3])do if i==j then return i end end end
end
-- A run of arrows that shares ONE course over two or three tiles is still one wall in the art: every tile of the
-- run stands at the top of the course. (Its parts made a shelf of half height in front of the corner.)
local function courseTop(p,lx,ly,a)
 local d=SIDE[a.dir]
 if not d then return a.hi end
 local lo,hi,n,up=a.lo,a.hi,1,1
 for s=-1,1,2 do
  local x,y=lx+d[1]*s,ly+d[2]*s
  while true do
   local b=p.arrows[x..':'..y]
   if not b or b.dir~=a.dir or math.abs(s>0 and b.lo-hi or b.hi-lo)>.002 then break end
   if s>0 then hi=b.hi;up=up+1 else lo=b.lo end
   n=n+1
   x,y=x+d[1]*s,y+d[2]*s
  end
 end
 if n<=3 and lo%1==0 and hi<lo+1.002 then
  if hi>lo+.998 then return hi end
  -- its last part turns the corner: the tile above it stands at the top of the course
  local k=(lx+d[1]*up)..':'..(ly+d[2]*up)
  local b=p.arrows[k]
  if (b and b.hi or p.cells[k] and not p.objects[k] and p[p.cells[k]][3])==lo+1 then return lo+1 end
 end
 return a.hi
end
-- No picture draws a pit in a cliff: up to four rock cells closed in by higher rock and floor rise to the lowest of what is round them.
M.PIT_CELLS=4
function M.fillPits(cells)
 local rock={}
 for _,c in pairs(cells)do if c.blocks and c.hmap and c.layer~=15 and not (c.arrow and c.arrow.exact) then rock[#rock+1]=c end end
 table.sort(rock,function(a,b)if a.base~=b.base then return a.base<b.base end;if a.cy~=b.cy then return a.cy<b.cy end;return a.cx<b.cx end)
 for _,c in ipairs(rock)do
  local pit,inPit,i={c},{[c]=true},1
  local rim,open
  while pit[i] and not open do
   for _,d in ipairs(DIRS)do
    local n=cells[key(pit[i].cx+d[1],pit[i].cy+d[2])]
    if not n then open=true;break end
    local floor=not n.blocks or not n.hmap
    if floor and (n.arrow or n.layer==15 or n.shape and n.shape.kind=='water' or not n.base or n.base<=c.base) then open=true;break end
    if n.base>c.base then rim=math.min(rim or n.base,n.base) elseif not inPit[n] then inPit[n]=true;pit[#pit+1]=n end
   end
   i=i+1;open=open or #pit>M.PIT_CELLS
  end
  if rim and not open then for _,q in ipairs(pit)do q.base,q.heightmapBase=rim,rim end end
 end
end
function M.arrowRamps(cells,regions)
 local n,px=0,V.require('Gen3Elevation').PIN_PX
 for _,c in pairs(cells)do c.hmap=nil;if c.arrow then c.arrow=nil;c.ramp=nil end end
 for _,r in ipairs(regions)do
  local p=r.def and M.pinned(r.def) and PinData.of(r.def)
  if p and p.arrows then
   local off=r.floorOffset or 0
   for ly=0,r.h-1 do Budget.check();for lx=0,r.w-1 do
    local c=cells[key(r.x+lx,r.y+ly)]
    if c then
     c.hmap=true
     c.heightmapBase=(c.floor and c.floor.height or 0)+off;c.heightmapHigh=c.floorHigh
     local a=p.arrows[math.min(lx,p.w-1)..':'..math.min(ly,p.h-1)]
     if a and c.shape and c.shape.stoneMask then
      local lo=a.lo*px+off;c.base=lo;c.heightmapBase=lo;c.floorHigh=nil;c.heightmapHigh=nil
     elseif a and c.blocks and c.layer~=15 then
      local lo,hi=a.lo*px+off,a.hi*px+off
      local q
      local ap=HIGH[a.dir] and not a.exact and roundEnd(p,lx,ly,a)
      if a.corners then q={};for i=1,4 do q[i]=a.corners[i]*px+off end
      elseif ap then q={lo,lo,lo,lo};q[ap]=hi;q.cone={apex=ap,D=hi-lo}
      elseif HIGH[a.dir] then q={lo,lo,lo,lo};for _,i in ipairs(HIGH[a.dir])do q[i]=hi end
      elseif a.inner then local o=(APEX[a.dir]+1)%4+1;q={hi,hi,hi,hi};q[o]=lo;q.cone={apex=o,D=hi-lo,inv=true}
      else local ap=APEX[a.dir];q={lo,lo,lo,lo};q[ap]=hi;q.cone={apex=ap,D=hi-lo} end
      if M.STEPS then
       if a.hi%1~=0 then hi=courseTop(p,lx,ly,a)*px+off end
       c.base=hi;c.heightmapBase=hi;c.arrow=a else q.comp={c};c.ramp=q;c.arrow=a end
      n=n+1
     end
    end
   end end
  end
 end
 M.fillPits(cells)
 local seen={}
 for _,c in pairs(cells)do
  if c.hmap and c.shape and c.shape.stoneMask and not seen[c] then
   local g,stack={},{c};seen[c]=true
   while #stack>0 do
    local q=table.remove(stack);g[#g+1]=q
    for _,d in ipairs(DIRS)do
     local nb=cells[key(q.cx+d[1],q.cy+d[2])]
     if nb and not seen[nb] and nb.hmap and nb.shape and nb.shape.stoneMask then seen[nb]=true;stack[#stack+1]=nb end
    end
   end
   local clo,wlo
   for _,q in ipairs(g)do
    local hb=q.heightmapBase or q.base or 0
    clo=clo and math.min(clo,hb) or hb
    for _,d in ipairs(DIRS)do
     local nb=cells[key(q.cx+d[1],q.cy+d[2])]
     if nb and not (nb.shape and nb.shape.stoneMask) and ((nb.collision or 0)==0 or (nb.shape and nb.shape.kind=='water')) then
      local nh=nb.heightmapBase or nb.base or 0
      wlo=wlo and math.min(wlo,nh) or nh
     end
    end
   end
   local lo=(wlo and clo and math.min(clo,wlo)) or clo or 0
   for _,q in ipairs(g)do q.base=lo;q.heightmapBase=lo;q.floorHigh=nil;q.heightmapHigh=nil end
  end
 end
 M.arrowCells=n
end
function M.restoreHeights(cells)
 -- The drawing often carries the land behind a building on under it. A building's own cell that would stand out above
 -- the land beside it keeps the building's floor; one that goes on from open ground of its height behind it stays.
 local own={}
 for _,c in pairs(cells)do
  if c.shape and c.shape.level then own[c]=true
  elseif c.bldModel and c.hmap and not c.blocks and c.heightmapBase>(c.base or 0)then
   local out,keep
   for _,d in ipairs(DIRS)do
    local n=cells[key(c.cx+d[1],c.cy+d[2])]
    if n and n.bldModel~=c.bldModel then
     local h=n.hmap and n.heightmapBase or n.base or 0
     if h<c.heightmapBase then out=true elseif not n.blocks then keep=true end
    end
   end
   if out and not keep then own[c]=true end
  end
 end
 for _,c in pairs(cells)do if c.hmap and not own[c] then c.base=c.heightmapBase;c.floorHigh=c.heightmapHigh end end
end
-- Ramp levels come from what lies beside it, never from the field's lo/hi.
function M.buildRamps(cells)
 local comp={}
 local function higherRock(c)
  for _,d in ipairs(DIRS)do
   local o=cells[key(c.cx+d[1],c.cy+d[2])]
   if o and o.blocks and o.base and o.base>c.base+.25 and not (o.floor and o.floor.cls=='FACE') then return true end
  end
 end
 local function member(c)return c and c.blocks and not c.hmap and c.base and c.floor and c.floor.cls=='FACE' and c.floor.srcMax and c.floor.height and (c.floor.srcMax-c.floor.height>.25 or higherRock(c)) end
 local n=0
 for _,c in pairs(cells)do if not c.arrow then c.ramp=nil end end
 local function vk(x,y)return x..','..y end
 for _,c in pairs(cells)do
  if member(c) and not comp[c] then
   local list,stack={},{c};comp[c]=true
   while #stack>0 do
    local q=table.remove(stack);list[#list+1]=q
    for _,d in ipairs(DIRS)do
     local o=cells[key(q.cx+d[1],q.cy+d[2])]
     if o and not comp[o] and member(o) then comp[o]=true;stack[#stack+1]=o end
    end
   end
   local inC={};for _,q in ipairs(list)do inC[q]=true end
   local srcs,adj={},{}
   local function link(a,b)adj[a]=adj[a] or {};adj[b]=adj[b] or {};adj[a][#adj[a]+1]=b;adj[b][#adj[b]+1]=a end
   local levels={}
   for _,q in ipairs(list)do
    local x,y=q.cx,q.cy
    local E={{x+1,y,x+1,y+1},{x,y,x,y+1},{x,y+1,x+1,y+1},{x,y,x+1,y}}
    for i,d in ipairs(DIRS)do
     local e=E[i];local a,b=vk(e[1],e[2]),vk(e[3],e[4]);link(a,b)
     local o=cells[key(x+d[1],y+d[2])]
     if o and not inC[o] and not o.blocks then
      local h=besideHeight(o)
      if h then
       local lv=math.floor(h*4+.5)/4
       if not srcs[lv]then srcs[lv]={};levels[#levels+1]=lv end
       srcs[lv][a]=true;srcs[lv][b]=true
      end
     end
    end
   end
   table.sort(levels)
   local dist={}
   for _,lv in ipairs(levels)do
    local dd,head,queue={},1,{}
    for v in pairs(srcs[lv])do dd[v]=0;queue[#queue+1]=v end
    while queue[head]do local v=queue[head];head=head+1
     for _,w in ipairs(adj[v] or {})do if dd[w]==nil then dd[w]=dd[v]+1;queue[#queue+1]=w end end end
    dist[lv]=dd
   end
   local vh={}
   for v in pairs(adj)do
    local top,num,den
    for i=#levels,1,-1 do local lv=levels[i];local d=dist[lv][v]
     if d==0 then top=lv;break end
     if d then num=(num or 0)+lv/d;den=(den or 0)+1/d end
    end
    vh[v]=top or (den and num/den) or nil
   end
   do
    local topLv=levels[1];for _,lv in ipairs(levels)do if lv>topLv then topLv=lv end end
    if not topLv or topLv<list[1].base+.25 then
     local function walk(o)return o and not o.blocks and besideHeight(o) end
     local function high(o,q)return o and o.blocks and o.base and not (o.floor and o.floor.cls=='FACE') and o.base>q.base+.25 end
     local valid={}
     for i,d in ipairs(DIRS)do
      local ok=true
      for _,q in ipairs(list)do
       local far=cells[key(q.cx+d[1],q.cy+d[2])];local near=cells[key(q.cx-d[1],q.cy-d[2])]
       if not ((inC[far] or high(far,q)) and (inC[near] or walk(near))) then ok=false;break end
      end
      if ok then
       local cnt=0
       for _,q in ipairs(list)do if not inC[cells[key(q.cx+d[1],q.cy+d[2])]] then cnt=cnt+1 end end
       valid[#valid+1]={i,cnt}
      end
     end
     table.sort(valid,function(a,b)return a[2]>b[2] end)
     if #valid>=1 and (#valid==1 or valid[1][2]>valid[2][2]) then -- both axes tied = no decision
      local d=DIRS[valid[1][1]];local ax=d[1]~=0
      local runs={} -- one run per row (E-W climb) or column (N-S climb)
      for _,q in ipairs(list)do local k=ax and q.cy or q.cx;runs[k]=runs[k] or {};runs[k][#runs[k]+1]=q end
      for _,run in pairs(runs)do
       table.sort(run,function(a,b)if ax then return (a.cx-b.cx)*d[1]<0 else return (a.cy-b.cy)*d[2]<0 end end) -- near end first
       local q1,qn=run[1],run[#run]
       local near=cells[key(q1.cx-d[1],q1.cy-d[2])];local far=cells[key(qn.cx+d[1],qn.cy+d[2])]
       if walk(near) and high(far,qn) then
        local hL,hT=besideHeight(near),far.base;local n=#run
        for k,q in ipairs(run)do
         local h0=hL+(hT-hL)*(k-1)/n;local h1=hL+(hT-hL)*k/n
         local x,y=q.cx,q.cy
         if ax then
          local xn,xf=(d[1]>0) and x or x+1,(d[1]>0) and x+1 or x
          vh[vk(xn,y)]=h0;vh[vk(xn,y+1)]=h0;vh[vk(xf,y)]=h1;vh[vk(xf,y+1)]=h1
         else
          local yn,yf=(d[2]>0) and y or y+1,(d[2]>0) and y+1 or y
          vh[vk(x,yn)]=h0;vh[vk(x+1,yn)]=h0;vh[vk(x,yf)]=h1;vh[vk(x+1,yf)]=h1
         end
        end
       end
      end
     end
    end
   end
   local fallback=list[1].base
   for _,q in ipairs(list)do
    local x,y=q.cx,q.cy
    local f=(#levels==0) and q.base or nil
    q.ramp={vh[vk(x,y)] or f or fallback,vh[vk(x+1,y)] or f or fallback,vh[vk(x+1,y+1)] or f or fallback,vh[vk(x,y+1)] or f or fallback} -- NW NE SE SW
    q.ramp.comp=list
    n=n+1
   end
  end
 end
 M.rampCells=n
end

M.SPOT_MIDS={[0x33B]=true,[0x33C]=true}
-- The small square door of a secret base (red, brown, yellow, blue cave), by tile behaviour: it is art on the front of
-- the rock. Its lid and its other sides are plain rock.
M.SECRET_DOOR={[400]=true,[402]=true,[404]=true,[410]=true}
-- The light spot of a cave wall. By the sea the same numbers are the edge of a rock island.
local function lightSpot(c)return M.SPOT_MIDS[c.mid] and not c.shape.coastalRidge end
function M.liftSpots(cells)
 for _,c in pairs(cells)do
  if c.blocks and c.base and lightSpot(c) then
   local best,face=c.base,nil
   for _,d in ipairs(DIRS)do
    local o=cells[key(c.cx+d[1],c.cy+d[2])]
    if o and o.blocks and o.base then
     if o.floor and o.floor.cls=='FACE' then face=face or o
     elseif o.base>best then best=o.base end
    end
   end
   if best>c.base then c.base=best
   elseif face and c.floor and c.floor.cls~='FACE' then
    local f={};for k,v in pairs(face.floor)do f[k]=v end
    c.floor=f;c.base=face.base
   end
  end
 end
end

-- A cave door outdoors is two tiles (R-50): the threshold on the floor and the arch behind it, standing in the wall.
-- The arch tile sits at the threshold's floor so doorAt draws it once, one course high, rock above and dark inside.
M.DOOR_BEHAVIOR={[0x60]=true,[0x69]=true,[0x6E]=true,[0x6F]=true,[0x8D]=true}
-- Petya 2026-11-19: 'een tegel opening met daarboven een soort boogje': the doorway cell keeps the wall's height and
-- shows its own tile (the opening) on its south face from the floor, the tile above it (the arch top) one course
-- higher, rock above. M.DOOR_RECESS=true brings back the old notch (doorway cell lowered to the threshold).
M.DOOR_RECESS=false
local darkHole
-- The dent of a secret base in a cliff (yellow, brown, red rock): a front picture, one course high. No side, top or neighbour wears it.
M.DENTS={[0x1A0]=true,[0x1A8]=true,[0x1B0]=true}
local function dent(c)return c.primary=='general' and M.DENTS[c.mid] or false end
function M.lowerArches(cells)
 for _,c in pairs(cells)do
  local s=c.blocks and c.base and cells[key(c.cx,c.cy+1)]
  if s and not s.blocks and s.base and M.DOOR_BEHAVIOR[s.behavior or -1] and c.base>s.base and not V.require('Gen3Parapet').keepsHeight(c) then
   if M.DOOR_RECESS then c.base=s.base;if c.heightmapBase then c.heightmapBase=s.base end
   else c.doorArch=true end
  elseif s and not M.DOOR_RECESS and not s.blocks and s.base and M.DOOR_BEHAVIOR[s.behavior or -1] and math.abs(c.base-s.base)<.25 and c.ts and c.mid and darkHole(c.ts,c.mid) then
   -- a doorway drawn at the floor (Route 125): it stands in the wall at the height of the rock behind it
   local n=cells[key(c.cx,c.cy-1)]
   if n and n.blocks and n.base and n.base>c.base+15.75 then c.base=n.base;if c.heightmapBase then c.heightmapBase=n.base end;c.doorArch=true end
  end
 end
end

M.SLOPES=true
M.SLOPE_RUN=1e9 -- px a wedge may drop in its own cell: 1e9 = whole drop in one cell, 16 = true 45 degrees.
function M.buildSlopes(cells)
 local n=0
 local function dropOf(c,d)
  local o=cells[key(c.cx+d[1],c.cy+d[2])]
  if not o or o.ramp and o.floor and o.floor.cls=='FACE' then return 0 end
  if o.stairs or (o.shape and o.shape.kind=='steps') or (o.floor and o.floor.step) then return 0 end
  local h=besideHeight(o)
  if not h then return 0 end
  local dd=c.base-h
  if dd<.25 then return 0 end
  return math.min(dd,M.SLOPE_RUN)
 end
 for _,c in pairs(cells)do
  if c.blocks and c.base and not c.ramp and not c.hmap and not c.boundary then -- the rock outside a map has steps like the drawn maps
   local dr={}
   for i,d in ipairs(DIRS)do dr[i]=dropOf(c,d) end
   if not (dr[1]>0 and dr[2]>0) and not (dr[3]>0 and dr[4]>0) and (dr[1]+dr[2]+dr[3]+dr[4])>0 then
    local r={c.base,c.base,c.base,c.base}
    for i=1,4 do if dr[i]>0 then for _,v in ipairs(RVS[i])do r[v]=math.min(r[v],c.base-dr[i]) end end end
    r.comp={c};r.slope=true
    for _,pr in ipairs({{1,3,1},{1,4,2},{2,3,4},{2,4,3}})do -- sides E+S -> apex NW(1), E+N -> SW(4)... see APEX
     local a,b=pr[1],pr[2]
     if dr[a]>0 and dr[b]>0 and math.abs(dr[a]-dr[b])<.25 then
      local ap={[ '13']=1,['14']=4,['23']=2,['24']=3}
      r.cone={apex=ap[a..b],D=dr[a]}
     end
    end
    c.ramp=r;n=n+1
   end
  end
 end
 for _,c in pairs(cells)do
  if c.blocks and c.base and not c.ramp and not c.hmap and not c.boundary then
   for _,dg in ipairs({{1,1,3},{-1,1,4},{1,-1,2},{-1,-1,1}})do
    local X=cells[key(c.cx+dg[1],c.cy+dg[2])]
    local A=cells[key(c.cx+dg[1],c.cy)];local B=cells[key(c.cx,c.cy+dg[2])]
    local hx=X and besideHeight(X)
    if hx and A and B and A.blocks and B.blocks and A.base and B.base and math.abs(A.base-c.base)<.25 and math.abs(B.base-c.base)<.25 and c.base-hx>.25 then
     local D=math.min(c.base-hx,M.SLOPE_RUN)
     local r={c.base,c.base,c.base,c.base};r[dg[3]]=c.base-D
     r.comp={c};r.slope=true;r.cone={apex=dg[3],D=D,inv=true}
     c.ramp=r;n=n+1;break
    end
   end
  end
 end
 M.slopeCells=n
end

local function floorOf(n)return n.floorHigh or n.base or 0 end
function besideHeight(n)
 if n and n.mass and n.mass.shore then return 0 end
 if not (n and n.shape) then return nil end
 if n.blocks then return n.base or 0 end
 local k=n.shape.kind
 if k=='water' then return n.base or 0 end
 if n.stairs or k=='steps' or (n.floor and n.floor.step) then return n.base or 0 end
 if (n.collision or 0)==0 then return floorOf(n) end
 return n.base or 0
end

local function lumOf(ts,mid)
 local Rock=V.require('Gen3Rock')
 ts.blocksLum=ts.blocksLum or {}
 local v=ts.blocksLum[mid]
 if v==nil then
  local t=Rock.tileArt(ts,mid);v=false
  if t and t.L then local sum=0;for k=0,255 do sum=sum+t.L[k] end;v=sum/256 end
  ts.blocksLum[mid]=v
 end
 return v or nil
end
-- Cave rock: every plateau is drawn in the light floor colour, only its sides are dark. A small rock is mostly sides, so its
-- own most common tile says nothing about its top.
M.CAVE_TOP={general__cave=0x211,general__meteor_falls=0x201,general__mirage_tower=0x211,general__rusturf_tunnel=0x211}
-- Navel Rock: the yellow pinnacle and the green mountain round it each keep their own floor and wall art.
local NAVEL_SIDE={[0x370]=true,[0x372]=true,[0x393]=true,[0x394]=true}
-- Dark green rock edges and the painted ladder head belong on neither the lid nor the upright wall.
local NAVEL_BASIN={[0x346]=true,[0x347]=true,[0x35B]=true,[0x35D]=true,[0x363]=true,[0x364]=true,[0x365]=true,
 [0x36B]=true,[0x36C]=true,[0x36D]=true,[0x373]=true,[0x374]=true,[0x383]=true,[0x388]=true,[0x38A]=true}
local function navelRock(c)
 if c.pair~='general__navel_rock' then return end
 local m=c.mid or 0
 if m<0x33C or (m>=0x350 and m<=0x35A) or NAVEL_SIDE[m] then return 0x211,0x219 end
 if NAVEL_BASIN[m] then return 0x364,0x36C end
 if (m>=0x343 and m<=0x365) or m==0x3A0 or m==0x3A2 or m==0x3B8 or m==0x3BA then return 0x34C,0x35C end
end
-- A cave tile with the painted rim of a plateau: it is the top of its own cell only.
local CAVE_RIM={}
for _,m in ipairs({0x208,0x209,0x20A,0x220,0x221,0x222,0x223,0x224,0x247,0x258,0x25A,0x25E,0x25F,0x26B,0x26E,0x273,0x284,0x28B,0x297,0x2A4,0x2D0,0x2D1,
 0x2D2,0x2DB,0x2DC,0x2E5,0x2E7,0x2E8,0x2E9,0x2EA,0x2F3,0x2F4,0x2FB,0x300,0x301,0x302,0x303,0x319,0x324,0x325,0x338,0x33A,0x342,0x355,0x35D,0x361,0x369,0x390,0x391})do CAVE_RIM[m]=true end
-- The cave tileset draws the same rock in five colours: brown, orange, grey, the Cave of Origin's pink and ice.
-- top = its floor (ice keeps its own), wall = its cliff seen from the front.
local FAMILY={brown={top=0x201,wall=0x219},orange={top=0x2D9,wall=0x2E1},grey={top=0x2F1,wall=0x2F9},pink={top=0x31B,wall=0x329},ice={wall=0x389}}
local function caveFamily(m)
 if m>=0x2D0 and m<=0x2E4 or m==0x300 or m==0x301 or m==0x308 or m==0x309 or m==0x310 or m==0x311 then return FAMILY.orange end
 if m==0x343 then return FAMILY.brown end
 if m>=0x2E5 and m<=0x316 and m~=0x30F or m==0x398 or m==0x399 or m==0x2A7 or m==0x2AF or m==0x2B6 or m==0x2B7 then return FAMILY.grey end
 if m==0x30F or m>=0x317 and m<=0x34E then return FAMILY.pink end
 if m==0x363 or m>=0x377 and m<=0x38F then return FAMILY.ice end
 return FAMILY.brown
end
local function caveTop(c)
 local m=c.mid or 0
 if c.pair=='general__navel_rock' then return (navelRock(c)) end
 local fam=c.pair=='general__cave' and caveFamily(m)
 if fam then return fam.top end
 return M.CAVE_TOP[c.pair or '']
end
-- A floor tile with only the lip of a cliff along its north side: the cliff itself is hidden behind it.
local function lip(ts,mid)
 ts.blocksLip=ts.blocksLip or {}
 local v=ts.blocksLip[mid]
 if v==nil then
  local t=V.require('Gen3Rock').tileArt(ts,mid);v=false
  if t and t.L and not t.foliage then
   local sum,rim,body=0,0,0
   for k=64,255 do sum=sum+t.L[k] end
   local dark=sum/192-.15
   for k=0,63 do if t.L[k]<dark then rim=rim+1 end end
   for k=64,255 do if t.L[k]<dark then body=body+1 end end
   v=rim>=12 and body<=12
  end
  ts.blocksLip[mid]=v
 end
 return v
end
local function massStats(mass)
 if mass.blocksStats then return mass.blocksStats end
 local Rock=V.require('Gen3Rock')
 local votes,ts={},nil
 for _,m in ipairs(mass.members)do
  if m.ts and m.mid and Rock.tileArt(m.ts,m.mid) then votes[m.mid]=(votes[m.mid] or 0)+1;ts=ts or m.ts end
 end
 local st={votes=votes,ts=ts}
 local bestTop,bn=nil,0
 for mid,n in pairs(votes)do
  local t=Rock.tileArt(ts,mid)
  if t and not t.face and not t.foliage and not t.lava and (n>bn or (n==bn and mid<bestTop)) then bestTop,bn=mid,n end
 end
 st.topLum=bestTop and lumOf(ts,bestTop) or nil
 local top=mass.members[1] and caveTop(mass.members[1])
 if top and ts and ts.midToSlot[top] then st.topLum=math.max(st.topLum or 0,lumOf(ts,top) or 0) end
 mass.blocksStats=st
 return st
end
local function faceLike(ts,mid,st)
 local Rock=V.require('Gen3Rock')
 local t=Rock.tileArt(ts,mid)
 if not t or t.foliage or t.lava or t.void then return false end
 if t.face then return true end
 local l=st and st.topLum and lumOf(ts,mid)
 return l and l<=st.topLum-M.TOP_LUM or false
end
M.FACE_REACH=3
-- Cave rock drawn beside water carries a wet rim in its tile. Each has a dry twin with the same rock: the wall wears that.
local DRY={[0x210]={0x25B,0x27A,0x2A3,0x343},[0x212]={0x25D,0x27C,0x2A5,0x392},[0x218]={0x263,0x2AB,0x2B3},[0x219]={0x264,0x2AC,0x2B4},
 [0x21A]={0x265,0x2AD,0x2B5},[0x220]={0x26A,0x26D,0x272,0x354,0x35C},[0x222]={0x26C,0x26F,0x274,0x356,0x35E}}
-- The right door jamb carries four black pixels of the opening. Mirroring it paints a slit in the next corner.
M.DRY_FACE={[0x215]=0x219,[0x307]=0x2F9,[0x235]=0x219,[0x237]=0x2F9}
-- A stone with braille on it is read from the south: that one face wears its own tile, unmirrored. Every other face, and the rock beside it, is plain rock.
M.PANEL={general__cave={[0x232]=true,[0x234]=true,[0x235]=true,[0x237]=true}}
for dry,t in pairs(DRY)do for _,m in ipairs(t)do M.DRY_FACE[m]=dry end end
for m,dry in pairs({[0x31F]=0x322,[0x34D]=0x322,[0x326]=0x320,[0x348]=0x320,[0x34E]=0x320})do M.DRY_FACE[m]=dry end -- wall tiles with crystals: the stones come from Gen3Crystal
local MAT={[0x28B]=true,[0x28C]=true,[0x284]=true} -- a light mat on top of a high wall is not the picture of that wall
local function rawFaceMid(c,cells)
 local Rock=V.require('Gen3Rock')
 if MAT[c.mid] and c.pair=='general__cave' then return 0x219 end
 local forced=Rock.FACE_TILE[Rock.mapId or '']
 if forced and c.ts.midToSlot[forced] then return forced end
 local _,own=navelRock(c)
 if own and c.ts.midToSlot[own] then return own end
 local mass=c.mass
 local st=mass and massStats(mass)
 if faceLike(c.ts,c.mid,st) then return c.mid end
 local wall=c.pair=='general__cave' and caveFamily(c.mid).wall
 if wall and not c.ts.midToSlot[wall] then wall=nil end
 if wall and lip(c.ts,c.mid) then return wall end
 do
  local seen={[c]=true};local ring={c}
  for _=1,M.FACE_REACH do
   local nxt={};local votes,best,bn={},nil,0
   for _,q in ipairs(ring)do
    for _,d in ipairs(DIRS)do
     local n=cells[key(q.cx+d[1],q.cy+d[2])]
     if n and not seen[n] and n.blocks and n.ts==c.ts and (not mass or n.mass==mass) then
      seen[n]=true;nxt[#nxt+1]=n
      if faceLike(n.ts,n.mid,st) and not darkHole(n.ts,n.mid) and not M.SECRET_DOOR[n.behavior] and not dent(n) then votes[n.mid]=(votes[n.mid] or 0)+1;if votes[n.mid]>bn or (votes[n.mid]==bn and n.mid<best) then best,bn=n.mid,votes[n.mid] end end
     end
    end
   end
   if best then return best end
   ring=nxt;if #ring==0 then break end
  end
  if mass and mass.blocksFace==nil then
   local best,bn=nil,0
   for mid,n in pairs(st.votes)do if faceLike(st.ts,mid,st) and (n>bn or (n==bn and mid<best)) then best,bn=mid,n end end
   if best and bn<3 and bn*10<#mass.members then best=nil end -- one stray dark tile (a door, a shadow) is not the wall of a mass of hundreds (Sootopolis faces went navy)
   mass.blocksFace=best or false
  end
  if mass and mass.blocksFace then return mass.blocksFace end
 end
 return wall or c.mid
end
local function faceMid(c,cells)
 local m=rawFaceMid(c,cells)
 local dry=c.pair=='general__cave' and M.DRY_FACE[m]
 return dry and c.ts.midToSlot[dry] and dry or m
end
-- A grass floor tile: most of its pixels are green. Its drop to lower ground is rock, never grass.
function M.grassTop(ts,mid)
 if not (ts and ts.imageData and ts.midToSlot and ts.midToSlot[mid]) then return false end
 ts.blocksGrass=ts.blocksGrass or {}
 local v=ts.blocksGrass[mid]
 if v==nil then
  local slot=ts.midToSlot[mid];local gx,gy,n=slot%ts.cols*16,math.floor(slot/ts.cols)*16,0
  for y=0,15 do for x=0,15 do local r,g,b=ts.imageData:getPixel(gx+x,gy+y);if g>r+.12 and g>b+.04 then n=n+1 end end end
  v=n>=192;ts.blocksGrass[mid]=v
 end
 return v
end
-- The north edge of a walkable rock top shows the sand or water behind it. Where that lies lower, the top is plain rock to its rim.
M.RIM={[0x081]=0x071,[0x173]=0x071,[0x17B]=0x071,[0x191]=0x071}
function M.rimTop(c,cells)
 local m=c.primary=='general' and M.RIM[c.mid]
 local n=m and cells[key(c.cx,c.cy-1)]
 return n and (n.base or 0)<(c.base or 0)-4 and m or nil
end
-- Grass, or a tile of trees and leaves: such a picture never hangs on the side of a drop.
function M.plantTop(ts,mid)local t=V.require('Gen3Rock').tileArt(ts,mid);return t and t.foliage and not t.void or M.grassTop(ts,mid) end
-- Terrain beside the rock belongs on the floor, not repeated down its wall.
M.BLUE_COL=.6
M.CROP_MAX=6
-- A face tile's art often carries a strip of what lies beside the rock (water, grass, sand) along an edge.
-- Edge columns and rows that are mostly not rock are cut off, so a wall shows rock only.
local function isLava(r,g,b)return r>.7 and g<.32 and b<.25 end
local function notRock(r,g,b)
 return (b>r+.15 and b>g-.05) or (g>r+.12 and g>b+.04) or (r>.78 and g>.68 and r-b>.2) or isLava(r,g,b)
end
local function edgeCrop(ts,mid)
 ts.blocksCrop=ts.blocksCrop or {}
 local w=ts.blocksCrop[mid]
 if w then return w end
 w={0,0,0,0}
 local slot=ts.imageData and ts.midToSlot and ts.midToSlot[mid]
 if slot then
  local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
  local col,row={},{}
  for i=0,15 do
   local nc,nr=0,0
   for j=0,15 do
    if notRock(ts.imageData:getPixel(gx+i,gy+j)) then nc=nc+1 end
    if notRock(ts.imageData:getPixel(gx+j,gy+i)) then nr=nr+1 end
   end
   col[i]=nc/16>=M.BLUE_COL;row[i]=nr/16>=M.BLUE_COL
  end
  local function ends(t,cap)
   local a,b=0,0
   while a<16 and t[a] do a=a+1 end
   while b<16-a and t[15-b] do b=b+1 end
   if a+b<=cap then return a,b end
   return 0,0
  end
  w[1],w[2]=ends(col,M.CROP_MAX);w[3],w[4]=ends(row,M.CROP_MAX)
 end
 ts.blocksCrop[mid]=w
 return w
end
-- Share of a face tile, inside its crop, that is still not rock (a corner tile with water drawn in its notch).
local function impure(ts,mid)
 ts.blocksImpure=ts.blocksImpure or {}
 local v=ts.blocksImpure[mid]
 if v then return v end
 v=0
 local slot=ts.imageData and ts.midToSlot and ts.midToSlot[mid]
 if slot then
  local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16
  local w=edgeCrop(ts,mid);local n,tot=0,0
  for y=w[3],15-w[4] do for x=w[1],15-w[2] do
   tot=tot+1;if notRock(ts.imageData:getPixel(gx+x,gy+y)) then n=n+1 end
  end end
  v=tot>0 and n/tot or 0
 end
 ts.blocksImpure[mid]=v
 return v
end
M.PURE=.03
local function grey(ts,mid) -- share of a tile that is not warm rock (the grey shadow drawn at a rock's foot)
 ts.blocksGrey=ts.blocksGrey or {}
 local v=ts.blocksGrey[mid]
 if v then return v end
 v=0
 local slot=ts.imageData and ts.midToSlot and ts.midToSlot[mid]
 if slot then
  local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16;local n=0
  for y=0,15 do for x=0,15 do
   local r,g,b=ts.imageData:getPixel(gx+x,gy+y);if b>=r-.03 then n=n+1 end -- rock is warm (red over blue); the shadow is grey or bluish
  end end
  v=n/256
 end
 ts.blocksGrey[mid]=v
 return v
end
-- A rock top shows rock only: no grass strip, no foot shadow.
local function lidDirty(ts,mid)return impure(ts,mid)>M.PURE or grey(ts,mid)>.01 end
local function cropWater(ts,mid,uv)
 if not (uv and ts) then return uv end
 local w=edgeCrop(ts,mid)
 if w[1]+w[2]+w[3]+w[4]==0 then return uv end
 local function lerp(p,q,t)return {p[1]+(q[1]-p[1])*t,p[2]+(q[2]-p[2])*t} end
 local s0,s1,t0,t1=w[1]/16,1-w[2]/16,w[3]/16,1-w[4]/16
 local function at(s,t)return lerp(lerp(uv[1],uv[2],s),lerp(uv[4],uv[3],s),t) end
 return {at(s0,t0),at(s1,t0),at(s1,t1),at(s0,t1)}
end
local function rockFace(ts,mid)local t=V.require('Gen3Rock').tileArt(ts,mid);return t and t.face end
M.LEDGE_REACH=12
M.LEDGE_VOTES=24
local function shoreArt(c,mid)
 return c.primary=='general' and ((mid>=0x150 and mid<=0x16D) or (mid>=0x172 and mid<=0x17E) or mid==0x182 or mid==0x184 -- 150-16D: sea with a boulder over the shore
  or (c.pair=='general__mossdeep' and (mid==0x202 or mid==0x203 or mid>=0x33B and mid<=0x33E)))
end
-- The red cliff of general__lavaridge: every tile that draws it, with a glint, a grey rim or a piece of lava beside it.
local RED_CLIFF={}
for m=0x268,0x27C do RED_CLIFF[m]=true end
for _,m in ipairs({0x213,0x215,0x21B,0x21D,0x289,0x306,0x307,0x30A,0x30B,0x30C,0x30E,0x30F,0x312,0x313,0x31E,0x323,0x32A,0x32B,0x32C,
 0x32D,0x331,0x332,0x334,0x33A,0x33B,0x33C,0x346,0x347,0x34D,0x27E,0x27F})do RED_CLIFF[m]=true end
local MIXED={[0x0EE]=true,[0x0EF]=true,[0x157]=true,[0x15E]=true,[0x15F]=true,[0x166]=true,[0x167]=true,[0x16E]=true,[0x16F]=true,
 [0x177]=true,[0x17F]=true,[0x187]=true,[0x18F]=true}
local function mixedRock(m)
 return MIXED[m] or (m>=0x068 and m<=0x06D) or (m>=0x070 and m<=0x07B) or (m>=0x080 and m<=0x082) or (m>=0x088 and m<=0x08C and m~=0x089)
  or m==0x090 or m==0x092 or m==0x09B or m==0x09C or m==0x0A8 or m==0x0AA or m==0x0AB or m==0x0AC
end
function M.ledgeFaceUV(c,cells,uvFor,lid)
 local slot=lid and 'lidCleanUV' or 'ledgeUV'
 if c[slot]~=nil then return c[slot] or nil end
 local cave=lid and caveTop(c) -- cave rock beside an exit: the top of its own colour, never the floor of the room
 if cave and c.ts and c.ts.midToSlot[cave] then c[slot]=uvFor(c.ts,cave) or false;return c[slot] or nil end
 local seen={[c]=true};local ring={c};local votes,ts,nv={},nil,0
 local from
 for _=1,M.LEDGE_REACH do
  local nxt={}
  for _,q in ipairs(ring)do
   for _,d in ipairs(DIRS)do
    local n=cells[key(q.cx+d[1],q.cy+d[2])]
    if n and not seen[n] then
     seen[n]=true
     if n.blocks and n.ts and n.mid and not n.boundary and not M.SECRET_DOOR[n.behavior] and nv<M.LEDGE_VOTES and not dent(n) and not (lid and rockFace(n.ts,n.mid)) then -- a face tile is no top
      local fm=n.shape and n.shape.coastalRidge and (lid and 0x071 or 0x0A9) or (lid and n.mid or faceMid(n,cells))
      if not ts then ts,from=n.ts,n end
      if n.ts==ts and (lid or not darkHole(ts,fm)) then votes[fm]=(votes[fm] or 0)+1;nv=nv+1 end
     end
     nxt[#nxt+1]=n
    end
   end
  end
  if nv>=M.LEDGE_VOTES or #nxt==0 then break end
  ring=nxt
 end
 local best,bn,bl
 for pass=1,lid and c.primary=='general' and 1 or 2 do -- clean rock tiles first; any voted tile only when none is clean (a top then takes plain rock, below)
  for mid,n in pairs(votes)do
   local l=lumOf(ts,mid) or 1
   if (pass==2 or (impure(ts,mid)<=M.PURE and not (lid and grey(ts,mid)>.01))) and (not best or n>bn or (n==bn and l<bl)) then best,bn,bl=mid,n,l end
  end
  if best then break end
 end
 if not lid and (best==0x072 or best==0x073) and c.primary=='general' then best,ts=0x0A9,c.ts end -- the side of a cliff seen from above makes stripes on a wall
 -- Volcanic edge tiles have a red corner that repeats down the face of every terrace.
 if best and c.pair=='general__lavaridge' and (RED_CLIFF[best] or (best>=0x27D and best<=0x27F) or best==0x316) then
  local m=lid and 0x271 or 0x27A
  if c.ts and c.ts.midToSlot[m] then best,ts=m,c.ts end
 end
 if best and shoreArt(c,best) then best=lid and 0x071 or 0x0A9;ts=c.ts end
 if best and not lid and c.primary=='general' and mixedRock(best) then best,ts=0x0A9,c.ts end -- a cliff-edge tile carries grass, sand or a shadow strip beside its rock
 -- The wall is drawn with the atlas of its own cell: a tile voted in the atlas of a neighbour map is looked up there.
 if best and ts~=c.ts then
  if best<0x200 and from.primary==c.primary and c.ts and c.ts.midToSlot[best] then ts=c.ts else best=nil end
 end
 if not best and c.primary=='general' and c.ts then
  local fb=c.pair=='general__fallarbor' and (lid and 0x241 or 0x264)
   or c.pair=='general__lavaridge' and (lid and 0x271 or 0x27A)
   or c.pair=='general__sootopolis' and (lid and 0x2D9 or 0x2E1)
   or (lid and (M.CAVE_TOP[c.pair or ''] or 0x071) or 0x0A9)
  if c.ts.midToSlot[fb] then best,ts=fb,c.ts end
 end
 local uv=best and cropWater(ts,best,uvFor(ts,best)) or nil
 c[slot]=uv or false
 return uv
end
local function topLike(c,st)
 local Rock=V.require('Gen3Rock')
 local t=Rock.tileArt(c.ts,c.mid)
 if t and t.foliage then return true end
 local top=caveTop(c) -- a floor tile with a dark rim along one side is no plain top either
 if top and c.mid~=top and c.ts.midToSlot[top] and (lumOf(c.ts,c.mid) or 1)<(lumOf(c.ts,top) or 0)-.015 then return false end
 return not faceLike(c.ts,c.mid,st)
end
local function wet(ts,mid) -- share of a tile's pixels that are water-blue or lava-red (a lid tile with a liquid notch)
 ts.blocksWet=ts.blocksWet or {}
 local v=ts.blocksWet[mid]
 if v then return v end
 v=0
 local slot=ts.imageData and ts.midToSlot and ts.midToSlot[mid]
 if slot then
  local gx,gy=slot%ts.cols*16,math.floor(slot/ts.cols)*16;local n=0
  for y=0,15 do for x=0,15 do
   local r,g,b=ts.imageData:getPixel(gx+x,gy+y);if (b>r+.15 and b>g-.05) or isLava(r,g,b) then n=n+1 end
  end end
  v=n/256
 end
 ts.blocksWet[mid]=v
 return v
end
M.NO_LID={general__meteor_falls={},general__cave={}} -- the purple slides and the bridge planks: never the top of the rock beside them
for _,m in ipairs({0x255,0x256,0x257,0x260,0x261,0x262,0x268,0x269,0x26A})do M.NO_LID.general__meteor_falls[m]=true end
for _,m in ipairs({0x2BB,0x2C3,0x393,0x39B})do for i=0,2 do M.NO_LID.general__cave[m+i]=true end end
local lidUV0
local function lidUV(c,cells,uvFor,st)
 local u=lidUV0(c,cells,uvFor,st,false)
 if c.ts and c.mid and wet(c.ts,c.mid)>.005 then u=lidUV0(c,cells,uvFor,st,true) or u end
 return u
end
function lidUV0(c,cells,uvFor,st,clean)
 if topLike(c,st) and not (clean and wet(c.ts,c.mid)>.005) then return uvFor(c.ts,c.mid) end
 local T=c.base or 0
 local seen={[c]=true};local ring={c}
 for _=1,M.LID_REACH do
  local nxt={}
  for _,q in ipairs(ring)do
   for _,d in ipairs({{0,-1},{-1,0},{1,0},{0,1}})do
    local n=cells[key(q.cx+d[1],q.cy+d[2])]
    if n and not seen[n] and n.shape then
     seen[n]=true
     if n.blocks then
      if math.abs((n.base or 0)-T)<=2 then
       if topLike(n,st) and not (lip(n.ts,n.mid) or n.pair=='general__cave' and CAVE_RIM[n.mid]) and not (clean and (wet(n.ts,n.mid)>.005 or impure(n.ts,n.mid)>M.PURE)) then local u=uvFor(n.ts,n.mid);if u then return u end end
       nxt[#nxt+1]=n
      end
     elseif not n.boundary and math.abs((n.floorHigh or n.base or 0)-T)<=2 and not (n.floor and n.floor.step) then
      local k=n.shape.kind
      local g=(k=='flat' or k=='grass') and (n.collision or 0)==0 and (n.shape.groundMid or n.mid) or (k=='tree' or k=='flat' or k=='grass') and n.shape.ground or nil
      if g and ((M.NO_LID[n.pair or ''] or {})[g] or lip(n.ts,g)) then g=nil end
      if g and not clean then local u=uvFor(n.ts,g);if u then return u end end
     end
    end
   end
  end
  ring=nxt;if #ring==0 then break end
 end
 local top=caveTop(c)
 return top and c.shape.kind=='caveWall' and uvFor(c.ts,top) or clean and M.ledgeFaceUV(c,cells,uvFor) or uvFor(c.ts,c.mid)
end

local function insetAt(lo,hi,lean,R,y)
 if y<lo or y>hi then return 0 end
 local drop=hi-lo;if drop<=0 then return 0 end
 local o=lean*(y-lo)/drop
 if R>0 and y>hi-R then local t=(y-(hi-R))/R;o=o+R*(1-math.sqrt(math.max(0,1-t*t))) end
 return o
end
-- A convex corner shares one quarter circle between the lid and the two walls.
local corners={{2,4},{4,1},{1,3},{3,2}}
local arc={{1,0},{.61732,.07612},{.29289,.29289},{.07612,.61732},{0,1}}
-- Both walls use the deeper inset and start bending above the higher landing.
-- Opposite bends normally share one tile. A three-wide sand outcrop
-- has a whole tile at each corner and a straight section in between.
local sandCorners={[0x080]={2,2},[0x082]={-2,2},[0x090]={2,-2},[0x092]={-2,-2}}
local function sandCorner(c,cells)
 local d=sandCorners[c.mid]
 if not d or c.primary~='general' then return false end
 local x,z=c.cx+d[1],c.cy+d[2]
 local function match(i,j,dx,dz)
  local n=cells[key(i,j)]
  local a=n and sandCorners[n.mid]
  return a and a[1]==dx and a[2]==dz
 end
 return match(x,c.cy,-d[1],d[2]) and match(c.cx,z,d[1],-d[2]) and match(x,z,-d[1],-d[2])
end
local function radius(y,lo,hi,wetFoot,other,wide)
 local bottom=math.min(lo,other)
 local d=hi-bottom
 local room=(wide and 15 or 7.5)-insetAt(bottom,hi,M.LEAN*d,math.min(M.FILLET,d/2),y)
 return math.max(0,math.min(room,wetFoot and 8 or (lo==other and 4 or 1.25)*(y-math.max(lo,other))))
end
local function face(emit,uv,shade,ax,az,bx,bz,ix,iz,lo,hi,ends,plain)
 if not uv then return end
 local u1,u2,vt,vb=uv[1][1],uv[2][1],uv[1][2],uv[3][2]
 local drop=hi-lo
 local lean=plain and 0 or M.LEAN*drop
 local R=plain and 0 or math.min(M.FILLET,drop/2)
 local endA,endB=ends and ends[1],ends and ends[2]
 local ex,ez=bx-ax,bz-az;local el=math.sqrt(ex*ex+ez*ez);ex,ez=ex/el,ez/el
 local function off(y)return insetAt(lo,hi,lean,R,y) end
 -- a face reaches SEAM past its ends and under its foot, so neighbours overlap instead of leaving a hairline
 local S=plain and 0 or M.SEAM
 local ra,rb=ends and ends.ra,ends and ends.rb
 local function point(y,a,k)
  local o,t=off(y),0
  local fn=a and endA or endB
  if fn then o,t=fn(y) end
  local joint=false
  if (a and ra) or (not a and rb) then
   local other=a and ends.loA or ends.loB
   joint=y==lo and other<lo
   local r=radius(y,lo,hi,a and ends.wetA or not a and ends.wetB,other,ends.wide)
   t=t+arc[k][1]*r;o=o+arc[k][2]*r
  else t=t-S end
  return {(a and ax+ex*t or bx-ex*t)+ix*o,not joint and y<lo+1e-6 and y-S or y,(a and az+ez*t or bz-ez*t)+iz*o}
 end
 local function span(y,other)
  return (u2-u1)*(ends.wide and .36 or .19)*(lo==other and 1 or math.max(0,math.min(1,(y-math.max(lo,other))/6)))
 end
 local function strip(ya,yb)
  local ct=hi-math.floor((hi-ya)/16+1e-6)*16
  local va,vbv
  if ct-16<lo-1e-6 then va=vb-(vb-vt)*(ya-lo)/16;vbv=vb-(vb-vt)*(yb-lo)/16
  else va=vt+(vb-vt)*(ct-ya)/16;vbv=vt+(vb-vt)*(ct-yb)/16 end
  -- Collapse the texture span with the arc at a terrace.
  local left,lt=0,0
  local right,rt=0,0
  if ra then left,lt=span(yb,ends.loA),span(ya,ends.loA) end
  if rb then right,rt=span(yb,ends.loB),span(ya,ends.loB) end
  local lb,l=u1+2*left,u1+2*lt
  local rbottom,r=u2-2*right,u2-2*rt
  local a,b=point(yb,true,1),point(ya,true,1)
  emit({a,point(yb,false,1),point(ya,false,1),b},{{lb,vbv},{rbottom,vbv},{r,va},{l,va}},shade)
  -- Each wall owns half the bend. The middle vertices coincide on the diagonal.
  if ra and ya>ends.loA then
   for k=2,3 do
    local h,g=point(yb,true,k),point(ya,true,k)
    local ub,u=u1+left*(3-k),u1+lt*(3-k)
    emit({h,a,b,g},{{ub,vbv},{lb,vbv},{l,va},{u,va}},shade+(ra-shade)*(k-1.5)/4)
    a,b,l,lb=h,g,u,ub
   end
  end
  if rb and ya>ends.loB then
   a,b=point(yb,false,1),point(ya,false,1)
   for k=2,3 do
    local h,g=point(yb,false,k),point(ya,false,k)
    local ub,u=u2-right*(3-k),u2-rt*(3-k)
    emit({a,h,g,b},{{rbottom,vbv},{ub,vbv},{u,va},{r,va}},shade+(rb-shade)*(k-1.5)/4)
    a,b,r,rbottom=h,g,u,ub
   end
  end
 end
 -- Faces that meet at an edge must cut it at the same heights, or the rounded tops leave hairline cracks:
 -- every face cuts its top at the same offsets below the top (FILLET_CUTS), then at its courses and breaks.
 local cuts={hi,lo}
 if ra then cuts[#cuts+1]=math.min(hi,math.max(lo,ends.loA)+(lo==ends.loA and 2 or 6)) end
 if rb then cuts[#cuts+1]=math.min(hi,math.max(lo,ends.loB)+(lo==ends.loB and 2 or 6)) end
 if not plain then for _,d in ipairs(M.FILLET_CUTS)do if hi-d>lo+1e-6 then cuts[#cuts+1]=hi-d end end end
 for y=hi-16,lo+1e-6,-16 do cuts[#cuts+1]=y end
 if ends and ends.breaks then for _,b in ipairs(ends.breaks)do if b>lo+1e-6 and b<hi-1e-6 then cuts[#cuts+1]=b end end end
 table.sort(cuts,function(p,q)return p>q end)
 local y1=hi
 for k=2,#cuts do if cuts[k]<y1-1e-4 then strip(y1,cuts[k]);y1=cuts[k] end end
end

local function rampWall(emit,uv,shade,ax,az,bx,bz,pA,pB,qA,qB,onlyOut)
 if not uv then return end
 local u1,u2,vt,vb=uv[1][1],uv[2][1],uv[1][2],uv[3][2]
 local function vOf(hh)return vb-(vb-vt)*math.min(1,math.max(0,hh)/16) end
 local function piece(x1,z1,x2,z2,p1,p2,q1,q2,out)
  if math.abs(p1-q1)<.25 and math.abs(p2-q2)<.25 then return end
  if onlyOut and not out then return end
  local lo1,lo2=math.min(p1,q1),math.min(p2,q2)
  local hi1,hi2=math.max(p1,q1),math.max(p2,q2)
  local v1,v2=vOf(hi1-lo1),vOf(hi2-lo2)
  local S=M.SEAM*3;local L=math.sqrt((bx-ax)^2+(bz-az)^2);local ex,ez=(bx-ax)/L,(bz-az)/L -- overlap the neighbours: the wall reaches SEAM past its true ends, under its foot and over its lid
  if x1==ax and z1==az then x1,z1=x1-ex*S,z1-ez*S end
  if x2==bx and z2==bz then x2,z2=x2+ex*S,z2+ez*S end
  lo1,lo2,hi1,hi2=lo1-S,lo2-S,hi1+S,hi2+S
  if out then emit({{x1,lo1,z1},{x2,lo2,z2},{x2,hi2,z2},{x1,hi1,z1}},{{u1,vb},{u2,vb},{u2,v2},{u1,v1}},shade)
  else emit({{x2,lo2,z2},{x1,lo1,z1},{x1,hi1,z1},{x2,hi2,z2}},{{u2,vb},{u1,vb},{u1,v1},{u2,v2}},shade) end
 end
 local dA,dB=pA-qA,pB-qB
 if dA*dB>=0 then piece(ax,az,bx,bz,pA,pB,qA,qB,(dA+dB)>0)
 else
  local s=dA/(dA-dB);local mx,mz=ax+(bx-ax)*s,az+(bz-az)*s
  local mh=pA+(pB-pA)*s
  piece(ax,az,mx,mz,pA,mh,qA,mh,dA>0);piece(mx,mz,bx,bz,mh,pB,mh,qB,dB>0)
 end
end
local RV={{2,3},{4,1},{3,4},{1,2}}
local OPP={2,1,4,3}
local NV={{1,4},{3,2},{2,1},{4,3}}
M.STAIR_TREADS=4
local function stairFlight(n,cells)
 local f=n.floor
 if not (n.stairs or (n.shape and n.shape.kind=='steps') or (f and f.step)) or not n.base then return nil end
 for _,ax in ipairs({{{0,-1},{0,1}},{{-1,0},{1,0}}})do
  local a=cells[key(n.cx+ax[1][1],n.cy+ax[1][2])]
  local b=cells[key(n.cx+ax[2][1],n.cy+ax[2][2])]
  if a and b and a.base and b.base then
   local B=n.base
   local da,db=a.base-B,b.base-B
   local up,dhi,dlo
   if da>.5 and db<-.5 then up,dhi,dlo=ax[1],a,b elseif db>.5 and da<-.5 then up,dhi,dlo=ax[2],b,a end
   if up then
    local R=dhi.base-B
    if dlo.base<B-.5 and not (dlo.floor and dlo.floor.step) and not (dhi.floor and dhi.floor.step) then B=dlo.base;R=dhi.base-B end
    return {up=up,foot=B,rise=R}
   end
  end
 end
 return nil
end
local function stairSide(emit,uv,shade,n,fl,ax,az,bx,bz,pA,pB)
 local T=M.STAIR_TREADS
 local nx0,nz0=n.cx*16,n.cy*16
 local function tOf(x,z) -- depth from the flight's lower edge, 0..16
  if fl.up[1]~=0 then return fl.up[1]>0 and (x-nx0) or (nx0+16-x) end
  return fl.up[2]>0 and (z-nz0) or (nz0+16-z)
 end
 local ta,tb=tOf(ax,az),tOf(bx,bz)
 local function lerp(s)return ax+(bx-ax)*s,az+(bz-az)*s,pA+(pB-pA)*s end
 if math.abs(ta-tb)<.01 then
  local k=ta<8 and 0 or T-1
  local H=fl.foot+(k+1)*fl.rise/T
  rampWall(emit,uv,shade,ax,az,bx,bz,pA,pB,math.max(H,pA),math.max(H,pB),false)
  return
 end
 for k=0,T-1 do
  local s0,s1=(16*k/T-ta)/(tb-ta),(16*(k+1)/T-ta)/(tb-ta)
  if s0>s1 then s0,s1=s1,s0 end
  local x1,z1,p1=lerp(s0);local x2,z2,p2=lerp(s1)
  local H=fl.foot+(k+1)*fl.rise/T
  rampWall(emit,uv,shade,x1,z1,x2,z2,p1,p2,math.max(H,p1),math.max(H,p2),false)
 end
end
-- Rock beside a mud slope carries the border of the slope: plain rock face.
local BESIDE_MUD={general__fallarbor={0x264,set({0x32A,0x32B,0x332,0x333})},
 general__mauville={0x0A9,set({0x268,0x269,0x270,0x271})},general__fortree={0x0A9,set({0x2E4,0x2E5,0x2EC,0x2ED})}}
-- Original edge tiles combine two planes, often with a painted ground shadow.
-- Use their matching interior texels for the separate 3D surfaces. A base
-- entrance or cave mouth keeps its own front, never a neighbour's side.
local function cliffArt(c)
 if c.primary~='general' then return end
 local m=c.mid
 local mud=BESIDE_MUD[c.pair];if mud and mud[2][m] then m=mud[1] end
 if c.pair=='general__mossdeep' and m==0x345 then return 0x071,0x0A9 end
 if c.pair=='general__sootopolis' and (m==0x2DE or m==0x2DF) and c.shape.kind=='cliff' then return 0x071,0x0A9,0x07C end -- the brown bank above a tree
 if c.pair=='general__sootopolis' and (c.shape.kind=='cliff' or c.shape.kind=='rock') and m>=0x2CD and m<=0x2FD then
  return 0x2D9,0x2E1
 end
 -- The pit in the white crater has dark green walls.
 if c.pair=='general__mossdeep' and (m==0x344 or m==0x34B or (m>=0x34D and m<=0x351)) then return 0x2B1,0x344 end
 if c.pair=='general__mossdeep' and (c.shape.kind=='cliff' or c.shape.kind=='rock')
   and (m==0x2A4 or m==0x352 or (m>=0x2A8 and m<=0x2BA) or (m>=0x338 and m<=0x33A) or (m>=0x340 and m<=0x34F)) then
  return 0x2B1,0x349
 end
 if c.pair=='general__lavaridge' and RED_CLIFF[m] then return 0x271,0x27A,0x30F end
 if c.shape.kind~='cliff' then return end
 if M.SECRET_DOOR[c.behavior] and m~=0x208 then return 0x071,0x0A9,0x07C end
 if c.pair=='general__dewford' and m==0x220 then return 0x071,0x0A9,0x07C end
 if c.pair=='general__fallarbor' and (m==0x2C2 or m==0x2C3) then return 0x269,0x269 end
 if c.pair=='general__fallarbor' and
   (m==0x208 or m>=0x220 and m<=0x222 or m==0x228 or m==0x22A or m==0x2D6 or m==0x2D7 or m>=0x238 and m<=0x24D or m>=0x253 and m<=0x255 or m>=0x25B and m<=0x25C
    or m>=0x263 and m<=0x265 or m==0x233 or m==0x234) then
  return 0x241,0x264,0x265
 end
 if c.pair=='general__fallarbor' and (m==0x201 or m==0x202 or m==0x203 or m==0x209 or m==0x20B or m==0x211 or m==0x213) then return 0x071,0x0A9,0x07C end
 if c.pair=='general__mauville' and (m>=0x21B and m<=0x21D or m>=0x22B and m<=0x22D or m==0x24B or m==0x24C) then return 0x071,0x0A9,0x07C end -- desert and pale grass edges
 if m>=0x068 and m<=0x06D or m>=0x070 and m<=0x07D or m>=0x080 and m<=0x082
   or m>=0x088 and m<=0x08C or m>=0x090 and m<=0x094 or m==0x09B or m==0x09C
   or m>=0x0A8 and m<=0x0AC or m>=0x0B4 and m<=0x0B7 or m==0x0BF or m==0x0A0 or m==0x0A2 or m==0x0A3 or MIXED[m] or c.shape.coastalRidge then
  return 0x071,0x0A9,0x07C
 end
 -- Rock wall with an end of the bike rail over it: the bar is a model (Gen3BuildPieces), the rock is plain.
 if c.pair=='general__lilycove' and (m==0x312 or m==0x314 or m==0x320 or m==0x322) then return 0x071,0x0A9,0x07C end
end
-- The seabed gets darker with its depth: three kinds of rock, each with its own top and wall.
local function seabed(m)
 if m>=0x24A and m<=0x25F or m>=0x2CA and m<=0x2DF then return 0x253,0x25B end
 if m>=0x232 and m<=0x249 and m~=0x238 and m~=0x239 or m>=0x262 and m<=0x264 or m>=0x26A and m<=0x26C or m>=0x2B2 and m<=0x2C9 then return 0x23B,0x243 end
 return 0x213,0x21E
end
local function flipUV(uv)return {uv[2],uv[1],uv[4],uv[3]} end
-- Every other plain cave wall is mirrored, against repetition. Not on the seabed: its rock has a dark right column, two of them would stand side by side.
local function mirrorFace(c,fuv)
 if fuv and c.shape.kind=='caveWall' and c.pair~='general__underwater' and (c.cx*17+c.cy*31)%2==1
   and not (c.doorArch or M.SPOT_MIDS[c.mid] or (c.ts and darkHole(c.ts,c.mid))) then return flipUV(fuv) end
 return fuv
end
local function coastalUV(c,cells,uvFor,lid,faceUV,fm)
 -- Every seabed ledge is plain sand on top and ribbed rock on its sides. Its rim tiles carry the end triangle of
 -- a terrace, a band of rock or a diagonal of the trench, which must not repeat on the flat top.
 if c.pair=='general__underwater' and c.shape.kind=='caveWall' and not c.doorArch then
  local top,wall=seabed(c.mid);wall=uvFor(c.ts,wall) or faceUV
  return c.ramp and wall or uvFor(c.ts,top) or lid,wall
 end
 -- Seafloor Cavern shares its tileset with the town. Its dark side rocks resemble openings.
 if c.pair=='general__pacifidlog' and not c.doorArch then
  local m=c.mid
  if (c.shape.kind=='caveWall' and m~=0x288 and m~=0x289 and m~=0x28A and m~=0x290 and m~=0x292)
    or (c.shape.kind=='cliff' and (m==0x276 or m==0x27E or m==0x293 or m==0x294)) then
   return uvFor(c.ts,0x279) or lid,uvFor(c.ts,0x281) or faceUV
  end
 end
 local top,wall=navelRock(c)
 if top and c.shape.kind=='caveWall' and not (c.doorArch or M.SPOT_MIDS[c.mid] or (top~=0x364 and c.ts and darkHole(c.ts,c.mid))) then
  return uvFor(c.ts,top) or lid,uvFor(c.ts,wall) or faceUV
 end
 if c.floor and c.floor.object and sandEnd(c,cells) then
  return uvFor(c.ts,c.base==0 and 0x124 or 0x071) or lid,uvFor(c.ts,0x0A9) or faceUV
 end
 -- A sea-level edge strip beside open water shows the shallows, not the dry cap.
 if c.primary=='general' and c.hmap and not c.arrow and c.base==0 and not c.ramp then
  local m=c.mid
  if m==0x15E or m==0x15F or m==0x166 or m==0x167 or m==0x16E or m==0x16F then
   local n=cells[key(c.cx+(m%2==0 and -1 or 1),c.cy)]
   if n and (n.shape.kind=='water' or n.mid==0x19B or n.mid==0x19E) and n.base==c.base then return uvFor(c.ts,0x19E) or lid,faceUV end
  end
 end
 -- The secret base mark is on the front of the rock, below the cap.
 if c.primary=='general' and c.mid==0x1A0 and c.arrow and c.arrow.dir=='N' then
  return uvFor(c.ts,0x071) or lid,faceUV
 end
 local cap,wall,alt=cliffArt(c)
 -- The general cliff's west slope and the shaded sides of a sea rock are drawn over a dark backing, never a cave opening.
 local west=c.primary=='general' and c.shape.kind=='cliff' and (c.mid==0x0EE or c.mid==0x0EF or c.mid==0x166 or c.mid==0x167 or c.mid==0x16E or c.mid==0x16F)
 local rim=c.pair=='general__mossdeep' and c.mid==0x352 -- the white rim of the crater pit, drawn over the dark of the pit
 local special=c.doorArch or lightSpot(c) or (not west and not rim and not M.SECRET_DOOR[c.behavior] and c.ts and darkHole(c.ts,c.mid))
 if cap and not special then
  -- Alternate clean centre motifs and mirror horizontally across columns to break wide-terrace repetition.
  if alt and (c.cx*7+c.cy*13)%11<4 then wall=alt end
  local wuv=uvFor(c.ts,wall) or faceUV
  if wuv and (c.cx*17+c.cy*31)%2==1 then wuv=flipUV(wuv) end
  if c.ramp then return c.ramp.slope and wuv or lid,wuv end
  return uvFor(c.ts,cap) or lid,wuv
 end
 if not special and c.primary=='general' and c.shape.kind=='cliff' and (west or shoreArt(c,c.mid) or (c.mid<0x200 and c.ts and wet(c.ts,c.mid)>.005)) then
  local wuv=uvFor(c.ts,0x0A9) or faceUV
  if wuv and (c.cx*17+c.cy*31)%2==1 then wuv=flipUV(wuv) end
  return uvFor(c.ts,0x071) or lid,wuv
 end
 if fm and shoreArt(c,fm) then faceUV=uvFor(c.ts,0x0A9) or faceUV end
 if c.shape.coastalRidge then return uvFor(c.ts,0x071) or lid,uvFor(c.ts,0x0A9) or faceUV end
 if c.primary=='general' and (c.mid==0x079 or c.mid==0x182 or c.mid==0x184) then
  local n=cells[key(c.cx,c.cy+1)]
  if n and n.shape.kind=='water' and n.mid==0x170 then return uvFor(c.ts,0x071) or lid,faceUV end
 end
 return lid,faceUV
end
local function appendRamp(c,cells,emit,uvFor)
 local r=c.ramp;local x,z=c.cx*16,c.cy*16
 local lid=uvFor(c.ts,c.mid);local fm=faceMid(c,cells);local fuv=fm and cropWater(c.ts,fm,uvFor(c.ts,fm)) or lid
 if impure(c.ts,fm or c.mid)>M.PURE then fuv=M.ledgeFaceUV(c,cells,uvFor) or fuv end
 if r.slope and not lightSpot(c) then lid=fuv
 elseif caveTop(c) and c.shape.kind=='caveWall' and not (c.doorArch or M.SPOT_MIDS[c.mid] or darkHole(c.ts,c.mid)) then lid=lidUV(c,cells,uvFor,c.mass and massStats(c.mass) or nil) or lid
 elseif c.ts and c.mid and wet(c.ts,c.mid)>.005 then lid=lidUV0(c,cells,uvFor,c.mass and massStats(c.mass) or nil,true) or lid -- a water notch in the lid art
 elseif c.floor and c.floor.cls=='FACE' and c.ts and c.mid and lidDirty(c.ts,c.mid) then lid=M.ledgeFaceUV(c,cells,uvFor,true) or lid end
 lid,fuv=coastalUV(c,cells,uvFor,lid,fuv,fm)
 fuv=mirrorFace(c,fuv)
 local Parapet=V.require('Gen3Parapet');local par=Parapet.is(c)
 if par then lid,fuv=Parapet.lid(c,uvFor) or lid,Parapet.face(c,uvFor) or fuv end
 if r.cone then
  local ax,az=({x,x+16,x+16,x})[r.cone.apex],({z,z,z+16,z+16})[r.cone.apex]
  local D=r.cone.D;local k=D/16;local T=r[1]>r[2] and r[1] or r[2];T=math.max(r[1],r[2],r[3],r[4])
  local N=6
  local inv=r.cone.inv
  local function hAt(px,pz)local d=math.sqrt((px-ax)^2+(pz-az)^2);if inv then return T-D+math.min(D,k*d) end;return T-math.min(D,k*d) end
  local function uvAt(u,v)
   local function mix(i,j)return lid[i][j]*(1-u)*(1-v)+lid[2][j]*u*(1-v)+lid[3][j]*u*v+lid[4][j]*(1-u)*v end
   return {mix(1,1),mix(1,2)}
  end
  for i=0,N-1 do for j=0,N-1 do
   local u0,u1,v0,v1=i/N,(i+1)/N,j/N,(j+1)/N
   local P={{x+16*u0,z+16*v0},{x+16*u1,z+16*v0},{x+16*u1,z+16*v1},{x+16*u0,z+16*v1}}
   local Q={{u0,v0},{u1,v0},{u1,v1},{u0,v1}}
   local vs,uvs={},{}
   for t=1,4 do vs[t]={P[t][1],hAt(P[t][1],P[t][2]),P[t][2]};uvs[t]=uvAt(Q[t][1],Q[t][2]) end
   emit(vs,uvs,1)
  end end
 else
 emit({{x,r[1],z},{x+16,r[2],z},{x+16,r[3],z+16},{x,r[4],z+16}},lid,1)
 end
 for i,d in ipairs(DIRS)do
  local n=cells[key(c.cx+d[1],c.cy+d[2])]
  if n and not (n.ramp and n.ramp.comp==r.comp) then
   local h=besideHeight(n)
   if h then
    local ax,az,bx,bz
    if i==1 then ax,az,bx,bz=x+16,z,x+16,z+16 elseif i==2 then ax,az,bx,bz=x,z+16,x,z elseif i==3 then ax,az,bx,bz=x+16,z+16,x,z+16 else ax,az,bx,bz=x,z,x+16,z end
    local qA,qB=h,h
    if n.ramp then qA,qB=n.ramp[NV[i][1]],n.ramp[NV[i][2]] end
    local wuv=V.require('Gen3Falls').is(n) and uvFor(n.ts,0x170) or fuv -- above the slope a fall shows its water
    rampWall(emit,wuv,M.SHADE[i],ax,az,bx,bz,r[RV[i][1]],r[RV[i][2]],qA,qB,n.blocks and true or false)
    local fl=M.STAIR_SIDES and not n.blocks and stairFlight(n,cells)
    if fl then stairSide(emit,fuv,M.SHADE[i],n,fl,ax,az,bx,bz,r[RV[i][1]],r[RV[i][2]]) end
   end
  end
 end
 if par then Parapet.append(c,cells,emit,uvFor,c.base or r[1]) end
 return true
end
-- A doorway tile has a dark opening at its foot; a rock tile with a grey foot shadow there is no door.
function darkHole(ts,mid)
 ts.blocksHole=ts.blocksHole or {}
 local v=ts.blocksHole[mid]
 if v==nil then
  v=false
  local slot=ts.imageData and ts.midToSlot and ts.midToSlot[mid]
  if slot then
   local gx,gy,l,m=slot%ts.cols*16,math.floor(slot/ts.cols)*16,0,0
   for y=12,14 do for x=7,8 do local r,g,b=ts.imageData:getPixel(gx+x,gy+y);l=l+.3*r+.59*g+.11*b;m=m+math.max(r,g,b) end end
   local l2,m2=0,0 -- an opening whose foot row is a grey shadow line (Route 105/111 mounds) is still dark higher up
   for y=8,10 do for x=7,8 do local r,g,b=ts.imageData:getPixel(gx+x,gy+y);l2=l2+.3*r+.59*g+.11*b;m2=m2+math.max(r,g,b) end end
   v=(l/6<.25 and m/6<.30) or (l2/6<.25 and m2/6<.30) -- real openings are dark in all channels, not saturated dark-red volcanic rock
  end
  ts.blocksHole[mid]=v
 end
 return v
end
-- Behind a high island the map leaves a single blocked strip before the surf lane.
-- Fit one rock shelf per course inside that strip, closing both ends down to sea level.
local function terrace(c,cells,emit,uvFor)
 local x,z=c.cx*16,c.cy*16
 local top=uvFor(c.ts,0x071)
 local wall=uvFor(c.ts,0x0A9)
 local alt=uvFor(c.ts,0x07C) or wall
 local n=math.floor(c.base/16)
 if not (top and wall) or n<2 then return false end
 local left,right=cells[key(c.cx-1,c.cy)],cells[key(c.cx+1,c.cy)]
 -- A rounded neighbour can recede at the join. Seal the rear up to the plateau.
 face(emit,wall,M.SHADE[3],x,z+16,x+16,z+16,0,-1,0,c.base,nil,true)
 local function cap(v)return {top[1][1],top[1][2]+(top[4][2]-top[1][2])*v} end
 for i=1,n do
  local h=i*16
  local a,b=z+16*(i-1)/n,z+16*i/n
  local u,v=cap((i-1)/n),cap(i/n)
  local r=top[2][1]
  emit({{x,h,a},{x+16,h,a},{x+16,h,b},{x,h,b}},{u,{r,u[2]},{r,v[2]},v},1)
  local rock=(c.cx*7+i*13)%11<4 and alt or wall
  if (c.cx+i)%2==1 then rock=flipUV(rock) end
  face(emit,rock,M.SHADE[4],x+16,a,x,a,0,1,h-16,h,nil,true)
  if not (left and left.shape.terrace) then face(emit,wall,M.SHADE[2],x,z+16,x,a,1,0,h-16,h,nil,true) end
  if not (right and right.shape.terrace) then face(emit,wall,M.SHADE[1],x+16,a,x+16,z+16,-1,0,h-16,h,nil,true) end
 end
 return true
end
function M.append(c,cells,emit,uvFor)
 if c.shape.terrace and terrace(c,cells,emit,uvFor) then return true end
 if c.ramp then return appendRamp(c,cells,emit,uvFor) end
 local T=c.base or 0
 local x,z=c.cx*16,c.cy*16
 local fm=faceMid(c,cells)
 local E=V.require('Gen3Elevation')
 local cave=caveTop(c) and c.shape.kind=='caveWall' and not (c.doorArch or M.SPOT_MIDS[c.mid] or (c.ts and darkHole(c.ts,c.mid)))
 local lid=(not cave and E.BAND_LEVEL=='lower' and c.floor and c.floor.cls=='FACE') and uvFor(c.ts,c.mid) or lidUV(c,cells,uvFor,c.mass and massStats(c.mass) or nil)
 if c.ts and c.mid and wet(c.ts,c.mid)>.005 then lid=lidUV0(c,cells,uvFor,c.mass and massStats(c.mass) or nil,true) or lid
 elseif not cave and c.floor and c.floor.cls=='FACE' and c.ts and c.mid and lidDirty(c.ts,c.mid) then lid=M.ledgeFaceUV(c,cells,uvFor,true) or cropWater(c.ts,c.mid,lid) end
 local fuv=cropWater(c.ts,fm or c.mid,fm and uvFor(c.ts,fm) or uvFor(c.ts,c.mid))
 if impure(c.ts,fm or c.mid)>M.PURE then fuv=M.ledgeFaceUV(c,cells,uvFor) or fuv end -- a notched corner tile: the ridge's clean rock instead
 local dented=dent(c) and c.shape.kind=='cliff'
 if dented then lid,fuv=M.ledgeFaceUV(c,cells,uvFor,true) or lid,M.ledgeFaceUV(c,cells,uvFor) or fuv end
 -- the opening of a doorway is drawn once, on its front; its other sides are plain rock
 if c.shape.kind=='caveWall' and c.ts and fm and (c.doorArch or darkHole(c.ts,fm)) then fuv=M.ledgeFaceUV(c,cells,uvFor) or fuv end
 lid,fuv=coastalUV(c,cells,uvFor,lid,fuv,fm)
 fuv=mirrorFace(c,fuv)
 if M.secretRock(c) then lid,fuv=uvFor(c.ts,0x210) or lid,uvFor(c.ts,0x202) or fuv end -- plain rock top, rock front of the north wall
 local Parapet=V.require('Gen3Parapet');local par=Parapet.is(c)
 if par then lid,fuv=Parapet.lid(c,uvFor) or lid,Parapet.face(c,uvFor) or fuv end -- a stone railing: plain floor under it, rock walls, the rail stands on top
 local drops={}
 local nb,top={},{}
 for i,d in ipairs(DIRS)do
  local n=cells[key(c.cx+d[1],c.cy+d[2])];nb[i]=n
  local h=besideHeight(n);top[i]=h
  if h and n and not n.ramp then
   local fl=not n.blocks and stairFlight(n,cells) -- a wall tile with a ladder on it is drawn as rock at its own height, not as a flight
   if fl and fl.foot<h then h=fl.foot end
   if n.slope then
    local lo=(n.base or 0)+math.min(n.slope[1],n.slope[2],n.slope[3],n.slope[4])
    if lo<h then h=lo end
   end
  end
  if h and n.ramp then
   local qA,qB=n.ramp[NV[i][1]],n.ramp[NV[i][2]]
   top[i]=math.min(h,qA,qB)
   local H=math.min(T,math.max(qA,qB))
   if math.min(qA,qB)<H-.25 then
    local o=OPP[i];local X,Z=n.cx*16,n.cy*16;local ax,az,bx,bz
    if o==1 then ax,az,bx,bz=X+16,Z,X+16,Z+16 elseif o==2 then ax,az,bx,bz=X,Z+16,X,Z elseif o==3 then ax,az,bx,bz=X+16,Z+16,X,Z+16 else ax,az,bx,bz=X,Z,X+16,Z end
    rampWall(emit,fuv,M.SHADE[i],ax,az,bx,bz,math.min(n.ramp[RV[o][1]],H),math.min(n.ramp[RV[o][2]],H),H,H,false)
   end
   h=H
  end
  if h and h<T-.25 then drops[i]=h end
 end
 -- A doorway is two tiles: the arch (this face tile, at the foot of a higher wall) and the floor in front of it.
 -- The arch stands once in the wall, one course high; above it plain rock, the floor inside it dark.
 local function doorAt(q,qn)return faceMid(q,cells)==q.mid and darkHole(q.ts,q.mid) and qn[4] and qn[3] and not qn[3].blocks and (besideHeight(qn[4]) or (q.base or 0))>(q.base or 0)+15.75 end
 local secret=M.SECRET_DOOR[c.behavior] and c.shape.kind=='cliff'
 local door=doorAt(c,nb)
 if door and M.DOOR_RECESS then
  -- the floor inside the opening is the arch's own dark (a patch from the middle of its hole)
  local a=uvFor(c.ts,c.mid)
  local function at(u,v)local function m(j)return a[1][j]*(1-u)*(1-v)+a[2][j]*u*(1-v)+a[3][j]*u*v+a[4][j]*(1-u)*v end;return {m(1),m(2)} end
  lid={at(.45,.8),at(.55,.8),at(.55,.9),at(.45,.9)}
 end
 if (door or c.doorArch) and not M.DOOR_RECESS then
  -- the doorway's own tile is its face, not its top: the top takes the rock lid of a neighbour of the same height
  for _,j in ipairs({2,1})do local n=nb[j];if n and n.blocks and n.base==c.base and not n.doorArch then lid=lidUV(n,cells,uvFor,n.mass and massStats(n.mass) or nil) or lid;break end end
 end
 local lean,R=M.LEAN,M.FILLET
 local function insetOwn(i,y)local h=drops[i];if not h or (nb[i] and nb[i].jumpSlope) then return 0 end;local drop=T-h;return insetAt(h,T,lean*drop,math.min(R,drop/2),y) end
 local function rampAt(o,px,py)local r=o.ramp;local dx,dy=px-o.cx,py-o.cy
  return r[(dy==0) and (dx==0 and 1 or 2) or (dx==1 and 3 or 4)] end
 local function endAt(i,j)
  local n,q=nb[j],cells[key(c.cx+DIRS[i][1]+DIRS[j][1],c.cy+DIRS[i][2]+DIRS[j][2])]
  local px,py=c.cx+((i==1 or j==1) and 1 or 0),c.cy+((i==3 or j==3) and 1 or 0)
  local hn,hq,he=top[j],besideHeight(q),drops[i] or T
  if n and n.ramp then hn=rampAt(n,px,py) elseif n and n.jumpSlope and drops[j] then hn=drops[j] end
  if q and q.ramp then hq=rampAt(q,px,py) end
  return function(y)
   local nS=hn and hn>=y-.25
   local qS=hq and hq>=y-.25
   if nS and qS then return 0,0 end
   if nS then
    if n.blocks and not n.ramp then
     local lo=math.max(he,hq or he);local hi=math.min(hn,T);local d=hi-lo
     if d<=0 then return 0,0 end
     return insetAt(lo,hi,lean*d,math.abs(hn-T)<.25 and math.min(R,d/2) or 0,y),0
    end
    return 0,0
   end
   if qS then return 0,0 end
   return insetOwn(i,y),insetOwn(j,y)
  end
 end
 local function ins(i,j)if not drops[i] then return (top[i] and top[i]>T+.25) and -1 or 0 end;local o=endAt(i,j)(T);return o-M.SEAM end
 local wide=not (drops[1] and drops[2] or drops[3] and drops[4]) and sandCorner(c,cells)
 c.roundSea,c.roundShallow=nil,nil
 local function convex(i,j)
  if not drops[i] or not drops[j] or T-math.max(drops[i],drops[j])<7.99 or door or c.doorArch or par or c.boundary or c.primary~='general' or (c.shape.kind~='cliff' and c.shape.kind~='caveWall' and not (c.shape.kind=='rock' and cliffArt(c))) then return end
  local a,b=nb[i],nb[j]
  if a.ramp or b.ramp or a.stairs or b.stairs or a.doorArch or b.doorArch or a.jumpSlope or b.jumpSlope then return end
  if M.DOOR_BEHAVIOR[a.behavior] or M.DOOR_BEHAVIOR[b.behavior] then return end
  if (a.ts and a.mid and darkHole(a.ts,a.mid)) or (b.ts and b.mid and darkHole(b.ts,b.mid)) then return end
  local q=cells[key(c.cx+DIRS[i][1]+DIRS[j][1],c.cy+DIRS[i][2]+DIRS[j][2])]
  if q and M.DOOR_BEHAVIOR[q.behavior] then return end
  if q and not q.ramp and (besideHeight(q) or T)<=math.max(drops[i],drops[j]) then return M.SHADE[j] end
 end
 local function sea(i,j)
  if drops[i]~=drops[j] then return end
  local function wetMid(n)
   if n.shape and n.shape.kind=='water' then return 0x170 end
   if n.ts==c.ts and n.base==0 and (n.mid==0x19B or n.mid==0x19E or n.mid==0x1AE) then return 0x19E end
  end
  local a,b=wetMid(nb[i]),wetMid(nb[j])
  if a and b and c.ts.midToSlot[math.max(a,b)] then return math.max(a,b) end
 end
 if not (convex(2,4) or convex(4,1) or convex(1,3) or convex(3,2)) then
  emit({{x+ins(2,4),T,z+ins(4,2)},{x+16-ins(1,4),T,z+ins(4,1)},{x+16-ins(1,3),T,z+16-ins(3,1)},{x+ins(2,3),T,z+16-ins(3,2)}},lid,1)
 else
  local rim,tex={},{}
  for k,pair in ipairs(corners)do
   local i,j=pair[1],pair[2]
   local X,Z=x+((k==2 or k==3) and 16 or 0),z+(k>=3 and 16 or 0)
   local dx,dz=(k==2 or k==3) and -1 or 1,k>=3 and -1 or 1
   local ix,iz=ins(dx==1 and 2 or 1,dz==1 and 4 or 3),ins(dz==1 and 4 or 3,dx==1 and 2 or 1)
   local bend=convex(i,j)
   local water=bend and sea(i,j)
   if water then
    c.roundSea=c.roundSea or {}
    c.roundSea[k]=drops[i]
    if water==0x19E then c.roundShallow=c.roundShallow or {};c.roundShallow[k]=true end
   end
   local r=bend and radius(T,drops[i],T,false,drops[j],wide) or 0
   for t=1,bend and #arc or 1 do
    local u,v=arc[t][1]*r,arc[t][2]*r
    if k%2==1 then u,v=v,u end
    rim[#rim+1]={X+dx*(ix+u),T,Z+dz*(iz+v)}
    tex[#tex+1]=bend and {lid[k][1]+dx*u*(lid[2][1]-lid[1][1])/16,lid[k][2]+dz*v*(lid[3][2]-lid[1][2])/16} or lid[k]
   end
  end
  for i=2,#rim-2,2 do emit({rim[1],rim[i],rim[i+1],rim[i+2]},{tex[1],tex[i],tex[i+1],tex[i+2]},1) end
 end
 local function ends(i,ja,jb)
  local b={}
  for _,j in ipairs({ja,jb})do local h=top[j];if h and h>drops[i]+.25 and h<T-.25 then b[#b+1]=h end
   local q=cells[key(c.cx+DIRS[i][1]+DIRS[j][1],c.cy+DIRS[i][2]+DIRS[j][2])];local hq=besideHeight(q);if hq and hq>drops[i]+.25 and hq<T-.25 then b[#b+1]=hq end end
  local ra,rb=convex(i,ja),convex(i,jb)
  local function edge(j,bend)
   local own=endAt(i,j)
   if not bend or drops[i]<=drops[j] then return own end
   -- The short wall starts exactly where the tall wall meets the terrace.
   local offset,along=endAt(j,i)(drops[i])
   return function(y)
    if y==drops[i] then return along,offset end
    return own(y)
   end
  end
  return {edge(ja,ra),edge(jb,rb),breaks=b,loA=drops[ja],loB=drops[jb],
   wide=wide,ra=ra,rb=rb,wetA=ra and sea(i,ja),wetB=rb and sea(i,jb)}
 end
 if drops[1] then face(emit,fuv,M.SHADE[1],x+16,z,x+16,z+16,-1,0,drops[1],T,ends(1,4,3)) end
 if drops[2] then face(emit,fuv,M.SHADE[2],x,z+16,x,z,1,0,drops[2],T,ends(2,3,4)) end
 local below=nb[3]
 if drops[3] and not M.DOOR_RECESS and below and below.blocks and not below.ramp and math.abs(drops[3]-(below.base or 0))<.25 and T>drops[3]+15.75 then
  -- the tile above a doorway is the arch's top: its own art one course high, rock above
  local bn={}
  for i,d in ipairs(DIRS)do bn[i]=cells[key(below.cx+d[1],below.cy+d[2])] end
  if doorAt(below,bn) then
   local e=ends(3,2,1);local f1=drops[3]+16
   face(emit,uvFor(c.ts,c.mid) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,drops[3],f1,e)
   if T>f1+.25 then face(emit,M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f1,T,e) end
   drops[3]=nil
  end
 end
 if drops[3] and M.DOOR_RECESS and below and below.blocks and not below.ramp and math.abs(drops[3]-(below.base or 0))<.25 and T>drops[3]+16.25 then
  local bn={}
  for i,d in ipairs(DIRS)do bn[i]=cells[key(below.cx+d[1],below.cy+d[2])] end
  if doorAt(below,bn) then
   local e=ends(3,2,1)
   face(emit,uvFor(below.ts,below.mid),M.SHADE[3],x,z+16,x+16,z+16,0,-1,drops[3],drops[3]+16,e)
   face(emit,M.ledgeFaceUV(below,cells,uvFor) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,drops[3]+16,T,e)
   drops[3]=nil
  end
 end
 if drops[3] and c.doorArch and T>drops[3]+15.75 then
  local e=ends(3,2,1);local f0=drops[3]
  local n=nb[4]
  -- Meteor Falls draws the opening two tiles high: the hole itself is the tile in front, 246 is only its arch.
  local foot=c.pair=='general__meteor_falls' and c.mid==0x246 and below and below.mid==0x24E and below.mid
  if foot then n=c end
  face(emit,uvFor(c.ts,foot or c.mid) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f0,f0+16,e)
  -- 2FE is already the arch. The next tile north is often plateau, not wall.
  if c.pair=='general__cave' and c.mid==0x2FE and below and below.mid==0x306 then
   if T>f0+16.25 then face(emit,uvFor(c.ts,0x2F9) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f0+16,T,e) end
   f0=T
  elseif T>f0+31.75 and n and n.mid and (foot or faceLike(n.ts or c.ts,n.mid,c.mass and massStats(c.mass))) then
   face(emit,uvFor(n.ts or c.ts,n.mid) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f0+16,f0+32,e);f0=f0+32
  else f0=f0+16 end
  if T>f0+.25 then face(emit,M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f0,T,e) end
  drops[3]=nil
 end
 if drops[3] and (door or secret or dented) and not M.DOOR_RECESS then
  local e=ends(3,2,1);local f1=math.min(T,drops[3]+16)
  face(emit,uvFor(c.ts,c.mid) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,drops[3],f1,e)
  if T>f1+.25 then face(emit,not secret and M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,f1,T,e) end
  drops[3]=nil
 end
 if drops[3] then
  local panel=(M.PANEL[c.pair or ''] or {})[c.mid] and uvFor(c.ts,c.mid)
  face(emit,panel or fuv,M.SHADE[3],x,z+16,x+16,z+16,0,-1,drops[3],T,ends(3,2,1))
 end
 if drops[4] then face(emit,fuv,M.SHADE[4],x+16,z,x,z,0,1,drops[4],T,ends(4,1,2)) end
 if M.UP_FACES then
  for i,d in ipairs(DIRS)do
   local n=nb[i]
   if n and not n.blocks then
    local h=besideHeight(n)
    if h and n.ramp then
     local qA,qB=n.ramp[NV[i][1]],n.ramp[NV[i][2]]
     if math.max(qA,qB)>T+.25 then
      local ax,az,bx,bz
      if i==1 then ax,az,bx,bz=x+16,z,x+16,z+16 elseif i==2 then ax,az,bx,bz=x,z+16,x,z elseif i==3 then ax,az,bx,bz=x+16,z+16,x,z+16 else ax,az,bx,bz=x,z,x+16,z end
      rampWall(emit,fuv,M.SHADE[i],ax,az,bx,bz,T,T,qA,qB,false)
     end
    elseif h and h>T+.25 then
     if i==1 then face(emit,fuv,M.SHADE[2],x+16,z+16,x+16,z,1,0,T,h,nil,true)
     elseif i==2 then face(emit,fuv,M.SHADE[1],x,z,x,z+16,-1,0,T,h,nil,true)
     elseif i==3 then face(emit,fuv,M.SHADE[4],x+16,z+16,x,z+16,0,1,T,h,nil,true)
     elseif door then
      face(emit,(not M.DOOR_RECESS and n.mid and faceLike(n.ts or c.ts,n.mid,c.mass and massStats(c.mass)) and uvFor(n.ts or c.ts,n.mid)) or M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z,x+16,z,0,-1,T,math.min(h,T+16),nil,true)
      if h>T+16.25 then face(emit,M.ledgeFaceUV(c,cells,uvFor) or fuv,M.SHADE[3],x,z,x+16,z,0,-1,T+16,h,nil,true) end
     else face(emit,fuv,M.SHADE[3],x,z,x+16,z,0,-1,T,h,nil,true) end
    end
   end
  end
 end
 V.require('Gen3Crystal').append(c,drops,emit,uvFor)
 if par then Parapet.append(c,cells,emit,uvFor,T) end
 return true
end
-- What shows beside a rounded corner that stands at the water: the sea itself, or the stony bank of a cave pool whose
-- water tiles carry a painted rim.
local CAVE_RIM={[0x281]=true,[0x282]=true,[0x280]=true,[0x288]=true,[0x289]=true,[0x28A]=true,[0x290]=true,[0x291]=true,[0x292]=true}
-- The mouth of a cave outdoors (tile 0A7) between two rock walls: the rock goes on above it, with the arch of the
-- tile behind (09F, rows 8-11) along the front edge.
function M.doorRoof(c,cells,emit,uvFor)
 local l,r,n=cells[key(c.cx-1,c.cy)],cells[key(c.cx+1,c.cy)],cells[key(c.cx,c.cy-1)]
 if c.mid~=0x0A7 or c.primary~='general' or c.blocks or not (l and r and n and l.blocks and r.blocks and n.blocks) then return end
 local h=math.min(l.base,r.base,n.base)-(c.base or 0)
 local lid,arch=lidUV(l,cells,uvFor,l.mass and massStats(l.mass) or nil),uvFor(c.ts,0x09F)
 if h<15.75 or not (lid and arch) then return end
 local x,z=c.cx*16,c.cy*16
 emit({{x,h,z},{x+16,h,z},{x+16,h,z+16},{x,h,z+16}},lid,1)
 local v,d=arch[1][2],(arch[4][2]-arch[1][2])/16
 emit({{x,h,z+16},{x+16,h,z+16},{x+16,h-4,z+16},{x,h-4,z+16}},
  {{arch[1][1],v+8*d},{arch[2][1],v+8*d},{arch[2][1],v+12*d},{arch[1][1],v+12*d}},M.SHADE[3])
end
-- A pond of the general tiles has a brown bank drawn in its own edge tiles.
local POND_RIM={[0x0B0]=true,[0x0B1]=true,[0x0B2]=true,[0x0B8]=true,[0x0BA]=true,[0x0C3]=true,[0x0C4]=true,[0x0CB]=true,[0x0CC]=true}
function M.seaCorners(c,cells,uvFor,quad,b)
 local x,z=c.cx*16,c.cy*16
 for k,h in pairs(c.roundSea)do
  local sx,sz=(k==2 or k==3) and 1 or -1,k>=3 and 1 or -1
  local n,m=cells[key(c.cx+sx,c.cy)],cells[key(c.cx,c.cy+sz)]
  local bank=c.secondary=='cave' and (n and CAVE_RIM[n.mid] or m and CAVE_RIM[m.mid])
  local pond=c.primary=='general' and (n and POND_RIM[n.mid] or m and POND_RIM[m.mid])
  local bed=c.pair=='general__underwater' and (n and n.shape and n.shape.kind=='water' and n.mid or m and m.shape and m.shape.kind=='water' and m.mid) -- the dark seabed, not a sea
  local t=uvFor(c.ts,bed or bank and 0x201 or pond and 0x0A9 or c.roundShallow and c.roundShallow[k] and 0x19E or 0x170)
  if t then
   local dx,dz=sx>0 and 8 or 0,sz>0 and 8 or 0
   local function at(i,j)return {x+dx+i,h+.05,z+dz+j} end
   local function tex(i,j)return {t[1][1]+(dx+i)*(t[2][1]-t[1][1])/16,t[1][2]+(dz+j)*(t[3][2]-t[1][2])/16} end
   local p,q={at(0,0),at(8,0),at(8,8),at(0,8)},{tex(0,0),tex(8,0),tex(8,8),tex(0,8)}
   if bank or pond or bed then quad(b.v,b.i,p,q) else quad(b.wv,b.wi,p,q) end
  end
 end
end
return M
