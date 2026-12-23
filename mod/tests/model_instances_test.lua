local M=dofile('lib/ModelInstances.lua')
local draws,offsets,uniform,attached=0,nil,0,nil
local mesh={attachAttribute=function(_,name,source,rate)assert(name=='VertexInstanceOffset' and rate=='perinstance');attached=source end,
 detachAttribute=function()attached=nil end}
local shader={send=function(_,name,value)assert(name=='sceneryInstances');uniform=value end}
love={graphics={getSupported=function()return {instancing=true}end,
 newMesh=function(format,positions)assert(format[1][1]=='VertexInstanceOffset');offsets={positions=positions,release=function(self)self.released=true end};return offsets end,
 drawInstanced=function(m,count)assert(m==mesh and count==2 and attached==offsets and uniform==1);draws=draws+1 end,
 draw=function(m)assert(m==mesh and uniform==0);draws=draws+1 end}}
local batch=assert(M.new(mesh,{{4,0,8},{-16,2,32}}))
assert(not attached and M.mesh(batch)==mesh)
M.draw(batch,shader);assert(draws==1 and not attached and uniform==0)
M.draw(mesh,shader);assert(draws==2)
love.graphics.drawInstanced=function()error('driver failed')end
assert(not pcall(M.draw,batch,shader));assert(not attached and uniform==0,'instance state leaked')
batch:release();assert(offsets.released,'placement buffer leaked')
love.graphics.getSupported=function()return {instancing=false}end
assert(not M.new(mesh,{{0,0,0}}),'unsupported GPU must keep merged geometry')
print('PASS model reuse, offsets, shader cleanup, ownership and unsupported fallback')
-- squares outside the view are not drawn, and the buffer is only refilled when the visible set changes
local fills,shown=0,nil
love.graphics.getSupported=function()return {instancing=true}end
love.graphics.newMesh=function(_,what)return {what=what,setVertices=function(self,l)fills=fills+1;self.positions=l end,release=function(self)self.released=true end}end
love.graphics.drawInstanced=function(_,count)shown=count end
local eye={vp={.01,0,0,0, 0,.01,0,0, 0,0,.01,0, 0,0,0,1}} -- sees -100..100 in x and y
local C=loadfile('lib/ModelInstances.lua')({require=function(n)return n=='Voxel3D' and eye or {}end})
local see={send=function()end,hasUniform=function(_,n)return n=='vp' end}
local field=C.field()
local b=assert(C.newCulled(mesh,{{0,0,-300},{10,0,40},{900,0,0},{-900,0,0}},field,16,48))
C.draw(b,see);assert(shown==2 and fills==1,'only the trees in view')
local eyeList=b.lists.eye.offsets
assert(eyeList.positions[1][3]==40,'south first')
C.draw(b,see);assert(fills==1,'a still view must not refill')
eye.vp={.01,0,0,-9, 0,.01,0,0, 0,0,.01,0, 0,0,0,1}
C.draw(b,see);assert(shown==1 and fills==2)
eye.vp={.01,0,0,-90, 0,.01,0,0, 0,0,.01,0, 0,0,0,1};shown=nil
C.draw(b,see);assert(shown==nil,'nothing in view: no draw')
C.draw(b,{send=function()end,hasUniform=function()return false end});assert(shown==4,'an unknown shader gets every tree')
b:release();assert(eyeList.released)
print('PASS trees outside the view stay out of the draw')
