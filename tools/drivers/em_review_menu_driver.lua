-- QA driver for the game review: open the start menu on the 3D field, open every entry, go back, and walk on.
--   EM_LEVEL=7 EM_DRIVER=<this file> tools/qa_tryp.sh "Gen3Scene.lua" <abs out> "-" 4 0 0
-- Prints [MENU] <entry> opened=<b> back=<b> active=<3D after closing>; shots menu.png and menu-<entry>.png.
return function(game)
 io.stdout:setvbuf('line')
 local U=dofile('tests/drivers/util.lua');local dir=assert(os.getenv('SHOT_DIR'))
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 love.window.setMode(960,540,{resizable=true,vsync=0})
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_OLDALE_TOWN',x=10,y=12,facing='down'}})
 U.wait(120)
 local export=assert(game.mods.exports.emerald_3d_voxel_mod,'mod not loaded')
 local C=(export.gen3 or export.firered).camera;C.setLevel(tonumber(os.getenv('EM_LEVEL')) or 7,game)
 export.lib.require('Gen3SceneOptions').tour:setIndex(2,game)
 local Flags=require('src.core.game3.scripting.flags');local Space=require('src.core.game3.scripting.space');local Menu=require('src.ui.game3.start_menu')
 local ids=require('src.ui.game3.screens').flags(game.session).IDS
 for _,n in ipairs{'SYS_POKEDEX_GET','SYS_POKEMON_GET','SYS_POKENAV_GET'} do print('[MENU] flag',n,ids[n],ids[n] and pcall(Flags.setFlag,Space.store,nil,ids[n],true)) end
 local Pk=require('src.core.game3.pokemon');local Party=require('src.core.game3.party')
 for _,n in ipairs{252,25,384} do Party.giveMonToPlayer(game.session,Pk.speciesFromNational(n),20) end
 local balls=tonumber(os.getenv('EM_BALLS')) or 0;if balls>0 then require('src.core.game3.bag').add(game.session.bag,4,balls) end
 for _=1,900 do if C.active then break end;U.wait(1) end;U.wait(60)
 U.shot(game,dir..'/walk.png')
 local function open() for _=1,6 do if Menu.isOpen() then return true end;U.tap(game,'start');U.wait(25) end;return Menu.isOpen() end
 if not open() then print('[MENU fail] start menu does not open') end
 U.shot(game,dir..'/menu.png')
 local entries={};for i,e in ipairs(Menu.ENTRIES or {}) do entries[i]=tostring(e.id or e.label or i) end;print('[MENU] entries',table.concat(entries,' '))
 for i,id in ipairs(entries) do if id~='exit' and id~='save' and Menu.ENTRIES[i].id then
  local ok,err=xpcall(function()
   assert(open(),'menu closed');Menu.cursor=i;U.wait(5);U.tap(game,'a');U.wait(110)
   local opened=not Menu.isOpen();U.shot(game,dir..'/menu-'..id..'.png')
   local n=0;while n<12 do U.tap(game,'b');U.wait(45);n=n+1;if game.phase=='field' and not Menu.isOpen() and C.active and n>2 then break end end
   print('[MENU]',id,'opened='..tostring(opened),'presses of B='..n,'active='..tostring(C.active))
  end,debug.traceback)
  if not ok then print('[MENU error]',id,(tostring(err):gsub('\n',' | '))) end
 end end
 for _=1,4 do U.tap(game,'b');U.wait(20) end
 local Player=require('src.core.game3.player');local x,y=Player.cellX,Player.cellY;local moved
 for _,d in ipairs{'left','right','up','down'} do U.hold(game,d,40);U.wait(20);if Player.cellX~=x or Player.cellY~=y then moved=true;break end end
 print('[MENU] walks after the menus',tostring(moved),'active',tostring(C.active));U.shot(game,dir..'/after.png')
 print('[EM QA] done');love.event.quit()
end
