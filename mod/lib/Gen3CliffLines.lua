-- One cliff line has one height. The drawn heights give every cell its own rise; where a line bends, neighbours of one line can
-- disagree. This follows the cliff's own tiles from corner to corner and levels each line on the land at its foot.
local M={}
local OPP={N='S',S='N',E='W',W='E'}
local STEP={N={0,-1},S={0,1},E={1,0},W={-1,0}}
-- Per tile: the sides where the line goes on, the sides of the low land, the sides of the high land, the way it rises.
local SHAPES={
 {{'E','W'},{'S'},{'N'},'N',0x274,0x323,0x32D,0x347},
 {{'N','S'},{'E'},{'W'},'W',0x272,0x307,0x331,0x34D,0x346},
 {{'N','S'},{'W'},{'E'},'E',0x270,0x289,0x306},
 {{'E','S'},{},{'N','W'},'NW',0x27B},
 {{'W','S'},{},{'N','E'},'NE',0x27C},
 {{'N','E'},{'S','W'},{},'NE',0x278,0x21B,0x30E},
 {{'N','W'},{'S','E'},{},'NW',0x27A,0x21D,0x30F},
 {{'E','S'},{'N','W'},{},'SE',0x268,0x213,0x30A},
 {{'W','S'},{'N','E'},{},'SW',0x26A,0x215,0x30B},
}
M.TILES={general__lavaridge={}}
for _,s in ipairs(SHAPES)do for i=5,#s do M.TILES.general__lavaridge[s[i]]=s end end
-- The caves draw each cliff with one set of eight tiles: the two top corners, the sides, the foot with its corners, the inner corners.
local TL,TR={{'S'},{'N','W'},{'E'},'E'},{{'S'},{'N','E'},{'W'},'W'}
local CAVES={
 general__cave={
  {TL,0x208,0x220,0x26A,0x26D,0x270,0x2D0,0x2E8,0x300,0x302},
  {TR,0x20A,0x222,0x26C,0x26F,0x271,0x2D2,0x2EA,0x301,0x303},
  {SHAPES[3],0x210,0x27A,0x2A3,0x2D8,0x2F0,0x304,0x308,0x30A,0x320,0x326,0x348,0x380},
  {SHAPES[2],0x212,0x27C,0x2A5,0x2DA,0x2F2,0x305,0x309,0x30B,0x31F,0x322,0x34D,0x382},
  {SHAPES[1],0x219,0x20B,0x20D,0x229,0x22C,0x232,0x234,0x235,0x236,0x237,0x2AC,0x2B4,0x2E1,0x2F9,0x2FF,0x307,0x30E,0x316,0x329,0x389},
  {SHAPES[6],0x218,0x268,0x2AB,0x2B3,0x2F8,0x30C,0x310,0x328,0x388},
  {SHAPES[7],0x21A,0x255,0x269,0x2AD,0x2B5,0x2E2,0x2FA,0x30D,0x311,0x32A,0x38A},
  {SHAPES[4],0x21B,0x2D3,0x2EB,0x31C,0x37B},
  {SHAPES[5],0x21C,0x2D4,0x2EC,0x31D,0x37C}},
 general__meteor_falls={
  {TL,0x208,0x21B,0x220,0x238,0x28D},{TR,0x20A,0x21D,0x222,0x239,0x28E},
  {SHAPES[3],0x210,0x228,0x295},{SHAPES[2],0x212,0x22A,0x296},
  {SHAPES[1],0x219,0x22E,0x22F,0x231,0x244,0x245,0x247,0x24C,0x24D,0x24F,0x254,0x25C,0x264,0x265,0x266,0x267,0x26C,0x26D,0x26E,0x26F,0x274,0x275,0x276,0x277},
  {SHAPES[6],0x218,0x230,0x29D},{SHAPES[7],0x21A,0x232,0x29E},{SHAPES[4],0x213,0x216},{SHAPES[5],0x214,0x215}},
 general__rusturf_tunnel={
  {TL,0x208,0x220},{TR,0x20A,0x222},{SHAPES[3],0x210},{SHAPES[2],0x212},{SHAPES[1],0x219},
  {SHAPES[6],0x218},{SHAPES[7],0x21A},{SHAPES[4],0x21B},{SHAPES[5],0x21C}},
}
CAVES.general__mirage_tower=CAVES.general__rusturf_tunnel
for pair,rows in pairs(CAVES)do
 local t={};M.TILES[pair]=t
 for _,r in ipairs(rows)do for i=2,#r do t[r[i]]=r[1] end end
