-- Real-time field actors own their model while the event is visible, including across water and shadow passes.
local Mat=dofile('lib/Mat4.lua')
local R={eye={20,30,80},focus={0,10,0},vp=Mat.identity(),tint={1,1,1},SHADOW_ALPHA=.4,depthReadable=function()return false end,
 size=function()return 320,180 end,project=function(x,y)return x,160-y*2 end}
local S={active=function()return true end,sunDir=function()return {0,-1,0}end,
 texture=function()return 'depth' end,snug=function(m)return m end,uvVP={},clipVP={},res=512,bias=.001}
local V=dofile('tests/modload.lua').namespace({Voxel3D=R,ShadowMap=S,ActorContact={draw=function()end},
 BodyPalette={of=function()end,gain=function()return 1 end,body=function()return nil,1 end}})
local L=V.require('Gen3Legends')
local enabled,pack,broken=true,'ready',nil
local made,freed,attempts,updates,paints=0,0,0,0,0
local last,model
local function new(dex,variant,opts)
 attempts=attempts+1
 if pack~='ready' then return nil,'missing' end
 assert(opts.fieldShadow and opts.anchorTravel)
 made=made+1
 local i={dex=dex,variant=variant}
 last=i
 function i:playContext(clip)self.context=clip;return clip=='idle'end
 function i:update(dt,runtime)
  if broken=='update' then return false,'lost' end
  if dt>0 then
   assert(runtime.species==self.dex)
   updates=updates+1;self.dt=dt
  end
 end
 function i:bounds()
  if broken=='bounds' then error('unusable geometry')end
  return {minX=-8,maxX=8,minY=-2,maxY=16,minZ=-9,maxZ=11}
 end
 function i:drawShadow(o)
  assert(o.lightViewProjection==S.clipVP)
  self.caster=o.modelMatrix
  return broken~='shadow'
 end
 function i:draw(o)
  if broken=='draw' then error('unsupported shader')end
  assert(o.camera.viewProjection==R.vp and o.shadow.map=='depth')
  if o.pass=='opaque' then
   paints=paints+1;model=o.modelMatrix
  else assert(o.pass=='additive' and o.skipHandlers)end
  return true
 end
 function i:release()assert(not self.freed);self.freed=true;freed=freed+1 end
 return i
end
V.mod.exports={models={apiVersion=2,newInstance=new},modelsEnabled=function()return enabled end,
 status=function()return {state=pack}end}
local function graphics(row)return row.gid end
local function position(row)if not row.away then return row.x or 50,12,16,0 end end
local function prepare(rows,map)L.prepare(map or 'EM_TEST',rows,graphics,position)end
local function show(row,dex)
 prepare({row})
 assert(not L.replaced(row,false))
 L.drawShadows()
 assert(L.replaced(row,true) and not L.replaced(row,false))
 L.draw()
 assert(L.replaced(row,false) and last.dex==dex)
 assert(last.caster==model)
end
local event={[41]=384,[187]=380,[188]=381,[197]=382,[198]=383,[200]=377,[201]=378,[202]=379,
 [205]=382,[206]=383,[207]=384,[221]=382,[222]=383,[229]=151,[232]=386,[237]=249,[238]=250}
for gid=0,255 do
 local row={gid=gid}
 if event[gid]then show(row,event[gid])
 else
  local before=attempts
  prepare({row});L.draw();assert(not L.replaced(row,false) and before==attempts)
 end
end
local row={gid=241}
row.gid=187;show(row,380);local previous=last
row.gid=188;show(row,381);assert(previous.freed)
row.gid=205;show(row,382);L.update(1/30);show(row,382);assert(last.dt<.01)
row.gid=197;show(row,382);assert(last.context=='idle')
for dex in pairs(dofile('wilds/data/wild_extras.lua').unique)do
 local wild={legendDex=dex,shiny=true,gid=810010}
 show(wild,dex);assert(last.variant=='shiny')
end
row={gid=237}
show(row,249)
-- An actor behind the player affects the orbit eye only while it crosses the sightline.
assert(L.eyeHeight(50,-34,50,30,91,90,200)>90)
local capped=L.eyeHeight(50,-34,50,30,91,90,95);assert(capped>90 and capped<=95)
-- A body that only a far higher eye could look over does not move the camera (the player shows through it).
assert(L.eyeHeight(50,-34,50,30,41,60,200)==60)
assert(L.eyeHeight(50,116,50,30,41,60,200)==60)
assert(L.eyeHeight(100,-34,100,30,41,60,200)==60)
assert(L.eyeHeight(50,41,50,30,41,60,200)==60)
local x,scale=model[4],model[6]
local initial,advance,draws=last,updates,paints
row.x=53;row.facing='left'
L.update(.05);show(row,249);show(row,249)
assert(last==initial and updates==advance+1 and paints==draws+2)
assert(model[4]==x+3 and model[6]==scale and model[3]<0)
local top,bottom=L.focusRange()
assert(top==0 and bottom>.6)
assert(L.veil(20,30,-34,20,12,41)==0) -- the sightline passes beside the body
assert(L.veil(x,70,-34,x,12,41)>0 and L.veil(x,70,-34,x,12,41)<=L.VEIL)
assert(L.veil(x,70,-34,x,12,-20)==0) -- the player stands in front of the body
local other={gid=237}
prepare({row,other});L.draw()
assert(L.replaced(row,false) and L.replaced(other,false) and made==freed+2)
prepare({row});assert(made==freed+1)
row.away=true;prepare({row});assert(made==freed and not L.replaced(row,false))
row.away=nil
for _,flag in ipairs({'mon','hidden','invisible','species'})do
 row[flag]=true;prepare({row});assert(made==freed);row[flag]=nil
end
row.visible=false;prepare({row});assert(made==freed);row.visible=true
prepare({row},'FR_OTHER');assert(made==freed)
enabled=false;prepare({row});assert(made==freed)
enabled=true;pack='building';local before=attempts
prepare({row});prepare({row});L.draw()
assert(attempts==before+1 and not L.replaced(row,false))
pack='ready';show(row,249)
broken='shadow';prepare({row});L.drawShadows();L.draw()
assert(not L.replaced(row,true) and L.replaced(row,false))
for _,fault in ipairs({'update','bounds','draw'})do
 broken=fault;L.update(3);prepare({row});L.draw()
 assert(made==freed and not L.replaced(row,false))
end
broken=nil;L.update(3);show(row,249)
-- The same pixel look as every other body: the pass gets the body with its colours and draws it once.
local Pixels=V.require('Gen3FieldPixels');local plain,given=Pixels.bodies,0
Pixels.bodies=function(list)for _,s in ipairs(list)do given=given+1;assert(s.model and s.gain==1);s.draw(R.vp)end;return true end
local before=paints;show(row,249);assert(given==1 and paints==before+1);Pixels.bodies=plain
L.release();L.release()
assert(made==freed and not L.replaced(row,false) and not L.focusRange())
print('Field models OK',made,'owned instances released')
