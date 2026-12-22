-- Which tiles draw a tree and how each is stood up
local V=...
local M={}
M.FAMILIES={dewford=true,lavaridge=true,mossdeep=true}
M.CLUSTERS={mossdeep={art={{0x31A,0x31B},{0x322,0x323}},
 sand={[0x308]=true,[0x309]=true,[0x310]=true,[0x311]=true},
 roots={[0x308]=true,[0x31A]=true,[0x31C]=true,[0x31E]=true,[0x324]=true,[0x355]=true},
 parts={[0x309]=true,[0x310]=true,[0x311]=true,[0x31B]=true,[0x31D]=true,[0x31F]=true,[0x322]=true,[0x323]=true,[0x325]=true,[0x326]=true,[0x327]=true,[0x356]=true}}}

local broad={{0x302,0x303,0x304},{0x30A,0x30B,0x30C},{0x312,0x313,0x314}}
local broadParts={[0x2FA]=true,[0x2FB]=true,[0x301]=true,[0x305]=true}
for _,row in ipairs(broad)do for _,mid in ipairs(row)do broadParts[mid]=true end end

M.NARROW={
 dewford={crown=0x243,foot=0x23A,over={0x239,0x219,0x242,0x247,0x287,0x28F}},
}

-- Ground tiles carrying a general narrow-tree crown overhang; a tile id substitutes clean ground.
M.CROWN_OVER={
 rustboro={[0x2C0]=true},
 battle_frontier_outside_west={[0x3F8]=true},
 ever_grande={[0x262]=0x001},
}

M.GENERAL={
 -- cliff: the same trunk tiles over a cliff face; their trees are drawn from the plain one, or the rock joins the trunk
 lavaridge={top=0x210,base={[0x210]=true,[0x211]=true,[0x218]=true,[0x21A]=true,[0x203]=true,[0x3B8]=true},
  cliff={[0x203]=0x210,[0x211]=0x210},over={0x210,0x211}},
}

M.PINE={
 lavaridge={foot={0x2C5,0x2C6,0x2C7,0x2CC,0x2CD},tip=0x2C4,crown=0x2CD,base=0x2CC,ground=0x271,over={[0x315]=true}},
}

-- Tiles whose over layer is only the tip of the tree to the south: that tree stands it, so the cell keeps its ground layer alone (no flat leaf square, no walk-under slab).
local function ids(...)local t={};for _,id in ipairs({...})do t[id]=true end;return t end
M.TIPS={
 general=ids(0x01D,0x025,0x02D,0x040,0x193,0x1E8,0x1E9,0x1EE,0x1EF,0x1F0,0x1F1,0x1F6,0x1F7,0x1FE,0x1FF),
 battle_frontier_outside_west=ids(0x3F8),dewford=ids(0x219,0x239,0x242,0x247,0x287,0x28F),
 fallarbor=ids(0x2C2,0x2C3,0x2CC,0x2CD,0x2D6,0x2D7),
 fortree=ids(0x207,0x222,0x223,0x227,0x24B,0x24C,0x276,0x2DC,0x2DD,0x2DE,0x2E6,0x300,0x309,0x316,0x317),
 lavaridge=ids(0x20B,0x210,0x21E,0x21F,0x2DC,0x2DD,0x2DE,0x2DF,0x2FB,0x31A,0x31B,0x3B1),
 lilycove=ids(0x277,0x27F,0x31B,0x31C),mauville=ids(0x21E,0x21F,0x243,0x278,0x279,0x2C1,0x36E,0x36F),
 petalburg=ids(0x207,0x252,0x253,0x271,0x272,0x279,0x288,0x289),rustboro=ids(0x2C0,0x316),
 sootopolis=ids(0x2DE,0x2DF)}
-- Feet of the narrow tree on another ground than plain grass, each with its own tree above it.
M.NARROW_FEET={battle_frontier_outside_east=ids(0x360,0x361,0x368,0x369),ever_grande=ids(0x26A),
 fortree=ids(0x253,0x2D7,0x2DF,0x2E7),lavaridge=ids(0x201),mauville=ids(0x226,0x2C9),rustboro=ids(0x307)}
-- Tiles whose ground layer carries the picture of a tree (a bridge over crowns, the feet of a narrow tree, a tip
-- in the lower layer): the same ground without the tree is drawn, or a flat square of leaves lies on the floor.
M.LEAF_FLOOR={fortree={[0x214]=0x213,[0x21C]=0x21B,[0x253]=0x26A,[0x256]=0x001},
 battle_frontier_outside_east={[0x360]=0x001,[0x361]=0x001,[0x368]=0x001,[0x369]=0x001},ever_grande={[0x26A]=0x222},
 lavaridge={[0x201]=0x001,[0x2DC]=0x279,[0x2DD]=0x279,[0x31A]=0x274,[0x31B]=0x274},
 mauville={[0x226]=0x221,[0x2C9]=0x204},rustboro={[0x307]=0x001}}

