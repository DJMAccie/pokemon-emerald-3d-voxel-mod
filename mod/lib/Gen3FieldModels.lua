-- The Pokemon of the overworld as moving 3D models. Every species has one set of key poses on the graphics card
-- (field_model_worker.lua makes it); an actor only says which two poses to mix, so a body costs one draw call.
-- An actor without a model that is ready keeps its sprite.
local V=...
local R,Shadow,Mat=V.require('Voxel3D'),V.require('ShadowMap'),V.require('Mat4')
local Pixels,Palette,Tries=V.require('Gen3FieldPixels'),V.require('BodyPalette'),V.require('Tries')
local M={LIMIT=150*1024*1024,bytes=0,list={}}
local FOLDER='mods/emerald_3d_voxel_mod/lib/'
local FORMAT={{'VertexPosition','float',2},{'VertexTexCoord','float',2},{'VertexColor','byte',4}}
local YAW={down=0,left=-math.pi/2,up=math.pi,right=math.pi/2}
local TALL=44 -- see M.fly
local LARGE=24 -- a body this high or wide can hide the player
local SHARED=[[
#pragma language glsl3
varying vec3 vWorld;
varying vec3 vNormal;
varying vec3 vSun;
varying vec2 vFirst;
varying vec2 vSecond;
varying float vFog;
flat varying vec4 fRect;
flat varying vec4 fOther;
flat varying vec4 fPrim;
flat varying vec4 fEnv;
flat varying vec4 fLook; // wrap of both textures, mode, how much of the second
flat varying float fLit;
uniform vec4 place;      // units of the world per unit of the model, height under which nothing shows, height of the water
]]
local VERTEX=SHARED..[[
uniform Image pose;
uniform mat4 body;
uniform mat4 camera;
uniform vec4 sheet;      // clip scale and shift: a body on its tile (Gen3FieldPixels), 1 1 0 0 on the screen
uniform mat4 sunVP;
uniform vec4 beat;       // two rows of the pose image, how much of the second, seconds
uniform vec3 right;
uniform vec3 up;
uniform vec2 mirror;     // 1 = upside down in the water, twice the height of its surface
uniform vec3 eye;
uniform vec4 fogBounds;
uniform vec3 fogOrigin;
uniform vec4 fogInfo;
uniform float openAir;
vec3 direction(float code){
 float a=floor(code/4096.0);
 vec2 e=vec2(a,code-a*4096.0)/4095.0*2.0-1.0;
 vec3 n=vec3(e,1.0-abs(e.x)-abs(e.y));
 if(n.z<0.0)n.xy=(1.0-abs(n.yx))*vec2(n.x<0.0?-1.0:1.0,n.y<0.0?-1.0:1.0);
 return n;
}
float haze(vec3 w){ // as Voxel3D
 if(fogInfo.x<=0.0)return 0.0;
 float d=fogInfo.w>0.5?length(w.xz-fogOrigin.xz):length(w-eye);
 if(fogInfo.w>1.5){
  vec2 side=mix(fogOrigin.xz-fogBounds.xy,fogBounds.zw-fogOrigin.xz,step(fogOrigin.xz,w.xz));
  vec2 run=abs(w.xz-fogOrigin.xz)/max(side,vec2(1.0));
  d=max(run.x,run.y);
 }
 float f=(1.0-exp(-fogInfo.x*max(0.0,d-fogInfo.y)))*exp(-max(w.y,0.0)*fogInfo.z);
 if(openAir>0.5){float far=length(w.xz-eye.xz);f=mix(f,1.0,.24*smoothstep(90.,380.,far)+.30*smoothstep(320.,820.,far));}
 return f;
}
vec4 position(mat4 unused,vec4 v){
 int at=int(v.x+0.5),part=int(v.y+0.5),a=int(beat.x+0.5),b=int(beat.y+0.5);
 int near=beat.z<0.5?a:b;
 fLook=texelFetch(pose,ivec2(part+5,near),0);
 if(fLook.z<-0.5)return vec4(2.0,2.0,2.0,1.0);
 fRect=texelFetch(pose,ivec2(part,near),0);
 fPrim=texelFetch(pose,ivec2(part+1,near),0);
 fEnv=texelFetch(pose,ivec2(part+2,near),0);
 fOther=texelFetch(pose,ivec2(part+3,near),0);
 vec4 scroll=texelFetch(pose,ivec2(part+4,near),0)*beat.w;
 vec4 size=texelFetch(pose,ivec2(part+6,near),0);
 vec4 last=texelFetch(pose,ivec2(part+7,near),0);
 vec4 p=texelFetch(pose,ivec2(at,a),0),q=texelFetch(pose,ivec2(at,b),0);
 bool card=fLook.z>0.5&&fLook.z<2.5;
 vec2 uv=VertexTexCoord.xy;
 vec3 w;
 float bias=0.0;
 vNormal=vec3(0.0,1.0,0.0);fLit=0.0;
 if(card){
  vec3 c=fLook.z<1.5?(near==a?p.xyz:q.xyz):mix(p.xyz,q.xyz,beat.z);
  w=(body*vec4(c,1.0)).xyz+(right*(uv.x*last.x+last.y)+up*(uv.y*last.z+last.w))*place.x;
 }else{
  w=(body*vec4(mix(p.xyz,q.xyz,beat.z),1.0)).xyz;
  vNormal=normalize(mat3(body)*mix(direction(p.w),direction(q.w),beat.z));
  fLit=last.x;bias=last.z;
  if(last.y>0.5)uv=vec2(dot(vNormal,right),dot(vNormal,up))*0.5+0.5;
 }
 vFirst=uv*size.xy+scroll.xy;vSecond=uv*size.zw+scroll.zw;
 vWorld=w;
 vSun=(sunVP*vec4(w,1.0)).xyz;
 if(mirror.x>0.5)w.y=mirror.y-w.y;
 vFog=haze(w);
 vec4 clip=camera*vec4(w,1.0);
 clip.z-=bias*clip.w;
 clip.xy=clip.xy*sheet.xy+clip.w*sheet.zw;
 return clip;
}
]]
local PIXEL=SHARED..[[
uniform Image MainTex;
uniform float split;     // 1 = Gen3FieldPixels makes the colour: shadow and haze go to the second canvas
uniform Image sunMap;
uniform vec4 sun;        // bias, darkness, texel; darkness 0 = no shadow
uniform vec3 tint;
uniform vec3 fogColor;
uniform float caster;    // 1 = write the depth from the sun
int fold(int i,int n,int how){
 if(how==0)return clamp(i,0,n-1);
 if(how==3)i=clamp(i,0,2*n-1);
 int m=how==1?n:2*n;
 i=i-m*int(floor(float(i)/float(m)));
 return i<n?i:2*n-1-i;
}
vec4 take(Image paint,vec4 r,vec2 uv,float how){
 ivec2 p=ivec2(floor(uv*r.zw)),n=ivec2(r.zw);
 int h=int(how+0.5);
 vec4 c=texelFetch(paint,ivec2(r.xy)+ivec2(fold(p.x,n.x,h%4),fold(p.y,n.y,(h/4)%4)),0);
 if(h>=16)c.a=c.r;
 return c;
}
vec4 smooth4(Image paint,vec4 r,vec2 uv,float how){
 vec2 t=uv*r.zw-.5,f=fract(t),one=1.0/r.zw;
 uv=(floor(t)+.5)*one;
 return mix(mix(take(paint,r,uv,how),take(paint,r,uv+vec2(one.x,0.0),how),f.x),
  mix(take(paint,r,uv+vec2(0.0,one.y),how),take(paint,r,uv+one,how),f.x),f.y);
}
float lightness(vec3 p){
 if(sun.y<=0.0||p.x<0.0||p.y<0.0||p.x>1.0||p.y>1.0||p.z>1.0)return 1.0;
 vec2 o[4]=vec2[4](vec2(-1.5,-.5),vec2(.5,-1.5),vec2(1.5,.5),vec2(-.5,1.5));
 float lit=0.0;
 for(int i=0;i<4;i++){vec4 c=Texel(sunMap,p.xy+o[i]*sun.zw);lit+=p.z-sun.x<=c.r+c.g/255.0?1.0:0.0;}
 return 1.0-sun.y*(1.0-lit*.25);
}
]]..Pixels.SNAP..[[
void effect(){
 vec4 colour=VaryingColor;
 if(vWorld.y<place.y)discard;
 bool card=fLook.z>0.5&&fLook.z<2.5; // a flame or a cloud
 vec4 a=card?smooth4(MainTex,fRect,vFirst,fLook.x):take(MainTex,fRect,vFirst,fLook.x),c;
 if(card){
  c=vec4(mix(fEnv.rgb,fPrim.rgb,a.r)*colour.rgb,(fLook.z<1.5?a.r:a.a)*fPrim.a*colour.a);
  if(c.a<(fLook.z<1.5?0.75:0.4))discard;
  c.a=1.0;
 }else{
  vec4 b=fLook.w<0.0?a:take(MainTex,fOther,vSecond,fLook.y);
  if(fLook.z>2.5){
   vec3 m=clamp((b.rgb-fPrim.rgb)*fEnv.a+a.rgb,0.0,1.0);
   c=vec4(mix(fEnv.rgb,fPrim.rgb,m),mix(a.a,b.a,fEnv.a)*fPrim.a);
  }else{
   c=vec4(mix(a.rgb,b.rgb,max(fLook.w,0.0)),a.a)*colour*fPrim;
   c.rgb+=fEnv.rgb;
  }
  if(c.a<0.01)discard;
 }
 if(caster>0.5){
  if(c.a<0.5)discard;
  float d=clamp(vSun.z,0.0,1.0)*255.0;
  love_Canvases[0]=vec4(floor(d)/255.0,fract(d),1.0,1.0);
  return;
 }
 float dark=1.0;
 if(fLit>0.5){
  vec3 n=normalize(vNormal);
  c.rgb*=clamp(.86+n.x*.10+n.y*.26+n.z*.12,.45,1.08);
  dark=.35+.65*lightness(vSun);
 }
 float edge=abs(vWorld.y-place.z)<0.45?1.0:0.0;
 if(split>0.5){love_Canvases[0]=c;love_Canvases[1]=vec4(dark,vFog,edge,1.0);return;}
 c.rgb=edge>0.5?vec3(.87,.95,1.0):snap(c.rgb)*dark;
 love_Canvases[0]=vec4(mix(c.rgb*tint,fogColor,vFog),c.a);
}
]]
local shader,thread,depth
local sets={}               -- name -> {pose,mesh,...} | 'busy' | time to ask again
local states=setmetatable({},{__mode='k'}) -- what an actor remembers between two frames
local clock,delta,frame,waiting=0,0,0,0 -- waiting: models the thread still has to make
local function channel(name)return love.thread.getChannel('e3d_field_'..name)end
local function drop(name)
 local s=sets[name];sets[name]=nil
 if type(s)=='table'then M.bytes=M.bytes-s.bytes;s.pose:release();s.paint:release();s.mesh:release()end
