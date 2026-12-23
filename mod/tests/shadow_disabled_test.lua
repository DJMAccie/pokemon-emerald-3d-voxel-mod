-- Direct native-adapter entry must honor OFF before touching GPU resources.
local modules={Mat4=dofile('lib/Mat4.lua'),Tries=dofile('lib/Tries.lua'),VoxelState={},Shadows={off=function()return true end},CanopyBillboard={shader=''}}
local V={require=function(name)return assert(modules[name],name)end}
love={graphics=setmetatable({},{__index=function(_,key)error('disabled shadow accessed GPU: '..key)end})}
local Shadow=assert(loadfile('lib/ShadowMap.lua'))(V)
assert(Shadow.begin(0,0,256,144)==false)
assert(not Shadow.active())
print('PASS disabled direct shadow pass performs no GPU work')
