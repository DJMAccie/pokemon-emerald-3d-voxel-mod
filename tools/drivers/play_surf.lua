-- Play script (tools/em_server.py: play <this file> <abs out> [map=EM_ROUTE109 look=down level=7 yaw=0 mons=130,320]).
-- For every Pokemon: hop on, the four sides, then a swim. Pictures <nr>_1hop .. _5right, one [PLAY] line per picture.
return function(game,env)
 local U=env.U
 local a={map='EM_ROUTE109',look='down',level='7',yaw='0',mons='130'}
 for k,v in env.args:gmatch('(%w+)=(%S+)')do a[k]=v end
 local Bodies,Surf,Day=env.lib('Gen3FieldModels'),env.lib('Gen3SurfMount'),env.lib('DayNight')
 local Map,Player=require('src.core.game3.map'),require('src.core.game3.player')
 local Pk,Party,Coll=require('src.core.game3.pokemon'),require('src.core.game3.party'),require('src.core.game3.collision')
 local sits=Bodies.seat or function()return nil end -- not in the code of before 23 Dec 2026
 Day.hours=function()return tonumber(a.hour)or 13 end
 require('src.core.game3.scripting.space').runOnFrame=function()return nil end
 env.exports.wilds.spawn=function()return nil end
 local v=({up={0,-1},down={0,1},left={-1,0},right={1,0}})[a.look]
 assert(Map.load(nil,game,a.map,{x=5,y=5,facing='down'}));pcall(Player.reset,5,5,'down')
 env.camera.setLevel(tonumber(a.level),game);env.camera.yaw=tonumber(a.yaw)
 env.build(a.map);U.wait(30)
 local d=Map.currentDef();d=d.midLayout or d
 local best
 for y=4,d.height-5 do for x=4,d.width-5 do
  if Coll.isWalkable(x,y)and not Coll.isWater(x,y)then
   local ok=true
   for n=1,5 do for s=-2,2 do ok=ok and Coll.isWater(x+v[1]*n+(v[2]~=0 and s or 0),y+v[2]*n+(v[1]~=0 and s or 0))end end
   local far=math.abs(x-d.width/2)+math.abs(y-d.height/2)
   if ok and(not best or far<best[1])then best={far,x,y}end
  end
 end end
 assert(best,'no shore in '..a.map)
 for nat in a.mons:gmatch('%d+')do
  nat=tonumber(nat)
  local party=game.session.party;for i=#party,1,-1 do party[i]=nil end
  Party.giveMonToPlayer(game.session,Pk.speciesFromNational(nat)or nat,30)
  Surf.choose(party[1])
  Player.surfing=false;pcall(Player.reset,best[2],best[3],a.look)
  local function snap(tag)
   env.shot(('%03d_%s'):format(nat,tag))
   local gid,x,z,lift,scale,seat=Surf.pose('down')
   env.say('%03d %s model %s sprite %s lift %s seat %s player %.0f,%.0f surfing %s hopping %s',nat,tag,tostring(sits(Surf)),
    tostring(gid),tostring(lift),tostring(seat),Player.px,Player.py,tostring(Player.surfing),tostring(Player.surfHopping))
  end
  Player.surfing=true -- a moment on the water: the model loads
  env.step(Bodies.seat and 5 or 200);local t=love.timer.getTime();while Bodies.seat and love.timer.getTime()-t<20 and not sits(Surf)do env.step(1)end
  env.say('%03d model %s after %.1f s',nat,tostring(sits(Surf)),love.timer.getTime()-t)
  Player.surfing=false;env.step(10)
  Player.startSurfing(game);Surf.choose(party[1]);env.step(8);snap('1hop')
  for _=1,200 do if not(Player.surfHopping or Player.moving)then break end env.step(1)end
  U.hold(game,a.look,40);env.step(25)
  for i,f in ipairs{'down','left','up','right'}do Player.facing=f;env.step(20);snap((i+1)..f)end
 end
end
