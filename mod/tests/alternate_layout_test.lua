-- Story scripts can change the layout while the engine keeps the same map definition.
local V=dofile('tests/modload.lua').namespace()
local P=V.require('Gen3PinData')
local function layout(id,x,y,mid)
 local l={mid=mid}
 function l:cellAt(cx,cy)
  assert(x==cx and y==cy,'wrong landmark for '..id)
  return {mid=self.mid}
 end
 return {id=id,midLayout=l}
end
local route=layout('EM_ROUTE130',41,18,0x170)
local sea=assert(P.MAPS.EM_ROUTE130)
assert(P.of(route)==sea and P.of({midLayout={}},route.id)==sea)
route.midLayout.mid=0x204
local island=assert(P.MAPS.EM_ROUTE130_MIRAGE)
assert(P.of(route)==island and sea~=island)
local function height(x,y)return island[assert(island.cells[x..':'..y])][3] end
for x=0,island.w-1 do assert(height(x,0)==0,'surf lane blocked') end
for x=35,48 do assert(height(x,1)==4 and height(x,2)==4,'ridge separated from plateau') end
for y=18,21 do
 local a=assert(island.arrows['41:'..y])
 assert(a.stairs and a.dir=='N' and a.hi==22-y and a.lo==21-y,'discontinuous stair flight')
end
route.midLayout.mid=0x170
assert(P.of(route)==sea,'stale island after the layout reset')
for _,r in ipairs({{'ENTRANCE_ROOM',12,8,0x211},{'INNER_ROOM',13,7,0x201}}) do
 local low,high='EM_SHOAL_CAVE_LOW_TIDE_'..r[1],'EM_SHOAL_CAVE_HIGH_TIDE_'..r[1]
 local dry,wet=assert(P.MAPS[low]),assert(P.MAPS[high])
 assert(dry~=wet)
 for _,id in ipairs({low,high}) do
  local def=layout(id,r[2],r[3],r[4])
  assert(P.of(def)==dry)
  def.midLayout.mid=0x170;assert(P.of(def)==wet)
  def.midLayout.mid=r[4];assert(P.of(def)==dry)
  def.midLayout.mid=0;assert(P.of(def)==P.MAPS[id],'unknown layout did not use map default')
 end
end

-- Four horizontal treads with continuous vertical faces fit entirely inside the blocked tile.
local B=V.require('Gen3Blocks')
local c={cx=0,cy=0,shape={kind='cliff',terrace=true},base=64}
local uv={{0,0},{1,0},{1,1},{0,1}}
local rows,front={},{}
assert(B.append(c,{['0:0']=c},function(q,t)
 local lo,hi,z0,z1=64,0,16,0
 for i,v in ipairs(q)do
  local x,y,z=v[1],v[2],v[3]
  assert(x>=0 and x<=16 and y>=0 and y<=64 and z>=0 and z<=16,'ledge outside the blocked tile')
  lo,hi=math.min(lo,y),math.max(hi,y)
  z0,z1=math.min(z0,z),math.max(z1,z)
  assert(t[i][1]>=0 and t[i][1]<=1 and t[i][2]>=0 and t[i][2]<=1,'ledge outside the atlas tile')
 end
 if lo==hi then rows[hi]={z0,z1}
 elseif z0==z1 and z0<16 then front[z0]=(front[z0] or 0)+hi-lo end
end,function()return uv end))
for i=1,4 do
 local t=assert(rows[i*16])
 assert(t[1]==(i-1)*4 and t[2]==i*4 and front[t[1]]==16,'gap at ledge '..i)
end
print('alternate layouts and stepped shore passed')
