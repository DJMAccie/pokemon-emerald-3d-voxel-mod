-- Stadium 2 models inside native Gen 3 battles
local V=...
local M={FINE=.2,FALL=2.2,owned={},drawing=false,active=false}
local StadiumModels=V.require('StadiumModels')
local BattleSpecies=V.require('BattleSpecies')
local Mat4=V.require('Mat4')
local R=V.require('Voxel3D')
local Pixels,Palette=V.require('Gen3FieldPixels'),V.require('BodyPalette')
local adapter
local ID={player=0,enemy=1,player2=2,enemy2=3}
local SIDE={[0]='player','enemy','player2','enemy2'}

-- battle() runs several times per frame, and require goes through the sandbox: look each module up once
local loaded={}
local function engine(name)
 local m=loaded[name]
 if not m then m=require(name);loaded[name]=m end
 return m
end

local moveRows={}
local function moveRow(name)
 local hit=moveRows[name]
 if hit~=nil then return hit or nil end
 local okM,Moves=pcall(engine,'src.core.game3.battle.moves')
 local num=okM and Moves.numForName and Moves.numForName(name)
 num=tonumber(num)
 moveRows[name]=num and {index=num,number=num} or false
 return moveRows[name] or nil
end

function M.battle()
 local Battle=engine('src.core.game3.battle')
 local st=Battle._st
 if not (st and Battle.isActive and Battle.isActive()) then return nil end
 adapter=adapter or {
  data={moves=setmetatable({},{
    __index=function(t,k) local row=moveRow(k); if row then rawset(t,k,row) end; return row end,
  }),pokemon={}},
  picFx={},
  hitSerial={player=0,enemy=0,player2=0,enemy2=0},
  fell={}, -- who fell down in the picture, and how long ago (s); the engine knows it before the attack is shown
  growInScale=function(self,b)
   local id=0;for side,n in pairs(ID)do if self[side]==b then id=n end end
   local ok,pres=pcall(engine('src.core.game3.battle.anim').present,id)
   if not (ok and type(pres)=='table') then return nil end
   if pres.substitute then return 0 end -- the doll stands there, as a flat picture
   local f=self.fell[SIDE[id]]
   if f and f.who==b and f.time<M.FALL then return nil end -- the clip of its fall
   if pres.visible==false then return 0 end
   local scale=tonumber(pres.scale) or 1
   if scale<.999 then return math.max(0,scale) end
   return nil
  end,
  fxFaintActive=function(self,b)for _,f in pairs(self.fell)do if f.who==b then return true end end return false end,
 }
 local State,Anim=engine('src.core.game3.battle.state'),engine('src.core.game3.battle.anim')
 for side,id in pairs(ID)do
  local bt=State.battler(st,id);bt=bt and Anim.shownBattler(id,bt);adapter[side]=bt
  local sp=bt and tonumber(bt.species or (bt.mon and bt.mon.species))
  local key=sp and BattleSpecies.speciesFor(bt)
  if type(key)=='string' and not adapter.data.pokemon[key] then
   local okN,nat=pcall(engine('src.core.game3.pokemon').national,sp)
   nat=okN and tonumber(nat) or (sp<=251 and sp or nil)
   if nat then adapter.data.pokemon[key]={dex=nat,index=nat} end
  end
 end
 return adapter
end

-- Where they stand: two in a line, or two pairs in the places of the cartridge (the first of each pair on the outer side).
M.WIDE={near=11,far=12}
function M.arena(cx,cz,yaw,b)
 local dx,dz=math.sin(yaw),-math.cos(yaw)
 local p,e=b and b.player2 and M.WIDE.near or 0,b and b.enemy2 and M.WIDE.far or 0
 local function at(along,side)return{cx+dx*along-dz*side,cz+dz*along+dx*side}end
 return{player=at(-18,-p),player2=at(-18,p),enemy=at(26,e),enemy2=at(26,-e)}
end

local PROXY={physical=33,special=52,status=45}
function M.moveSelector(move)
 move=tonumber(move)
 if not move then return nil end
 if move<=251 then return move end
 local ok,row=pcall(function() return require('src.core.game3.battle.moves').get(move) end)
 local cat=ok and type(row)=='table' and row.category or 'physical'
 return PROXY[cat] or PROXY.physical
end

function M.reset()
 StadiumModels.release()
 adapter=nil;M.owned={};M.active=false;M.pendingMove=nil