end
function M.release()
 for name,s in pairs(sets)do if type(s)=='table'then drop(name)end end
 M.list={}
 if depth then depth:release();depth=nil end
 Pixels.release()
end
local closes
local function start()
 if thread then
  if thread:isRunning()then return true end
  Tries.failed('field models',thread:getError());thread,waiting=nil,0
  for name,s in pairs(sets)do if s=='busy'then sets[name]=nil end end
 end
 if not Tries.may('field models')then return false end
 thread=love.thread.newThread(FOLDER..'field_model_worker.lua')
 channel('jobs'):clear();channel('made'):clear();thread:start()
 -- a thread that still runs keeps the game from closing well
 if not closes then
  closes=true
  require('src.core.SessionLifecycle').registerProcessShutdown(function()
   if thread then channel('jobs'):clear();channel('jobs'):push(false);thread:wait()end
  end)
 end
 return true
end
-- Where the models of #1-251 are: the storage of this mod in the save game (src/mods/Storage.lua).
local function storage()
 local mod=V.mod
 local ok,at=pcall(function()return mod.storage:context(mod.game)end)
 return ok and type(at)=='table'and('mod_storage/%s/%s/emerald_3d_voxel_mod'):format(at.gameVersion,at.playthroughId)or''
end
local function ask(def,first)
 local s=sets[def.name]
 if type(s)=='table'then s.used=frame;return s end
 if s=='busy'or s and clock<s or not start()then return end
 sets[def.name]='busy';waiting=waiting+1
 local job={name=def.name,nat=def.nat,variant=def.variant,clip=def.clip,dive=def.dive,base=storage(),
  shiny=def.variant=='shiny'and def.nat>251 and require('mods.emerald_3d_voxel_mod.models.lib.shiny').fromRom(def.nat)or nil}
 channel('jobs'):performAtomic(function(jobs)
  local rest={}
  if first then for i=1,jobs:getCount()do rest[i]=jobs:pop()end end
  jobs:push(job);for _,j in ipairs(rest)do jobs:push(j)end
 end)
