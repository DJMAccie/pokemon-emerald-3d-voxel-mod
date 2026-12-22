-- One Pokemon model -> data the graphics card animates by itself: key poses of one clip in a float image, all
-- textures in one atlas, one static mesh. Runs in the thread of Gen3FieldModels (field_model_worker.lua).
local LIB='mods.emerald_3d_voxel_mod.models.lib.'
local Pack,Renderer,Sampler=require(LIB..'pack'),require(LIB..'renderer'),require(LIB..'sampler')
local Effects,Dynamic=require(LIB..'effect_renderer'),require(LIB..'effects.dynamic_object')
local ffi=require('ffi')
local floor,min,max,abs=math.floor,math.min,math.max,math.abs
local M={RATE=15,MOST=48,PART=8} -- key poses per second and at most; texels per part behind the vertices
local ATLAS=256
local BIAS,DECAL=4/65535,.5 -- decals lie this much closer to the eye, a later one a little more
local SLOTS=10 -- gas clouds per emitter

local function normal(x,y,z)
 local s=abs(x)+abs(y)+abs(z);if s<1e-6 then x,y,z,s=0,1,0,1 end
 x,y,z=x/s,y/s,z/s
 if z<0 then x,y=(1-abs(y))*(x<0 and-1 or 1),(1-abs(x))*(y<0 and-1 or 1)end
 return floor((x*.5+.5)*4095+.5)*4096+floor((y*.5+.5)*4095+.5)
end
local function wraps(s,t)return Sampler.wrapCode(s)+4*Sampler.wrapCode(t)end

-- The frames of the clip to take, in order, and the seconds they last together.
local function frames(model,clip)
 local list,anim={},nil
 if clip and clip.beat then -- from one frame to another and back
  anim=model.anims[clip.anim or Pack.contextIndex(model,'idle')or 1]
  local a,b=clip.beat[1],clip.beat[2]
  local time=max(clip.least or .5,min(1.2,2*abs(b-a)/Pack.FPS))
  local n=max(8,floor(time*M.RATE+.5))
  for i=0,n-1 do list[i+1]=a+(b-a)*(.5-.5*math.cos(2*math.pi*i/n))end
  return list,time
 end
 anim=model.anims[Pack.contextIndex(model,'idle')or 1]
 local count=max(1,anim and anim.frames or 1)
 local n=max(1,min(M.MOST,floor(count*M.RATE/Pack.FPS+.5)))
 for i=0,n-1 do list[i+1]=i*count/n end
 return list,count/Pack.FPS
end

-- What the shader needs of one part: textures, colours, how they mix. The rare two-texture materials of the
-- disc all come down to `mix(a,b,m)*prim+add`, or the lava of Slugma's kin (mode 3).
local function material(r,part)
 local prim,model=part.prim,r.model
 local mt,site,state=r:currentMaterial(prim),prim.callbackOffset,r.handlerState or{}
 local set=r:callbackUsesMaterialFx(prim)and site and state.textureSetBySite and state.textureSetBySite[site]or nil
 local attribute=site and state.attributesBySite and state.attributesBySite[site]
 local colour=attribute and attribute.color or mt and mt.primitiveColor or{1,1,1,1}
 local env=mt and mt.environmentColor or{1,1,1,1}
 local tex=r:currentTexture(prim)
 local owned=set and r:callbackOwnsTexture(prim)or false
 local wrapS,wrapT=Renderer.callbackPrimaryWrap(prim,mt,set,owned)
 local s,t=1,1
 if set then s,t=Renderer.callbackTextureCoordinateScale(model,prim,tex,set.samplers and set.samplers[1])end
 local a,b=nil,nil
 if set then a,b=Renderer.callbackTextureScroll(set,owned);if not set[2]then a=set.scroll and set.scroll[1]end end
 local look=Renderer.primitiveRenderState(model,prim,{disableCulling=true})
 local one={tex=tex,wrap=wraps(wrapS,wrapT),s=s,t=t,scroll=a}
 local out={first=one,mode=0,prim=colour,env={0,0,0,0},mix=-1,lit=Renderer.surfaceLit(look,model,mt),gen=look.textureGenEnabled}
 local two
 if set and set[2]then
  local s2,t2=Renderer.callbackTextureCoordinateScale(model,prim,set[2],set.samplers and set.samplers[2])
  two={tex=set[2],wrap=wraps(Renderer.callbackSecondaryWrap(set)),s=s2,t=t2,scroll=b}
 end
 local c=mt and mt.phase5 and mt.combiner
 if c and two and c.color1[1]==3 then out.mode,out.second,out.mix,out.env=3,two,env[4],env
 elseif c and c.color1[4]==3 then
  out.env,out.prim=colour,{1,1,1,1}
  if two and c.color0[4]==2 then out.first=two end
 elseif two then
  out.second,out.mix=two,c and env[4]or set.mix or 100/255
  if c then out.prim={1,1,1,1}end
 end
 if c then -- an intensity texture of the disc has its coverage in red
  local i,j=Renderer.phase5IntensityAlpha(mt,set,model,tex)
  if i then one.wrap=one.wrap+16 end;if j and two then two.wrap=two.wrap+16 end
 end
 if prim.effect=='fire'then out.mode,out.env=2,env elseif mt and mt.intensity then out.mode,out.env=1,env end
 return out
