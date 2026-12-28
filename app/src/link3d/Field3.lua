-- START > ONLINE in the games of generation 3: from a town, route, house or POKéMON CENTER to a trade, a battle or the UNION ROOM, and back to the same cell. GPL-3.0
local Strings = require("src.core.Strings")
local Field3 = { LOCK = "online" }
local yield = coroutine.yield
local TRADE, SINGLE, DOUBLE = 3, 0, 1 -- the engine's Union.LINK_GROUP
local ROWS = { { "TRADE", TRADE }, { "BATTLE", SINGLE }, { "DOUBLE BATTLE", DOUBLE }, { "UNION ROOM" }, { "WONDER TRADE" }, { "EXIT" } }

-- texts of the wireless desk: RUBY and SAPPHIRE have only the cable desk, so their ROM does not have them
local RS_TEXTS = {
  CableClub_Text_PleaseWaitBCancel = "Please wait.\nB BUTTON: CANCEL", gText_UR_Exit = "EXIT", gText_UR_Colon = ":", gText_UR_ID = "ID",
  gText_UR_ChooseJoinCancel = "A: JOIN  B: CANCEL", gText_UR_AwaitingPlayersResponse = "Waiting for {STR_VAR_1}.",
  gText_UR_TrainerAppearsBusy = "The other TRAINER is busy.", gText_UR_TradeOfferRejected = "The other TRAINER does not want to trade.",
  ["gTexts_UR_PlayerDisconnected[2]"] = "The other TRAINER left.",
}
for i = 0, 1 do
  RS_TEXTS["gTexts_UR_BattleDeclined[" .. i .. "]"] = "The other TRAINER does not want to battle."
  RS_TEXTS["gTexts_UR_CantTransmitToTrainer[" .. i .. "]"] = "FIRERED and LEAFGREEN can trade with you in the UNION ROOM only."
end
for i = 0, 3 do RS_TEXTS["gTexts_UR_ChooseTrainer[" .. i .. "]"] = "Please choose a TRAINER." end

local function link() return require("src.core.game3.link") end
local function message() return require("src.ui.game3.message") end
local function choice() return require("src.ui.game3.choice") end

local function isRs() return require("src.core.game3.link.family").isRubySapphire(link().version()) end

-- waits until fn() is true, at most `frames` long
local function wait(fn, frames)
  local n = 0
  while not fn() and n < (frames or math.huge) do n = n + 1; yield() end
end

local function say(text)
  message().show(text)
  wait(function() return not message().isOpen() end)
end

-- a text with a list beside it; gives the number of the row, nil = B, or stop() says that it is not a question any more
local function ask(text, rows, stop)
  local M, picked = message(), nil
  M.show(text, { stay = true })
  wait(function() return M.isWaiting() or not M.isOpen() or stop and stop() end)
  if not (stop and stop()) then
    choice().multi(rows, 0, function(i) picked = i end, { maxRight = 29, left = 20, top = 1 })
    wait(function() return picked or not choice().isOpen() or stop and stop() end)
    if not picked then choice().reset() end
  end
  M.close()
  return picked and rows[picked + 1] and picked + 1 or nil
end

-- Only places a player can walk into again without harm. No caves, gyms, ships, lifts, Safari Zone, Battle Frontier, secret bases, contests:
-- their puzzles and counters start again when the map is loaded again. MAP_TYPE: 1 town, 2 city, 3 route, 6 sea route, 8 indoors.
function Field3.safe(map, def)
  local kind = tonumber(def and def.mapType)
  if kind == 1 or kind == 2 then return true end
  if kind == 3 or kind == 6 then return map:find("ROUTE_?%d") ~= nil end
  if kind ~= 8 or map:find("SAFARI") then return false end
  return (map:find("_POKEMON_CENTER_[12]F$") or map:find("^SEVII_ONE_ISLAND_POKECENTER") or map:find("_HOUSE%d?$") or map:find("_HOUSE_%dF$") or map:find("_MART$")) ~= nil
end

-- why not here and now, or nil
function Field3.refuse(session)
  local L, Space = link(), package.loaded["src.core.game3.scripting.space"]
  local Player, Collision = require("src.core.game3.player"), package.loaded["src.core.game3.collision"]
  if L.link ~= nil or L.trade().isActive() or require("src.core.game3.warp").isBusy() or require("src.core.game3.battle").isActive()
    or Space and Space.vm and Space.vm:isRunning() then return Strings("You can't do that now.") end
  if Player.surfing or Player.underwater then return Strings("You can't go online on the water.") end
  if Player.biking then return Strings("Please get off your BIKE first.") end
  local map = L.currentMap()
  local def = L.mapDef(map)
  if not Field3.safe(map, def) or require("src.core.game3.safari").isActive(session) then
    return Strings("You can't go online here. Please go to a town, a route, a house or a POKéMON CENTER.")
  end
  -- on a door, stairs or a bridge the way back would not end on this cell or this height
  local x, y = L.playerCell()
  local height, here = Collision and Collision.elevationAt and Collision.elevationAt(x, y), true
  for _, w in ipairs(def.warps or {}) do here = here and not (tonumber(w.x) == x and tonumber(w.y) == y) end
  if not here or height and height ~= Player.elevation and not (height == 0 and tonumber(def.mapType) == 8) then return Strings("You can't go online on this spot. Please take a few steps.") end
