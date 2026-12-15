-- The start of a battle, one picture every 20 frames.
-- EM_GENDER=0|1 EM_WIN=1280x720 EM_AT=EM_ROUTE101,8,10 EM_TRAINER=318 or EM_SAFARI=1 (else wild) EM_T=last frame
return function(game)
 local U=dofile('tests/drivers/util.lua')
 local dir=assert(os.getenv('SHOT_DIR'));assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa%-p%d$'))
 local g=tonumber(os.getenv('EM_GENDER')) or 1
 local w,h=(os.getenv('EM_WIN') or '1280x720'):match('(%d+)x(%d+)')
 love.window.setMode(tonumber(w),tonumber(h),{resizable=true})
 local m=os.getenv('EM_AT') or 'EM_ROUTE101,8,10';local id,x,y=m:match('([^,]+),(%d+),(%d+)')
 game:_handleBootAction({action='new_game',name=g==1 and 'MAY' or 'BRENDAN',gender=g,start={map=id,tonumber(x),tonumber(y),x=tonumber(x),y=tonumber(y),facing='down'}})
 U.wait(90)
 local P=require('src.core.game3.pokemon');require('src.core.game3.party').giveMonToPlayer(game.session,P.speciesFromNational(255),12)
 local ex=game.mods.exports.emerald_3d_voxel_mod
 for i=1,120 do U.wait(30);local st=ex.status();if st.state=='ready' or st.state=='failed' then break end end
 if os.getenv('EM_TRAINER') then local id=tonumber(os.getenv('EM_TRAINER')) print('[TR] trainer',pcall(require('src.core.game3.battle_bridge').start,game.mods,game,require('src.core.game3.scripting.trainers').foeFromId(id),{wild=false,trainerId=id,fade=false}))
 else print('[TR] wild',pcall(require('src.core.game3.battle_bridge').startWild,game.mods,game,{species=P.speciesFromNational(263),level=3},{safari=os.getenv('EM_SAFARI') and true or nil})) end
 local Anim=require('src.core.game3.battle.anim')
 local Bt=ex.lib.require('Gen3Battle')
 for t=1,(tonumber(os.getenv('EM_T')) or 560) do
  U.wait(1)
  if t%40==0 and t>300 then U.tap(game,'a') end
  local s=Anim.stage and Anim.stage();local tp=s and s.trainer and s.trainer.player
  if t%20==0 and t>=120 then
   print('[TR]',t,'visible',tp and tp.visible,'x',tp and tp.x,'ox',tp and tp.ox,'oy',tp and tp.oy,'frame',tp and tp.frame,'active',Bt.active)
   if tp and tp.visible then U.shot(game,string.format('%s/t%d_%03d.png',dir,g,t)) end
  end
 end
 print('fallback '..tostring(Bt.fallbacks or 0))
 love.event.quit()
end
