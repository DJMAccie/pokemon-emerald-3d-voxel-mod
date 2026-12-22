-- The five Fortree ladders must still have solid rails when seen edge-on.
local fortree=assert(loadfile('lib/Gen3Fortree.lua'))()
local function uv()return {{0,0},{1,0},{1,1},{0,1}}end
local function vertex(p)return table.concat(p,',')end
local function check(x,y)
 local foot={mid=fortree.RAIL_FOOT,cx=x,cy=y,base=0,ts={}}
 foot.pair='general__fortree';foot.shape={}
 local cells={[x..':'..y]=foot,[x..':'..(y-1)]={cx=x,cy=y-1,mid=fortree.RUNG},[x..':'..(y-2)]={cx=x,cy=y-2,mid=fortree.RAIL_TOP}}
 fortree.prepare(cells)
 local edges,faces={},0
 local function emit(p)
  faces=faces+1
  for j=1,4 do
   local a,b=vertex(p[j]),vertex(p[j%4+1])
   local key=a<b and a..'/'..b or b..'/'..a
   edges[key]=(edges[key] or 0)+1
  end
 end
 fortree.append(foot,cells,emit,uv)
 assert(faces>0,'ladder not drawn')
 for edge,count in pairs(edges)do assert(count==2,'open or duplicated ladder edge '..edge)end
 foot.treeLadder=nil;cells[x..':'..(y-1)]={cx=x,cy=y-1,mid=fortree.RUNG};cells[x..':'..(y-2)]=nil
 fortree.prepare(cells)
 fortree.append(foot,cells,function()error('ordinary path mistaken for ladder')end,uv)
end
check(10,7)
check(25,7)
check(32,7)
check(12,17)
check(37,17)
print('PASS Fortree ladder shells and ordinary path tiles')
