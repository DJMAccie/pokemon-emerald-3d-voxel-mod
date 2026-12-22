-- The pixel look of the 3D Pokemon in the world: each body is drawn small on a shared sheet, one texel = half a world unit
-- as in the sprites next to it, and laid over the scene with a dark line round it. Every texel keeps its depth.
local V=...
local R,PixelCanvas=V.require('Voxel3D'),V.require('PixelCanvas')
local M={
 UNIT=.5,    -- world units per texel (sheet_worker.lua: the sprites have two pixels per unit)
 LINE=.3,    -- brightness of the line round a body, as in the sprites
 SHEET=1024,
}
local colour,depth,shader
local COMPOSITE=[[
#pragma language glsl3
uniform Image modelDepth;
uniform vec4 from;  // where the tile starts on the screen, screen pixels per texel, samples per texel along one side
uniform vec4 tile;  // where it starts on the sheet, size in texels
uniform float line; // brightness of the outline
// one texel: the mean of its samples, nothing when the body covers less than half of it; near = the depth in front
vec4 cell(Image model,ivec2 at,out float near){
 near=1.0;
 if(at.x<0||at.y<0||at.x>=int(tile.z)||at.y>=int(tile.w))return vec4(0.0);
 int n=int(from.w);float hit=0.0;vec4 sum=vec4(0.0);
 for(int y=0;y<n;y++)for(int x=0;x<n;x++){
  ivec2 p=ivec2(tile.xy)+at*n+ivec2(x,y);
  vec4 c=texelFetch(model,p,0);
  if(c.a>0.02){hit+=1.0;sum+=c;near=min(near,texelFetch(modelDepth,p,0).r);}
 }
 return hit*2.0>=float(n*n)?vec4(sum.rgb/sum.a,sum.a/hit):vec4(0.0);
}
vec4 effect(vec4 unused,Image model,vec2 uv,vec2 screen){
 ivec2 at=ivec2(floor((gl_FragCoord.xy-from.xy)/from.z));
 float near,shade=1.0;
 vec4 c=cell(model,at,near);
 if(c.a==0.0){
  shade=line;
  c=cell(model,at-ivec2(0,1),near);
  if(c.a==0.0)c=cell(model,at-ivec2(1,0),near);
  if(c.a==0.0)c=cell(model,at+ivec2(1,0),near);
  if(c.a==0.0)c=cell(model,at+ivec2(0,1),near);
  if(c.a==0.0)discard;
 }
 gl_FragDepth=near;
 return vec4(floor(c.rgb*31.0+0.5)/31.0*shade,c.a);
}
]]
function M.release()
 if colour then colour:release();colour=nil end
 if depth then depth:release();depth=nil end
end
local function targets()
 shader=shader or love.graphics.newShader(COMPOSITE)
 if colour then return end
 local ok,canvas=PixelCanvas.new(M.SHEET,M.SHEET);assert(ok,canvas)
 colour=canvas;colour:setFilter('nearest','nearest')
 depth=assert(R.newDepth(M.SHEET,M.SHEET),'no readable model depth')
end
-- The tile of one body: `area` = the part of the screen it can touch, x and y = its middle on the screen (the texels keep
-- to it, so they do not run over the body when the camera moves), `unit` = screen pixels per world unit there.
function M.tile(area,x,y,unit)
 local left,top,wide,high=area[1],area[2],area[3],area[4]
 local step=math.max(1,unit*M.UNIT)
 local n=step>=2 and 2 or 1
 step=math.max(step,(math.max(wide,high)+1)*n/(M.SHEET-4*n)) -- a very large body still fits on the sheet
 local x0,y0=x-math.ceil((x-left)/step+1)*step,y-math.ceil((y-top)/step+1)*step
 return {x=x0,y=y0,step=step,n=n,cols=math.ceil((left+wide-x0)/step)+1,rows=math.ceil((top+high-y0)/step)+1,
  line=1-(1-M.LINE)*math.min(1,math.max(.45,unit*M.UNIT))} -- far away one pixel is more than a texel: a lighter line
end
-- tiles: from M.tile, with `s`; open(): the shader of the bodies; body(s,view): one body, view = clip scale x, y and shift x, y.
function M.draw(tiles,open,body)
 targets()
 local g,size=love.graphics,M.SHEET
 local w,h=R.size()
 local i=1
 while i<=#tiles do
  local x,y,high,last=0,0,0,i-1
  for k=i,#tiles do
   local t=tiles[k];local tw,th=t.cols*t.n,t.rows*t.n
   if x+tw>size then x,y,high=0,y+high,0 end
   if y+th>size then break end
   t.at={x,y};x,high,last=x+tw,math.max(high,th),k
  end
  assert(last>=i,'a body larger than the sheet')
  g.push('all')
  g.setCanvas({colour,depthstencil=depth});g.setScissor();g.clear(0,0,0,0,true,true)
  g.setBlendMode('alpha','alphamultiply');g.setDepthMode('lequal',true)
  open()
  for k=i,last do
   local t=tiles[k];local zoom=t.n/t.step
   g.setScissor(t.at[1],t.at[2],t.cols*t.n,t.rows*t.n)
   body(t.s,{w*zoom/size,h*zoom/size,2*(t.at[1]+(w/2-t.x)*zoom)/size-1,2*(t.at[2]+(h/2-t.y)*zoom)/size-1})
  end
  g.pop()
  g.push('all')
  g.origin();g.setScissor();g.setShader(shader);g.setMeshCullMode('none');g.setDepthMode('lequal',true)
  g.setBlendMode('alpha','alphamultiply');g.setColor(1,1,1,1)
  shader:send('modelDepth',depth)
  for k=i,last do
   local t=tiles[k]
   shader:send('from',{t.x,t.y,t.step,t.n});shader:send('tile',{t.at[1],t.at[2],t.cols,t.rows});shader:send('line',t.line)
   g.draw(colour,t.x,t.y,0,t.cols*t.step/size,t.rows*t.step/size)
  end
  g.pop()
  i=last+1
 end
end
return M
