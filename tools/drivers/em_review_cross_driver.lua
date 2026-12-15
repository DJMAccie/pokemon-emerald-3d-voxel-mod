-- QA driver for the game review: walk over every map connection in the game with the direction key, as a player does.
--   EM_PART=1/4 EM_LEVEL=7 EM_DRIVER=<this file> tools/qa_tryp.sh "Gen3Scene.lua" <abs out> "-" 4 0 0
-- Per connection one cell on land and one on water (surfing), the middle one of all cells where both sides are free.
--   EM_EDGES="EM_A north,EM_B east" = only these (fair times: one game at a time)
--   [CRS] <map> <dir> <to> <land|water> x y crossed=<b> flat=<frames without 3D after the key> worst=<ms of the slowest frame> at=<frame> end=<map>
--   [CRS none] <map> <dir> <to>      no free cell pair on this edge (cut off by trees, or reached by warp only)
return function(game)
 io.stdout:setvbuf('line')
 local U=dofile('tests/drivers/util.lua');local dir=assert(os.getenv('SHOT_DIR'))
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 love.window.setMode(960,540,{resizable=true,vsync=0})
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}})
 U.wait(90)
 local export=assert(game.mods.exports.emerald_3d_voxel_mod,'mod not loaded')
 local C=(export.gen3 or export.firered).camera
 local settle=tonumber(os.getenv('EM_SETTLE')) or 60 -- frames before the walk; 900 = a player who walked up to the edge (neighbour built ahead)
 local Map=require('src.core.game3.map');local Player=require('src.core.game3.player');local Coll=require('src.core.game3.collision')
 C.setLevel(tonumber(os.getenv('EM_LEVEL')) or 4,game)
 local maps=game.data.maps;local KEY={north='up',south='down',west='left',east='right'}
 local todo={}
 for id,def in pairs(maps) do if type(id)=='string' and id:match('^EM_') and type(def)=='table' then
  for _,c in ipairs(def.connections or {}) do if KEY[c.dir] then todo[#todo+1]={id,c.dir,c.map} end end end end
 table.sort(todo,function(a,b) return table.concat(a,' ')<table.concat(b,' ') end)
 if (os.getenv('EM_EDGES') or '')~='' then local want,t={},{};for e in os.getenv('EM_EDGES'):gmatch('[^,]+') do want[e]=true end
  for _,e in ipairs(todo) do if want[e[1]..' '..e[2]] then t[#t+1]=e end end;todo=t end
 local part,of=(os.getenv('EM_PART') or '1/1'):match('(%d+)/(%d+)');print('[CRS total]',#todo)
 local t0=love.timer.getTime()
 for i,t in ipairs(todo) do if (i-1)%tonumber(of)==tonumber(part)-1 then
  local id,d,to=t[1],t[2],t[3];local key=KEY[d]
  if love.timer.getTime()-t0>(tonumber(os.getenv('EM_BUDGET')) or 340) then print('[CRS stop] out of time before',id,d);break end
  local ok,err=xpcall(function()
   local def=maps[id];local L=Map.ensureMidLayout(game,id,def);local w,h=L.trueWidth or L.width,L.trueHeight or L.height
   assert(Map.load(nil,game,id,{x=math.floor(w/2),y=math.floor(h/2),facing=key}))
   local dd=maps[to];Map.ensureMidLayout(game,to,dd)
   local conn;for _,c in ipairs(def.connections) do if c.dir==d and c.map==to then conn=c end end
   local free={land={},water={}}
   for n=0,((d=='north' or d=='south') and w or h)-1 do
    local x=d=='west' and 0 or d=='east' and w-1 or n;local y=d=='north' and 0 or d=='south' and h-1 or n
    local okL,lx,ly=pcall(Coll.connectionLanding,dd,conn,key,x,y)
    if okL and lx and dd.midLayout and dd.midLayout.collAt then
     local wa,wb=Coll.isWaterOn(def,x,y),Coll.isWaterOn(dd,lx,ly)
     if wa and wb then free.water[#free.water+1]={x,y}
     elseif not wa and not wb and Coll.isWalkable(x,y) then
      Player.surfing=false
      local c=dd.midLayout:collAt(lx,ly);if c==0 or c==false then free.land[#free.land+1]={x,y} end end
    end
   end
   if #free.land+#free.water==0 then print('[CRS none]',id,d,to) end
   for _,kind in ipairs{'land','water'} do local f=free[kind]
    if #f>0 then
     local x,y=unpack(f[math.ceil(#f/2)])
     assert(Map.load(nil,game,id,{x=x,y=y,facing=key}));Player.reset(x,y,key);if kind=='water' then Player.surfing=true end
     U.wait(20);for _=1,900 do if C.active then break end;U.wait(1) end;U.wait(settle)
     local flat,worst,at,crossed,black=0,0,0,false,0
     for n=1,90 do
      if not crossed then table.insert(game.input.pressQueue,key);game.input.state[key]=true else game.input.state[key]=false end
      U.wait(1);local dt=love.timer.getDelta()*1000
      if dt>worst then worst,at=dt,n end;if not C.active then flat=flat+1 end
      if Map.current~=id then crossed=true end
     end
     game.input.state[key]=false
     print(string.format('[CRS] %s %s %s %s %d %d crossed=%s flat=%d worst=%.0f at=%d end=%s',id,d,to,kind,x,y,tostring(crossed),flat,worst,at,tostring(Map.current)))
     if not crossed or flat>0 then U.shot(game,string.format('%s/%s-%s-%s.png',dir,id,d,kind)) end
    end
   end
  end,debug.traceback)
  if not ok then print('[CRS error]',id,d,to,(tostring(err):gsub('\n',' | '))) end
 end end
 print('[EM QA] done');love.event.quit()
end
