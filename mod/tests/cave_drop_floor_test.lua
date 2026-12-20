-- The side of a drop wears the floor under a stone or crack, never the stone itself.
local M=assert(loadfile('lib/Gen3Cave.lua'))({require=function()return {}end})
local n,bad=0,0
local function eq(a,b,what)n=n+1;if a~=b then bad=bad+1;print('FAIL  '..what..': '..tostring(a)) end end
local P='general__pacifidlog'
eq(M.dropFloor{pair=P,mid=0x20F,shape={kind='rock',ground=0x234,stoneMask={}}},0x234,'masked stone')
eq(M.dropFloor{pair=P,mid=0x21F,shape={kind='rock',ground=0x234,floorTile=0x234}},0x234,'boulder')
eq(M.dropFloor{pair=P,mid=0x236,shape={kind='flat'}},0x234,'cracked floor')
eq(M.dropFloor{pair=P,mid=0x2BD,shape={kind='flat'}},nil,'plain floor')
eq(M.dropFloor{pair='x',mid=1,shape={kind='rock',ground=0x170,stoneMask={},wet=true}},nil,'stone in water')
eq(M.dropFloor{pair='x',mid=1,shape={kind='rock',ground={1,2},stones=true}},nil,'rim stones')
print((n-bad)..'/'..n..' checks passed')
assert(bad==0,'wrong side material on drop')
