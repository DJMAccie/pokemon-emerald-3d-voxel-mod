-- Friends who play near you, in 3D (lib/Gen3Friends): their names above their heads, the Pokemon behind them and the one that carries them.
local Load=assert(loadfile('tests/modload.lua'))()
local checks,total=0,17
local function check(ok,what)assert(ok,what);checks=checks+1 end
local function stub(name,t)package.loaded[name]=t;return t end

local Player=stub('src.core.game3.player',{px=160,py=160})
stub('src.core.game3.objects',{})
local figures,tags,drawn,scale={},{},nil,nil
local Tags=stub('src.ui.game3.link_tags',{sources=function()return tags and{byVobj=tags}or nil end,draw=function(list,_,x,y,w,h)drawn={n=#list,w=w,h=h};for i,a in ipairs(list)do drawn[i]={a.eventObject.virtualId,a.x+8,a.y-16,a.graphicsId}end end})
love={graphics=setmetatable({scale=function(x,y)scale={x,y}end},{__index=function()return function()end end})}
local Friends=stub('src.link3d.Friends',{})
local view={active=true,level=7,yaw=1,worldDirection=function(f)return f end}
local surf,asked={gid=950,scale=1.25,seat=10,deep=4,neck=true},nil
local V=Load.namespace({Voxel3D={size=function()return 480,320 end,project=function(x,y,z)return x,z-y end},Gen3Figures={count=function()return #figures end,get=function(i)return figures[i]end},Gen3Integration=view,
 Gen3SurfMount={sprite=function(who)asked=who;return surf end,seat=function(m,_,way,bob)return m.seat+(way=='down'and m.deep or 0),10,nil end}})
V.mod.exports={}
local M=assert(loadfile('lib/Gen3Friends.lua'))(V)
local canvas={getWidth=function()return 960 end,getHeight=function()return 640 end}

-- 1. names
local function figure(id,x,z,extra)
 local f={eo={virtualId=id},x=x,z=z,made=true,model={1,0,0,x+8, 0,1,0,0, 0,0,1,z+16, 0,0,0,1}}
 for k,v in pairs(extra or{})do f[k]=v end
 figures[#figures+1]=f
end
figure('friend1',100,120);figure(nil,110,120);figure('pet',120,120);figure('friend2',200,150);figure('friend3',300,150,{made=false,model=false});figure('friend4',160,700)
tags.friend1,tags.friend2,tags.friend3,tags.friend4={name='MAY'},{name='LEAF'},{name='RED'},{name='BLUE'}
check(M.names(canvas,240,160)==2 and drawn.n==2,'only who has a name, is drawn and is near')
check(drawn[1][1]=='friend1'and drawn[1][2]==54 and drawn[1][3]==(136-M.HEAD)/2,'above the head, in the measure of the 2D view')
check(drawn[1][4]==nil and drawn.w==240 and scale[1]==4 and scale[2]==4,'as big as in 2D')
figures[4]=nil;check(M.names(canvas,240,160)==1 and drawn.n==1,'who goes is gone')
figures={};figure('friend1',-40,120);drawn=nil;check(M.names(canvas,240,160)==0 and drawn==nil,'not beside the picture')
tags=nil;check(M.names(canvas,240,160)==0,'nobody has a name')
Tags.draw=function()error('no font')end;tags={friend1={name='MAY'}};figures={};figure('friend1',100,120);check(M.names(canvas,240,160)==1,'a mistake in the font does not stop the 3D')

-- 2. what the app asks for
local undo=M.install()
check(Friends.sprite(25)==nil and Friends.lead({})==nil,'the other half of the mod is not there')
V.mod.exports.resolveGen3Sprite=function(species,terrain,shiny)return species*10+(shiny and 1 or 0),terrain end
V.mod.exports.getActiveFollowerMon=function(game)return game.first end
check(Friends.sprite(25,true)==251 and Friends.sprite(25)==250,'the Pokemon behind him, shiny or not')
check(Friends.lead({first='PIKACHU'})=='PIKACHU','the one that follows us is the one that others see')
local friend,r,p={mon=130,shiny=true},{facing='down',raiseY=1},{raiseY=1}
check(Friends.mount(friend,r,p)==true and asked.species==130 and asked.shiny==true and p.carries,'his own Pokemon carries him')
check(p.graphicsId==950 and p.scale==1.25 and p.pull==10 and r.raiseY==1-14,'he sits on its back')
friend.hop,friend.len,friend.t=true,16,8;r.raiseY=-12;Friends.mount(friend,r,p);check(r.raiseY==-12-7,'half way of the jump: half as high')
view.active=false;check(Friends.mount(friend,r,p)==false,'in 2D the game draws what carries him')
view.active,surf=true,nil;check(Friends.mount(friend,r,p)==false,'no picture yet')
undo();check(Friends.sprite==nil and Friends.mount==nil and Friends.lead==nil,'gone with the mod')
package.loaded['src.link3d.Friends']=nil;check(type(M.install())=='function','the engine without our app has no friends')
print(checks..'/'..total..' checks passed')
assert(checks==total)
