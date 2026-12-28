-- WONDER TRADE without a connection, in the games of all three generations: give a POKéMON away and get a random one back. GPL-3.0
-- The swap is one place in the party and one save file, written by the engine's own safe save: after a crash either everything happened or nothing.
local Strings = require("src.core.Strings")
local Model = require("src.online.union.TradePrepModel")
local Txn = require("src.online.union.TradeTxn")
local Wonder = {}

local INTRO = "Give a POKéMON and get a random one!\fIt comes from this game, not from another player.\fYour game is saved at once:\nno way back."
local WHY = { none = "No POKéMON was found. Nothing was traded.", save = "The game couldn't be saved. Nothing was traded.", busy = "You can't do that now. Nothing was traded.",
  half = "The save went wrong. Nothing was traded.\fPlease SAVE the game yourself now." }
local TOUR = "\fIf TOUR is on: please switch it off first."
local HM = { CUT = true, FLY = true, SURF = true, STRENGTH = true, FLASH = true, WHIRLPOOL = true, WATERFALL = true, ROCKSMASH = true, DIVE = true }

local SHOWN = 40 -- frames that a text without a button stays

local function random(n) return love.math.random(n) - 1 end

-- Ruby, Sapphire, Emerald, FireRed and LeafGreen know only the POKéMON of their own region until the player has the National Dex
local function region(adapter)
  if adapter.gen < 3 then return nil end
  local Family, Dex = require("src.core.game3.link.family"), require("src.core.game3.dex")
  if Family.nationalDex(adapter:save(), adapter.version) then return nil end
  if Family.of(adapter.version) == "frlg" then return function(sp) return sp.national <= 151 end end
  return function(sp) return Dex.inRegional(sp.localKey, adapter.version) end
end

-- THE one place where the POKéMON of the other side comes from: today the app makes it, later it can come from a pool of players.
-- Gives a record that passed the checks for a trade with a real player, and the name of its TRAINER, or nil
function Wonder.partner(adapter, given)
  local data = Model.datasetFor(adapter.version)
  if not data then return nil end
  local from = { national = data.localToNational[given.species], level = given.level }
  for _ = 1, 20 do
    local rec, trainer = require("src.link3d.House").make(data, from, region(adapter), random)
    local report = rec and Model.convert(adapter.version, adapter.version, rec)
    if report and report.ok and adapter:validate(report.final) then return report.final, trainer end
  end
end

-- a trade with a real TRAINER that was cut off: online, the app still finds out how it ended (within a day). Until then this POKéMON stays here
local function inOpenTrade(adapter, rec)
  local id = Txn.identityOf(adapter.gen, rec)
  local function mine(e, other) return other == id and os.time() - (tonumber(e.at) or 0) < Txn.JOURNAL_TTL end
  for _, e in ipairs(Txn.readJournal(adapter.version)) do if mine(e, e.out and e.out.identity) then return true end end
  for _, e in ipairs(adapter.gen == 3 and require("src.core.game3.link.trade").pendingTrades() or {}) do if mine(e, Txn.identityOf(3, e.sent)) then return true end end
end

local function nameOf(adapter, species)
  local data = Model.datasetFor(adapter.version)
  local sp = data and data.species[data.localToNational[species]]
  return sp and sp.name or tostring(species)
end