-- The long round bush of the jungle routes: bodies left, middle, right; its rim lies on the row to the north,
-- over tall grass or over the feet of a tree row.
M.LONG_BUSH={fortree={[0x270]='left',[0x271]='mid',[0x272]='right'}}
M.LONG_RIM={fortree=ids(0x279,0x27A,0x27B,0x281,0x282,0x283)}

function M.of(secondary,mid,collision,behavior,ground,surf)
 local over=M.CROWN_OVER[secondary]
 if over and over[mid] and not surf then
  return {kind='flat',groundMid=type(over[mid])=='number' and over[mid] or nil,reviewedSurface=true}
 end
 if (M.LONG_BUSH[secondary] or {})[mid] then
  return {kind='flat',groundMid=0x001,longBush=M.LONG_BUSH[secondary][mid],reviewedSurface=true,noFurniture=true}
 end
 if (M.NARROW_FEET[secondary] or {})[mid] then
  return {kind='tree',root=true,ground=mid>=0x2D7 and mid<=0x2E7 and secondary=='fortree' and 0x001 or nil,anchorX=8,anchorZ=12,art={{0x00F},{0x017}}}
 end
 if not M.FAMILIES[secondary] then return nil end
 local cluster=M.CLUSTERS[secondary]
 if secondary=='mossdeep' and broadParts[mid] then
  return {kind='tree',root=mid==0x313,ground=ground,anchorX=8,anchorZ=10,art=broad}
 end
 if secondary=='mossdeep' and (mid==0x2F0 or mid==0x2F1 or mid==0x2F8 or mid==0x2F9) then
  return {kind='tree',root=mid==0x2F0,ground=ground,groundMid=0x19E,anchorX=16,anchorZ=31,art=cluster.art}
 end
 if cluster and (cluster.roots[mid] or cluster.parts[mid]) then
  return {kind='tree',root=cluster.roots[mid] or false,ground=ground,groundMid=cluster.sand[mid] and 0x124 or nil,anchorX=16,anchorZ=31,art=cluster.art}
 end
 local p=M.PINE[secondary]
 if p then
  if mid==p.tip then return {kind='flat',groundMid=p.ground,ashTop=true,reviewedSurface=true} end
  if p.over[mid] then return {kind='flat',ashTop=true,reviewedSurface=true} end -- a tip over the path keeps the path
  for _,f in ipairs(p.foot)do
   if mid==f then return {kind='flat',ground=p.ground,ashPine=true,reviewedSurface=true} end
  end
 end
 local n=M.NARROW[secondary]
 if n then
  -- A distant connected tile can lack collision data. Only an explicit zero marks a walkable crown.
  if (mid==n.crown or mid==n.foot) and collision~=0 then
   return {kind='tree',root=true,narrow=true,ground=ground,anchorX=8,anchorZ=12,art={{n.crown},{n.foot}},artTipRows=1}
  end
  for _,o in ipairs(n.over)do
   if mid==o and not surf then return {kind='flat',reviewedSurface=true} end
  end
 end
 local g=M.GENERAL[secondary]
 if g and (collision or 0)~=0 and g.base[mid] then
  return {kind='tree',root=true,general=true,ground=ground,anchorX=8,anchorZ=12,art={{g.top},{g.cliff[mid] or mid}},artTipRows=1}
 end
end

-- The foot row of a cliff with the tip of the tree in front painted over it: where the height drawing gives the
-- cell a rock ramp it is that cliff, and the tree stands one row to the south.
function M.foot(cells)
 for _,c in pairs(cells)do
  if c.mid==0x0CE and c.primary=='general' and c.collision==7 and c.floor and c.floor.cls=='FACE' and c.shape and c.shape.kind=='tree' then
   c.shape=V.require('Gen3EmeraldShapes').of(c.primary,c.secondary,0x091,c.behavior,7)
   if c.ts and c.ts.midToSlot[0x091] then c.mid=0x091 end
  end
 end
end

