-- What covers one part of a model, as plain numbers: for the field models (lib/Gen3FieldBake.lua) and the pixel look.
local LIB='mods.emerald_3d_voxel_mod.models.lib.'
local Renderer,Sampler=require(LIB..'renderer'),require(LIB..'sampler')
local floor,min,max=math.floor,math.min,math.max
local M={}
local function wraps(s,t)return Sampler.wrapCode(s)+4*Sampler.wrapCode(t)end
-- What the shader needs of one part: textures, colours, how they mix. The rare two-texture materials of the
-- disc all come down to `mix(a,b,m)*prim+add`, or the lava of Slugma's kin (mode 3).
function M.material(r,part)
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

-- How light the body is: four fifths of its skin is darker than this, 0..1. For BodyPalette.gain.
local function fold(i,n,how)
 if how==0 then return max(0,min(n-1,i))end
 if how==3 then i=max(0,min(2*n-1,i))end
 local m=how==1 and n or 2*n
 i=i%m;return i<n and i or 2*n-1-i
end
function M.bright(r)
 local bins,all={},0
 for _,part in ipairs(r.parts)do
  local prim=part.prim
  if #prim.idx>0 and prim.effect~='fire'and Renderer.primitiveRenderState(r.model,prim).drawStatic then
   local look=M.material(r,part);local one=look.first;local t=r.model.textures[one.tex]
   if t and not look.gen then
    local rows,p1,p2,p3=Renderer.points(part),unpack(look.prim)
    for i=1,#prim.idx-2,3 do
     local a,b,c=rows[prim.idx[i]],rows[prim.idx[i+1]],rows[prim.idx[i+2]]
     local ux,uy,uz,vx,vy,vz=b[1]-a[1],b[2]-a[2],b[3]-a[3],c[1]-a[1],c[2]-a[2],c[3]-a[3]
     local area=math.sqrt((uy*vz-uz*vy)^2+(uz*vx-ux*vz)^2+(ux*vy-uy*vx)^2)
     for k=0,3 do -- the middle and three points round it
      local wa,wb=k==1 and.6 or k==0 and 1/3 or.2,k==2 and.6 or k==0 and 1/3 or.2;local wc=1-wa-wb
      local x=fold(floor((a[4]*wa+b[4]*wb+c[4]*wc)*one.s*t.w),t.w,one.wrap%4)
      local y=fold(floor((a[5]*wa+b[5]*wb+c[5]*wc)*one.t*t.h),t.h,floor(one.wrap/4)%4)
      local red,green,blue,alpha=t.rgba:byte((y*t.w+x)*4+1,(y*t.w+x)*4+4)
      if alpha and alpha>127 and area==area then
       local l=(.299*red*min(1,(a[9]*wa+b[9]*wb+c[9]*wc)*p1)+.587*green*min(1,(a[10]*wa+b[10]*wb+c[10]*wc)*p2)
        +.114*blue*min(1,(a[11]*wa+b[11]*wb+c[11]*wc)*p3))/255
       local bin=max(0,min(63,floor(l*64)));bins[bin]=(bins[bin]or 0)+area;all=all+area
      end
     end
    end
   end
  end
 end
 local sum=0
 for bin=63,0,-1 do sum=sum+(bins[bin]or 0);if all>0 and sum>=all*.2 then return (bin+.5)/64 end end
end
return M