end

local WHY = {
  bad_egg = "A BAD EGG is in your party. It can't go online.", enigma_berry = "A POKéMON of yours holds an ENIGMA BERRY. Please take it away first.",
  no_mons = "You need a POKéMON that can battle.", need_two_mons = "You need two POKéMON that can battle.",
}
local function checkParty(session, group)
  local L, two = link(), 0
  for _, mon in ipairs(session.party or {}) do
    if group == TRADE or type(mon) == "table" and not (mon.isEgg or mon.egg) then two = two + 1 end
  end
  local ok, why = L.battle().validateParty(session, group == DOUBLE and L.USING.DOUBLE_BATTLE or L.USING.SINGLE_BATTLE, { unionRoom = group == TRADE or not group })
  if not ok then return Strings(WHY[why] or "Your party can't go online.") end
  if two < 2 and (group == TRADE or not group) then return Strings("You need at least two POKéMON for that.") end
end

-- the rules of the cartridges: said before, not after the search
local function tradeRules(session)
  if Field3.told == session then return end
  Field3.told = session
  local family = isRs() and "rs" or require("src.core.game3.link.family").of()
  if family == "frlg" then
    say(Strings("You can trade with FIRERED and LEAFGREEN here.\fWith EMERALD too, when your network machine on ONE ISLAND works and the other TRAINER is CHAMPION.\fWith all other games you trade in the UNION ROOM."))
  elseif family == "rs" then
    say(Strings("You can trade with RUBY, SAPPHIRE and EMERALD here.\fWith all other games you trade in the UNION ROOM."))
  else
    say(Strings("You can trade with EMERALD, RUBY and SAPPHIRE here.\fWith FIRERED and LEAFGREEN too, when you are CHAMPION and the network machine of the other TRAINER works.\fWith older games you trade in the UNION ROOM."))
  end
end

local function connect()
  local L, M = link(), message()
  if L.adapterConnected() then return true end
  local ok, why = L.connect()
  if ok then
    M.show(Strings("Looking for TRAINERS nearby.\nB BUTTON: CANCEL"), { stay = true })
    yield()
    while not L.adapterConnected() do
      local state = L.connectState()
      if state == "error" or state == "offline" then ok, why = false, L.connectError() or state; break end
      if L.inputPressed("b") then
        require("src.online.Connect").disconnect()
        M.close()
        return false
      end
      yield()
    end
    M.close()
  end
  if not ok then say(L.reasonText(why)) end
  return ok
end

local function save(session)
  say(Strings("Your progress will be saved first."))
  local SaveMenu, saved = require("src.ui.game3.save_menu"), nil
  SaveMenu.show({ session = session, game = link().game(), onClose = function() saved = SaveMenu._phase end })
  wait(function() return saved end)
  if saved == "save_failed" then say(Strings("Without a save you can't go online. If TOUR is on: please switch it off first.")) end
  return saved == "saved"
end

local function unionRoom(session)
  local L, Plaza, there = link(), require("src.core.game3.link.union_plaza_map"), false
  Plaza.ensure(L.game())
  L.healPlayerParty()
  L.union().resetTrade()
  local x, y = L.playerCell()
  session.dynamicWarp = { map = L.currentMap(), warpId = 0xFF, x = x, y = y } -- the exit of the room leads here
  local toX, toY = Plaza.entry()
  require("src.core.game3.warp").scripted(require("src.core.game3.runtime")._mod, L.game(), "warp", Plaza.MAP_ID, toX, toY, "up", function() there = true end)
  wait(function() return there end, 1200)
  require("src.core.game3.field").unlock()
  if L.union().onUnionRoomMap() then L.union().run(nil) end
end

