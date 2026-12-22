-- Clean pictures for the site: no test label, no town sign. EM_SHOT_W=1920 EM_SHOT_H=1080 tools/em_server.py start, then
-- echo "play $PWD/tools/drivers/play_stills.lua <abs out> at=EM_FORTREE_CITY:20:12:7:0:11,..." (map:x:y:level:yaw:hour) | tools/em_server.py job --agent lead --tree after
return function(game,env)
 local a={};for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Map,Player=require('src.core.game3.map'),require('src.core.game3.player')
 local Sign,Tour,Day=require('src.ui.game3.map_name_popup'),env.lib('TourMode'),env.lib('DayNight')
 local draw,label,hours=Sign.draw,Tour.overlay,Day.hours
 require('src.core.game3.scripting.space').runOnFrame=function()end
 Sign.draw=function()end;if label then Tour.overlay=function()end end
 local n=0
 for id,x,y,level,yaw,hour in a.at:gmatch('([%w_]+):(%d+):(%d+):(%d+):([%d.]+):([%d.]+)')do
  n=n+1;Day.hours=function()return tonumber(hour)end
  assert(Map.load(nil,game,id,{x=tonumber(x),y=tonumber(y),facing=a.face or 'down'}));pcall(Player.reset,tonumber(x),tonumber(y),a.face or 'down')
  env.camera.setLevel(tonumber(level),game);env.camera.yaw=tonumber(yaw);env.build(id);env.step(tonumber(a.wait)or 240)
  env.camera.yaw=tonumber(yaw);env.step(3);env.shot(string.format('%02d_%s_%s_%s',n,id,x,y))
 end
 Sign.draw,Tour.overlay,Day.hours=draw,label,hours
end
