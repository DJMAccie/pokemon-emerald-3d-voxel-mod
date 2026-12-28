-- Gen3SurfMount
-- The player's own Pokemon carries them over the water: the one that used Surf, drawn under the player in the 3D world.
-- Without a Pokemon to show (no Surf user in the party) the player swims as before.
local V=...
local M={
 carries=true, -- Gen3FieldModels: its seat is above the middle of the tile
 MIN_W=22, -- a small Pokemon grows until its longest side is this many world units, so the player fits on it
 MAX_GROW=1.5,
 MAX_W=48, -- a giant shrinks to three cells, so it fits in a river
 SIT=3, -- units the feet of the player sink into the back
 SEAT_MIN=2,SEAT_MAX=40,
 WARM=5, -- s between two looks at the party on land, so the sprite is ready before the player surfs
 EASE=.12, -- s the player takes to settle on a Pokemon that shows without a hop (a loaded game, a late sprite)
 PULL_FRONT=10,PULL_BACK=4, -- the player draws at 7, in front of the Pokemon; a long neck that comes to the camera hides them
 NECK=8, -- units the head must rise above the back for that
 ASK=1, -- s between two looks for a newer sprite
 SAVE_KEY='gen3_surf_mount',
}
local chosen,pending,shownAt,warmAt
local sprites={}
local eng=require

local function shinyOf(mon)
 local ok,shiny=pcall(function()return eng('src.core.game3.summary_data').isShiny(mon)end)
 return ok and shiny and true or false
end
local function usable(mon)return type(mon)=='table' and tonumber(mon.species)~=nil and not mon.isEgg and not mon.egg end
local function party()
 local ok,Field=pcall(eng,'src.core.game3.field')
 return ok and Field and Field._session and Field._session.party or nil
end
local function remember(mon)
 if not usable(mon)then return end
 chosen={species=tonumber(mon.species),shiny=shinyOf(mon)}
 local save=V.mod and V.mod.save
 if save and save.set then pcall(save.set,save,M.SAVE_KEY,chosen.species*2+(chosen.shiny and 1 or 0))end
end
local function forget()
 chosen=nil
 local save=V.mod and V.mod.save
 if save and save.set then pcall(save.set,save,M.SAVE_KEY,0)end
end
local function stored()
 if chosen then return chosen end
 local save=V.mod and V.mod.save
 local ok,n=pcall(function()return save and save.get and save:get(M.SAVE_KEY)end)
 n=ok and tonumber(n)
 if n and n>=2 then chosen={species=math.floor(n/2),shiny=n%2==1}end
 return chosen
end
-- Who carries the player: the Pokemon that used Surf if it is still in the party, else the first one that knows Surf.
local function rider()
 local list=party();if not list then return nil end
 local want=stored()
 if want then
  local same
  for _,mon in ipairs(list)do
   if usable(mon) and tonumber(mon.species)==want.species then
    if shinyOf(mon)==want.shiny then return want end
    same=same or mon
   end
  end
  if same then return {species=want.species,shiny=shinyOf(same)}end
 end
 local ok,mon=pcall(function()return eng('src.core.game3.field_moves').partyMoveUser(list,'SURF')end)
 if ok and usable(mon)then return {species=tonumber(mon.species),shiny=shinyOf(mon)}end
 return nil
end
local function sprite(who)
 local ex=V.mod and V.mod.exports
 if not (ex and type(ex.surfMount)=='function')then return nil end
 local key=who.species*2+(who.shiny and 1 or 0)
 local m=sprites[key]
 local now=love.timer.getTime()
 if m and now<m.again then return m end
 -- ask again now and then: the sprite made from the 3D model can arrive after the icon
 local ok,gid,at,span=pcall(ex.surfMount,who.species,who.shiny)
 if not (ok and gid)then
  if m then m.again=now+M.ASK end
  return m
 end
 if not (m and m.gid==gid)then
  span=math.max(1,span or 24)
  local grow=math.min(M.MAX_W/span,math.max(1,math.min(M.MAX_GROW,M.MIN_W/span)))
  at=type(at)=='table' and at or {}
  m={gid=gid,scale=grow,seat=math.max(M.SEAT_MIN,math.min(M.SEAT_MAX,(at.back or 8)*grow-M.SIT)),
   deep=(at.deep or 0)*grow,neck=(at.neck or 0)*grow>=M.NECK}
  sprites[key]=m
 end
 m.again=now+M.ASK
 return m
