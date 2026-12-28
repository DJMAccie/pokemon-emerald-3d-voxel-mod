-- Gen3Blocks.fillPits: a hole of 1 to 4 rock cells between higher rock and floor is filled; what may be meant stays.
local V;V={require=function(n)local ok,m=pcall(function()return assert(loadfile('lib/'..n..'.lua'))(V)end);return ok and m or {}end,data=function(n)return assert(loadfile('data/'..n..'.lua'))(V)end,mod={log={warn=function()end,info=function()end}}}
local B=V.require('Gen3Blocks')
-- one letter per cell, one number for its height: r rock, f floor, w water, s stair
local function field(...)
 local cells={}
 for y,line in ipairs({...})do local x=0;for kind,h in line:gmatch('(%a)(%d)')do
  local c={cx=x,cy=y-1,base=h*16,blocks=kind=='r',hmap=true,shape={kind=kind=='w'and'water'or kind=='r'and'cliff'or'ground'},arrow=kind=='s'and{}or nil}
  cells[x..':'..(y-1)]=c;x=x+1 end end
 B.fillPits(cells);return function(x,y)return cells[x..':'..y].base/16 end
end
local n=0;local function same(what,got,want)assert(got==want,('%s: %s, not %s'):format(what,got,want));n=n+1 end
same('between rock',field('r3r3r3','r3r2r3','r3r4r3')(1,1),3)
same('beside a higher floor',field('r3r3r3','f2r1r3','r3r3r3')(1,1),2)
local two=field('r3r3r3r3','f3r1r1r3','r3f2r3r3');same('two cells',two(1,1),2);same('two cells, the other',two(2,1),2)
same('a floor as low as the rock is a way in',field('r3r3r3','f1r1r3','r3r3r3')(1,1),1)
same('water',field('r3r3r3','w2r1r3','r3r3r3')(1,1),1)
same('a stair',field('r3r3r3','s2r1r3','r3r3r3')(1,1),1)
same('the edge of the map',field('r3r3','r1r3','r3r3')(0,1),1)
same('five cells are a place',field('r3r3r3r3r3r3r3','r3r1r1r1r1r1r3','r3r3r3r3r3r3r3')(1,1),1)
same('the floor itself never moves',field('r3r3r3','r3f1r3','r3r3r3')(1,1),1)
print('PASS '..n..' rock pits')
