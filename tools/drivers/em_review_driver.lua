-- QA driver for tools/review_sweep.sh: visit every Emerald map once, at level 4 and 7, and print one line per view.
--   EM_PART=1/8 (every 8th map, starting at the 1st) or EM_ONLY=EM_A,EM_B; EM_LEVELS file from qa_tryp; EM_BUDGET=<s> stops in time.
--   EM_SETTLE=600 waits that many frames before a view is timed: the scenery around the map is then built (default 50, 25).
-- The player stands where a visitor arrives: the walkable cell nearest to the map's first warp, and on a large outdoor
-- map also the one nearest to the centre (view 'mid'). Lines:
--   [REV begin] <map>                          (log lines up to [REV end] belong to this map)
--   [REV] <map> <view> <level> x y active=<b> native=<b> ready=<frames until 3D> dt=<median>/<p95> draw=<median ms CPU> lua=<MB> tex=<MB> img=<n> shot=<b>
-- active=false with native=true: the mod leaves this map to the original 2D on purpose.
return function(game)
 io.stdout:setvbuf('line')
 local U=dofile('tests/drivers/util.lua')
 local dir=assert(os.getenv('SHOT_DIR'));local t0=love.timer.getTime()
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 love.window.setMode(960,540,{resizable=true,vsync=0})
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}})
 U.wait(90)
 local export=assert((game.mods and game.mods.exports or {}).emerald_3d_voxel_mod,'mod not loaded')
 local C=assert((export.gen3 or export.firered).camera,'no gen3 camera');local Scene=export.lib.require('Gen3Scene')
 if os.getenv('EM_TOUR') then export.lib.require('Gen3SceneOptions').tour:setIndex(2,game) end
 if os.getenv('EM_HOUR') and export then local h=tonumber(os.getenv('EM_HOUR'));export.lib.require('DayNight').hours=function()return h end end -- EM_HOUR=13: daylight whatever the clock says
 local Map=require('src.core.game3.map');local Player=require('src.core.game3.player');local Coll=require('src.core.game3.collision')
 local maps=game.data.maps;local all={}
 for id,def in pairs(maps) do if type(id)=='string' and id:match('^EM_') and type(def)=='table' then all[#all+1]=id end end
 table.sort(all);print('[REV maps]',#all)
 if os.getenv('EM_LIST') then for _,id in ipairs(all) do print('[REV map]',id) end;love.event.quit();return end
 local ids={};local part,of=(os.getenv('EM_PART') or '1/1'):match('(%d+)/(%d+)')
 if (os.getenv('EM_ONLY') or '')~='' then for id in os.getenv('EM_ONLY'):gmatch('[^,]+') do ids[#ids+1]=id end
 else for i,id in ipairs(all) do if (i-1)%tonumber(of)==tonumber(part)-1 then ids[#ids+1]=id end end end
 local levels=os.getenv('EM_LEVELS') and dofile(os.getenv('EM_LEVELS')) or {4,7}
 local function near(cx,cy,w,h) -- nearest walkable cell that is no warp
  local best,bd
  for y=0,h-1 do for x=0,w-1 do local d=(x-cx)^2+(y-cy)^2
   if (not bd or d<bd) and Coll.isWalkable(x,y) and not Coll.warpAt(x,y) then best,bd={x,y},d end end end
  return best
 end
 local drawn,cpu=Scene.draw,{}
 Scene.draw=function(...) local t=love.timer.getTime();local r=drawn(...);cpu[#cpu+1]=(love.timer.getTime()-t)*1000;return r end
 local function med(t,q) if #t==0 then return -1 end;table.sort(t);return t[math.max(1,math.ceil(#t*(q or .5)))] end
 for _,id in ipairs(ids) do
  if love.timer.getTime()-t0>(tonumber(os.getenv('EM_BUDGET')) or 1e9) then print('[REV stop] out of time before',id);break end
  print('[REV begin]',id)
  local ok,err=xpcall(function()
   local def=maps[id];local lay=Map.ensureMidLayout(game,id,def)
   local w,h=lay and (lay.trueWidth or lay.width) or 1,lay and (lay.trueHeight or lay.height) or 1
   local wp=def.warps and def.warps[1];local wx,wy=tonumber(wp and wp.x) or math.floor(w/2),tonumber(wp and wp.y) or math.floor(h/2)
   assert(Map.load(nil,game,id,{x=wx,y=wy,facing='down'}))
   local views={{'in',near(wx,wy+.1,w,h) or {wx,wy}}}
   if w*h>=900 and wp then views[2]={'mid',near(math.floor(w/2),math.floor(h/2),w,h) or {wx,wy}} end
   -- a dark cave stays 2D until Flash is used: one view as it is, the rest lit
   if def.cave==1 and (game.session.flashLevel or 0)>0 then table.insert(views,1,{'dark',views[1][2]}) end
   for _,v in ipairs(views) do
    local x,y=v[2][1],v[2][2]
    if v[1]=='mid' then assert(Map.load(nil,game,id,{x=x,y=y,facing='down'})) end
    pcall(Player.reset,x,y,'down')
    if v[1]~='dark' and (game.session.flashLevel or 0)>0 then local F=require('src.core.game3.field_view');F.setFlashLevel(0);F.setFlashRadius(5000);game.session.flashLevel=0 end
    for n,level in ipairs(v[1]=='dark' and {levels[1]} or levels) do
     C.setLevel(level,game);C.yaw=tonumber(os.getenv('EM_YAW')) or 0;U.wait(2)
     local ready=0;local native=Scene.nativeRequired(game)
     while not C.active and ready<(native and 120 or 900) do U.wait(1);ready=ready+1 end
     U.wait(tonumber(os.getenv('EM_SETTLE')) or n==1 and 50 or 25);native=Scene.nativeRequired(game)
     local dt={};cpu={};for _=1,30 do U.wait(1);dt[#dt+1]=love.timer.getDelta()*1000 end
     local s=love.graphics.getStats()
     if os.getenv('EM_GC') then collectgarbage();collectgarbage() end -- lua= is then what is really kept, for a leak check
     local active=C.active;local shot=U.shot(game,string.format('%s/%s-%s-%d.png',dir,id,v[1],level))
     print(string.format('[REV] %s %s %d %d %d active=%s native=%s ready=%d dt=%.1f/%.1f draw=%.1f lua=%d tex=%d img=%d shot=%s',id,v[1],level,x,y,
      tostring(active),tostring(native),ready,med(dt),med(dt,.95),med(cpu),collectgarbage('count')/1024,s.texturememory/1048576,s.images,tostring(shot==true)))
    end
   end
  end,debug.traceback)
  if not ok then print('[REV error]',id,(tostring(err):gsub('\n',' | '))) end
  print('[REV end]',id)
 end
 print('[EM QA] done')
 love.event.quit()
end
