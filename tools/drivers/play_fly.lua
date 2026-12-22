-- Play script (tools/em_server.py: play <this file> <abs out> [from=MAPSEC_PETALBURG_CITY to=MAPSEC_MAUVILLE_CITY level=4 mons=276,18 stop=2]).
-- One Fly flight per Pokemon. Pictures <nr>_1mount 2liftoff 3early 4half 5late 6landing, one [PLAY] line per picture and the frame times.
return function(game,env)
 local U=env.U
 local a={from='MAPSEC_PETALBURG_CITY',to='MAPSEC_MAUVILLE_CITY',level='4',mons='276'}
 for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Fly,Path,Bodies,Day=env.lib('Gen3FlyOver'),env.lib('Gen3FlyPath'),env.lib('Gen3FieldModels'),env.lib('DayNight')
 local Field,Map,Player=require('src.core.game3.field'),require('src.core.game3.map'),require('src.core.game3.player')
 local Pk,Party=require('src.core.game3.pokemon'),require('src.core.game3.party')
 Day.hours=function()return tonumber(a.hour)or 13 end
 require('src.core.game3.scripting.space').runOnFrame=function()end
 if a.clean then require('src.ui.game3.map_name_popup').draw=function()end;env.lib('TourMode').overlay=function()end end -- for the site; until the worker restarts
 local from,to=assert(Field.flyDestination(a.from)),assert(Field.flyDestination(a.to))
 for nat in a.mons:gmatch('%d+')do
  nat=tonumber(nat)
  assert(Map.load(nil,game,from.map,{x=from.x,y=from.y,facing='down'}));pcall(Player.reset,from.x,from.y,'down')
  env.camera.setLevel(tonumber(a.level),game);env.camera.yaw=0
  env.build(from.map);env.step(5)
  local party=game.session.party;for i=#party,1,-1 do party[i]=nil end
  Party.giveMonToPlayer(game.session,Pk.speciesFromNational(nat)or nat,30)
  Field.flyTo(a.to,party[1],{dest=to})
  local shots={{'mount',.55,'1mount'},{'fly',.04,'2liftoff'},{'fly',.30,'3early'},{'fly',.50,'4half'},{'fly',.80,'5late'},{'dismount',.45,'6landing'}}
  local started,n,ms=false,1,{}
  for i=1,6000 do
   if Fly.active()then local ok,why=pcall(Fly.update,1/60,game);if not ok then env.say('error %s',tostring(why));Fly.abort(why)end end
   local t=love.timer.getTime();env.step(1);ms[#ms+1]=(love.timer.getTime()-t)*1000
   local s=Fly.state()
   if s then
    started=true
    local want=shots[n];local total={mount=Path.MOUNT,fly=s.T,dismount=Path.DISMOUNT}
    if want and s.phase==want[1]and s.t>=want[2]*total[want[1]]then
     env.shot(('%03d_%s'):format(nat,want[3]));n=n+1
     if a.stop and n>tonumber(a.stop)then Fly.abort('stop')end
     env.say('%03d %s model %s seat %s height %.0f',nat,want[3],tostring(Bodies.drawn and Bodies.drawn(s)),tostring(s.seat),s.h or 0)
    end
   elseif started or i>1500 then break end
  end
  table.sort(ms)
  env.say('%03d %s frames %d median %.1f ms p99 %.1f ms, now at %s %d,%d',nat,started and'landed'or'NO FLIGHT',#ms,ms[math.ceil(#ms/2)],ms[math.ceil(#ms*.99)],
   Map.current,Player.cellX,Player.cellY)
 end
end
