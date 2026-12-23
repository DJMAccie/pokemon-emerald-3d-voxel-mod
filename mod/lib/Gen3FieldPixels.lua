-- The pixel look of the 3D Pokemon, in the world and in battle: each body is drawn small on a shared sheet, its texels a little
-- finer than those of the sprites next to it so eyes and beaks stay sharp, and laid over the scene in the few colours of its own
-- sprite (BodyPalette), with a dark line round it and where one part of the body stands before another. Every texel keeps its depth.
local V=...
local R,PixelCanvas,Tries=V.require('Voxel3D'),V.require('PixelCanvas'),V.require('Tries')
local M={
 UNIT=1/3,   -- world units per texel (sheet_worker.lua: the sprites have two pixels per unit)
 LINE=.3,    -- brightness of the line round a body, as in the sprites
 OWN=.3,     -- how much of the light and colour of the model a texel keeps
 FOLD=5,     -- texels: a part of the body that lies this much deeper than its neighbour gets a dark edge
 SHEET=1024,
}
-- snap(c): c as light as in the sprite (gain), then the colour of the sprite that comes closest, or c itself in 32 steps. The kind of colour counts more than light.
M.SNAP=[[
uniform vec4 shades[15];
uniform float many;
uniform float gain;
uniform float own;       // how much a texel keeps of the light and colour of the model
vec3 snap(vec3 c){
 c=min(c*gain,vec3(1.0));
 if(many<0.5)return floor(c*31.0+0.5)/31.0;
 float least=1e9;vec3 best=c;
 for(int i=0;i<15;i++){
  if(float(i)>=many)break;
  vec3 d=c-shades[i].rgb;
  float y=dot(d,vec3(.299,.587,.114));
  vec2 k=(d.br-y)*vec2(.564,.713);
  float far=y*y*.55+dot(k,k)*2.2+shades[i].a;
  if(far<least){least=far;best=shades[i].rgb;}
 }
 return mix(best,c,own);
}
]]
-- Three steps for each body: its samples (colour, more, depth), its texels (cells, cellDepth: each is worked out once,
-- however large it is on the screen), its blocks on the screen.
local colour,more,depth,cells,cellDepth,shader,blocks
local TEXELS=[[
#pragma language glsl3
uniform Image modelDepth;
uniform Image extra;   // brightness of the shadow on the body, haze, 1 = edge of the water
uniform float bare;    // 1 = nothing is written there
uniform float samples; // per texel, along one side
uniform vec4 tile;     // where it starts on the sheets, size in texels
uniform float line;    // brightness of the outline
uniform vec3 lens;     // depth -> distance; how much deeper is a fold
uniform vec3 tint;
uniform vec3 fogColor;
]]..M.SNAP..[[
// one texel: the mean of its samples, nothing when the body covers less than half of it; near = the depth in front
vec4 cell(Image model,ivec2 at,out float near,out vec4 rest){
 near=1.0;rest=vec4(1.0,0.0,0.0,1.0);
 if(at.x<0||at.y<0||at.x>=int(tile.z)||at.y>=int(tile.w))return vec4(0.0);
 int n=int(samples);float hit=0.0;vec4 sum=vec4(0.0),other=vec4(0.0);
 for(int y=0;y<n;y++)for(int x=0;x<n;x++){
  ivec2 p=ivec2(tile.xy)+at*n+ivec2(x,y);
  vec4 c=texelFetch(model,p,0);
  if(c.a>0.02){hit+=1.0;sum+=c;near=min(near,texelFetch(modelDepth,p,0).r);if(bare<0.5)other+=texelFetch(extra,p,0);}
 }
 if(hit*2.0<float(n*n))return vec4(0.0);
 if(bare<0.5)rest=other/hit;
 return vec4(sum.rgb/sum.a,sum.a/hit);
}
float distance1(float d){return lens.y/(d*2.0-1.0-lens.x);}
vec4 effect(vec4 unused,Image model,vec2 uv,vec2 screen){
 ivec2 at=ivec2(gl_FragCoord.xy)-ivec2(tile.xy);
 ivec2 side[4]=ivec2[4](ivec2(0,-1),ivec2(-1,0),ivec2(1,0),ivec2(0,1));
 float near,other;vec4 rest,spare;
 vec4 c=cell(model,at,near,rest);
 vec3 paint;
 if(c.a==0.0){
  for(int i=0;i<4&&c.a==0.0;i++)c=cell(model,at+side[i],near,rest);
  if(c.a==0.0)discard;
  paint=snap(c.rgb)*line;
 }else{
  float here=distance1(near),fold=0.0;
  for(int i=0;i<4;i++){if(cell(model,at+side[i],other,spare).a>0.0&&here-distance1(other)>lens.z)fold=1.0;}
  paint=snap(c.rgb*(1.0-.45*fold));
 }
 gl_FragDepth=near;
 if(rest.b>0.5)paint=vec3(.87,.95,1.0);
 return vec4(mix(paint*rest.r*tint,fogColor,rest.g),c.a);
}
]]
local BLOCKS=[[
#pragma language glsl3
uniform Image cellDepth;
uniform vec3 from;     // where the tile starts on the screen, screen pixels per texel
uniform vec4 tile;
vec4 effect(vec4 unused,Image cells,vec2 uv,vec2 screen){
 ivec2 at=ivec2(floor((gl_FragCoord.xy-from.xy)/from.z));
 if(at.x<0||at.y<0||at.x>=int(tile.z)||at.y>=int(tile.w))discard;
 at+=ivec2(tile.xy);
 vec4 c=texelFetch(cells,at,0);
 if(c.a==0.0)discard;
 gl_FragDepth=texelFetch(cellDepth,at,0).r;
 return c;
}
]]
function M.works()return Tries.may('pixel look')and R.depthReadable()end
function M.release()
 for _,c in pairs{colour,more,depth,cells,cellDepth}do c:release()end
 colour,more,depth,cells,cellDepth=nil,nil,nil,nil,nil
