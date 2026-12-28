-- four bodies in a double battle: place, attack, hit, faint, hiding of the flat pictures; with the real AnimCoords of the engine
local root='.'
local function same(what,got,want)assert(tostring(got)==tostring(want),what..': '..tostring(got)..', not '..want)end
local made={}
local function inst(dex)local i={dex=dex,plays={}};function i:playContext(n)self.plays[#self.plays+1]=n;return true end;function i:playMove(m)self.plays[#self.plays+1]='move'..m;return true end;function i:update()return true end;function i:isFinished()return false end;function i:metrics()return{height=52,floor=0,radius=10,width=20}end;function i:draw()return true end;function i:release()self.gone=true end;made[dex]=i;return i end
local V={mod={exports={modelsEnabled=function()return true end,battleEnabled=function()return true end,models={apiVersion=2,newInstance=inst}},log={warn=print}}}
local cache={Voxel3D={vp={},eye={0,0,0},focus={0,0,1},tint={1,1,1}},Gen3FieldPixels={bodies=function(l)for _,b in ipairs(l)do b.draw({})end return true end},BodyPalette={body=function()end},Shadows={enabled=function()return false end}}
function V.require(n)if not cache[n]then cache[n]=assert(loadfile(root..'/lib/'..n..'.lua'))(V)end return cache[n]end
function V.data(n)return assert(loadfile(root..'/data/'..n..'.lua'))(V)end
local Coords=require('src.core.game3.battle.anim_coords')
local function b(id,sp)return{id=id,species=sp,mon={species=sp,hp=20}}end
local four={[0]=b(0,1),b(1,4),b(2,7),b(3,25)}
local st={double=true,player=four[0],enemy=four[1],battlers=four}
package.loaded['src.core.game3.battle']={_st=st,isActive=function()return true end}
package.loaded['src.core.game3.pokemon']={national=function(s)return s end}
local pres={};for i=0,3 do pres[i]={visible=true,scale=1}end
local Anim={shownBattler=function(_,b)return b end,present=function(k)return pres[Coords.idOf(k)]end,idOf=Coords.idOf,launchMove=function()end,faintMon=function()end,blinkMon=function()end}
package.loaded['src.core.game3.battle.anim']=Anim
package.loaded['src.core.game3.battle.moves']={numForName=function()end,get=function()return{category='physical'}end}
local M=V.require('Gen3StadiumModels');M.install()
local cam={arenaYaw=0}
M.update(1/60);M.draw({},cam,0,0,function()return 0 end)
local n=0;for k in pairs(M.owned)do n=n+1 end;same('bodies in 3D',n,4)
local back=M.hideNative();local h={};for i=0,3 do h[#h+1]=tostring(pres[i].battlerInvisible==true)end;same('flat pictures hidden',table.concat(h,' '),'true true true true');back()
local names={[0]=1,4,7,25}
for id=0,3 do Anim.launchMove(85,{attackerId=id,attackerSide=id%2==0 and'player'or'enemy'});M.update(1/60);local who={};for i=0,3 do local m=made[names[i]];if m and m.plays[#m.plays]=='move85'then who[#who+1]=i;m.plays={}end end;same('attack of '..id,table.concat(who,','),id)end
Anim.blinkMon(3);M.update(1/60);same('hit on 3',made[25].plays[#made[25].plays],'hit')
Anim.faintMon(2);M.update(1/60);same('faint of 2',made[7].plays[#made[7].plays],'faint')
st.double,st.battlers=false,nil;M.reset();M.update(1/60);M.draw({},cam,0,0,function()return 0 end);n=0;for k in pairs(M.owned)do n=n+1 end;same('bodies in a single battle',n,2)
print('four battlers ok')
