-- Contact sheets of the overworld sprites: every water Pokemon, 30 species from the 3D model and as the menu icon (same scale),
-- all 386 icons. EM_EXTRAS_FILE=$PWD/mod/wilds/data/wild_extras.lua EM_DRIVER=<this file> tools/qa_tryp.sh "<files>" <abs out> "-" 7 0 60
return function(game)
 local U=dofile('tests/drivers/util.lua');local dir=assert(os.getenv('SHOT_DIR'))
 assert(love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa'),'refusing a non-QA identity')
 game:_handleBootAction({action='new_game',name='MAY',gender=1,start={map='EM_LITTLEROOT_TOWN',x=10,y=10,facing='down'}})
 U.wait(60)
 local ex=game.mods.exports.emerald_3d_voxel_mod
 for _=1,240 do local st=ex.status and ex.status();if st and(st.state=='ready'or st.state=='failed')then break end U.wait(30)end
 local Pk=require('src.core.game3.pokemon');local Enc=require('src.core.game3.encounters');Enc.ensureLoaded()
 local seen,list={},{}
 local function add(nat)if nat and not seen[nat]then seen[nat]=true;list[#list+1]=nat end end
 for id in pairs(game.data.maps)do
  local t=Enc.tableFor(id);local a=t and t.water
  for _,e in ipairs(a and(a.slots or a.mons or a)or{})do add(Pk.national(tonumber(e.species or e[1])))end
 end
 for _,m in pairs(dofile(assert(os.getenv('EM_EXTRAS_FILE'),'EM_EXTRAS_FILE')).maps)do for _,r in ipairs(m.water or{})do add(r[1])end end
 table.sort(list);print('[spr] water species',#list,table.concat(list,' '))
 local S=ex.sheets
 local function board(name,ids,cols,cell,rows)
  local cv=love.graphics.newCanvas(cols*cell,math.ceil(#ids/cols)*cell*#rows)
  local gids={}
  for _,nat in ipairs(ids)do
   local sp=Pk.speciesFromNational(nat)
   for _=1,3000 do local g=ex.resolveGen3Sprite(sp,name=='water'and'water'or nil,false);if ex.gen3SpriteReady(g)then gids[nat]=g;break end U.wait(1)end
  end
  love.graphics.push('all');love.graphics.reset();love.graphics.setCanvas(cv);love.graphics.clear(.31,.47,.88,1)
  local none={}
  for i,nat in ipairs(ids)do
   local spr=gids[nat]and ex.gen3Actors.sprites[gids[nat]]
   if not(spr and spr.hd)then none[#none+1]=nat else spr=spr.hd
    local z=2*spr.unit;for r,row in ipairs(rows)do love.graphics.draw(spr.image,spr.quads[row],((i-1)%cols)*cell+math.floor((cell-spr.width*z)/2),(math.floor((i-1)/cols)*#rows+r)*cell-spr.height*z-2,0,z,z)end end
  end
  love.graphics.pop();print('[spr] '..name..' without hd:',#none,table.concat(none,' '))
  local f=io.open(dir..'/'..name..(name=='water'and#ids==20 and'_icon'or'')..'.png','wb');f:write(cv:newImageData():encode('png'):getString());f:close()
 end
 board('water',list,12,110,{0,2})
 local some={1,4,5,6,276,277,16,18,25,24,130,143,149,95,208,129,257,260,306,321,350,373,376,382,383,384,10,172,285,359}
 board('some_model',some,15,100,{2})
 S.get=function()end
 board('some_icon',some,15,100,{2})
 local all={};for i=1,386 do all[i]=i end
 board('icons',all,24,100,{0})
 board('water',{7,60,72,73,129,130,131,183,278,279,283,284,318,319,320,321,349,350,370,382},10,110,{0,2})
 print('[EM QA] done');love.event.quit()
end