-- the names of the HM moves in a record
local function hmMoves(data, rec)
  local out = {}
  for _, m in ipairs(rec.moves) do
    local known = data and data.moves[data.localToMove[m.id]]
    if known and HM[known.key] then out[#out + 1] = known.name end
  end
  return out
end

-- a map with a PC, or one floor above it. INDIGO_PLATEAU_LOBBY is the POKéMON CENTER of the LEAGUE in RED, BLUE and YELLOW
local function isCenter(map)
  map = tostring(map)
  return map:find("POKECENTER") or map:find("POKEMON_CENTER") or map == "INDIGO_PLATEAU_LOBBY"
end

-- why this one can't be given away on this map (nil = it can), its name and an HM move that it knows
function Wonder.look(adapter, index, map)
  local party, data = adapter:save().party, Model.datasetFor(adapter.version)
  local mon = party[index]
  if mon.isEgg or mon.egg then return Strings("An EGG can't be traded here.") end
  local rec, others, team = adapter:pack(mon), false, {}
  local name = mon.nickname or nameOf(adapter, rec.species)
  local lock, item = adapter:lockOf({ where = "party", index = index }, mon), adapter.gen > 1 and rec.item or 0
  local row = data and data.items.byLocal[item]
  if lock == "mail" or row and row.mail then return Strings("%s is holding MAIL. Please take it first.", name) end
  if item ~= 0 then return Strings("%s is holding %s.\fIt would be gone too. Please take it first.", name, row and row.name or Strings("an item")) end
  if lock then return Strings("%s can't be traded now.", name) end
  if inOpenTrade(adapter, rec) then return Strings("%s is in a trade that did not end yet.\fPlease go online first.", name) end
  for i, other in ipairs(party) do
    if i ~= index and not (other.isEgg or other.egg) then
      others = others or (tonumber(other.hp) or 0) > 0
      for _, move in ipairs(hmMoves(data, adapter:pack(other))) do team[move] = true end
    end
  end
  if not others then return Strings("%s is your last POKéMON that can battle. You need it!", name) end
  local moves = hmMoves(data, rec)
  for _, move in ipairs(moves) do -- without it there is no way off an island or out from behind a tree, and no PC there with another one
    if not team[move] and not isCenter(map) then return Strings("%s is the only one here that knows %s.\fYou could get stuck. Please do this in a POKéMON CENTER.", name, move) end
  end
  return nil, name, moves[1]
end

-- remembers everything that a trade changes; calling the result puts it all back
local function remember(save)
  local PARTS, kept = { party = true, pokedex = true, dex = true, mail = true }, {}
  local function keep(t, all)
    if kept[t] then return end
    kept[t] = {}
    for k, v in pairs(t) do
      kept[t][k] = v
      if type(v) == "table" and (all or PARTS[k]) then keep(v, true) end
    end
  end
  keep(save)
  return function()
    for t, was in pairs(kept) do
      for k in pairs(t) do if was[k] == nil then t[k] = nil end end
      for k, v in pairs(was) do t[k] = v end
    end
  end
end

-- `new` takes the place of the old one, with the engine's own steps: Pokedex, friendship and an evolution that needs a trade
local function put(adapter, index, new)
  if adapter.gen < 3 then return adapter:put({ where = "party", index = index }, new) end
  local save, Evolution = adapter:save(), require("src.core.game3.evolution") -- not adapter:put: that writes in the story of FIRERED that another player was there
  if not require("src.core.game3.scripting.natives_trade").tradeMons(save, index - 1, new) then return false end
  local into = Evolution.tradeTarget(new, save)
  if into then Evolution.apply(new, into, save, save.bag, "trade") end
  return true, into
end

-- The trade itself, in one frame and without a screen: afterwards it is done and saved, or nothing changed.
-- Gives { sent =, received = (before it evolved), trainer =, name =, evolved = name or nil }, or nil and the key of a text in WHY
function Wonder.swap(adapter, index)
  local save = adapter:save()
  local mon = save.party[index]
  local rec, trainer = Wonder.partner(adapter, mon and adapter:pack(mon) or {})
  if not rec then return nil, "none" end
  if not adapter:write() then return nil, "save" end -- first see if this game can be saved at all: TOUR is on, the disk is full
  if adapter:save() ~= save or save.party[index] ~= mon then return nil, "busy" end
  local back = remember(save)
  local ran, done, evolved = pcall(put, adapter, index, adapter:native(rec))
  if ran and done and adapter:write() then
    return { sent = mon, received = adapter:native(rec), trainer = trainer, name = nameOf(adapter, rec.species), evolved = evolved and nameOf(adapter, evolved) }
  end
  if not ran then print("[wonder] " .. tostring(done)) end
  back() -- and no second try: on a full disk that could damage the last good copy of the save
  return nil, ran and done and "half" or "busy" -- half: the new party can already be on the disk, a save by the player puts that right
end

local told = setmetatable({}, { __mode = "k" })

-- One visit, inside a coroutine. ui is the screen of this generation: say(text, alone) alone = goes on without a button, sure(text) = YES or NO,
-- choose() = a number in the party or nil, no() = why not now, map() = the name of this map, play(trade) = the animation
function Wonder.talk(ui, adapter)
  local save = adapter:save()
  if #save.party < 2 then return ui.say(Strings("You need at least two POKéMON for that.")) end
  if not told[save] then ui.say(Strings(INTRO)) end
  told[save] = true
  while true do
    local index = ui.choose()
    if not index or not save.party[index] then return end
    local no, name, move = Wonder.look(adapter, index, ui.map())
    if no then
      ui.say(no)
    elseif ui.sure((move and Strings("%s knows %s. You may need that move on your way.", name, move) .. "\f" or "") .. Strings("You can't get %s back.\nGive it away?", name)) then
      ui.say(Strings("Trading...\nB BUTTON: SKIP"), true)
      local trade, why = nil, "busy"
      if adapter:save() == save and not ui.no() then trade, why = Wonder.swap(adapter, index) end
      if not trade then return ui.say(Strings(WHY[why]) .. (why == "save" and adapter.gen == 3 and Strings(TOUR) or "")) end
      ui.play(trade)
      ui.say(Strings("You got %s!", trade.name))
      if trade.evolved then ui.say(Strings("%s evolved into %s!", trade.name, trade.evolved)) end
      return
    end
  end
end

-- ---- RUBY, SAPPHIRE, EMERALD, FIRERED, LEAFGREEN: a row of START > ONLINE, inside its coroutine (see Field3.lua, which owns say, wait and refuse)
function Wonder.gen3(session, say, wait, refuse)
  local L, M, ui = require("src.core.game3.link"), require("src.ui.game3.message"), {}
  local function stay(text) M.show(text, { stay = true }); wait(function() return M.isWaiting() or not M.isOpen() end) end
  function ui.say(text, alone)
    if not alone then return say(text) end
    stay(text)
    wait(function() end, SHOWN)
    M.close()
  end
  function ui.no() return refuse(session) end
  function ui.map() return L.currentMap() end
  function ui.sure(text)
    local Choice, yes = require("src.ui.game3.choice"), nil
    stay(text)
    Choice.yesNo(function(v) yes = v end)
    Choice.cursor = 2 -- NO first
    wait(function() return yes ~= nil or not Choice.isOpen() end)
    M.close()
    return yes
  end
  function ui.choose()
    local Party, slot = require("src.ui.game3.party_menu"), nil
    Party.show(session.party, nil, { mode = "choose", session = session, onSelect = function(n) slot = n end })
    wait(function() return not Party.isOpen() end)
    return slot
  end
  function ui.play(t)
    local Scene, done = require("src.core.game3.trade_scene"), false
    if not pcall(Scene.play, t.sent, t.received, function() done = true end, { otName = t.trainer, uiDriven = true }) then return Scene.cancel() end
    wait(function()
      local s = Scene.state()
      local last = s and #s.phases - 1 -- the last two: fade out, the music of the map comes back
      if s and s.phaseIndex > 1 and s.phaseIndex < last and L.inputPressed("b") then s.phaseIndex, s.frames, s.timer = last, 0, 0 end
      return done
    end, 7200)
    if not done then Scene.cancel() end
  end
  return Wonder.talk(ui, Txn.newAdapter(L.game(), session.version))
end

-- ---- the games of the GAME BOY: a row in the START menu. Every box there calls back when it closes, and the coroutine goes on
local function step(co)
  local ok, err = coroutine.resume(co)
  if not ok then print("[wonder] " .. tostring(err)) end
end

local function await(start)
  local co, back, value = coroutine.running(), false, nil
  start(function(v)
    if back then return end
    back, value = true, v
    if coroutine.status(co) == "suspended" then step(co) end
  end)
  while not back do coroutine.yield() end
  return value
end

-- 18 letters on a line; the first two lines at once, the others one by one after A
local function lines(text)
  local pages = {}
  for page in (text .. "\f"):gmatch("(.-)\f") do
    local out = {}
    for part in page:gmatch("[^\n]+") do
      local line
      for word in part:gmatch("%S+") do
        local more = line and line .. " " .. word or word
        if line and #more:gsub("[\128-\191]", "") > 18 then out[#out + 1], line = line, word else line = more end
      end
      out[#out + 1] = line
    end
    pages[#pages + 1] = table.concat(out, "\v"):gsub("\v", "\n", 1)
  end
  return table.concat(pages, "\f")
end

-- game = the engine's Game or Game2, gen = 1 or 2
function Wonder.open(game, gen)
  local Screens, TextBox = require("src.ui.Screens"), require("src.render.TextBox")
  local world, ui = gen == 1 and game.overworld or game.world, {}
  local function push(text, done, opts) game.stack:push(TextBox.new(game, lines(text), done, opts)) end
  function ui.say(text, alone) await(function(go) push(text, go, alone and { auto = { delay = SHOWN } } or nil) end) end
  function ui.sure(text) return await(function(go) push(text, nil, { defaultNo = true, choice = go }) end) end
  function ui.no()
    local water = gen == 1 and world.player.surfing or gen == 2 and require("src.world.gen2.FieldMoves").isSurfing(world.playerState)
    if water then return Strings("You can't do that on the water.") end
    if game.linkSession or game.linkNet or world.map and world.map.id == "UNION_ROOM" or not game:quickSaveAllowed() then return Strings("You can't do that now.") end
  end
  function ui.map() return world.map and world.map.id end
  function ui.choose()
    return await(function(go)
      if gen == 1 then
        Screens.push(game, "PartyMenu", { pickOnly = true, onCancel = function() go() end, onSwitch = function(mon)
          for i, m in ipairs(game.save.party) do if m == mon then return go(i) end end
          go()
        end })
      else
        local function pop(index) game.stack:pop(); go(index) end
        Screens.push(game, "Gen2PartyMenu", { party = game.save.party, prompt = "choose", onChoose = function(index) pop(index) end, onCancel = function() pop() end })
      end
    end)
  end
  function ui.play(t)
    await(function(go)
      local mine, new, screen, opts = t.sent, t.received, nil, nil
      if gen == 1 then
        screen, opts = "TradeAnim", { sent = mine, received = new, enemyName = t.trainer, playerOt = mine.ot, playerOtId = mine.otId, enemyOtId = new.otId, onDone = go }
      else
        if not (game.data.gen2Trade and world.eventTables and world.eventTables.tradeTexts) then return go() end
        screen, opts = "Gen2TradeAnim", { row = { get = new.species, otName = t.trainer, otId = new.otId }, given = mine, received = new, save = game.save,
          eventTables = world.eventTables, onDone = function() game.stack:pop(); go() end }
      end
      local ok, anim = pcall(Screens.push, game, screen, opts)
      if not ok then return go() end -- no picture: the texts that follow say it all
      local update = anim.update
      function anim:update(dt) -- B skips the rest
        if not game.input:wasPressed("b") then return update(self, dt) end
        if gen == 2 then return self:finish() end
        self.seq = #self.seqList
        self:advance()
      end
    end)
  end
  step(coroutine.create(function()
    local no = ui.no()
    if no then return ui.say(no) end
    Wonder.talk(ui, Txn.newAdapter(game, game.save.version or require("src.core.GameVersion").get()))
  end))
end

return Wonder
