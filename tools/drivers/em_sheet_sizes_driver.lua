-- QA driver for tools/sheet_sizes.py: the outline (box and area) of all 386 models, front and side, in model units,
-- with the Pokedex length; and every evolution.
return function(game)
 local U=dofile('tests/drivers/util.lua')
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}})
 U.wait(60)
 local ex=game.mods.exports.emerald_3d_voxel_mod
 for _=1,240 do local st=ex.status and ex.status();if st and(st.state=='ready'or st.state=='failed')then break end U.wait(30)end
 local models=ex.models;local M=models.matrix;local PK=require('src.core.game3.pokemon')
 local BIG=256;local color=love.graphics.newCanvas(BIG,BIG);local depth=love.graphics.newCanvas(BIG,BIG,{format='depth24',readable=false})
 local pitch=math.rad(22);local view=M.lookAt(0,math.sin(pitch)*50,math.cos(pitch)*50,0,0,0)
 local vp=M.multiply(M.orthographic(-16,16,16,-16,1,120),view)
 for id=1,386 do
  local inst=models.newInstance(id,'normal',{textureFilter='nearest',anisotropy=4,flipY=false,anchorTravel=true})
  inst:playContext('idle',true);inst:seekFrame(0);inst:update(0)
  local b=inst:bounds();local dm=PK.dexEntry(PK.speciesFromNational(id)).height
  local L=math.min(math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ),3.3*dm/10*59)
  local bad=b.maxY-b.minY>3.4*dm/10*59
  local k=24/L;local out={}
  for i,yaw in ipairs({0,-math.pi/2})do
   local model=M.compose(M.translation(0,bad and -8 or -(b.maxY-b.minY)*k/2,0),M.rotationY(yaw),M.scale(k,k,k),M.translation(bad and 0 or -(b.minX+b.maxX)/2,bad and 0 or -b.minY,bad and 0 or -(b.minZ+b.maxZ)/2))
   love.graphics.push('all');love.graphics.origin();love.graphics.setCanvas({color,depthstencil=depth});love.graphics.clear(0,0,0,0,true,true);love.graphics.setDepthMode('lequal',true)
   inst:draw({pass='all',modelMatrix=model,camera={view=view,viewProjection=vp},light={direction={-.35,.75,.6},ambient={.62,.62,.62},diffuse={.55,.55,.55}},flipWinding=true,disableCulling=true})
   love.graphics.pop()
   local d=color:newImageData();local p=d:getString();local x0,x1,y0,y1,n=999,-1,999,-1,0
   for y=0,BIG-1 do for x=0,BIG-1 do if p:byte((y*BIG+x)*4+4)>127 then n=n+1;if x<x0 then x0=x end;if x>x1 then x1=x end;if y<y0 then y0=y end;if y>y1 then y1=y end end end end
   local u=32/BIG/k
   out[#out+1]=('%.1f %.1f %.1f %d'):format((x1-x0+1)*u,(y1-y0+1)*u,n*u*u,(x0==0 or y0==0 or x1==BIG-1 or y1==BIG-1)and 1 or 0)
   d:release()
  end
  print(('[sil] %d %d %s %s %s'):format(id,dm,(PK.name(PK.speciesFromNational(id))or'?'):gsub(' ','_'),out[1],out[2]));inst:release()
  if id%6==0 then U.wait(1)end
 end
 for id=1,386 do
  for _,e in pairs(PK.evolutions(PK.speciesFromNational(id)))do
   local to=type(e)=='table'and(e.species or e.target or e.into or e[3]or e[1])
   if to then print(('[evo] %d %d'):format(id,PK.national(tonumber(to)or PK.speciesFromName(to))))end
  end
 end
 print('[EM QA] done');love.event.quit()
end