end
-- One new model per frame at most, and room for it.
local function receive()
 local d=thread and channel('made'):pop();if not d then return end
 waiting=waiting-1
 if d.why then
  sets[d.name]=clock+15
  if not d.why:find('no model',1,true)then print('[field models] '..d.name..': '..d.why)end
  return
 end
 local g=love.graphics
 d.poses=d.pose;d.pose=g.newImage(d.poses,{linear=true});d.poses:release();d.poses=nil
 d.pose:setFilter('nearest','nearest')
 local paint=d.paint;d.paint=g.newImage(paint);d.paint:setFilter('nearest','nearest');paint:release()
 local mesh=g.newMesh(FORMAT,d.vertices,'triangles','dynamic') -- a static one makes the driver wait a frame
 mesh:setVertices(d.mesh);mesh:setVertexMap(d.index,'uint16');mesh:setTexture(d.paint)
 d.mesh:release();d.index:release();d.mesh,d.index=mesh,nil
 d.used=frame;sets[d.name]=d;M.bytes=M.bytes+d.bytes
 while M.bytes>M.LIMIT do
  local old,name=frame,nil
  for n,s in pairs(sets)do if type(s)=='table'and s.used<old then old,name=s.used,n end end
  if not name then break end
  drop(name)
 end
end
-- A new frame: the scene calls `take` for every actor next.
function M.begin(outdoors)
 local now=love.timer.getTime()
 delta=math.min(.1,math.max(0,now-clock));clock=now;frame=frame+1
 M.list={};M.outdoors=outdoors
 local e=V.mod and V.mod.exports
 M.on=Tries.may('field models')and e and e.fieldModel and e.models and (not e.modelsEnabled or e.modelsEnabled())and R.depthReadable~=nil
 if M.on then
  if not shader then
   local ok,s=pcall(V.require("NewShader").make,PIXEL,VERTEX)
   if not ok then Tries.failed('field models',s);M.on=false;return end
   shader=s
  end
  local ok,why=pcall(receive);if not ok then print('[field models] '..tostring(why))end
  local one=waiting==0 and e.sheets and table.remove(e.sheets.soon,1)
  local def=one and e.sheets.model(unpack(one,1,3))
  if def then ask(def)end
 end
