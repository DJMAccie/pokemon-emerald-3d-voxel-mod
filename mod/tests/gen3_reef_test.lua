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
