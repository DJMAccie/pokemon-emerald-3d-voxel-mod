-- Water outside the picture costs nothing; SKY draws into the scene without the copy; reflections stay inside the water's rectangle
local Bounds=assert(loadfile('lib/ScreenBounds.lua'))()
-- camera at the origin looking along +z, 90 degrees
local vp={1,0,0,0, 0,1,0,0, 0,0,1,-1, 0,0,1,0}
local function mesh(x0,y0,z0,x1,y1,z1)
 local v={{x0,y0,z0},{x1,y1,z1}}
 return {getVertexCount=function()return #v end,getVertex=function(_,i)return unpack(v[i])end}
end
assert(not Bounds.rect(vp,50,0,10,60,1,20),'right of the picture')
assert(not Bounds.rect(vp,-1,0,-20,1,1,-10),'behind the lens')
local a,b,c,d=Bounds.rect(vp,-5,-5,10,5,5,20);assert(a==-.5 and b==-.5 and c==.5 and d==.5)
a,b,c,d=Bounds.rect(vp,-5,-5,-10,5,5,20);assert(a==-1 and d==1,'through the lens: the whole picture')
assert(Bounds.of(mesh(1,2,3,4,5,6))[6]==6 and not Bounds.of({}))

local log,level={},0
local function say(name,answer)return function()log[#log+1]=name;return answer end end
local scissor
love={graphics={getScissor=function()end,setScissor=function(...)if ... then scissor={...}end end,setDepthMode=say('depthmode')}}
local R={vp=vp,eye={0,0,0},skyEdge=10,size=function()return 100,100 end,depthReadable=function()return true end,
 draw=say('flat'),beginCast=say('cast',{}),endCast=say('endCast'),beginWater=function()log[#log+1]='copy';return {},{}end,endWater=say('end')}
local Water={CAST_ALPHA=.5,CAST_WOBBLE=.006,enabled=function()return level>0 end,level=function()return level end,
 begin=function(_,sky)log[#log+1]=sky and 'sky' or 'full';return true end,draw=say('water'),finish=function()end}
local modules={Voxel3D=R,Water=Water,ScreenBounds=Bounds}
local pass=assert(loadfile('lib/WaterSurfacePass.lua'))({require=function(n)return assert(modules[n],n)end})
local there,away={mesh(-5,-5,10,5,5,20)},{mesh(50,0,10,60,1,20)}
local function run(draws)log={};pass.draw(draws,function()end,say('mirror'));return table.concat(log,' ')end
for l=0,2 do level=l;assert(run({away})=='','nothing in view')end
level=0;assert(run({there,away})=='flat')
level=1;assert(run({there,away})=='cast mirror endCast sky depthmode water end',run({there,away}))
assert(scissor[1]<=25 and scissor[1]>10 and scissor[1]+scissor[3]>=75 and scissor[3]<80)
level=2;assert(run({away,there})=='cast mirror endCast copy full water end')
print('PASS water outside the picture costs nothing')
