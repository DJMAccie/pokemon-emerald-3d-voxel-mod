-- at=MAP:x:y:level:yaw:hour mons=288,263 [gap=1.6] [far=2.5] [face=down] [battle=foe:mine]
return function(game,env)
 local a={};for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Map,Player=require('src.core.game3.map'),require('src.core.game3.player')
 local Day,Tour,Sign=env.lib('DayNight'),env.lib('TourMode'),require('src.ui.game3.map_name_popup')
 local Bodies,Scene=env.lib('Gen3FieldModels'),env.lib('Gen3Scene')
 local P=require('src.core.game3.pokemon')
 require('src.core.game3.scripting.space').runOnFrame=function()end
 Sign.draw=function()end;Tour.overlay=function()end
 local id,x,y,level,yaw,hour=a.at:match('([%w_]+):(%d+):(%d+):(%d+):([%d.]+):([%d.]+)')
 x,y=tonumber(x),tonumber(y)
 Day.hours=function()return tonumber(hour)end
 assert(Map.load(nil,game,id,{x=x,y=y,facing='up'}));pcall(Player.reset,x,y,'up')
 env.camera.setLevel(tonumber(level),game);env.camera.yaw=tonumber(yaw);env.build(id)
 local list={}
 for m in (a.mons or''):gmatch('[%w-]+')do list[#list+1]=m end
 local sheets=game.mods.exports.emerald_3d_voxel_mod.sheets
 local who={}
 local begin=Bodies.drawShadows
 local gap,far=tonumber(a.gap)or 1.8,tonumber(a.far)or 3
 Bodies.drawShadows=function(...)
  for i,m in ipairs(list)do
   local nat,opt=tonumber(m:match('%d+')),m:match('%a+')
   local def=sheets.model(nat,opt=='s',opt=='f')
   who[i]=who[i]or{}
   if def then
    Bodies.warm(def)
    local X,Z=x*16+8+(i-(#list+1)/2)*gap*16,y*16+8-far*16
    pcall(Bodies.add,def,'t'..i,who[i],X,Scene.groundAt(X,Z),Z,opt=='f'and 20 or 0,a.face or'down')
   end
  end
  return begin(...)
 end
 if #list>0 then
  env.step(tonumber(a.wait)or 200);env.camera.yaw=tonumber(yaw);env.step(3)
  local Px=env.lib('Gen3FieldPixels')
  if a.vary then
   local i=0
   for u,o in a.vary:gmatch('([%d.]+)/([%d.]+)')do i=i+1;Px.UNIT,Px.OWN=tonumber(u),tonumber(o);env.step(2);env.shot((a.name or'line')..'_u'..i)end
  else env.shot(a.name or'line')end
  for i=2,tonumber(a.frames)or 1 do env.step(tonumber(a.every)or 4);env.shot((a.name or'line')..'_'..i)end
 end
 if a.battle then
  local foe,mine=a.battle:match('(%d+):(%d+)')
  local party=game.session.party;for i=#party,1,-1 do party[i]=nil end
  require('src.core.game3.party').giveMonToPlayer(game.session,P.speciesFromNational(tonumber(mine)),40)
  env.say('battle %s',tostring(pcall(require('src.core.game3.battle_bridge').startWild,game.mods,game,{species=P.speciesFromNational(tonumber(foe)),level=30},{})))
  local shots=0
  for i=1,1500 do env.step(1)
   if i%60==0 then love.event.push('keypressed','z','z',false);env.step(3);love.event.push('keyreleased','z','z')end
   if a.series and i>=tonumber(a.t1)and i%tonumber(a.series)==0 then shots=shots+1;env.shot((a.name or'b')..'_battle'..shots);if shots==(tonumber(a.n)or 6)then break end end
   if not a.series and i==(tonumber(a.t1)or 700) then env.shot((a.name or'b')..'_battle');break end
  end
 end
end
