-- POKEPORT_DRIVER script: what a new player gets, with every option of the mod and the engine at its default.
-- Run it twice on one QA profile: EM_PHASE=new (new game in the truck, walk, warp to Littleroot, walk, save) and
-- EM_PHASE=load (continue from the title, compare place and party, walk again).
return function(game)
 local U=dofile('tests/drivers/util.lua')
 local dir=assert(os.getenv('SHOT_DIR'));local phase=os.getenv('EM_PHASE') or 'new'
 assert((love.filesystem.getIdentity()=='pokemon-love2d-rseqa' or love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa%-p%d$')),'refusing a non-QA identity')
 local bad=0
 local function check(ok,label) print((ok and 'PASS ' or 'FAIL ')..label);if not ok then bad=bad+1 end;return ok end
 local function finish() print('[EM QA] done '..phase..' fails '..bad);love.event.quit(bad==0 and 0 or 1);U.wait(10) end
 for _=1,900 do if game.phase=='boot' and game.boot then break end;U.wait(1) end
 check(game.boot~=nil,'boot screen reached')
 local export=(game.mods and game.mods.exports or {}).emerald_3d_voxel_mod
 check(export~=nil,'mod is on without touching a setting')
 local ns=export and (export.gen3 or export.firered);local C=ns and ns.camera
 local Map=require('src.core.game3.map');local Player=require('src.core.game3.player')
 local function where(tag)
  local s=game.session or {};print('[EM new]',tag,'map',Map.current and Map.current.id or s.mapId or s.map or '?','cell',Player.cellX,Player.cellY,'level',C and C.level,'active',C and C.active)
 end
 local function settle(n) U.wait(60);for _=1,900 do if not C or C.active then break end;U.wait(1) end;U.wait(n or 40) end
 -- walk in a direction that is free: true once the cell changed
 local function walk()
  for _,d in ipairs({'down','left','right','up'}) do
   local x,y=Player.cellX,Player.cellY;U.hold(game,d,40);U.wait(20)
   if Player.cellX~=x or Player.cellY~=y then return true,d end
  end
  return false
 end
 if phase=='new' then
  game:_handleBootAction({action='new_game',name='MAY',gender=1})
  settle();where('start');U.shot(game,dir..'/new_1_start.png')
  check(pcall(function() assert(Map.load(nil,game,'EM_LITTLEROOT_TOWN',{x=10,y=12,facing='down'})) end),'Littleroot loads')
  pcall(Player.reset,10,12,'down');settle(120);where('littleroot');U.shot(game,dir..'/new_2_littleroot.png')
  local ok,d=walk();check(ok,'the player walks ('..tostring(d)..')')
  local S=require('src.core.game3.runtime').getSession()
  require('src.core.game3.party').giveMon(S,require('src.core.game3.constants').of('emerald'):require('species','SPECIES_TREECKO'),5,'TREECKO')
  check(#S.party==1,'a Treecko in the party')
  where('save');check(game:saveGame()~=false,'saveGame wrote the slot')
  local f=assert(io.open(dir..'/place.lua','w'));f:write(string.format('return {%d,%d}',Player.cellX,Player.cellY));f:close()
 else
  local want=dofile(dir..'/place.lua')
  game:_handleBootAction({action='continue'});settle(120);where('continue')
  local S=require('src.core.game3.runtime').getSession()
  check(Player.cellX==want[1] and Player.cellY==want[2],'same place as saved ('..want[1]..','..want[2]..')')
  check(S and S.party and #S.party==1,'party is back')
  U.shot(game,dir..'/load_1.png');local ok=walk();check(ok,'the player walks after loading')
  U.wait(60);U.shot(game,dir..'/load_2.png')
 end
 finish()
end