end
-- The colours of a body for `snap`; palette and gain: from BodyPalette, nil = its own colours, its own light.
function M.colours(to,palette,gain)
 to:send('gain',gain or 1)
 to:send('many',palette and #palette or 0);to:send('own',M.OWN)
 if palette then to:send('shades',unpack(palette))end
end
local function canvas()
 local ok,c=PixelCanvas.new(M.SHEET,M.SHEET);assert(ok,c)
 c:setFilter('nearest','nearest');return c
end
local function targets()
 local make=V.require('NewShader').make
 shader,blocks=shader or make(TEXELS),blocks or make(BLOCKS)
 if cellDepth then return end
 M.release()
 colour,more,cells=canvas(),canvas(),canvas()
 depth=assert(R.newDepth(M.SHEET,M.SHEET),'no readable model depth')
 cellDepth=assert(R.newDepth(M.SHEET,M.SHEET),'no readable model depth')
end
-- The part {left,top,wide,high} of the picture (w by h) that a ball round x,y,z can touch, nil = none of it.
function M.area(x,y,z,r,w,h)
 local m=R.vp
 local far=m[13]*x+m[14]*y+m[15]*z+m[16]
 if far<-r then return end
 if far<2*r then return {0,0,w,h}end
 local function span(i,size)
  local c=(m[i]*x+m[i+1]*y+m[i+2]*z+m[i+3])/far
  local e=r*(math.sqrt(m[i]^2+m[i+1]^2+m[i+2]^2)+math.abs(c))/(far-r)
  local from,to=math.max(0,math.floor((c-e+1)/2*size)),math.min(size,math.ceil((c+e+1)/2*size))
  return from,to-from
 end
 local left,wide=span(1,w)
 local top,high=span(5,h)
 return wide>0 and high>0 and{left,top,wide,high}or nil
end
-- Where a point is on the screen and the screen pixels per world unit there.
local function middle(x,y,z,w,h)
 local m=R.vp
 local far=m[13]*x+m[14]*y+m[15]*z+m[16]
 if far<8 then return w/2,h/2,h/64 end -- the lens is in the body
 return ((m[1]*x+m[2]*y+m[3]*z+m[4])/far+1)/2*w,((m[5]*x+m[6]*y+m[7]*z+m[8])/far+1)/2*h,
  math.sqrt(m[1]^2+m[2]^2+m[3]^2)*w/2/far
end
-- The tile of a body in a ball of radius r round x,y,z; nil = not on the screen.
function M.place(x,y,z,r,fine)
 local w,h=R.size()
 local area=M.area(x,y,z,r,w,h);if not area then return end
 local cx,cy,unit=middle(x,y,z,w,h)
 return M.tile(area,cx,cy,unit,fine),cy/h,unit/h
end
-- The tile of one body: `area` = the part of the screen it can touch, x and y = its middle on the screen (the texels keep
-- to it, so they do not run over the body when the camera moves), `unit` = screen pixels per world unit there.
-- fine: world units per texel, nil = as in the world
function M.tile(area,x,y,unit,fine)
 local left,top,wide,high=area[1],area[2],area[3],area[4]
 fine=fine or M.UNIT
 local step=math.max(1,unit*fine)
 local n=step>=2 and 2 or 1
 step=math.max(step,(math.max(wide,high)+1)*n/(M.SHEET-4*n)) -- a very large body still fits on the sheet
 local x0,y0=x-math.ceil((x-left)/step+1)*step,y-math.ceil((y-top)/step+1)*step
 return {x=x0,y=y0,step=step,n=n,cols=math.ceil((left+wide-x0)/step)+1,rows=math.ceil((top+high-y0)/step)+1,
  fold=M.FOLD*step/unit,line=1-(1-M.LINE)*math.min(1,math.max(.45,unit*fine))} -- far away one pixel is more than a texel: a lighter line
end
-- tiles: from M.tile, with `s` and `palette`; open(): the shader of the bodies; body(s,view): one body, view = clip scale x, y
-- and shift x, y. look: tint, fogColor, bare = the bodies write their colour only.
function M.draw(tiles,open,body,look)
 targets()
 local g,size,m=love.graphics,M.SHEET,R.vp
 local a=(m[9]*m[13]+m[10]*m[14]+m[11]*m[15])/(m[13]^2+m[14]^2+m[15]^2) -- depth = a + b/distance
 local b=m[12]-a*m[16]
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
  g.setCanvas(look.bare and{colour,depthstencil=depth}or{colour,more,depthstencil=depth});g.setScissor();g.clear(0,0,0,0,true,true)
  g.setBlendMode('alpha','alphamultiply');g.setDepthMode('lequal',true)
  open()
  for k=i,last do
   local t=tiles[k];local zoom=t.n/t.step
   g.setScissor(t.at[1],t.at[2],t.cols*t.n,t.rows*t.n)
   body(t.s,{w*zoom/size,h*zoom/size,2*(t.at[1]+(w/2-t.x)*zoom)/size-1,2*(t.at[2]+(h/2-t.y)*zoom)/size-1})
  end
  g.setCanvas{cells,depthstencil=cellDepth};g.setScissor();g.clear(0,0,0,0,true,true)
  g.origin();g.setShader(shader);g.setMeshCullMode('none');g.setDepthMode('always',true)
  g.setBlendMode('replace','premultiplied');g.setColor(1,1,1,1)
  shader:send('modelDepth',depth);shader:send('extra',more);shader:send('bare',look.bare and 1 or 0)
  shader:send('tint',look.tint);shader:send('fogColor',look.fogColor or{0,0,0})
  for k=i,last do
   local t=tiles[k]
   t.box={t.at[1],t.at[2],t.cols,t.rows}
   shader:send('samples',t.n);shader:send('tile',t.box);shader:send('line',t.line)
   shader:send('lens',{a,b,t.fold});M.colours(shader,t.palette,t.gain)
   g.draw(colour,t.at[1],t.at[2],0,t.cols/size,t.rows/size)
  end
  g.pop()
  g.push('all')
  g.origin();g.setScissor();g.setShader(blocks);g.setMeshCullMode('none');g.setDepthMode('lequal',true)
  g.setBlendMode('alpha','alphamultiply');g.setColor(1,1,1,1)
  blocks:send('cellDepth',cellDepth)
  for k=i,last do
   local t=tiles[k]
   blocks:send('from',{t.x,t.y,t.step});blocks:send('tile',t.box)
   g.draw(cells,t.x,t.y,0,t.cols*t.step/size,t.rows*t.step/size)
  end
  g.pop()
  i=last+1
 end
end
-- Bodies of the large renderer (models/lib/model_api.lua): battles and legends. list: {instance, model = its matrix, fine,
-- palette, gain, draw(camera matrix)}; sets top and bottom = where they stand in the picture, 0..1. Answers false when it does not work here: then draw them without this look.
function M.bodies(list,tint)
 if not M.works()then return false end
 local tiles={}
 for _,s in ipairs(list)do
  local b,m=s.instance:bounds(),s.model
  local k=math.sqrt(m[1]^2+m[5]^2+m[9]^2)
  local r=b.radius*k*1.15+1 -- smoke and flames round the body
  if r>1.05 then
   local t,y,unit=M.place(m[1]*b.cx+m[2]*b.cy+m[3]*b.cz+m[4],m[5]*b.cx+m[6]*b.cy+m[7]*b.cz+m[8],
    m[9]*b.cx+m[10]*b.cy+m[11]*b.cz+m[12],r,s.fine)
   if t then
    local half=(b.maxY-b.minY)/2*k*unit
    s.top,s.bottom=y-half,y+half
    t.s,t.palette,t.gain=s,s.palette,s.gain;tiles[#tiles+1]=t
   end
  end
 end
 if #tiles==0 then return true end
 local v=R.vp
 love.graphics.push('all')
 local ok,why=pcall(M.draw,tiles,function()end,function(s,to)
  local m={unpack(v)}
  for i=1,4 do m[i]=v[i]*to[1]+v[12+i]*to[3];m[4+i]=v[4+i]*to[2]+v[12+i]*to[4]end
  s.draw(m)
 end,{tint=tint,bare=true})
 love.graphics.pop()
 if not ok then Tries.failed('pixel look',why)end
 return ok
end
return M