end

-- Gen 3 battles never flip battle.animPlaying, so this starts StadiumModels' move animation.
local function performPendingMove(b)
 local pending=M.pendingMove
 M.pendingMove=nil
 if not (pending and pending.move and b and next(M.owned or {})~=nil) then
  return false
 end
 local stadiumMove=M.moveSelector(pending.move) or pending.move
 local key="\0move:"..tostring(stadiumMove)
 b.data=b.data or {}
 b.data.moves=b.data.moves or {}
 b.data.moves[key]={index=stadiumMove,number=stadiumMove}
 local hadName,hadPlaying,hadAttacker=b.animName,b.animPlaying,b.animAttackerIsPlayer;b.animSide=pending.side
 b.animName,b.animPlaying,b.animAttackerIsPlayer=key,true,pending.player~=false
 StadiumModels.animWasPlaying=false
 local ok,err=pcall(StadiumModels.update,b,0)
 b.animName,b.animPlaying,b.animAttackerIsPlayer,b.animSide=hadName,hadPlaying,hadAttacker,nil
 if not ok then
  print('[emerald 3d] move animation: '..tostring(err))
  return false
 end
 M.lastMove={move=pending.move,stadiumMove=stadiumMove,player=pending.player~=false}
 return true
end

M.performPendingMove = performPendingMove

function M.update(dt)
 local b=M.battle()
 if not b then
  if M.active then M.reset() end
  return false
 end
 M.active=true
 for _,f in pairs(b.fell)do f.time=f.time+(tonumber(dt)or 0)end
 performPendingMove(b)
 local ok,err=pcall(StadiumModels.update,b,dt)
 if not ok then print('[emerald 3d] stadium update: '..tostring(err)) end
 return true
end

local contactMesh,contactImage
local function contactShadow(c,travel)
 if not V.require('Shadows').enabled() then return end
 if not contactImage then
  local data=love.image.newImageData(16,16)
  for y=0,15 do for x=0,15 do
   local d=math.sqrt(((x+.5-8)/8)^2+((y+.5-8)/8)^2)
   data:setPixel(x,y,.02,.025,.03,math.max(0,1-d*d)*.85)
  end end
  contactImage=love.graphics.newImage(data);contactImage:setFilter('linear','linear');data:release()
  contactMesh=R.newMesh({{-1,0,-1,0,0,1},{1,0,-1,1,0,1},{1,0,1,1,1,1},{-1,0,1,0,1,1}},{1,2,3,1,3,4})
 end
 if not contactMesh then return end
 M.contactDraws=(M.contactDraws or 0)+1
 M.lastContact=c
 local r=c.radius
 local lx,lz=(travel and travel[1] or 0),(travel and travel[3] or 0)
 local len=math.sqrt(lx*lx+lz*lz)
 local ox,oz=0,0
 if len>1e-6 then ox,oz=lx/len*r*.2,lz/len*r*.2 end
 R.withEffect('alpha',function()
  love.graphics.setColor(1,1,1,1)
  love.graphics.setDepthMode('always',false)
  R.draw(contactMesh,contactImage,Mat4.mul(Mat4.translate(c.x+ox,(c.y or 0)+.08,c.z+oz),
    Mat4.scale(r,1,r*.8)))
 end)
end

local function modelTint(t)
 if not t then return {1,1,1} end
 return {1-(1-(t[1] or 1))*.5,1-(1-(t[2] or 1))*.5,1-(1-(t[3] or 1))*.5}
end
-- The solid part of the bodies with the pixel look of the world (FINE: world units per texel; a body is smaller here).
-- Without the colours of its sprite while a flash or a ball colours it.
local sharp,eased
local function solid(placements,context,owned)
 local list={}
 for side,p in pairs(placements)do
  if p.flightHidden then owned[side]=true
  elseif p.instance then
   local a=p.actor
   local plain=context.flashing or (a.flash or 0)>0 or p.release or p.plasma or type(p.intake)=='table'and p.intake.active
   local palette,gain=Palette.body(p.instance,a.dex,a.variant=='shiny')
   list[#list+1]={instance=p.instance,model=p.modelMatrix,fine=M.FINE,palette=not plain and palette or nil,gain=gain,
    draw=function(vp)
     owned[side]=StadiumModels.draw(p,{viewProjection=vp,view=context.view,light=context.light,flashing=context.flashing},'opaque')or nil
    end}
  end
 end
 local ok=Pixels.bodies(list,context.tint)
 sharp=nil
 for _,s in ipairs(list)do if s.top then
  sharp=sharp or{1,0};sharp[1],sharp[2]=math.min(sharp[1],s.top-.03),math.max(sharp[2],s.bottom+.02)
 end end
 return ok
