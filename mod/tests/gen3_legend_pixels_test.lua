-- Only the field actors get the lower-resolution colour pass. Composite with the corresponding depth.
local w,h,canRead=1920,1080,true
local active,stack='world',{}
local drawn,paints,released,allocs=0,0,0,0
local setDepth,shader
local function noop()end
local function create(x,y)
 allocs=allocs+1
 return {getWidth=function()return x end,getHeight=function()return y end,setFilter=noop,
  release=function(self)assert(not self.freed);self.freed=true;released=released+1 end}
end
local R={depthReadable=function()return canRead end,size=function()return w,h end,newDepth=create}
local g={
 newCanvas=create,
 newShader=function(src)
  assert(src:find('gl_FragDepth',1,true))
  local sh=create(0,0)
  function sh:send(k,v)self[k]=v end
  return sh
 end,
 push=function(mode)assert(mode=='all');stack[#stack+1]=active end,
 pop=function()active=assert(table.remove(stack))end,
 setCanvas=function(c)active=c end,
 setShader=function(sh)shader=sh end,
 setDepthMode=function(compare,write)setDepth=compare=='lequal' and write end,
 setMeshCullMode=noop,setScissor=noop,setColor=noop,setBlendMode=noop,origin=noop,clear=noop,
 draw=function(colour,x,y,angle,sx,sy)
  assert(active=='world' and setDepth)
  assert(shader.modelDepth:getWidth()==colour:getWidth())
  assert(shader.pixel[2]==1/colour:getHeight())
  assert(x==0 and y==0 and angle==0 and sx*colour:getWidth()==w and sy*colour:getHeight()==h)
  drawn=drawn+1
 end,
}
love={graphics=g}
local p=dofile('tests/modload.lua').load('Gen3LegendPixels',{Voxel3D=R})
local function render()
 paints=paints+1
 assert(active[1]:getHeight()==540 and active.depthstencil:getHeight()==540)
 assert(active[1]:getWidth()==960)
end
assert(p.draw(render) and p.draw(render))
assert(allocs==3 and paints==2 and drawn==2 and #stack==0)
w,h=2880,1620
assert(p.draw(render) and drawn==3)
canRead=false
assert(not p.draw(render) and paints==3)
p.release();p.release()
assert(allocs==released and active=='world')
canRead=true
assert(not p.draw(function()error('unsupported target')end))
assert(active=='world' and #stack==0 and released==allocs)
assert(not p.draw(render) and paints==3)
print('Legend pixel pass OK')
