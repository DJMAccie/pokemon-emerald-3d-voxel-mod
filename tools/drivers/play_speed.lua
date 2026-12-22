-- Frame time per map in the one game: echo "play $PWD/tools/drivers/play_speed.lua $PWD/scratch/speed/out levels=47 n=240" | tools/em_server.py job --agent lead --tree after
-- cpu = the Lua time of a frame, all = the same frame until the graphics card is done with it (one after the other, so an upper limit);
-- flow = the mean of n frames in a row, as in play: this one must stay under 16.7.
local SPOTS={{'EM_SLATEPORT_CITY',19,20},{'EM_ROUTE120',20,50},{'EM_ROUTE125',30,20},{'EM_ROUTE131',30,18},{'EM_LILYCOVE_CITY',40,20},
 {'EM_BATTLE_FRONTIER_OUTSIDE_WEST',30,40},{'EM_ROUTE119',20,70},{'EM_FORTREE_CITY',20,10}}
return function(game,env)
 local a={};for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Map=require('src.core.game3.map')
 require('src.core.game3.scripting.space').runOnFrame=function()end
 env.lib('DayNight').hours=function()return 13 end
 local n=tonumber(a.n or 240)
 local tiny=love.graphics.newCanvas(1,1)
 local function sync()love.graphics.push('all');love.graphics.setCanvas(tiny);love.graphics.clear();love.graphics.setCanvas();love.graphics.pop();tiny:newImageData():release()end
 local clock=love.timer.getTime
 local function mid(t,q)table.sort(t);return t[math.max(1,math.floor(#t*q))]*1000 end
 env.say('window %dx%d',love.graphics.getPixelDimensions())
 for _,s in ipairs(SPOTS)do
  if not a.map or s[1]:find(a.map,1,true)then
   assert(Map.load(nil,game,s[1],{x=s[2],y=s[3],facing='down'}))
   for level in tostring(a.levels or '4'):gmatch('%d')do
    env.camera.setLevel(tonumber(level),game);env.camera.yaw=0;env.build(s[1]);env.step(200)
    local cpu,all={},{}
    for i=1,n do sync();local t=clock();env.step(1);cpu[i]=clock()-t;sync();all[i]=clock()-t end
    sync();local t=clock();for _=1,n do env.step(1)end;sync();local flow=(clock()-t)/n*1000
    env.say('%s level %s flow %.1f cpu %.1f all %.1f p95 %.1f max %.1f ms',s[1],level,flow,mid(cpu,.5),mid(all,.5),mid(all,.95),mid(all,1))
    if a.shot then env.shot(s[1]..'_'..level)end
   end
  end
 end
end
