-- Height pins for the current layout, including changes made by map scripts.
local V=...
local M={}
local Budget=V.require and V.require('BuildBudget') or {}
local tick,check=Budget.tick or function()end,Budget.check or function()end
-- A map with a drawn height map: one pin per flat area, every floor cell set (cells), ramp arrows per cell (arrows).
local HM
local function heightmap(id,layout)
 HM=HM or V.data('gen3_heightmaps')
 local src=HM[id];if not src then return nil end
 local W,hgt,order,arrows,falls,objects=src[1],{},{},{},{},{}
 local i=0
 for tok in src[3]:gmatch('%S+')do tick()
  local k=(i%W)..':'..math.floor(i/W);i=i+1
  local object=tok:match('^o(%-?[%d.]+)$')
  local n=tonumber(object or tok)
  if object then objects[k]=true end
  if n then hgt[k]=n;order[#order+1]=k
  elseif tok~='.' then
   local up,c1,c2,c3,c4=tok:match('^q([NSEW])([%d.]+),([%d.]+),([%d.]+),([%d.]+)$')
   local corners=up and {tonumber(c1),tonumber(c2),tonumber(c3),tonumber(c4)}
   if corners then tok=up..math.min(unpack(corners))..':'..math.max(unpack(corners)) end
   local tag,dir,kind,lo,hi=tok:match('^([sw]?)([NSEW][EW]?)([io]?)(%-?[%d.]+):(%-?[%d.]+)$')
   assert(dir,'Invalid height-map token in '..id..': '..tok)
   local a={dir=dir,inner=kind=='i',lo=tonumber(lo),hi=tonumber(hi),stairs=tag=='s',corners=corners or nil,exact=src.exact}
   assert(a.lo and a.hi and a.lo<=a.hi,'Invalid height-map edges in '..id..': '..tok)
   if tag=='w' then falls[k]=a;hgt[k]=a.hi;order[#order+1]=k else arrows[k]=a end
  end
 end
 assert(i==W*src[2],'Height-map size mismatch in '..id)
 -- An exact map fits corner to corner already: none of the repairs below.
 if not src.exact then
 if layout then V.require('Gen3CliffLines').level(W,src[2],arrows,hgt,objects,layout) end
 -- A straight cliff cell between two cells of its own line that agree, with one edge like theirs and a lower rise, is a notch: it takes theirs.
 local function same(a,b,dir)return a and b and a.lo==b.lo and a.hi==b.hi and not (a.stairs or b.stairs) and a.dir:find(dir,1,true) and b.dir:find(dir,1,true) end
 for k,a in pairs(arrows)do tick() if #a.dir==1 and not a.stairs then
  local x,y=k:match('^(%d+):(%d+)$');local dx=(a.dir=='N' or a.dir=='S') and 1 or 0
  local p,q=arrows[(x-dx)..':'..(y-1+dx)],arrows[(x+dx)..':'..(y+1-dx)]
  if same(p,q,a.dir) and (a.lo==p.lo)~=(a.hi==p.hi) and a.hi-a.lo<p.hi-p.lo then a.lo,a.hi=p.lo,p.hi end
 end end
 -- Cells of a cliff above all the land round them (a lone pillar, the corner rocks of a wall) are drawn a storey
 -- too high when the cliff goes on beside them one storey lower: their top comes down to the highest neighbour. Not so for a rock on
 -- its own and for a ridge with a face on both sides.
 for _=1,2 do
 local peaks,seen={},{}
 for k,a in pairs(arrows)do tick() if not seen[k] and not a.stairs then
  local group,inside,sides,ways,top,n,cliff,same={k},{[k]=true},{},{},nil,0,0,0
  for _,q in ipairs(group)do
   seen[q]=true
   for w in arrows[q].dir:gmatch('.')do ways[w]=true end
   local x,y=q:match('^(%d+):(%d+)$')
   for dy=-1,1 do for dx=-1,1 do
    local nk=(x+dx)..':'..(y+dy);local r=arrows[nk]
    if r and r.hi==a.hi and not r.stairs then
     if not inside[nk] then inside[nk]=true;group[#group+1]=nk end
    elseif not sides[nk] then
     local h=r and r.hi or hgt[nk]
     if h then sides[nk]=true;n=n+1;top=math.max(top or h,h) end
    end
   end end
  end
  if top and top<a.hi then
   local d,met=a.hi-top,{}
   for _,q in ipairs(group)do
    local x,y=q:match('^(%d+):(%d+)$')
    for _,s in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local nx,ny=x+s[1],y+s[2];local nk=nx..':'..ny;local r=arrows[nk]
     if #a.dir==2 and #group==1 and (nx<0 or ny<0 or nx>=W or ny>=src[2]) then cliff=cliff+1
     elseif r and not inside[nk] then
      if not met[nk] then met[nk]=1;cliff=cliff+1 end
      if met[nk]==1 and r.hi==top and r.lo==arrows[q].lo-d then met[nk]=2;same=same+1 end
     end
    end
   end
   local g=#group
   if g==1 and #a.dir==1 and n>=5 and cliff>=2 or cliff>=3 and not (ways.N and ways.S or ways.E and ways.W) and g<=4 and same>=1 then
    for _,q in ipairs(group)do peaks[arrows[q]]=d end
   end
  end
 end end
 for a,d in pairs(peaks)do a.lo,a.hi=a.lo-d,a.hi-d end
 end
 -- Where a south cliff jumps one row, the drawing gives half the height to each of the two corner cells: a notch with
 -- a floor in the face. The upper one is an inner corner, the lower one an outer corner, both of the full height.
 for k,u in pairs(arrows)do tick()
  local x,y=k:match('^(%d+):(%d+)$');local l=arrows[x..':'..(y+1)]
  if l and u.dir=='N' and l.dir=='N' and not u.stairs and not l.stairs and u.lo==l.hi and u.hi-l.lo==1 and u.lo-l.lo==.5 then
   for d,side in pairs({[-1]='NE',[1]='NW'})do
    local front,top=(x+d)..':'..(y+1),(x-d)..':'..y
    if (hgt[front] or arrows[front] and arrows[front].hi)==l.lo and (hgt[top] or arrows[top] and arrows[top].lo)==u.hi then
     u.dir,u.inner,u.lo,l.dir,l.hi=side,true,l.lo,side,u.hi;break
    end
   end
  end
 end
 end
 local pins,cells={},{}
 for _,k in ipairs(order)do tick()
  if hgt[k] and not cells[k] then
   local h=hgt[k];local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x),tonumber(y)
   pins[#pins+1]={x,y,h};local zi=#pins;cells[k]=zi
   local stack={{x,y}}
   while #stack>0 do
    local q=table.remove(stack)
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}})do
     local nx,ny=q[1]+d[1],q[2]+d[2];local nk=nx..':'..ny
     if hgt[nk]==h and not cells[nk] then cells[nk]=zi;stack[#stack+1]={nx,ny} end
    end
   end
  end
 end
 pins.cells,pins.arrows,pins.waterfalls,pins.objects,pins.w,pins.h=cells,arrows,falls,objects,W,src[2]
 return pins
end
M.MAPS=setmetatable({},{__index=function(t,id)local p=heightmap(id);if p then rawset(t,id,p) end;return p end})
-- Map scripts replace the tiles in place. A landmark selects the drawing even if the map id stays the same.
local swaps={EM_ROUTE130={x=41,y=18,[0x204]='EM_ROUTE130_MIRAGE'}}
local function tide(room,x,y,dry)
 local low,high='EM_SHOAL_CAVE_LOW_TIDE_'..room,'EM_SHOAL_CAVE_HIGH_TIDE_'..room
 local t={x=x,y=y,[dry]=low,[0x170]=high}
 swaps[low],swaps[high]=t,t
end
tide('ENTRANCE_ROOM',12,8,0x211)
tide('INNER_ROOM',13,7,0x201)
-- The corners of a sea island, in deep and in shallow water. The same tiles are the quarters of a loose boulder, so
-- the drawing leaves some on the water. Where the island goes on beside them they are its round corner, one course
-- high, like the corners 0x182/0x184. {side of the island, arrow, the other half and the other row of a boulder}
local NORTH={[0x175]={1,'SE',0x176,0x17D},[0x176]={-1,'SW',0x175,0x17E},[0x15E]={1,'SE',0x15F,0x16E},[0x15F]={-1,'SW',0x15E,0x16F},
 [0x172]={1,'SE',0x174,0x17D},[0x174]={-1,'SW',0x172,0x17E}}
local MOSSDEEP={[0x33B]={1,'SE',0x33D,0x17D},[0x33D]={-1,'SW',0x33B,0x17E}}
local SOUTH={[0x17D]={1,'NE',0x17E},[0x17E]={-1,'NW',0x17D},[0x16E]={1,'NE',0x16F},[0x16F]={-1,'NW',0x16E}}
local function islandCorners(p,l)
 local function mid(x,y)local c=l:cellAt(x,y);return c and c.mid end
 local function top(x,y)local k=x..':'..y;local a=p.arrows[k];return a and a.hi or p.cells[k] and p[p.cells[k]][3] or 0 end
 local function pass(corner,fits)
  local found={}
  local function try(k,lo)
   local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x),tonumber(y)
   local m=mid(x,y)
   local q=corner[m] or (corner==NORTH and l.pair=='general__mossdeep' and MOSSDEEP[m])
   if q and fits(x,y,q,lo+1) then found[k]={dir=q[2],inner=false,lo=lo,hi=lo+1} end
  end
  for k,zi in pairs(p.cells)do tick() try(k,p[zi][3]) end
  -- (a corner drawn as a part of one course is the whole round corner too)
  for k,a in pairs(p.arrows)do tick() if a.hi<1 then try(k,0) end end
  for k,a in pairs(found)do p.arrows[k]=a;p.cells[k]=nil;p.objects[k]=nil end
 end
 pass(NORTH,function(x,y,q,hi)
  local high=math.max(top(x+q[1],y),top(x,y+1)) -- (the corner of a higher wall is its own drawing)
  return not (mid(x+q[1],y)==q[3] and mid(x,y+1)==q[4]) and top(x+q[1],y+1)>=hi and high>=hi and high<=hi+1
 end)
 pass(SOUTH,function(x,y,q,hi)
  return p.arrows[x..':'..(y-1)] and top(x,y-1)>=hi and (mid(x+q[1],y)==q[3] or top(x+q[1],y)>=hi)
 end)
