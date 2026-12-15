-- The follow camera at given places: CAM_CASES="EM_MAP,x,y;EM_MAP,x,y" CAM_LEVEL=7
return function(game)
 io.stdout:setvbuf('line')
 local U=dofile('tests/drivers/util.lua');local dir=assert(os.getenv('SHOT_DIR'))
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 love.window.setMode(960,540,{resizable=true,vsync=0})
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}})
 U.wait(90)
 local export=assert(game.mods.exports.emerald_3d_voxel_mod)
 local C=(export.gen3 or export.firered).camera;C.setLevel(tonumber(os.getenv("CAM_LEVEL")) or 7,game)
 local S=export.lib.require('Gen3Scene');local Clear=export.lib.require('Gen3CamClear');local Map=require('src.core.game3.map')
 local R=export.lib.require('Voxel3D')
 local function solid()
  for _,f in pairs(S)do if type(f)=='function' then
   for i=1,60 do local n,v=debug.getupvalue(f,i);if not n then break end
    if n=='cache' and type(v)=='table' and v.solid then return v.solid end end end end
 end
 local n=0
 for m,x,y,w in (os.getenv('CAM_CASES')..';'):gmatch('([%w_]+),(%d+),(%d+),?(%d*);')do
  x,y=tonumber(x),tonumber(y)
  if pcall(function()assert(Map.load(nil,game,m,{x=x,y=y,facing='up'}))end) then
   U.wait(tonumber(os.getenv('EM_SETTLE')) or 220)
   local g=solid();local e=R.camera and R.camera.eye or {0,0,0}
   local t={}
   if g then for d=0,80,8 do t[#t+1]=math.floor(Clear.topAt(g,x*16+8,y*16+8+d)) end end
   local k={}
   for d=0,4 do local c=S.debugRaw(x,y+d);k[#k+1]=c and (c.shape and c.shape.kind or '?')..(c.column and '/col' or '')..(c.bldModel and '/bld' or '')..':'..string.format('%x',c.mid) or '-' end
   print(string.format('[CAM] %s %d,%d g=%.0f eye=%.0f,%.0f,%.0f tops=%s kinds=%s',m,x,y,S.groundAt(x*16+8,y*16+8),e[1]-x*16,e[2],e[3]-y*16,table.concat(t,','),table.concat(k,' ')))
   n=n+1;U.shot(game,string.format('%s/c%03d.png',dir,n));U.wait(2)
  else print('[CAM] load failed',m)end
 end
 print('[EM QA] done');love.event.quit()
end
