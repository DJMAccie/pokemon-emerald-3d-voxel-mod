-- Only visible, full-colour wild encounters opt in to a field model. Keep the 2D fallback.
local extra=dofile('wilds/data/wild_extras.lua')
local fromNational={[377]=401,[378]=402,[379]=403,[380]=407,[381]=408,[382]=404,[383]=405,[384]=406,[385]=409,[386]=410}
local toNational={}
for nat,id in pairs(fromNational)do toNational[id]=nat end
local settings={}
local caught=false
local function noOp() end
local function canvas()return{setFilter=noOp}end
love={graphics={newCanvas=canvas,push=noOp,pop=noOp,setCanvas=noOp,clear=noOp,setColor=noOp,draw=noOp,ellipse=noOp,setShader=noOp,newShader=canvas,setScissor=noOp}}
local Pokemon={national=function(s)return toNational[s]or s end}
package.loaded['src.core.game3.pokemon']=Pokemon
package.loaded['src.core.game3.collision']={isGrass=function()return true end}
package.loaded['src.core.game3.dex']={isCaught=function()return caught end}
package.loaded['src.core.game3.map']={}
local mod={options={get=function(_,k)return settings[k] end}}
local actors={base=810000,sprites={[1]={image={},width=16,height=16,frameCount=9,quads={}}}}
actors.sprite=function(id)actors.sprites[id]=actors.sprites[1];return actors.sprites[1]end
local presentation=dofile('wilds/lib/gen3/presentation.lua')(mod,actors,{})
presentation.sprite=function()return 1 end
local g={session={}}
local n=0
local function check(r,wanted)
 presentation.apply(r,g,extra.unique)
 assert(r.legendDex==wanted,('bad dex for %s expected %s got %s'):format(tostring(r.species),tostring(wanted),tostring(r.legendDex)))
 assert(r.graphicsId)
 n=n+1
end
local found=0
for dex in pairs(extra.unique)do
 local id=fromNational[dex] or dex
 local row={visible=true,species=id,terrain='land',shiny=true,personality=1234}
 check(row,dex)
 assert(row.shiny and row.personality==1234)
 found=found+1
end
assert(found==21)
for _,id in ipairs({1,149,248,373,376})do check({visible=true,species=id},nil)end
local r={species=407,visible=true}
for _,k in ipairs({'ambient','scenery','mon','trainer'})do
 check(r,380);r[k]=true;check(r,nil);r[k]=nil
end
r.visible=false;check(r,nil);r.visible=true
r.behavior='hidden';check(r,nil);r.behavior='idle'
settings.wild_silhouettes='all';check(r,nil)
settings.wild_silhouettes='undiscovered';check(r,nil);caught=true;check(r,380)
settings.wild_silhouettes='off';r.terrain='water'
settings.water_spawns='silhouettes';check(r,nil)
settings.water_spawns='hidden_silhouettes';check(r,nil)
settings.water_spawns='swimming_sprites';check(r,380)
settings.sprite_fade='faded';check(r,nil)
settings.sprite_fade='solid';settings.pokemon_grass_render_mode='immersed';r.terrain='land';check(r,380)
r.species=408;check(r,381)
presentation.sprite=function()return nil end;check(r,nil)
print('Presentation OK',n,'cases,',found,'unique dex entries')
