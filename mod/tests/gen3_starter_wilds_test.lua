-- The nine starters: 1 wild in 100 on every map with a wild table (wilds/lib/gen3/init.lua `sample`), only with all_species.
local STARTER={[1]='land',[4]='land',[7]='water',[152]='land',[155]='land',[158]='water',[252]='land',[255]='land',[258]='water'}
-- Base tables of the fake maps; species ids = national numbers, 300 = the map's own species.
local function slots(lo,hi)return{slots={{species=300,minLevel=lo,maxLevel=hi},{species=300,minLevel=lo+1,maxLevel=hi+2}}}end
local tables={EM_TEST={land=slots(20,24),water=slots(30,35)},EM_LOW={land=slots(2,3)},EM_ROUTE101={land=slots(2,3)}}
local function stub(name,t)package.loaded[name]=t end
stub('src.core.game3.mb',{id=function()end})
stub('src.core.game3.player',{cellX=0,cellY=0})
stub('src.core.game3.map',{current='EM_TEST',currentDef=function()end})
stub('src.core.game3.collision',{})
stub('src.core.game3.objects',{})
stub('src.core.game3.encounters',{ensureLoaded=function()end,tableFor=function(m)return tables[m]end})
stub('src.core.game3.pokemon',{name=function(s)return'P'..s end,keyName=function(s)return'P'..s end,national=function(s)return s end,speciesFromNational=function(n)return n end})
stub('src.core.game3.field',{interact=function()end})
stub('src.mods.Gen3Compat',{worldBusy=function()return false end})
stub('src.core.game3.dex',{isCaught=function()return false end})
stub('src.core.game3.summary_data',{})
love={math={random=math.random}}
local opts={all_species=true,water_spawns='swimming_sprites',enable_idle=true}
local fake={
 actors="return function() return {rows={},add=function()end,clear=function()end} end",
 settings='return function() return {} end',
 sheets='return function() return {} end',
 presentation='return function() return {sprite=function() return 1 end} end',
 followers='return function() return {rows={}} end',
 flyers='return function() return {reset=function()end} end',
 catching='return function() return {} end',
 identity='return function() return {assign=function(r) return r end} end',
}
local hooks,pick={},nil
local mod={exports={},options={get=function(_,k)return opts[k]end},hooks={wrap=function(_,name,f)hooks[name]=f end},log={info=function()end},
 read=function(_,path)
  local name=path:match('^wilds/lib/gen3/(.+)%.lua$')
  if name and fake[name]then return fake[name]end
  if path=='wilds/lib/shared_simulation.lua'then return'return{new=function(o) capture(o.pick) return{}end}'end
  local f=io.open(path,'rb');if not f then return end;local s=f:read('*a');f:close();return s
 end}
_G.capture=function(f)pick=f end
assert(loadfile('wilds/lib/gen3/init.lua'))()(mod)
mod.exports.sharedSpawns.configure({role='host',session='t',request=function()end})
local sample=assert(pick,'sample not handed to the simulation')

local checks,total=0,8
local function check(ok,what)assert(ok,what);checks=checks+1 end
local N=200000
-- `n` rolls of `roll`; every starter must be on its terrain and inside lo..hi
local function count(n,roll,terrain,lo,hi)
 local found,seen,bad=0,{},nil
 for _=1,n do
  local e=roll();local t=e and STARTER[e.species]
  if t then
   found=found+1;seen[e.species]=(seen[e.species]or 0)+1
   if terrain=='water'and t~='water'then bad='land starter on water: '..e.species end
   if lo and(e.level<lo or e.level>hi)then bad='level '..e.level end
  end
 end
 assert(not bad,bad)
 return found,seen
end
local function kinds(seen)local k=0;for _ in pairs(seen)do k=k+1 end;return k end
math.randomseed(61)
local found,seen=count(N,function()return sample('EM_TEST','land')end,'land',20,26)
check(found>=N*.008 and found<=N*.012,'land share '..found)
check(kinds(seen)==9,'not all nine on land')
for nat,c in pairs(seen)do assert(c>found/9*.7 and c<found/9*1.3,'uneven '..nat..' '..c)end
found,seen=count(N,function()return sample('EM_TEST','water')end,'water',30,37)
check(found>=N*.008 and found<=N*.012 and kinds(seen)==3,'water share '..found)
check(count(N,function()return sample('EM_LOW','land')end,'land',5,5)>0,'level floor 5')
check(count(N,function()return sample('EM_NONE','land')end,'land')==0 and count(1000,function()return sample('EM_LOW','water')end,'water')==0,'starter without a wild table')
-- the step encounters (encounter.species) take the same share
local own={speciesId=300,level=21}
found=count(N,function()local e=hooks['encounter.species'](function()return own end,own,{mapId='EM_TEST',terrain='grass'});return{species=e.speciesId,level=e.level}end,'land',20,26)
check(found>=N*.008 and found<=N*.012,'step share '..found)
opts.all_species=false
check(count(N,function()return sample('EM_TEST','land')end,'land')==0,'starter with all_species off')
opts.all_species=true
-- the rule is the only source: no fixed rows left
local rows=0
for _,a in pairs(dofile('wilds/data/wild_extras.lua').maps)do
 for _,list in pairs(a)do for _,r in ipairs(list)do if STARTER[r[1]]then rows=rows+1 end end end
end
check(rows==0,'fixed starter rows: '..rows)
print(checks..'/'..total..' checks passed')
