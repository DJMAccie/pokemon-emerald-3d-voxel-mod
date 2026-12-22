local reef=dofile('lib/Gen3Reef.lua')
local function check(pair,ids,expected)
 local cells={}
 for i,mid in ipairs(ids)do
  local x,y=(i-1)%2,math.floor((i-1)/2)
  cells[x..':'..y]={cx=x,cy=y,primary='general',pair=pair,mid=mid,shape={kind='cliff'}}
 end
 reef.join(cells)
 for _,c in pairs(cells)do
  if expected then
   assert(c.shape.reef and c.shape.nativeReefFloor and c.shape.level==0)
  else assert(c.shape.kind=='cliff') end
 end
end
check('general__mossdeep',{0x33B,0x33D,0x17D,0x17E},true)
check('general__mossdeep',{0x33B,0x33C,0x17A,0x071},false)
check('general__fortree',{0x33B,0x33D,0x17D,0x17E},false)
check('general__mossdeep',{0x175,0x176,0x17D,0x17E},true)
-- Brown rock caps can live entirely in the upper art layer.
local water={getPixel=function()return 0,0,1,1 end}
local cap={getPixel=function(_,x,y)if x>6 and x<10 and y>6 and y<10 then return .8,.6,.4,1 end;return 0,0,0,0 end}
local ts={midToSlot={[0x175]=0},cols=1,imageData=water,overImageData=cap}
local count=0
reef.append({cx=0,cy=0,mid=0x175,ts=ts,shape={}},{},{{0,0},{1,0},{1,1},{0,1}},function()count=count+1 end)
assert(count==9) -- one skin of 3x3 pixels that comes down to the water at its edge: no walls round it
local cells={}
for i,mid in ipairs({0x150,0x151,0x158,0x159})do
 local x,y=(i-1)%2,math.floor((i-1)/2)
 cells[x..':'..y]={cx=x,cy=y,primary='general',pair='general__test',mid=mid,shape={},base=i*8}
end
reef.join(cells)
cells['2:1']={shape={kind='water'},base=96}
cells['0:-1']={shape={kind='water'},floor={waterfall=true},base=32}
reef.settle(cells)
for _,c in pairs(cells)do if c.shape.reef then assert(c.base==96 and c.shape.level==96) end end
cells['2:1'].base=0
reef.settle(cells)
for _,c in pairs(cells)do if c.shape.reef then assert(c.base==0 and c.shape.level==0) end end