-- Past the map edge the forest starts on the floor of the last map row: a beach runs on
-- between the first two rows of trees, no strip of grass along the sand.
function M.shoreFill(cells)
 local todo={}
 for _,c in pairs(cells)do
  if c.boundary and c.primary=='general' and c.shape and c.shape.kind=='tree' and c.shape.town then todo[#todo+1]=c end
 end
 for round=1,2 do
  local hit={}
  for _,c in ipairs(todo)do
   local town=c.shape.town
   for _,d in ipairs({{0,-1},{0,1},{-1,0},{1,0}})do
    local n=c.shape.ground~=town and cells[(c.cx+d[1])..':'..(c.cy+d[2])]
    local s=n and n.pair==c.pair and n.shape
    if s and (n.boundary and s.town and s.ground==town or not n.boundary and (n.mid==town
     or n.mid>=0x200 and (s.ground==town or s.groundMid==town or (M.TIPS[n.secondary] or {})[n.mid]))) then hit[#hit+1]=c;break end
   end
  end
  for _,c in ipairs(hit)do local sh={};for k,v in pairs(c.shape)do sh[k]=v end;sh.ground=sh.town;c.shape=sh end
 end
end

function M.claim(cells)
 M.shoreFill(cells)
 for _,c in pairs(cells)do
  -- The rim of a terrace with a tree row behind it: the same rim as in front of grass, without the strip of leaves.
  if c.secondary=='lavaridge' and c.mid==0x316 and c.ts and c.ts.midToSlot[0x26C] then c.mid=0x26C end
  -- A crown at the shore: its feet are in the next row.
  if c.primary=='general' and (c.mid==0x1FC or c.mid==0x1FD) then
   c.shape={kind='tree',ground=0x001,root=false}
  end
  local floor=(M.LEAF_FLOOR[c.secondary] or {})[c.mid]
  if floor and c.shape and (c.shape.kind=='flat' or c.shape.kind=='tree') then
   local sh={};for k,v in pairs(c.shape)do sh[k]=v end;sh.groundMid=floor;c.shape=sh
  end
 end
 for _,c in pairs(cells)do
  -- Staggered trees in shallows share diagonal quarters. The southern
  -- quarter distinguishes these from the same corners on grass.
  if c.secondary=='mossdeep' and (c.mid==0x324 or c.mid==0x325) then
   local south=cells[c.cx..':'..(c.cy+1)]
   if south and south.pair==c.pair then
    if c.mid==0x325 and (south.mid==0x324 or south.mid==0x2F8) then
     c.shape=M.of(c.secondary,0x2F0,nil,nil,c.shape.ground)
    elseif c.mid==0x324 and (south.mid==0x325 or south.mid==0x2F9) then
     c.shape=M.of(c.secondary,0x2F1,nil,nil,c.shape.ground)
    end
   end
  end
  -- The shared corner starts a second sand tree only beside its sand crown.
  if c.secondary=='mossdeep' and c.mid==0x356 and c.shape.kind=='tree' then
   local east=cells[(c.cx+1)..':'..c.cy]
   if east and east.pair==c.pair and east.mid==0x309 then
    c.shape=M.of(c.secondary,0x308,nil,nil,c.shape.ground)
   end
  end
  -- The last map row can hold a tip whose tree is off the map.
  if c.primary=='general' and (M.TIPS.general[c.mid] or (M.TIPS[c.secondary] or {})[c.mid]) then
   local tree=cells[c.cx..':'..(c.cy+1)]
   if not tree or tree.shape and tree.shape.kind=='tree' then
    c.treeOwned=true
    -- Tall grass below such a tip has the blades of plain tall grass, not blades cut from the tree.
    if c.mid==0x025 and c.shape and c.shape.kind=='grass' and c.ts and c.ts.midToSlot[0x00D] then c.mid=0x00D end
   end
  end
  local bush=(M.LONG_RIM[c.secondary] or {})[c.mid] and cells[c.cx..':'..(c.cy+1)] or c
  if bush.shape and bush.shape.longBush then c.treeOwned=true end
  local over=M.CROWN_OVER[c.secondary]
  if over and over[c.mid] then
   local south=cells[c.cx..':'..(c.cy+1)]
   if south and south.shape and south.shape.kind=='tree' then c.treeOwned=true end
  end
  local n=M.FAMILIES[c.secondary] and M.NARROW[c.secondary]
  if n then
   for _,o in ipairs(n.over)do
    if c.mid==o then
     local south=cells[c.cx..':'..(c.cy+1)]
     -- With its trunk past the edge of the map the crown has no tree to sit on.
     if south and south.shape and (south.shape.kind=='tree' or south.boundary) then c.treeOwned=true end
    end
   end
  end
  local g=M.FAMILIES[c.secondary] and M.GENERAL[c.secondary]
  if g then
   if c.shape and c.shape.general then
    local north=cells[c.cx..':'..(c.cy-1)]
    if north and (north.collision or 0)==0 and north.mid==g.top then
     c.shape.art={{north.mid},{c.mid}};c.shape.crownFloor=true
    end
   end
   for _,o in ipairs(g.over)do
    if c.mid==o then
     local south=cells[c.cx..':'..(c.cy+1)]
     if south and south.shape and south.shape.general then c.treeOwned=true end
    end
   end
  end
 end
end
return M