end
local function has(t,d)for _,v in ipairs(t)do if v==d then return true end end end
local function most(votes)
 local best,n
 for v,k in pairs(votes)do if not n or k>n or (k==n and v<best) then best,n=v,k end end
 return best,n or 0
end
-- A rim: the first tile of higher land behind a cliff that falls away to the north, one course.
local RIMS={general__cave={0x209,0x221,0x224,0x247,0x258,0x259,0x25A,0x25E,0x25F,0x267,0x26E,0x273,0x28B,0x28C,0x298,0x299,0x29A,0x2D1,0x2DB,0x2DC,0x2E5,0x2E6,0x2E7,0x2E9,0x2F3,0x2F4,0x324,0x325,0x332,0x355,0x357,0x379,0x383,0x390},
 general__meteor_falls={0x209,0x21E,0x221,0x236,0x248,0x24A,0x258,0x259,0x26B,0x271,0x27A,0x27D,0x27F,0x286},
 general__rusturf_tunnel={0x209,0x221,0x250,0x252},general__mirage_tower={0x209,0x258}}
-- Caves: a wall cell stands on the land at its foot and ends at the land behind it, one course. The land itself stays as drawn.
-- A cell without land beside it stays as drawn too, unless more of its neighbours in the cliff ask for another height.
local function join(cells,at,hgt,objects,layout,beside)
 local rim={};for _,v in ipairs(RIMS[layout.pair] or {})do rim[v]=true end
 local function whole(a)return a.lo%1==0 and a.hi%1==0 and a.hi>a.lo end
 -- What the neighbours on one side say about the edge of this cell that they touch: its foot (2) or its top (3).
 local function edge(c,side,f)
  for _,d in ipairs(c.s[side])do
   local k=beside(c,d);local n=at[k]
   if n then
    if n.lo then f(has(n.s[2],OPP[d]) and n.lo or has(n.s[3],OPP[d]) and n.hi or nil,false) end
   elseif hgt[k] and not (side==2 and d=='S' and rim[layout:cellAt(c.x,c.y+1).mid]) then f(hgt[k],not objects[k]) end
  end
 end
 for _,c in ipairs(cells)do if whole(c.a) then c.lo,c.hi=c.a.lo,c.a.hi end end
 for _,c in ipairs(cells)do
  c.fits=c.lo~=nil
  for side=2,3 do edge(c,side,function(h)if h and h~=(side==2 and c.lo or c.hi) then c.fits=false end end) end
 end
 local todo={}
 for _,c in ipairs(cells)do if not c.fits then
  local v={};local bad
  for side=2,3 do edge(c,side,function(h,land)if land then if h%1~=0 or v[side] and v[side]~=h then bad=true end;v[side]=h end end) end
  if bad or v[2] and v[3] and v[3]-v[2]~=1 then c.lo,c.hi=nil,nil;c.keep=true
  elseif v[2] or v[3] then c.lo=v[2] or v[3]-1;c.hi=c.lo+1
  else todo[#todo+1]=c end
 elseif c.hi-c.lo==1 then
  local land;for side=2,3 do edge(c,side,function(_,l)land=land or l end) end
  if not land then todo[#todo+1]=c end
 end end
 for _=1,60 do
  local moved
  for _,c in ipairs(todo)do
   local votes={}
   local function vote(h,w)if h and h%1==0 then votes[h]=(votes[h] or 0)+w end end
   vote(c.lo,.5)
   for _,d in ipairs(c.s[1])do local n=at[beside(c,d)];if n and has(n.s[1],OPP[d]) then vote(n.lo,1) end end
   for side=2,3 do edge(c,side,function(h)vote(h and h+2-side,2) end) end
   local v=most(votes);if v and v~=c.lo then c.lo,c.hi=v,v+1;moved=true end
  end
  if not moved then break end
 end
 for _,c in ipairs(cells)do if c.lo then c.a.lo,c.a.hi=c.lo,c.hi end end
end
-- W,H: size of the drawing; arrows, hgt: its cells by 'x:y' (changed in place); layout: the tiles of the map.
function M.level(W,H,arrows,hgt,objects,layout)
 local tiles=layout and M.TILES[layout.pair];if not tiles then return end
 local shape,cells={},{}
 for y=0,H-1 do for x=0,W-1 do
  local k=x..':'..y;local a,raw=arrows[k],layout:cellAt(x,y);local s=raw and tiles[raw.mid]
  if s and ((a and not a.stairs) or hgt[k] and not CAVES[layout.pair]) then shape[k]=s;cells[#cells+1]={x=x,y=y,k=k,s=s,a=a} end
 end end
 local at={};for _,c in ipairs(cells)do at[c.k]=c end
 local function beside(c,d)return (c.x+STEP[d][1])..':'..(c.y+STEP[d][2]) end
 if CAVES[layout.pair] then return join(cells,at,hgt,objects,layout,beside) end
 local lines={}
 for _,c in ipairs(cells)do if not c.line then
  local l={c,rises={},tops={},low={},high={}};lines[#lines+1]=l;c.line=l
  local i=1
  while l[i]do
   local q=l[i];i=i+1
   if q.a then local r=math.max(1,math.floor(q.a.hi-q.a.lo+.5));l.rises[r]=(l.rises[r] or 0)+1;l.tops[q.a.hi]=(l.tops[q.a.hi] or 0)+1 end
   for _,d in ipairs(q.s[1])do
    local n=at[beside(q,d)]
    if n and not n.line and has(n.s[1],OPP[d]) then n.line=l;l[#l+1]=n end
   end
  end
 end end
 -- What lies on the low and the high side: land with a height, or the edge of another line.
 for _,c in ipairs(cells)do
  for side,list in ipairs({c.line.low,c.line.high})do for _,d in ipairs(c.s[side+1])do
   local k=beside(c,d);local n=at[k]
   if not n and hgt[k] and not objects[k] then list[#list+1]=hgt[k]
   elseif n and n.line~=c.line then
    if has(n.s[2],OPP[d]) then list[#list+1]={n.line,'lo'} elseif has(n.s[3],OPP[d]) then list[#list+1]={n.line,'hi'} end
   end
  end end
 end
 local function seen(list)
  local votes={}
  for _,v in ipairs(list)do
   if type(v)=='table' then v=v[1][v[2]] end
   if v then votes[v]=(votes[v] or 0)+1 end
  end
  return most(votes)
 end
 local function set(l,lo,hi)
  local rise=most(l.rises) or 1
  l.lo=lo or hi-rise;l.hi=hi and hi>l.lo and hi or l.lo+rise
 end
 for _,l in ipairs(lines)do
  for _,v in ipairs(l.low)do if type(v)=='number' then
   local lo,hi=(seen(l.low)),(seen(l.high))
   if hi and hi<=lo and hi==most(l.tops) then lo=nil end -- the same height on both sides: the drawing decides which side is right
   set(l,lo,hi);break
  end end
 end
 -- The others stand on the lines already known, the one with the most contact first.
 repeat
  local pick,n,lo,hi
  for _,l in ipairs(lines)do if not l.lo then
   local v,k=seen(l.low);if k>0 and (not n or k>n) then pick,n,lo,hi=l,k,v,nil end
  end end
  if not pick then for _,l in ipairs(lines)do if not l.lo then
   local v,k=seen(l.high);if k>0 and (not n or k>n) then pick,n,lo,hi=l,k,nil,v end
  end end end
  if pick then set(pick,lo,hi) end
 until not pick
 for _,c in ipairs(cells)do local l=c.line;if l.lo then
  local a=c.a
  if not a then
   hgt[c.k]=nil;objects[c.k]=nil
   a={dir=c.s[4],inner=#c.s[3]==2};arrows[c.k]=a
  end
  a.lo,a.hi=l.lo,l.hi
 end end
end
return M
