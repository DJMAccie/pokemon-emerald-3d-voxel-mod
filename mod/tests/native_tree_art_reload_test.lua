-- Evicting a tileset must never cache empty crowns or consume atlas space.
local function fakeData(w,h)
 local px={};local d={w=w,h=h,released=false}
 function d:setPixel(x,y,r,g,b,a)px[y*w+x]={r,g,b,a}end
 function d:getPixel(x,y)
  assert(not self.released,'Cannot use object after it has been released.')
  local p=px[y*w+x];if p then return p[1],p[2],p[3],p[4]end
  return 0,0,0,0
 end
 function d:release()self.released=true end
 return d
end
love={graphics={getSystemLimits=function()return {texturesize=4096}end,newImage=function()return {setFilter=function()end,replacePixels=function()end}end},
 image={newImageData=fakeData}}
local V=dofile('tests/modload.lua').namespace()
local N=assert(loadfile('lib/NativeTreeArt.lua'))(V)
-- a 1x2 tile art: leaf-green crown over trunk, ground = flat grey
local function tileset()
 local img=fakeData(32,32)
 for y=0,31 do for x=0,15 do img:setPixel(x,y,.5,.5,.5,1)end end -- slot 0: ground
 for y=0,15 do for x=0,15 do if (x-8)^2+(y-8)^2<49 then img:setPixel(16+x,y,.1,.6,.1,1)else img:setPixel(16+x,y,.5,.5,.5,1)end end end
 for y=16,31 do for x=4,11 do img:setPixel(16+x,y,.4,.25,.1,1)end end -- slot 3: trunk
 return {imageData=img,midToSlot={[1]=0,[0x10]=1,[0x18]=3},cols=2,rows=2,layered=false}
end
local function shape()return {art={{0x10},{0x18}},ground=1}end
local ok,err
-- 1. healthy tileset builds a card and caches it
local ts=tileset()
local card=N.gen3({ts=ts,mid=0x10,shape=shape()})
assert(card and card.w==16 and card.h==32,'healthy tileset must build a card')
local used=N.used()
assert(N.gen3({ts=ts,mid=0x10,shape=shape()})~=nil,'second call must reuse the card')
assert(N.used()==used,'second call took atlas room')
-- 2. imageData freed (nil): no crash, no card, no atlas cell taken
local cells=N.used()
local lost=tileset();lost.imageData=nil
ok,err=pcall(N.gen3,{ts=lost,mid=0x10,shape={art={{0x10},{0x18}},ground=1,artTipRows=1}})
assert(ok,'imageData nil crashed: '..tostring(err));assert(err==nil,'lost tileset must give no card')
assert(N.used()==cells,'a lost tileset took atlas room')
-- 3. released ImageData (getPixel throws): same
lost=tileset();lost.imageData:release()
ok,err=pcall(N.gen3,{ts=lost,mid=0x10,shape=shape()})
assert(ok and err==nil,'released imageData crashed or built a card: '..tostring(err))
-- 4. layered tileset that lost only its top layer must not build a half-art card
lost=tileset();lost.layered=true
ok,err=pcall(N.gen3,{ts=lost,mid=0x10,shape=shape()})
assert(ok and err==nil,'layered tileset without its top layer built a card: '..tostring(err))
-- 5. no permanent empty tree: the same ts gets its pixels back and then builds a real card
local back=tileset();local data=back.imageData;back.imageData=nil
assert(N.gen3({ts=back,mid=0x10,shape={art={{0x10},{0x18}},ground=1,artTipRows=0,x=1}})==nil)
back.imageData=data
local c2=N.gen3({ts=back,mid=0x10,shape={art={{0x10},{0x18}},ground=1,artTipRows=0,x=1}})
assert(c2 and c2.w==16,'restored tileset stayed empty (a failed build was cached)')
-- 6. ts without midToSlot or no ts at all
assert(N.gen3({ts=nil,mid=0x10,shape=shape()})==nil)
assert(N.gen3({ts={imageData=tileset().imageData},mid=0x10,shape=shape()})==nil)
-- 7. callers' contract: addInstance/appendModel accept nil
assert(N.addInstance(nil,{},0,0,0)==false);assert(N.appendModel(nil,{},{},5,0,0,0)==5)
print('native_tree_art_lostdata_test: PASS')