end
-- The corners of a ledge are the ledge, also where the drawing holds them for a loose rock at the same height. As a
-- thing on the ground they stood as a dark block or a fin beside the ledge. Only the four together are a loose rock.
local LEDGE={[0x06B]=true,[0x06D]=true,[0x07B]=true,[0x07D]=true,[0x074]=true,[0x075]=true,[0x089]=true}
local function ledgeCorners(p,l)
 local function mid(x,y)local c=p.objects[x..':'..y] and l:cellAt(x,y);return c and c.mid end
 local rock,flat={},{}
 for k in pairs(p.objects)do tick()
  local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x),tonumber(y)
  local m=mid(x,y)
  if m==0x06B and mid(x+1,y)==0x06D and mid(x,y+1)==0x07B and mid(x+1,y+1)==0x07D then
   for _,q in ipairs({k,(x+1)..':'..y,x..':'..(y+1),(x+1)..':'..(y+1)})do rock[q]=true end
  elseif LEDGE[m] or (m==0x07C and LEDGE[mid(x+1,y)]) then flat[k]=true end
 end
 for k in pairs(flat)do tick() if not rock[k] then p.objects[k]=nil end end
end
-- A one-wide ridge ends in a round nose: 0x07B and 0x07D together under its two flanks. The drawing holds some of
-- those four one course too low or as a straight slope, so the end was a loose lump with a cut foot.
local function ridgeNoses(p,l)
 local function mid(x,y)local c=l:cellAt(x,y);return c and c.mid end
 local function top(x,y)local k=x..':'..y;local a=p.arrows[k];return a and a.hi or p.cells[k] and p[p.cells[k]][3] end
 local noses={}
 for k in pairs(p.arrows)do tick()
  local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x),tonumber(y)
  if mid(x,y)==0x07B and mid(x+1,y)==0x07D and p.arrows[(x+1)..':'..y] then
   local w,e=mid(x,y-1),mid(x+1,y-1)
   local a,b=p.arrows[x..':'..(y-1)],p.arrows[(x+1)..':'..(y-1)]
   if (w==0x073 or w==0x089) and e==0x075 and a and b and (a.dir=='E' or a.dir=='SE' or a.dir=='NE') and b.dir=='W' then
    local hi=math.max(a.hi,b.hi)
    if hi%1==0 and a.hi>=hi-1 and a.hi%1==0 and b.hi%1==0 and top(x,y+1)==hi-1 and top(x+1,y+1)==hi-1 then noses[#noses+1]={x,y,w,hi} end
   end
  end
 end
 for _,n in ipairs(noses)do tick()
  local x,y,hi=n[1],n[2],n[4]
  p.arrows[x..':'..y]={dir='NE',inner=false,lo=hi-1,hi=hi}
  p.arrows[(x+1)..':'..y]={dir='NW',inner=false,lo=hi-1,hi=hi}
  p.arrows[(x+1)..':'..(y-1)]={dir='W',inner=false,lo=hi-1,hi=hi}
  if n[3]==0x073 then p.arrows[x..':'..(y-1)]={dir='E',inner=false,lo=hi-1,hi=hi} end
 end
 return noses
end
-- The 2x2 boulder drawings: tiles NW NE SW SE, the ground tile under the stone, the tileset pair they belong to.
M.BOULDERS={
 {0x083,0x084,0x08B,0x08C,ground=0x001},
 {0x093,0x094,0x09B,0x09C,ground=0x071},
 {0x06B,0x06D,0x07B,0x07D,ground=0x071},
 {0x0A3,0x0A4,0x0AB,0x0AC,ground=0x121},
 {0x0A3,0x082,0x0AB,0x0AC,ground=0x121},
 {0x253,0x254,0x25B,0x25C,ground=0x241,pair='general__fallarbor'},
 {0x26B,0x26D,0x273,0x275,ground=0x001,pair='general__lavaridge'},
}
-- The four together are always a loose boulder. Where the height drawing makes a ledge or a step of them they get object
-- pins on the floor that most of the cells beside them have, and a slope beside them ends at that floor.
local AWAY={{0,-1,'N','S'},{1,-1,'N','S'},{-1,0,'W','E'},{-1,1,'W','E'},{2,0,'E','W'},{2,1,'E','W'},{0,2,'S','N'},{1,2,'S','N'}}
local function boulders(p,l)
 local function mid(x,y)local c=l:cellAt(x,y);return c and c.mid end
 for y=0,p.h-2 do tick() for x=0,p.w-2 do for _,b in ipairs(M.BOULDERS)do
  if mid(x,y)==b[1] and (not b.pair or b.pair==l.pair) and mid(x+1,y)==b[2] and mid(x,y+1)==b[3] and mid(x+1,y+1)==b[4]
   and not (p.objects[x..':'..y] and p.objects[(x+1)..':'..(y+1)]) then
   local count,floor,most,old={},nil,0,-9
   for i=0,3 do local a=p.arrows[(x+i%2)..':'..(y+math.floor(i/2))];old=a and math.max(old,a.hi) or old end
   for _,s in ipairs(AWAY)do
    local k=(x+s[1])..':'..(y+s[2]);local a,z=p.arrows[k],p.cells[k]
    local h=z and p[z][3] or a and (a.dir:find(s[3],1,true) and a.lo or a.dir==s[4] and a.hi<old and a.hi)
    if h and h%1==0 then
     count[h]=(count[h] or 0)+1
     if count[h]>most then floor,most=h,count[h] end
    end
   end
   if floor then
    p[#p+1]={x,y,floor}
    for i=0,3 do local k=(x+i%2)..':'..(y+math.floor(i/2));p.arrows[k]=nil;p.cells[k]=#p;p.objects[k]=true end
    for _,s in ipairs(AWAY)do
     local a=p.arrows[(x+s[1])..':'..(y+s[2])]
     if a and a.dir:find(s[4],1,true) and a.lo<floor then a.hi=floor end
    end
   end
  end
 end end end
end
-- The top of a rock between its two flanks is as high as they are. The drawing left some at the foot: a rock with a pit.
local function sunkTops(p)
 local up={}
 local function flank(x,y,dir)local a=p.arrows[x..':'..y];return a and not a.inner and not a.stairs and a.dir:find(dir,1,true) and a end
 for k,e in pairs(p.arrows)do tick() if e.dir=='E' or e.dir=='NE' then
  local x,y=k:match('^(%d+):(%d+)$');x,y=tonumber(x)+1,tonumber(y)
  local a,w=p.arrows[x..':'..y],flank(x+1,y,'W')
  local h=a and a.dir=='N' and not a.stairs and a.hi or not a and p.cells[x..':'..y] and p[p.cells[x..':'..y]][3]
  if flank(x-1,y,'E') and w and (e.dir=='E' or w.dir=='W') and w.lo==e.lo and w.hi==e.hi and h==e.lo and e.hi-e.lo==1 then up[#up+1]={x,y,a,e.hi} end
 end end
 for _,q in ipairs(up)do tick()
  local x,y,a,hi=q[1],q[2],q[3],q[4]
  if a then a.lo,a.hi=a.lo+1,a.hi+1 else p[#p+1]={x,y,hi};p.cells[x..':'..y]=#p end
 end
 return up
end
-- The back rim of a sea rock, 0x17B between its corners, is as high as the top in front of it.
local function seaRims(p,l,up)
 for _,q in ipairs(up)do tick()
  local x,y=q[1],q[2]-1
  local c=l:cellAt(x,y);local k=x..':'..y
  if c and c.mid==0x17B and p.cells[k] and p[p.cells[k]][3]==q[4]-1 then p[#p+1]={x,y,q[4]};p.cells[k]=#p end
 end
end
function M.of(def,fallback)
 local id,l=def.id or fallback,def.midLayout
 local t=swaps[id]
 local c=t and l and l.cellAt and l:cellAt(t.x,t.y)
 id=c and t[c.mid] or id
 -- A map no one has read yet is finished before others see it: this work may be spread over frames.
 local p=rawget(M.MAPS,id) or heightmap(id,l and tonumber(def.mapType)==4 and l or nil)
 if p and not p.cornersDone and l and l.cellAt then
  if (l.pair or ''):find('^general__') then
   check();seaRims(p,l,sunkTops(p));check();islandCorners(p,l);check();ledgeCorners(p,l);check();ridgeNoses(p,l);check();boulders(p,l)
  end
  p.cornersDone=true
 end
 if p then
  local old=rawget(M.MAPS,id)
  if old and old.cornersDone then p=old else M.MAPS[id]=p end
 end
 return p
end
return M