end

-- Width and height of the flame card, as sendFlameBillboard of the renderer has it.
local function flame(rows)
 local a,b,c,d=rows[1],rows[4],rows[9],rows[10]
 local x,y,z=(c[1]+d[1])/2,(c[2]+d[2])/2,(c[3]+d[3])/2
 local function far(u,v,w)return math.sqrt(u*u+v*v+w*w)end
 return x,y,z,far(d[1]-c[1],d[2]-c[2],d[3]-c[3]),far((a[1]+b[1])/2-x,(a[2]+b[2])/2-y,(a[3]+b[3])/2-z)
end

-- All textures side by side, without a gap: the shader never reads outside the rectangle of a part.
local function atlas(model,used)
 local list,x,y,high,w={},0,0,0,ATLAS
 for tex in pairs(used)do list[#list+1]=tex;w=max(w,model.textures[tex].w)end
 table.sort(list,function(a,b)
  local p,q=model.textures[a],model.textures[b]
  if p.h~=q.h then return p.h>q.h end
  return a<b
 end)
 local rect={}
 for _,tex in ipairs(list)do local t=model.textures[tex]
  if x+t.w>w then x,y,high=0,y+high,0 end
  rect[tex]={x,y,t.w,t.h};x,high=x+t.w,max(high,t.h)
 end
 local h=max(1,y+high)
 local out=ffi.new('uint8_t[?]',w*h*4)
 for _,tex in ipairs(list)do local t,at=model.textures[tex],rect[tex]
  local from=ffi.cast('const uint8_t*',t.rgba)
  for row=0,t.h-1 do ffi.copy(out+((at[2]+row)*w+at[1])*4,from+row*t.w*4,t.w*4)end
 end
 return out,w,h,rect
end

-- `clip`: nil = the idle clip; {anim=n, beat={from,to}, least=seconds}
function M.bake(bytes,clip)
 local model=assert(Pack.parse(bytes))
 local r=assert(Renderer.new(model,{anchorTravel=true}))
 local list,time=frames(model,clip)
 if clip and clip.anim then r.animIndex=clip.anim end
 local parts,vertices,opaque={},0,0
 for _,part in ipairs(r.parts)do
  if Renderer.primitiveRenderState(model,part.prim).drawStatic and #part.prim.idx>0 then
   parts[#parts+1]={part=part,first=vertices,count=part.prim.nverts,effect=part.prim.effect=='fire'}
   vertices=vertices+part.prim.nverts
  end
 end
 local solid=#parts
 -- the gas and flames that the disc spawns while it plays: a fixed number of cards
 local fx=Dynamic.profile(model.species)and tonumber(model.species)~=78 and model.species or nil
 local function advance(frame,step)
  r.time=frame/Pack.FPS
  if fx then r.handlerRuntime={callbackFrame=step,species=fx,dynamicObjectEnabled=true,dynamicObjectUpdateEnabled=true}end
  r:updatePose(true)
 end
 local function effects()
  local out={}
  for site,effect in pairs(r.handlerState and r.handlerState.dynamicObjectsBySite or{})do out[#out+1]={site,effect}end
  table.sort(out,function(a,b)return tostring(a[1])<tostring(b[1])end)
  return out
 end
 local step=0
 if fx then
  for _=1,2 do for f=0,floor(time*Pack.FPS)-1 do step=step+1;advance(f,step)end end
  for e,effect in ipairs(effects())do for m=1,max(1,#(effect[2].emitters or{}))do for slot=1,SLOTS do
   parts[#parts+1]={gas={e,m,slot},first=vertices,count=4};vertices=vertices+4
  end end end
 end
 local rows,width=#list,vertices+#parts*M.PART
 local pose=ffi.new('float[?]',width*rows*4)
 local used,kept={},{}
 local function put(row,x,a,b,c,d)local i=(row*width+x)*4;pose[i],pose[i+1],pose[i+2],pose[i+3]=a or 0,b or 0,c or 0,d or 0 end
 local bounds
 local lows,middles,quads={},{},{}
 -- How high the back of the body is: straight down on its middle third, without a fin or a spike.
 local function back(row)
  local hits,x={},(bounds.minX+bounds.maxX)/2
  for i=6,12 do
   local z,top=bounds.minZ+(bounds.maxZ-bounds.minZ)*i/18
   for _,entry in ipairs(parts)do
    local idx=entry.part and entry.part.prim.idx or{}
    for t=1,#idx,3 do
     local a,b,c=(row*width+entry.first+idx[t]-1)*4,(row*width+entry.first+idx[t+1]-1)*4,(row*width+entry.first+idx[t+2]-1)*4
     local ax,az,bx,bz,cx,cz=pose[a]-x,pose[a+2]-z,pose[b]-x,pose[b+2]-z,pose[c]-x,pose[c+2]-z
     local d=(bz-cz)*(ax-cx)+(cx-bx)*(az-cz)
     if d~=0 then
      local u,v=((cz-bz)*cx+(bx-cx)*cz)/d,((az-cz)*cx+(cx-ax)*cz)/d
      if u>=0 and v>=0 and u+v<=1 then top=max(top or -math.huge,u*pose[a+1]+v*pose[b+1]+(1-u-v)*pose[c+1])end
     end
    end
   end
   hits[#hits+1]=top
  end
  table.sort(hits)
  return hits[math.ceil(#hits*.35)]or bounds.minY+(bounds.maxY-bounds.minY)*.6
 end
 local backs={}
 for row=0,rows-1 do
  if fx then
   local last=floor(list[row+1]);local before=row>0 and floor(list[row])or-1
   for f=before+1,last do step=step+1;advance(f,step)end
  end
  if not fx or list[row+1]~=floor(list[row+1])then advance(list[row+1],step)end
  local b=r:poseBounds();bounds=bounds or b;lows[row+1]=b.minY
  local now=fx and effects()
  local sum,n=0,0
  for p,entry in ipairs(parts)do
   local at=vertices+(p-1)*M.PART
   if entry.part then
    local part=entry.part
    local look=material(r,part);kept[#kept+1]={row,at,look}
    used[look.first.tex or 0]=true;if look.second then used[look.second.tex]=true end
    if look.mode==2 then
     local x,y,z,w,h=flame(part.rows)
     for i=0,entry.count-1 do put(row,entry.first+i,x,y,z,0)end
     look.card={w,-w/2,-h,h}
    else
     for i=1,entry.count do local v=part.rows[i];sum=sum+v[2];put(row,entry.first+i-1,v[1],v[2],v[3],normal(v[6],v[7],v[8]))end
     n=n+entry.count
    end
   else
    local effect=now[entry.gas[1]]and now[entry.gas[1]][2]
    local emitter=effect and effect.emitters and effect.emitters[entry.gas[2]]
    local one=emitter and emitter.particles and emitter.particles[entry.gas[3]]
    local look
    if one and one.active then
     local values={dynamicObjectGastlyAlternate=model.variant=='shiny',modelAlphaByte=255}
     local state=Effects.materialState(effect.species,one.age,values)
     local tex=state and effect.textureSlots[max(1,min(#effect.textureSlots,state.frame or 1))]
     if tex and model.textures[tex]then
      local t=model.textures[tex]
      local card=Effects.billboardGeometry(one,emitter.origin,effect.geometry,t.w,t.h,{right={1,0,0},up={0,1,0},forward={0,0,1}})
      local c=card.center
      for i=0,3 do put(row,entry.first+i,c[1],c[2],c[3],0)end
      quads[p]=quads[p]or{card.vertices,t.w,t.h}
      -- the corner of the card follows from the texture coordinate
      local u0,u1,v0,v1=math.huge,-math.huge,math.huge,-math.huge
      local x0,x1,y0,y1=0,0,0,0
      for i=1,4 do local v=card.vertices[i]
       if v[4]<u0 then u0,x0=v[4],v[1]-c[1]end;if v[4]>u1 then u1,x1=v[4],v[1]-c[1]end
       if v[5]<v0 then v0,y0=v[5],v[2]-c[2]end;if v[5]>v1 then v1,y1=v[5],v[2]-c[2]end
      end
      local kx,ky=(x1-x0)/max(1e-6,u1-u0),(y1-y0)/max(1e-6,v1-v0)
      local su,sv=quads[p][2]/t.w,quads[p][3]/t.h
      look={mode=1,first={tex=tex,wrap=0,s=su,t=sv},prim=state.primitiveColor,env=state.environmentColor,mix=-1,
       card={kx*su,x0-kx*u0,ky*sv,y0-ky*v0}}
      used[tex]=true
     end
    end
    kept[#kept+1]={row,at,look or false}
   end
  end
  middles[row+1]=sum/max(1,n);backs[row+1]=back(row)
 end
 used[0]=nil
 local paint,aw,ah,rect=atlas(model,used)
 -- how fast a texture runs, in its own size per second
 local function rates(entry)
  if not entry.part then return{0,0,0,0}end
  local out={}
  local function read()local l=material(r,entry.part);local a,b=l.first.scroll or{0,0},l.second and l.second.scroll or{0,0};return{a[1]or 0,a[2]or 0,b[1]or 0,b[2]or 0}end
  r.displayTime=0;r:updatePose(true);local a=read()
  r.displayTime=.1;r:updatePose(true);local b=read()
  for i=1,4 do local d=b[i]-a[i];out[i]=(d-floor(d+.5))*10 end
  return out
 end
 for _,entry in ipairs(parts)do entry.rates=rates(entry)end
 local none={0,0,1,1}
 local rank=0
 for p,entry in ipairs(parts)do if entry.part and entry.part.prim.decal then entry.bias=BIAS*(1+rank*DECAL);rank=rank+1 end end
 for _,k in ipairs(kept)do
  local row,at,look=k[1],k[2],k[3]
  local entry=parts[(at-vertices)/M.PART+1]
  if not look then put(row,at+5,0,0,-1,-1)
  else
   local one,two=look.first,look.second or look.first
   local a,b=rect[one.tex]or none,rect[two.tex]or none
   put(row,at,a[1],a[2],a[3],a[4]);put(row,at+3,b[1],b[2],b[3],b[4])
   put(row,at+1,look.prim[1],look.prim[2],look.prim[3],look.prim[4]or 1)
   put(row,at+2,look.env[1],look.env[2],look.env[3],look.env[4]or 0)
   put(row,at+4,unpack(entry.rates))
   put(row,at+5,one.wrap,two.wrap,look.mode,look.mix)
   if look.gen then
    local t=model.textures[one.tex]
    local s,v=Sampler.textureGenScale(entry.part.prim.sampler,entry.part.prim.textureScale,t.w,t.h)
    put(row,at+6,s,v,s,v)
   else put(row,at+6,one.s,one.t,two.s,two.t)end
   if look.card then put(row,at+7,unpack(look.card))
   else put(row,at+7,look.lit and 1 or 0,look.gen and 1 or 0,entry.bias or 0,0)end
  end
 end
 -- the mesh: which vertex and which part, texture coordinate, colour
 local mesh,index=ffi.new('struct { float v[4]; uint8_t c[4]; }[?]',vertices),{}
 for p,entry in ipairs(parts)do
  local at=vertices+(p-1)*M.PART
  if entry.part or quads[p]then
   for i=1,entry.count do
    local m,v=mesh[entry.first+i-1]
    m.v[0],m.v[1]=entry.first+i-1,at
    if entry.part then v=entry.part.rows[i];m.v[2],m.v[3]=v[4],v[5]
     for c=0,3 do m.c[c]=max(0,min(255,floor(v[9+c]*255+.5)))end
    else v=quads[p][1][i];m.v[2],m.v[3]=v[4],v[5];for c=0,3 do m.c[c]=255 end end
   end
   for _,i in ipairs(entry.part and entry.part.prim.idx or{1,2,3,1,3,4})do index[#index+1]=entry.first+i-1 end
  end
 end
 local order=ffi.new('uint16_t[?]',#index);for i,v in ipairs(index)do order[i-1]=v end
 return {pose=pose,width=width,rows=rows,time=time,paint=paint,paintWidth=aw,paintHeight=ah,mesh=mesh,vertices=vertices,
  index=order,indices=#index,bounds=bounds,lows=lows,middles=middles,backs=backs,parts=solid}
end
return M