-- the wireless desk of the engine without its script: AUTO, CHOOSE or SET PIN, wait, walk in. True = in the room.
-- Two friends who met in the world (src/link3d/Meet.lua) have a pin already; stop() says that the friend does not come any more.
local function desk(group, pin, stop)
  local L, U = link(), link().union()
  local ctx, _, adapters = { specialVars = {}, stringVars = {} }, L.vmCtx()
  L.setVar(ctx, L.VAR_0x8004, group)
  local mode, direct = pin and 1 or nil, require("src.ui.game3.link_menu").Direct
  if pin then U.direct = { mode = "pin", pin = pin, auto = false } elseif not U.directModes(ctx, {}, function(v) mode = v end) then say(L.reasonText()); return false end
  wait(function() return mode end)
  if mode ~= 0 and mode ~= 1 then return false end
  U[mode == 1 and "tryBecomeLinkLeader" or "tryJoinLinkGroup"](ctx, adapters)
  while ctx.nativePoll or ctx.stateWait do -- what `waitstate` does in the script: a step may put the next one in its place
    local key = ctx.nativePoll and "nativePoll" or "stateWait"
    local step = ctx[key]
    ctx[key] = nil
    if not step() and not ctx[key] then ctx[key] = step end
    if stop and direct.view == "wait" and stop() then direct.onWaitCancel() end
    yield()
  end
  local result = L.getVar(ctx, L.VAR_RESULT)
  if result == L.LINKUP.CONNECTION_ERROR then say(Strings("The connection was lost. Please try again.")) end
  if result ~= L.LINKUP.SUCCESS then return false end
  local Space = require("src.core.game3.scripting.space")
  if group ~= TRADE then wait(function() return not L.link or Space.vm and Space.vm:isRunning() end, 1200) end -- the engine walks us to our place
  return true
end

local function talk(session)
  local no, saved = Field3.refuse(session), false
  if no then return say(no) end
  local labels = {}
  for i, row in ipairs(ROWS) do labels[i] = Strings(row[1]) end
  while true do
    local pick = ask(Strings("Play with TRAINERS nearby,\nor do a WONDER TRADE alone."), labels)
    if not pick or pick == #ROWS then return end
    if ROWS[pick][1] == "WONDER TRADE" then return require("src.link3d.Wonder").gen3(session, say, wait, Field3.refuse) end -- needs no connection
    local group = ROWS[pick][2]
    local bad = checkParty(session, group)
    if bad then
      say(bad)
    else
      if group == TRADE then tradeRules(session) end
      if connect() then
        saved = saved or save(session)
        if saved and connect() then -- again: the host of the network may have changed in the meantime
          if not group then return unionRoom(session) end
          if desk(group) then return end
        end
      end
    end
  end
end

-- everything of this menu away and the player free again
local function quit()
  local L = link()
  for _, name in ipairs({ "leaveDirect", "directList" }) do L.clientCall(name) end
  L.closeLink("online_menu")
  for _, ui in ipairs({ require("src.ui.game3.link_menu").Direct, require("src.ui.game3.pin_entry"), choice(), message() }) do pcall(ui.reset) end
end

-- 0 = not in a link room. Nobody else does this outside a POKéMON CENTER, and inside one the player did not come through the door of the desk
local function hook(L)
  if Field3.hooked == L then return end
  Field3.hooked = L
  local back = L.returnFromLinkRoom
  function L.returnFromLinkRoom(ctx, adapters)
    local s = L.session()
    if s and type(s.dynamicWarp) == "table" and tonumber(s.dynamicWarp.warpId) == -1 then L.setVar(ctx, L.VAR_CABLE_CLUB_STATE, 0) end
    return back(ctx, adapters)
  end
end

-- a loaded save (see app/assemble.sh): the app was closed inside a link room, the player stands outside again
function Field3.loaded(session)
  local home = session.dynamicWarp
  if type(home) == "table" and tonumber(home.warpId) == -1 then
    require("src.core.game3.scripting.flags").setVar(session, nil, require("src.core.game3.link.family").var(session.version, "VAR_CABLE_CLUB_STATE"), 0)
  end
end

-- fn: what to do in place of the menu, for Meet.lua
function Field3.open(_, session, fn)
  if Field3.busy then return end
  local L, Field = link(), require("src.core.game3.field")
  session = L.session() or session
  hook(L)
  local own = require("src.core.game3.rom_text").overrides
  for key, text in pairs(RS_TEXTS) do own[key] = isRs() and require("src.core.game3.scripting.text_ir").fromAscii(Strings(text)) or nil end
  if not Field3.refuse(session) and L.inLinkRoom() then L.setVar(nil, L.VAR_CABLE_CLUB_STATE, 0) end
  Field.lock(Field3.LOCK)
  Field3.busy = coroutine.create(fn or talk)
  require("src.core.game3.task").spawn(function()
    local co = Field3.busy
    if co then
      local ok, err = false, "another save was loaded"
      if L.session() == session then ok, err = coroutine.resume(co, session) end
      if ok and coroutine.status(co) ~= "dead" then return false end
      Field3.busy = nil
      if not ok then
        print("[online] " .. tostring(err))
        pcall(quit)
      end
    end
    Field.unlock(Field3.LOCK) -- the field may refuse while a warp ends: then again in the next frame
    return not Field._locks[Field3.LOCK]
  end)
end

Field3.TRADE, Field3.SINGLE = TRADE, SINGLE
Field3.wait, Field3.say, Field3.ask, Field3.checkParty, Field3.connect, Field3.save, Field3.desk = wait, say, ask, checkParty, connect, save, desk

return Field3