end

local function warm(who)local m=sprite(who);if m then V.require('Gen3FieldModels').warm(V.mod.exports.fieldModel(m.gid))end end

-- How high the trainer sits on `who` with sprite `m`, the pull to the camera and how far back. Also for a friend (Gen3Friends).
function M.seat(m,who,view,bob)
 local back=V.require('Gen3FieldModels').seat(who) -- a 3D model: on its back, in the middle of its tile, never under the water
 local seat=back and math.max(1,back+bob-M.SIT)or m.seat+((view=='down' or view=='up') and m.deep or 0)
 return seat,(view=='down' and m.neck) and M.PULL_FRONT or M.PULL_BACK,back and -8
end
M.sprite=sprite

-- What the world draws under the player: sprite id, x and z (a cell corner in pixels, like the player), lift, scale,
-- how much higher the player sits, the pull to the camera and how far back the player sits. nil = no Pokemon to show.
-- `view`: where the Pokemon looks as the camera sees it ('down' = to the camera).
function M.pose(view)
 local P=eng('src.core.game3.player')
 if P.underwater or not (P.surfing or P.surfHopping or P.dismounting)then
  shownAt=nil
  local now=love.timer.getTime()
  if not warmAt or now>=warmAt then
   warmAt=now+M.WARM
   local who=rider();if who then warm(who)end
  end
  return nil
 end
 local who=rider();if not who then return nil end
 local m=sprite(who);if not m then return nil end
 local Fx=eng('src.core.game3.field_effects')
 local bob=Fx.surfBlobY2 and Fx.surfBlobY2() or 0
 local t=math.max(0,math.min(1,(P.progress or 0)/math.max(1,P.stepFrames or 16)))
 local x,z,share
 if P.surfHopping then x,z,share=(P.targetX or P.cellX)*16,(P.targetY or P.cellY)*16,t
 elseif P.dismounting then x,z,share=P.cellX*16,P.cellY*16,1-t
 else x,z,share=P.px or 0,P.py or 0,1 end
 local now=love.timer.getTime()
 if not shownAt then shownAt=P.surfing and now or now-M.EASE end
 share=share*math.min(1,(now-shownAt)/M.EASE)
 local seat,pull,back=M.seat(m,M,view,bob)
 return m.gid,x,z,-bob,m.scale,seat*share,pull,back and back*share
end
function M.state()return chosen end -- QA drivers read the choice
function M.choose(mon)remember(mon)end

function M.install()
 local Field=eng('src.core.game3.field')
 local Player=eng('src.core.game3.player')
 local execute,start=Field.executeFieldMove,Player.startSurfing
 local wrappedExecute,wrappedStart
 if execute then
  wrappedExecute=function(payload,...)
   if type(payload)=='table' and payload.action=='surf' and usable(payload.mon)then
    pending=payload.mon
    warm({species=tonumber(pending.species),shiny=shinyOf(pending)}) -- ask for the sprite and the model now: the Pokemon shows itself first
   end
   return execute(payload,...)
  end
  Field.executeFieldMove=wrappedExecute
 end
 if start then
  wrappedStart=function(...)
   local mon=pending;pending=nil
   if not mon then
    -- the field effect names the party slot (pokeemerald/src/field_effect.c:2985)
    pcall(function()
     local slot=eng('src.core.game3.field_effects').fieldEffectArgument(0,nil)
     local list=party()
     if slot and list then mon=list[(tonumber(slot) or 0)+1] end
    end)
   end
   if usable(mon)then remember(mon)else forget()end
   shownAt=nil
   return start(...)
  end
  Player.startSurfing=wrappedStart
 end
 return function()
  if wrappedExecute and Field.executeFieldMove==wrappedExecute then Field.executeFieldMove=execute end
  if wrappedStart and Player.startSurfing==wrappedStart then Player.startSurfing=start end
  pending,shownAt,warmAt,sprites=nil,nil,nil,{}
 end
end
return M