end
-- The part of the picture (0..1) with the battling bodies, which stays sharp; it glides along when one jumps.
function M.focusRange()
 if M.active and not M.battle()then M.reset()end -- the battle is over: nobody asks M.update any more
 local want=M.active and next(M.owned)and sharp
 if not want then eased=nil;return end
 local t=love.timer.getTime()
 local k=eased and 1-math.exp(-math.min(.1,math.max(0,t-eased[3]))/.08)or 1
 eased=eased or{want[1],want[2]}
 for i=1,2 do eased[i]=math.max(0,math.min(1,eased[i]+(want[i]-eased[i])*k))end
 eased[3]=t
 return eased[1],eased[2]
end
function M.draw(game,cam,cx,cz,groundAt)
 local b=M.active and M.battle()
 if not b then M.owned={} return end
 local yaw=cam.arenaYaw or cam.yaw or 0
 local arena=M.arena(cx,cz,yaw,b)
 local groundY=groundAt(cx,cz)
 local ok,placements=pcall(StadiumModels.placements,arena,groundY,{player={},enemy={},player2={},enemy2={}},b)
 if not ok then print('[emerald 3d] stadium placements: '..tostring(placements));M.owned={} return end
 local context={
  viewProjection=R.vp,
  view=Mat4.lookAt(R.eye,R.focus,{0,1,0}),
  tint=modelTint(R.tint),
  light={direction={0.35,0.7,0.62},ambient={0.46,0.46,0.46},diffuse={0.72,0.72,0.72}},
 }
 local owned={}
 for _,pass in ipairs({'opaque','additive'})do
  if pass=='opaque' then
   for _,placement in pairs(placements)do
    if placement.contact then contactShadow(placement.contact,context.light.direction) end
   end
  end
  if pass~='opaque' or not solid(placements,context,owned) then
   for side,placement in pairs(placements)do
    if StadiumModels.draw(placement,context,pass) then owned[side]=true end
   end
  end
 end
 M.owned=owned
end

function M.install()
 local Anim=require('src.core.game3.battle.anim')
 local launch,faint=Anim.launchMove,Anim.faintMon
 Anim.launchMove=function(moveId,opts)
  local side=opts and opts.attackerSide
  if M.active then M.pendingMove={move=tonumber(moveId),player=side=='player',side=SIDE[tonumber(opts and opts.attackerId)or(side=='player'and 0 or 1)]} end
  return launch(moveId,opts)
 end
 Anim.faintMon=function(key,opts)
  local b=M.active and adapter
  if b then
   local side=SIDE[Anim.idOf(key)]
   if side and b[side] then b.fell[side]={who=b[side],time=0}end
  end
  return faint(key,opts)
 end
 local blink=Anim.blinkMon
 Anim.blinkMon=function(key,opts)
  local b=M.active and adapter
  if b then
   local side=SIDE[Anim.idOf(key)]
   if side then b.hitSerial[side]=b.hitSerial[side]+1 end
  end
  return blink(key,opts)
 end
 return function()
  Anim.launchMove,Anim.faintMon,Anim.blinkMon=launch,faint,blink
  M.reset()
 end
end

function M.hideNative()
 if not (M.active and adapter) then return function() end end
 local Anim=require('src.core.game3.battle.anim')
 local restore={}
 for side,id in pairs(ID)do
  if M.owned[side] then
   local ok,pres=pcall(Anim.present,id)
   if ok and type(pres)=='table' and not pres.substitute then
    restore[#restore+1]={pres,pres.battlerInvisible}
    pres.battlerInvisible=true
   end
  end
 end
 return function()
  for _,r in ipairs(restore)do r[1].battlerInvisible=r[2] end
 end
end

function M.status()
 return {active=M.active,owned=M.owned,provider=StadiumModels.status(),
  pendingMove=M.pendingMove,lastMove=M.lastMove,
  contactDraws=M.contactDraws,lastContact=M.lastContact}
end
return M
