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
local function has(t,d)for _,v in ipairs(t)do if v==d then return true end end end
local function most(votes)
 local best,n
 for v,k in pairs(votes)do if not n or k>n or (k==n and v<best) then best,n=v,k end end
 return best,n or 0
end
-- W,H: size of the drawing; arrows, hgt: its cells by 'x:y' (changed in place); layout: the tiles of the map.
function M.level(W,H,arrows,hgt,objects,layout)
 local tiles=layout and M.TILES[layout.pair];if not tiles then return end
 local shape,cells={},{}
 for y=0,H-1 do for x=0,W-1 do
  local k=x..':'..y;local a,raw=arrows[k],layout:cellAt(x,y);local s=raw and tiles[raw.mid]
  if s and ((a and not a.stairs) or hgt[k]) then shape[k]=s;cells[#cells+1]={x=x,y=y,k=k,s=s,a=a} end
 end end
 local at={};for _,c in ipairs(cells)do at[c.k]=c end
 local function beside(c,d)return (c.x+STEP[d][1])..':'..(c.y+STEP[d][2]) end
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