end
-- Make this model before all others: its actor comes soon (Gen3SurfMount, Gen3FlyOver).
function M.warm(def)if M.on and def then ask(def,true)end end
-- Is this actor a model now? While the scene collects: the set of its species.
function M.has(gid,who,draw)
 if draw==M.collect then
  local def=M.on and who and not who.legendDex and V.mod.exports.fieldModel(gid)
  local set=def and ask(def)
  return set and set.name and def or nil
 end
 local s=who and states[who]
 return s and s.frame==frame and s.gid==gid and(draw==Shadow.draw and s.cast or draw~=Shadow.draw and s.drawn)or nil
end
function M.collect()end -- only the name of a pass, as Shadow.draw and R.draw are
-- Which two key poses this body is between; answers the height of the seat on its back (Gen3FieldBake, saddle).
local function beat(s,set,turn)
 local at=((turn or(clock+s.off)/set.time)%1)*set.rows
 local a=math.floor(at);local b=(a+1)%set.rows;a=a%set.rows
 s.beat={a,b,at%1,clock%64}
 local tops=set.seat.tops
 return tops[a+1]+(tops[b+1]-tops[a+1])*(at%1)
end
-- A bird with real wing beats (Gen3FieldBake, loop): beats, and now and then it glides on its open wings, its
-- first pose. `rate`: beats faster or slower; `rest`: it may glide, `hold` seconds at a time (nil = as long as it may).
M.BANK=-.9
M.BEATS,M.GLIDE=4,1.8 -- under the player: this many beats, then so long
local function wings(s,set,rate,rest,hold)
 local many=hold and M.BEATS or 1
 local w=s.wings or{at=love.math.random(),go=1,left=many};s.wings=w
 if w.hold then
  w.hold=w.hold+delta
  if rest and w.hold<(hold or math.huge)then return w.at+.035*math.sin(w.hold*2*math.pi/M.GLIDE)end -- the wings give a little
  w.hold,w.go,w.left=nil,0,many
 end
 w.go=math.min(1,w.go+delta/.2)
 local step=delta*rate/set.time*w.go
 if rest then
  local still=math.ceil(w.at+1e-6)-w.at -- until the wings are out
  if w.left<=1 then step=step*math.max(.2,math.min(1,still/.35))end
  if step>=still then w.left=w.left-1;if w.left<=0 then w.at,w.hold=w.at+still,0;return w.at end end
 else w.left=many end
 w.at=w.at+step
 return w.at
