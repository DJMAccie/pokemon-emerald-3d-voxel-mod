-- Playing with others: what the mod must leave alone where two games are linked, and what it draws there.
local Load=assert(loadfile('tests/modload.lua'))()
local checks,total=0,29
local function check(ok,what)assert(ok,what);checks=checks+1 end
local function stub(name,t)package.loaded[name]=t;return t end
local function source(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end

-- 1. the A button and the catch keys (wilds/lib/gen3/init.lua)
local Map=stub('src.core.game3.map',{current='EM_ROUTE101',currentDef=function()end})
local Player=stub('src.core.game3.player',{cellX=5,cellY=5,facing='down',update=function()end})
local person,remote
local Objects=stub('src.core.game3.objects',{at=function(x,y)return person and x==5 and y==6 end,blocks=function(x,y)return remote and x==5 and y==6 end})
local talked=0
local Field=stub('src.core.game3.field',{interact=function()talked=talked+1;return'engine'end})
stub('src.core.game3.mb',{id=function()end});stub('src.core.game3.collision',{});stub('src.core.game3.encounters',{ensureLoaded=function()end,tableFor=function()end})
stub('src.mods.Gen3Compat',{worldBusy=function()return false end})
stub('src.core.game3.dex',{});stub('src.core.game3.link.link_players',{isLinkRoom=function(m)return m=='EM_TRADE_CENTER'or m=='EM_BATTLE_COLOSSEUM_2P'end})
local Pokemon=stub('src.core.game3.pokemon',{name=function(s)return'P'..s end,national=function(s)return s end,types=function()return{0,0}end,playerSecretId=function(s)return s.secretId or 0 end})
local fake={
 actors='return function()return{rows={},clear=function()end}end',settings='return function()return{}end',sheets='return function()return{}end',
 presentation='return function()return{sprite=function()return 1 end}end',flyers='return function()return{reset=function()end}end',
 followers='return function()return{rows={{mon={species=25},cellX=5,cellY=6}}}end',catching='return function(_,_,_,b)busyOf(b)return{}end',
 identity='return function()return{assign=function(r)return r end}end'}
local queued,busy=0,nil
_G.busyOf=function(b)busy=b end
local mod={exports={},options={get=function()return true end},hooks={wrap=function()end},log={info=function()end},world={game={session={}},queueScript=function()queued=queued+1 end},
 read=function(_,path)local name=path:match('^wilds/lib/gen3/(.+)%.lua$');return name and fake[name]or source(path)end}
love={math={random=math.random}}
assert(loadfile('wilds/lib/gen3/init.lua'))()(mod)
check(Field.interact({})==true and queued==1 and talked==0,'the follower answers when nobody stands there')
person=true;check(Field.interact({})=='engine'and talked==1,'a person comes first')
person,remote=nil,true;check(Field.interact({})=='engine'and talked==2,'a trainer from another game comes first')
remote=nil
for _,m in ipairs{'EM_TRADE_CENTER','EM_BATTLE_COLOSSEUM_2P','EM_UNION_ROOM','EM_UNION_ROOM_PLAZA'}do Map.current=m;check(busy(),'no throwing in '..m)end
check(Field.interact({})=='engine'and queued==1,'no follower talk in a link room')
Map.current='EM_ROUTE101';check(not busy(),'throwing on a route')

-- 2. a wild Pokemon that is shiny here is shiny in the game of a friend, and Mew and Deoxys can be traded
local Real=require('src.core.game3.summary_data')
local session={trainerId=0x1234,secretId=0xBEEF,party={},name='RED'}
mod.world.game={session=session}
local wild
local Battle=stub('src.core.game3.battle',{start=function(o)wild=o.foe;return true end,isActive=function()return false end})
stub('src.core.game3.battle_bridge',{startWild=function(_,_,foe)return Battle.start({wild=true,foe=foe})end})
mod.world.startWildBattle=function(_,species,level)return require('src.core.game3.battle_bridge').startWild(mod,mod.world.game,{species=species,level=level})end
local Identity=assert(loadfile('wilds/lib/gen3/identity.lua'))()(mod)
local low=0x0101;local high=bit.bxor(low,bit.bxor(0x1234,0xBEEF),3)
check(Identity.assign({personality=high*65536+low}).shiny==true,'shiny for this trainer')
check(Identity.assign({personality=low*65536+low}).shiny==false,'not shiny for this trainer')
for i=1,2000 do local row=Identity.assign({});assert(row.shiny==Real.isShiny({personality=row.personality,otId=0x1234,otSecretId=0xBEEF}))end
Identity.begin({species=151,level=30,personality=7,shiny=false});check(wild.modernFatefulEncounter==true,'Mew in a wild battle')
Identity.begin({species=25,level=5,personality=7,shiny=false});check(wild.modernFatefulEncounter==nil and wild.personality==7,'others stay as they are')
local caught
stub('src.core.game3.bag',{});stub('src.core.game3.storage',{})
stub('src.core.game3.party',{giveMon=function(_,species,level)return true,nil,{species=species,level=level}end})
stub('src.core.game3.battle.catching',{tryCatch=function()return true,3 end,storeCaught=function(_,foe)caught=foe.mon;return{success=true}end})
local Catch=assert(loadfile('wilds/lib/gen3/catching.lua'))()(mod,{spawns={}},{rows={}},busy)
for species,want in pairs{[151]=true,[410]=true,[25]=false}do
 assert(Catch.resolve(mod.world.game,{species=species,level=30,personality=99,shiny=true},4))
 check((caught.modernFatefulEncounter or false)==want and caught.isShiny==true and caught.personality==99,'caught '..species)
end

-- 3. TOUR stops when a link opens, and comes back after it
local Tour=Load.load('TourMode',{DebugWalk={on=function()return false end}})
local save=function()return true end
local Game3=stub('src.core.Game3',{saveGame=save})
local print=print;_G.print=function()end
Tour.update(true);check(Game3.saveGame~=save and Game3.saveGame()==false,'TOUR refuses to save')
local open=true;require('src.core.game3.link').link={isOpen=function()return open end}
Tour.update(true);check(Game3.saveGame==save,'saving works while two games are linked')
open=false;for _=1,31 do Tour.update(true)end;check(Game3.saveGame~=save,'TOUR goes on after it');Tour.update(false)

-- 4. battles: only the picture changes, never the state of a link battle
local V=Load.namespace(setmetatable({},{__index=function()return setmetatable({},{__index=function()return function()end end})end}))
local fainted,launched=0,0
stub('src.core.game3.battle.anim',{idOf=function(k)return k=='player'and 0 or k=='enemy'and 1 or k end,launchMove=function()launched=launched+1 end,faintMon=function()fainted=fainted+1 end,blinkMon=function()end})
local Models=assert(loadfile('lib/Gen3StadiumModels.lua'))(V)
Models.install();Models.active=true
local Anim=require('src.core.game3.battle.anim')
Anim.launchMove(33,{attackerId=3,attackerSide='enemy'});check(Models.pendingMove.side=='enemy2' and launched==1,'the third and fourth Pokemon have no model that attacks')
Anim.launchMove(33,{attackerId=1,attackerSide='enemy'});check(Models.pendingMove and Models.pendingMove.move==33 and launched==2,'the first two have')

-- 5. the view: 2D in the Union Room, and the mouse and key 3 in a menu
local hooks,drawn,shown={},nil,nil
local FieldView=stub('src.core.game3.field_view',{draw=function()drawn='2D'end})
stub('src.core.game3.display',{present=function()end});stub('src.render.Tilt',{})
local menu=false;stub('src.ui.game3.hud',{isMenuOpen=function()return menu end})
local relative,pressed=false,nil
love={window={hasFocus=function()return true end},mouse={getRelativeMode=function()return relative end,setRelativeMode=function(v)relative=v end},keyboard={isDown=function()return false end},
 mousemoved=function()end,mousepressed=function()shown='engine'end,mousereleased=function()end}
local quiet=setmetatable({},{__index=function(_,name)
 if name=='ModSetting'then return{new=function()return{setIndex=function(s,i)s.at=i-1 end,get=function(s)return s.at or 6 end,read=function()end,schema=function()return{}end,sync=function()end}end}end
 if name=='RenderRecovery'then return{new=function()return{ready=function()return true end,succeeded=function()end,update=function()end,reset=function()end,failed=function(_,e)error(e)end}end}end
 if name=='Gen3Scene'then return{draw=function()drawn='3D';return true end,nativeRequired=function()return false end}end
 if name=='Gen3SceneOptions'then return{settings={},update=function()end}end
 if name=='Gen3FlyOver'then return{install=function()return function()end end,frame=function()end,active=function()return false end}end
 if name=='CameraSettings'then return{invertY={get=function()return false end}}end
 return setmetatable({},{__index=function(_,k)
  if k=='setting'or k=='props'or k=='surfaces'or k=='arenaFill'or k=='spriteLight'then return{schema=function()return{}end,key=k}end
  return function()return function()end end end})
end})
local W=Load.namespace(quiet)
W.mod={id='e3d',exports={},options={define=function(_,t)return t end},hooks={wrap=function(_,n,f)hooks[n]=f end},events={on=function()end},input={press=function(_,_,b)pressed=b;return b end,release=function()end}}
local Camera=assert(loadfile('lib/Gen3Integration.lua'))(W)
Camera.install()
local game={phase='field',session={}}
FieldView.draw(game,1,1);check(drawn=='3D','3D on a route')
Map.current='EM_UNION_ROOM_PLAZA';FieldView.draw(game,1,1);check(drawn=='2D','trainers of Gen 1 and 2 are only drawn in 2D')
Map.current='EM_TRADE_CENTER';FieldView.draw(game,1,1);check(drawn=='3D','the trade room is 3D')
local function tick()hooks['core.update'](function()end,game,1/60)end
local function key()return hooks['input.key'](function()return'engine'end,game,{key='3',phase='pressed'})end
tick();check(relative==true,'the mouse looks around')
menu=true;tick();check(relative==false and key()=='engine','a menu has the mouse and key 3')
love.mousepressed(1,1,1,false);check(pressed=='a'and shown==nil,'a click in a menu is still A')
menu=false;tick();check(relative==true and key()==true,'after it as before')
Map.current='EM_UNION_ROOM';tick();check(relative==false,'nothing to look around at in 2D')
_G.print=print
print(checks..'/'..total..' checks passed')
assert(checks==total)
