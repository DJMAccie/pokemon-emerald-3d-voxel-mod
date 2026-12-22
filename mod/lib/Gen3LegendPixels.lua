-- A light pixel finish for live field models. Keep their per-pixel depth for terrain, the player and water.
local V=...
local R=V.require('Voxel3D')
local PixelCanvas=V.require('PixelCanvas')
local M={}
local colour,depth,shader
local disabled=false
-- Use the same four neighbours as the wild sprite sheets, with a gentler outline on the larger models.
local composite=[[
#pragma language glsl3
uniform Image modelDepth;
uniform vec2 pixel;
vec4 effect(vec4 colour, Image model, vec2 uv, vec2 screen) {
 vec2 source=uv;
 vec4 c=Texel(model,source);
 float shade=1.0;
 if(c.a<0.5) {
  shade=0.46;
  source=uv-vec2(0.0,pixel.y);
  c=Texel(model,source);
  if(c.a<0.5) { source=uv-vec2(pixel.x,0.0); c=Texel(model,source); }
  if(c.a<0.5) { source=uv+vec2(pixel.x,0.0); c=Texel(model,source); }
  if(c.a<0.5) { source=uv+vec2(0.0,pixel.y); c=Texel(model,source); }
  if(c.a<0.5) discard;
 }
 gl_FragDepth=Texel(modelDepth,source).r;
 return vec4(floor(c.rgb*shade*31.0+0.5)/31.0,1.0);
}
]]
function M.release()
 if colour then colour:release();colour=nil end
 if depth then depth:release();depth=nil end
 if shader then shader:release();shader=nil end
end
local function targets(w,h)
 if colour and colour:getWidth()==w and colour:getHeight()==h then return end
 M.release()
 shader=love.graphics.newShader(composite)
 local ok,canvas=PixelCanvas.new(w,h)
 assert(ok,canvas)
 colour=canvas
 colour:setFilter('nearest','nearest')
 depth=assert(R.newDepth(w,h),'no readable model depth')
 shader:send('modelDepth',depth)
 shader:send('pixel',{1/w,1/h})
end
local function paint(render,w,h,step)
 local g=love.graphics
 local cw,ch=math.ceil(w/step),math.ceil(h/step)
 targets(cw,ch)
 g.setCanvas({colour,depthstencil=depth})
 g.clear(0,0,0,0,true,true)
 g.origin()
 g.setScissor()
 g.setColor(1,1,1,1)
 local areas=render() -- nil = the whole picture
 -- Restore the world's colour and depth targets before compositing.
 g.pop()
 g.push('all')
 g.origin()
 g.setShader(shader)
 g.setMeshCullMode('none')
 g.setDepthMode('lequal',true)
 g.setBlendMode('replace','premultiplied')
 g.setColor(1,1,1,1)
 for _,a in ipairs(areas or{{0,0,w,h}})do g.setScissor(unpack(a));g.draw(colour,0,0,0,w/cw,h/ch)end
end
function M.draw(render)
 if disabled or not (R.depthReadable and R.depthReadable())then return false end
 local w,h=R.size()
 local step=math.max(1,math.floor(h/540+.5))
 love.graphics.push('all')
 local ok,err=pcall(paint,render,w,h,step)
 love.graphics.pop()
 if not ok then
  M.release();disabled=true
  print('[emerald 3d] field pixel pass unavailable: '..tostring(err))
 end
 return ok
end
return M
