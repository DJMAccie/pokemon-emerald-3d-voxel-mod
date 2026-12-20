-- Mt. Chimney pines have alternating narrow and wide rows. A closed crown
-- shares every edge between two faces, including where the silhouette recedes.
local loader=assert(loadfile('tests/modload.lua'))()
local Pine=loader.load('Gen3AshPine')
local ts={cols=4,midToSlot={[Pine.GROUND]=0,[Pine.TOP]=1,[Pine.BASE]=2,[Pine.CROWN]=3},imageData={}}
function ts.imageData:getPixel(x,y)
 local inset=y%4
 if x>=16 and x%16>=inset and x%16<16-inset then return 1,1,1 end
 return 0,0,0
end
local cell={cx=12,cy=38,mid=Pine.BASE,collision=7,pair='general__lavaridge',ts=ts}
assert(Pine.is(cell))
local function uvFor(source,mid)
 assert(source==ts and (mid==Pine.BASE or mid==Pine.CROWN))
 return {{0,0},{1,0},{1,1},{0,1}}
end
local edges={}
local top,faces,trunk=0,0,0
local function key(p)return ('%.8f %.8f %.8f'):format(p[1],p[2],p[3])end
Pine.append(cell,function(p,t)
 for i,a in ipairs(p)do
  for _,v in ipairs(t[i])do assert(v>=-1e-8 and v<=1+1e-8,'UV outside tile')end
  top=math.max(top,a[2])
 end
 if p[3][2]==0 then trunk=trunk+1;return end
 faces=faces+1
 for i,a in ipairs(p)do
  local s,e=key(a),key(p[i%4+1])
  assert(s~=e,'collapsed crown edge')
  local k=s<e and s..'/'..e or e..'/'..s
  local edge=edges[k] or {count=0,balance=0}
  edge.count=edge.count+1
  edge.balance=edge.balance+(s<e and 1 or -1)
  edges[k]=edge
 end
end,uvFor)
assert(top==54 and trunk==4,'tree height or trunk changed')
for k,e in pairs(edges)do
 assert(e.count==2 and e.balance==0,'open or duplicated crown edge '..k)
end
assert(faces==22*8+6,'expected one ring per row and two end caps')
print('PASS Mt. Chimney pine crown closed at every row')
