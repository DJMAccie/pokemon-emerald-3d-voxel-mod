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
local cap={getPixel=function(_,x,y)if x==8 and y==8 then return .8,.6,.4,1 end;return 0,0,0,0 end}
local ts={midToSlot={[0x175]=0},cols=1,imageData=water,overImageData=cap}
local count=0
reef.append({cx=0,cy=0,mid=0x175,ts=ts},{},{{0,0},{1,0},{1,1},{0,1}},function()count=count+1 end)
assert(count==5)
