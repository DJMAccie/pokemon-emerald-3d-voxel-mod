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
 lavaridge={top=0x210,base={[0x210]=true,[0x211]=true,[0x218]=true,[0x21A]=true,[0x203]=true,[0x3B8]=true},over={0x210,0x211}},
}

M.PINE={
 lavaridge={foot={0x2C5,0x2C6,0x2C7,0x2CC,0x2CD},tip=0x2C4,crown=0x2CD,base=0x2CC,ground=0x271},
}

function M.of(secondary,mid,collision,behavior,ground,surf)
 local over=M.CROWN_OVER[secondary]
 if over and over[mid] and not surf then
  return {kind='flat',groundMid=type(over[mid])=='number' and over[mid] or nil,reviewedSurface=true}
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
  return {kind='tree',root=true,general=true,ground=ground,anchorX=8,anchorZ=12,art={{g.top},{mid}},artTipRows=1}
 end
end

function M.claim(cells)
 for _,c in pairs(cells)do
  -- Shore crowns sometimes overlap the next row instead of a normal trunk.
  if c.primary=='general' and (c.mid==0x1FC or c.mid==0x1FD) then
   local foot=cells[c.cx..':'..(c.cy+1)]
   c.shape={kind='tree',ground=0x001,root=c.mid==0x1FC and foot and foot.mid==0x1F3,
    anchorX=16,anchorZ=28,art=V.require('Gen3EmeraldShapes').treeArt,artTipRows=1}
  end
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
     if south and south.shape and south.shape.kind=='tree' then c.treeOwned=true end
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
