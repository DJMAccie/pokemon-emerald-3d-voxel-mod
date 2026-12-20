-- Only overhead views should move the underwater fog origin to the player's position.
local scene={focus={696,8,600}}
local modules={Voxel3D=scene, DayNight={time=function()return 13 end,mix=function()return {day=1}end}}
local V={require=function(name)return assert(modules[name],name)end}
modules.ForestAtmos=assert(loadfile('lib/ForestAtmos.lua'))(V)
local atmosphere=assert(loadfile('lib/NativeAtmosphere.lua'))(V)
local function map(name,mapType)
 return atmosphere.gen3({id='EM_'..name,mapType=mapType})
end
for _,id in ipairs({'UNDERWATER_ROUTE124','UNDERWATER_ROUTE125','UNDERWATER_MARINE_CAVE','UNDERWATER_SEALED_CHAMBER'})do
 local m=map(id,5)
 scene.camera=nil
 local a=atmosphere.fog(m)
 assert(a.origin==scene.focus and not a.bounds,'overhead fog must track the player')
 assert(a.start==96 and a.density==.0028 and a.heightK==0)
 scene.focus={32,8,16}
 assert(atmosphere.fog(m).origin==scene.focus,'moving focus')
 scene.camera={eye={1,2,3},focus={0,0,0}}
 assert(not atmosphere.fog(m).origin,'walking cameras must retain the eye origin')
end
scene.camera=nil
assert(not atmosphere.fog(map('ROUTE124',6)))
assert(not atmosphere.fog(map('MT_PYRE_SUMMIT',4)))
assert(not atmosphere.fog(map('MT_PYRE_2F',4)).origin)
print('PASS underwater fog tracks the overhead camera focus and preserves first person, third person and Mt. Pyre')
