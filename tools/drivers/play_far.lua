-- The far land round a place, after all its maps are built: echo "play $PWD/tools/drivers/play_far.lua $PWD/scratch/x/out at=EM_ROUTE123:119:5,EM_ROUTE132:72:10 yaws=0,1.5708" | tools/em_server.py job --agent lead --tree after
return function(game,env)
 local a={};for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Map=require('src.core.game3.map')
 require('src.core.game3.scripting.space').runOnFrame=function()end
 env.lib('DayNight').hours=function()return tonumber(a.hour or 13)end
 local Far=env.lib('Gen3FarLand');local work,took,worst,busy=Far.work,0,0,false
 Far.work=function(...)local t=love.timer.getTime();busy=work(...);t=love.timer.getTime()-t;took=took+t;worst=math.max(worst,t);return busy end
 for id,x,y in a.at:gmatch('([%w_]+):(%d+):(%d+)')do
  assert(Map.load(nil,game,id,{x=tonumber(x),y=tonumber(y),facing='down'}))
  env.camera.setLevel(tonumber(a.level or 7),game);env.camera.yaw=0;env.build(id);env.step(5)
  if a.first then env.shot(id..'_'..x..'_first')end
  local n=5;took,worst=0,0;while busy and n<4000 do env.step(1);n=n+1 end
  env.say('%s %s,%s far land ready after %d frames, %.0f ms work, worst slice %.1f ms, fps %d',id,x,y,n,took*1000,worst*1000,love.timer.getFPS())
  env.step(100)
  for yaw in (a.yaws or '0,1.5708,3.1416,4.7124'):gmatch('[%d.]+')do env.camera.yaw=tonumber(yaw);env.step(3);env.shot(id..'_'..x..'_'..yaw)end
 end
 Far.work=work
end
