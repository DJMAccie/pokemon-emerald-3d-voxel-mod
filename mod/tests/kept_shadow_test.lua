-- The kept shadow picture is drawn again for a new caster or a new outline, not when the engine swaps a tileset's
-- two pictures (every step of the water): that made Petalburg and Mauville draw it in every frame.
local shader=setmetatable({},{__index=function()return function()end end})
local function thing()return setmetatable({},{__index=function()return function()end end})end
local modules={Mat4=dofile('lib/Mat4.lua'),Tries=dofile('lib/Tries.lua'),VoxelState={},Shadows={off=function()return false end},CanopyBillboard={shader=''},
 NewShader={make=function()return shader end},PixelCanvas={new=function()return true,thing()end},Voxel3D={eye={0,0,1}},
 ModelInstances={mesh=function(m)return m end,draw=function()end}}
local V={require=function(name)return assert(modules[name],name)end}
love={image={newImageData=thing},graphics=setmetatable({getSystemLimits=function()return{texturesize=16384}end,
 newMesh=thing,newImage=thing,getBlendMode=function()return'alpha','alphamultiply'end},{__index=function()return function()end end})}
modules.VoxelState.FOCAL,modules.VoxelState.angle=1,0
local Shadow=assert(loadfile('lib/ShadowMap.lua'))(V);Shadow.vSign=1
local ts,ground,flags={},thing(),thing()
local function frame(image,over,mesh,cut)
 local was=Shadow.stillDraws
 assert(Shadow.begin(0,0,256,144,true))
 Shadow.still(mesh or ground,image,nil,ts);Shadow.still(flags,over)
 assert(Shadow.settle(cut),'the kept picture failed');Shadow.finish()
 return Shadow.stillDraws-was
end
local a,b,over=thing(),thing(),thing()
assert(frame(a,over)==1);assert(frame(a,over)==0)
assert(frame(b,over)==0,'a swapped ground picture drew the shadows again')
assert(frame(b,thing())==1,'a new upper picture (flag, steam) kept its old shadow')
over=thing();frame(b,over)
assert(frame(b,over,thing())==1,'a new mesh kept the old shadow')
frame(b,over);assert(frame(b,over,nil,7)==1,'a cut deck kept its shadow');assert(frame(a,over,nil,7)==0)
-- an error between begin and settle: the list of casters is new, the picture is not
assert(Shadow.begin(0,0,256,144,true));Shadow.still(thing(),a,nil,ts);Shadow.finish()
assert(frame(a,over,nil,7)==1,'after a broken frame the old picture was taken for the new one')
print('PASS the kept shadows survive a swapped tileset picture and follow every real change')