end
-- A body can be longer or wider than its tile. Next to a wall or furniture it moves to the free side, so that a head
-- or a tail is not in it: x and z of that step, for a body that reaches hx and hz from its middle. Between two walls
-- the face goes first: it steps back from what it looks at (the Vigoroth at the TV in May's house).
local function room(s,x,z,hx,hz)
 local cx,cz=math.floor(x/16),math.floor(z/16)
 local def=require('src.core.game3.map').currentDef();local map=def and def.midLayout
 local at=('%s:%d:%d'):format(def and def.id or'',cx,cz)
 if s.at~=at then
  s.at=at
  local function solid(i,j)
   if not (map and map.collAt and i>=0 and j>=0 and i<map.width and j<map.height)then return 0 end
   local ok,c=pcall(map.collAt,map,i,j);return ok and c and c~=0 and 1 or 0
  end
  s.free={solid(cx-1,cz),solid(cx+1,cz),solid(cx,cz-1),solid(cx,cz+1)}
 end
 local function away(a,b,look,over)
  if a+b==2 then if over==0 or math.abs(look)<.7 then return 0 end;return look>0 and -over-3 or over+3 end
  return (a-b)*over
 end
 local f=s.free
 return away(f[1],f[2],math.sin(s.turn),math.max(0,math.min(8,hx-8))),away(f[3],f[4],math.cos(s.turn),math.max(0,math.min(8,hz-8)))
end
-- x, floor, z: the middle of the tile; lift: how far the engine raises the actor; size: 1 = as large as the species is.
function M.add(def,gid,who,x,floor,z,lift,facing,size)
 local set,k=sets[def.name],def.scale*(size or 1)
 local s=states[who]
 local want=who.heading or YAW[facing]or 0
 if not s then s={turn=want,walk=0,off=love.math.random()*64,tx=x,tz=z};states[who]=s end
 local dx,dz=x-s.tx,z-s.tz
 local step=math.sqrt(dx*dx+dz*dz)
 if step>24 then s.turn,step,s.px=want,0,nil end -- another place: no turn, no step
 s.tx,s.tz=x,z
 s.walk=(step<.01 and math.floor(s.walk+.5)or s.walk+step/16)%2
 local old=s.turn
 s.turn=s.turn+((want-s.turn+math.pi)%(2*math.pi)-math.pi)*(1-math.exp(-delta/.05))
 local box=set.box
 local swims,flies=def.sunk,def.raise or def.dive
 local hop,lean=0,0
 if not (swims or flies)then local a=math.sin(math.pi*s.walk);hop,lean=math.abs(a)*.8,a*.07 end
 if who.heading then -- a bird in the sky leans into its turn
  local want=delta>0 and math.max(-.5,math.min(.5,(s.turn-old)/delta*M.BANK))or 0
  s.bank=(s.bank or 0)+(want-(s.bank or 0))*(1-math.exp(-delta/.5));lean=s.bank
 end
 local high,wide=(box.maxY-box.minY)*k,(box.maxX-box.minX)*k
 local float=def.hovers and not flies and wide>2*high and 5 or 0 -- a gull with its wings out does not lie on its belly
 -- Who floats or flies moves up and down in its clip: the lowest pose touches the ground or stays above the water,
 -- and a swimmer never comes out of the water.
 local deep=swims and math.max(2,high*swims)
 local feet=swims and math.max(set.mean,set.top-(deep-1)/k)or def.hovers and set.low or set.rest
 local rise=lift+hop+float-(deep or 0)+(def.raise or 0)
 -- who carries the player has its seat above the middle of the tile, not the middle of its body
 local seat=who.carries and set.seat
 if not (swims or flies or who.carries)then
  local long=(box.maxZ-box.minZ)*k
  local side=math.abs(math.sin(s.turn))>.7
  local px,pz=room(s,x,z,(side and long or wide)/2,(side and wide or long)/2)
  local ease=s.px and 1-math.exp(-delta/.12)or 1
  s.px,s.pz=s.px or 0,s.pz or 0
  s.px,s.pz=s.px+(px-s.px)*ease,s.pz+(pz-s.pz)*ease
  x,z=x+s.px,z+s.pz
 end
 s.model=Mat.mul(Mat.mul(Mat.translate(x,floor+rise,z),Mat.rotateY(s.turn)),Mat.mul(Mat.mul(Mat.rotateZ(lean),Mat.rotateX(def.dive or 0)),
  Mat.mul(Mat.scale(k,k,k),Mat.translate(-(seat and seat.x or(box.minX+box.maxX)/2),-feet,-(seat and seat.z or(box.minZ+box.maxZ)/2)))))
 s.back=rise+(beat(s,set,def.clip and def.clip.loop and wings(s,set,1,who.heading and not who.moving))-feet)*k
 s.place={k,def.cut and floor+def.cut or -1e6,swims and floor or -1e6,0}
 s.set,s.gid,s.frame,s.cast,s.drawn=set,gid,frame,false,false
 s.palette=Palette.of(def.nat,def.variant=='shiny');s.gain=Palette.gain(s.palette,set.bright)
 s.x,s.z,s.ground,s.lift,s.height,s.width=x,z,floor,rise,high,wide
 s.reach=math.max(s.height,s.width,(box.maxZ-box.minZ)*k)+4
 s.water=swims or def.raise
 s.large=s.height>LARGE or s.width>LARGE
 s.sky=who.heading~=nil
 M.list[#M.list+1]=s
end
-- How high above the floor the back of this body is now; nil when it is not a model.
function M.seat(who)local s=states[who];return s and s.frame==frame and s.back or nil end
-- The Pokemon that flies with the player on its back (Gen3FlyOver): `wide` = its longest side at most. Answers how far its back
-- is above y; the seat stays there, the body beats its wings round it. `rate`, `rest`: see wings.
function M.fly(def,who,x,y,z,turn,pitch,wide,rate,rest)
 local set=M.on and ask(def);if not (set and set.name)then return end
 local s=states[who]or{off=0};states[who]=s
 local box=set.box
 local back,mean=beat(s,set,def.clip and def.clip.loop and wings(s,set,rate or 1,rest,M.GLIDE)),0
 local seat=set.seat -- in the body as it leans
 for _,b in ipairs(seat.tops)do mean=mean+b/set.rows end
 -- a tall bird on long legs gets smaller: the player sits at most TALL above its feet
 local k=math.min(wide/math.max(box.maxX-box.minX,box.maxY-box.minY,box.maxZ-box.minZ),TALL/math.max(1e-6,mean-seat.low))
 s.back=(mean-seat.low)*k
 s.model=Mat.mul(Mat.mul(Mat.translate(x,y+s.back,z),Mat.rotateY(turn)),Mat.mul(Mat.mul(Mat.rotateX(-pitch),Mat.scale(k,k,k)),
  Mat.mul(Mat.translate(-seat.x,-back,-seat.z),Mat.rotateX(def.dive or 0))))
 s.place={k,-1e6,-1e6,0}
 s.set,s.frame,s.cast,s.drawn,s.air,s.water=set,frame,false,false,true,true
 s.palette=Palette.of(def.nat,def.variant=='shiny');s.gain=Palette.gain(s.palette,set.bright)
 s.x,s.z,s.ground,s.lift,s.height,s.width,s.reach=x,z,y,0,(box.maxY-box.minY)*k,wide,wide+8
 M.list[#M.list+1]=s
 return s.back
end
-- Where the birds in the sky are in the picture (middle and reach, 0..1): TiltShift keeps them sharp.
function M.spots()
 local out,w,h={},R.size()
 for _,s in ipairs(M.list)do if s.sky and s.drawn then
  local x,y=R.project(s.x,s.ground+s.lift+s.height/2,s.z)
  local _,top=R.project(s.x,s.ground+s.lift+s.height/2+s.reach/2,s.z)
  if x and top and x>0 and x<w and y>0 and y<h then local r=math.max(4,y-top);out[#out+1]={x/w,y/h,r/w,r/h}end
 end end
 return out
end
function M.drawn(who)local s=states[who];return s and s.frame==frame and s.drawn end
local function send(name,...)if shader:hasUniform(name)then shader:send(name,...)end end
local function view(camera,caster,mirror)
 local look=Mat.lookAt(R.eye,R.focus,{0,1,0})
 love.graphics.setShader(shader);love.graphics.setMeshCullMode('none');love.graphics.setColor(1,1,1,1)
 send('camera','row',camera);send('sheet',{1,1,0,0});send('sunVP','row',caster and Shadow.clipVP or Shadow.uvVP);send('caster',caster and 1 or 0);send('split',0)
 send('right',{look[1],look[2],look[3]});send('up',{look[5],look[6],look[7]});send('eye',R.eye)
 send('mirror',mirror and{1,mirror}or{0,0})
 local lit=not caster and Shadow.active()
 send('sunMap',Shadow.texture());send('sun',{Shadow.bias,lit and R.SHADOW_ALPHA or 0,1/Shadow.res,1/Shadow.res})
 local t,f=R.tint,R.fog
 send('tint',{t[1],t[2],t[3]})
 send('fogColor',f and f.color or{0,0,0});send('fogBounds',f and f.bounds or{0,0,0,0});send('fogOrigin',f and f.origin or{0,0,0})
 send('fogInfo',{not caster and f and f.density or 0,f and f.start or 0,f and f.heightK or 0,f and(f.bounds and 2 or f.origin and 1)or 0})
 send('openAir',M.outdoors and 1 or 0)
end
local function body(s,model)
 Pixels.colours(shader,s.palette,s.gain)
 shader:send('pose',s.set.pose);shader:send('body','row',model or s.model);shader:send('beat',s.beat);shader:send('place',s.place)
 love.graphics.draw(s.set.mesh)
end
local function area(s,w,h)return Pixels.area(s.x,s.ground+s.lift+s.height/2,s.z,s.reach,w,h)end
local function pass(run)
 love.graphics.push('all')
 local ok,why=pcall(run)
 love.graphics.pop()
 if not ok then Tries.failed('field models',why)end
 return ok
end
function M.drawShadows()
 if #M.list==0 then return end
 local ok=pass(function()
  view(Shadow.clipVP,true)
  for _,s in ipairs(M.list)do if not s.air then body(s,Shadow.snug(s.model))end end
 end)
 for _,s in ipairs(M.list)do s.cast=ok end
end
-- With the pixel look of the sprites. False = it does not work here: M.render.
function M.pixels()
 if #M.list==0 or not Pixels.works()then return false end
 local tiles={}
 for _,s in ipairs(M.list)do
  local t=Pixels.place(s.x,s.ground+s.lift+s.height/2,s.z,s.reach)
  if t then t.s,t.palette,t.gain=s,s.palette,s.gain;tiles[#tiles+1]=t end
 end
 love.graphics.push('all')
 local ok,why=pcall(Pixels.draw,tiles,function()view(R.vp);send('split',1)end,function(s,sheet)shader:send('sheet',sheet);body(s)end,
  {tint=R.tint,fogColor=R.fog and R.fog.color})
 love.graphics.pop()
 if not ok then Tries.failed('pixel look',why)end
 for _,s in ipairs(M.list)do s.drawn=ok end
 return ok
end
-- Answers which parts of the screen it painted.
function M.render()
 if #M.list==0 then return end
 local areas,w,h={},R.size()
 local ok=pass(function()
  love.graphics.setBlendMode('alpha','alphamultiply');love.graphics.setDepthMode('lequal',true)
  view(R.vp)
  for _,s in ipairs(M.list)do local a=area(s,w,h);if a then areas[#areas+1]=a;body(s)end end
 end)
 for _,s in ipairs(M.list)do s.drawn=ok end
 return areas
end
-- Upside down in the water with its surface at height h; the current canvas is the one for mirrored actors.
function M.reflect(h)
 local near={}
 for _,s in ipairs(M.list)do if s.drawn and math.abs(s.ground-h)<24 and area(s,1,1)then near[#near+1]=s end end
 if #near==0 then return end
 pass(function()
  local g=love.graphics;local c=g.getCanvas();local w,wh=c:getDimensions()
  if depth and(depth:getWidth()~=w or depth:getHeight()~=wh)then depth:release();depth=nil end
  depth=depth or assert(R.newDepth(w,wh),'no depth for the reflection')
  g.setCanvas({c,depthstencil=depth});g.clear(false,false,true);g.setDepthMode('lequal',true);g.setBlendMode('alpha','alphamultiply')
  view(R.vp,false,2*h+V.require('Water').CAST_RAISE)
  for _,s in ipairs(near)do
   local place=s.place;s.place={place[1],math.max(place[2],h),-1e6,0};body(s);s.place=place
  end
 end)
end
function M.contacts()
 for _,s in ipairs(M.list)do if s.drawn and not s.water then V.require('ActorContact').draw(s.x,s.z,s.ground,s.lift,s.width)end end
end
return M
