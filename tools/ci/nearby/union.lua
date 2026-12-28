-- The UNION ROOM: invite the other trainer, agree, and fight or trade. For all three generations and between them. GPL-3.0.
local U, X, F3 = require('tests.engine._union_trade_fixture'), require('tests.engine._xgen_fixture'), require('tests.engine._g3u_fixture')
local L = require('tests.support.g3u_loopback')
local Room, Txn, Model = require('src.online.union.Room'), require('src.online.union.TradeTxn'), require('src.online.union.TradePrepModel')
local BattleSession, Launch, Table = require('src.online.union.BattleSession'), require('src.ui.g3u.Launch'), require('src.battle.g3u.Table')
local Version, SaveData = require('src.core.GameVersion'), require('src.core.SaveData')
local M = {}
local BASE = {red = 'red', blue = 'red', yellow = 'red', gold = 'gold', silver = 'gold', crystal = 'gold', ruby = 'emerald', sapphire = 'emerald', emerald = 'emerald', firered = 'emerald', leafgreen = 'emerald'}
local gen = Version.generation

local function meet(P, activity)
  local ctx = U.ctxFor(BASE[P.mine], P.name, P.first and 1 or 2); ctx.version, ctx.profile.version = P.mine, P.mine
  local room = Room.new({client = P.Client}); assert(room:join(ctx) ~= false)
  local other = P.wait('other trainer', function() room:poll(); for _, m in ipairs(room:members()) do if m.id ~= P.Client.you().id and m.online ~= false then return m end end end)
  if P.first then room:invite(other.id, activity) else P.wait('invite', function() room:poll(); local inv = room:incoming()[1]; if inv then room:reply(inv.id, true); return true end end) end
  local prep = P.wait('room', function() room:poll(); return room:prep() end)
  return prep, P.wait('seat', P.Client.seat)
end

-- An action for an older state of the room is answered with a nack: send it again, as the screens of the engine do.
local function agree(P, prep, tell, ready)
  local told = false
  P.wait('go', function()
    for _, e in ipairs(prep:poll()) do if e.kind == 'nack' and (e.of == 'xg_roster' or e.of == 'xg_offer') then told = false end end
    if prep.state == 'prep' and not told then told = true; tell() end
    if prep.state == 'prep' and prep:canReady() and not prep.mine.ready then local digest = ready(); if digest then prep:ready(digest) end end
    return prep.state == 'go'
  end)
end

local function result(P, r, began)
  if type(r) ~= 'table' then r = {outcome = r} end
  P.say('result', tostring(r.outcome) .. ' ' .. tostring(r.why)); P.say('over', ('%.1f'):format(P.now() - began))
end

-- Two different generations: the battle of src/battle/g3u with the numbers of the lower one.
local function mixed(P, prep, seat)
  local gens = {[seat] = gen(P.mine), [1 - seat] = gen(P.theirs)}
  local low, lower = math.min(gens[0], gens[1]), BattleSession.lowerSeat(gens)
  local data = low == 1 and F3.gen1() or F3.gen2()
  local records = F3.randomParty(assert(Table.build(data, low)), L.lcg(seat + 11), 3)
  agree(P, prep, function() prep:roster(3, ('%016x'):format(0xabc0 + seat)) end, function() return prep.peer.roster and '00000000000000aa' end)
  local bs = BattleSession.new({net = P.Client.roomSession(), seat = seat, go = prep.go, gens = gens, data = lower == seat and data or nil, records = records, names = {[0] = 'RED', [1] = 'BLUE'},
    client = {report = P.Client.report}, now = P.now})
  local bot, began, turn = L.bot(bs, {seed = seat * 5 + 2, switches = true}), P.now(), 0
  P.wait('end of the battle', function()
    bot(); for n in pairs(bs.myHashes) do if n > turn then turn, began = n, P.now() end end
    if P.kill == 'battle' and turn >= 2 then P.die() end
    return bs.result
  end, 90)
  local function hp(list) local t = {}; for i, m in ipairs(list or {}) do t[i] = m.hp end; return table.concat(t, '/') end
  result(P, bs.result, began); P.say('same.turns', turn); P.say('same.hp', hp(seat == 0 and bs:myParty() or bs:foeParty()) .. ' ' .. hp(seat == 0 and bs:foeParty() or bs:myParty()))
end

-- Two games of Gen 1 or of Gen 2: their own link battle.
local function native(P, prep, seat)
  local g, game, press = gen(P.mine), nil, nil
  if g == 1 then
    local Kit = require('tests.modkit.link'); local data = require('tests.modkit.fixtures').fresh(); local input = Kit.prepare(data)
    game = Kit.fakeGame(data, seat == 0 and {'FIXMON_A', 'FIXMON_C'} or {'FIXMON_B', 'FIXMON_A'}, {name = P.name, level = 20})
    press = function(b) input.pressed = b and {[b] = true} or {} end
  else
    game, press = require('gen2')(P.name, seat)
  end
  agree(P, prep, function() prep:roster(#game.save.party, ('%016x'):format(0xabc0 + seat)) end, function() return prep.peer.roster and '00000000000000aa' end)
  local over, began, frames, battle = nil, P.now(), 0, nil
  assert(Launch.start(game, g, {net = P.Client.roomSession(), seat = seat, go = prep.go, gens = {[0] = g, [1] = g}, names = {[0] = 'RED', [1] = 'BLUE'}, client = P.Client, onDone = function(r) over = r or 'none' end}))
  P.wait('end of the battle', function()
    for _ = 1, battle and 20 or 1 do
      if over then break end
      local top = game.stack:top(); if top and top.localHashes then battle = top end
      if battle then
        frames = frames + 1
        if P.kill == 'battle' and frames == 1500 then P.die() end
        if P.Client.room() and P.link() then began = P.now() end
      end
      local want = 'a'
      if top and top.party and top.index and top ~= battle then
        local mon = top.party[top.index]; if not mon or (mon.hp or 0) <= 0 then want = 'down' end
        if g == 1 then for i, m in ipairs(top.party) do if m.hp > 0 then top.index = i; break end end; want = 'a' end
      end
      press(want); game.stack:update(1 / 60); if g == 2 then press(nil); game.stack:update(1 / 60) end
    end
    return over
  end, 90)
  result(P, over, began)
  local function hp(list) local t = {}; for i, m in ipairs(list) do t[i] = m.hp end; return table.concat(t, '/') end
  local me, foe
  if g == 1 then me, foe = battle.player.mon.hp, battle.enemy.mon.hp else me, foe = hp(battle.battle.party), hp(battle.battle.enemyParty) end
  P.say('same.hp', (seat == 0 and me or foe) .. ' ' .. (seat == 0 and foe or me))
  local n = 0; for turn in pairs(battle.localHashes) do n = math.max(n, turn) end; P.say('same.turns', n)
end

function M.battle(P)
  Version.set(P.mine)
  local prep, seat = meet(P, 'xg_battle')
  if gen(P.mine) ~= gen(P.theirs) then mixed(P, prep, seat)
  elseif gen(P.mine) == 3 then
    agree(P, prep, function() prep:roster(3, ('%016x'):format(0xabc0 + seat)) end, function() return prep.peer.roster and '00000000000000aa' end)
    require('desk').fight(P, seat, prep.go.seed)
  else native(P, prep, seat) end
end

-- ------- trading. The save of the player is a real file, so that he can be killed and start again

local function file() return SaveData.saveFilename() end
local function game(P)
  Version.set(P.mine)
  local base = BASE[P.mine]
  if gen(P.mine) == 3 then return require('desk').game(P) end
  local g = base == 'red' and U.g1game() or U.g2game(); g.save.party[2] = g.save.party[2] or U.bulba2()
  g.save.version = P.mine; if base == 'red' then g.save.boxes = {} end
  local text = love.filesystem.read(file()); if text then g.save = SaveData.decode(text) end
  g.writeSave = function(self) return love.filesystem.write(file(), SaveData.encode(self.save)) end
  if not text then for _, m in ipairs(g.save.party) do m.ot = P.name end; g:writeSave() end
  return g
end
local function party(P, g)
  local t = {}
  for i, m in ipairs(gen(P.mine) == 3 and g.saved().party or SaveData.decode(love.filesystem.read(file())).party) do t[i] = tostring(m.species) .. ':' .. tostring(m.ot or m.otName) end
  return table.concat(t, ' ')
end
local function finish(P, g)
  P.try(function() return #Txn.pending(P.mine) == 0 end, P.kill and 0 or 90)
  P.say('party', party(P, g)); P.say('pending', #Txn.pending(P.mine))
end

function M.trade(P)
  Model.datasetSource = function(v) return X.data(BASE[v]) end
  local g = game(P); P.say('before', party(P, g))
  local prep = meet(P, 'xg_trade')
  local adapter = Txn.newAdapter(g, P.mine)
  local model = Model.new({version = P.mine, peerVersion = P.theirs, owned = adapter:owned()})
  local txn = Txn.new({game = g, prep = prep, model = model, adapter = adapter, peerName = P.first and 'BLUE' or 'RED'})
  local chosen = model:choose(1); if not (chosen and chosen.ok) then error('not chosen: ' .. require('src.core.SaveSerializer').encode({chosen})) end
  local payload, digest = model:payload()
  local got
  agree(P, prep, function() prep:offer(payload, digest) end, function()
    local offer = prep.peer.offer
    if not (offer and offer.payload) then return end
    if got ~= offer.offerRev then got = offer.offerRev; local ok, why, more = model:receive(offer.payload, function(final) return adapter:validate(final) end); assert(ok, tostring(why) .. ' ' .. tostring(type(more) == 'table' and (more.field or more.error))) end
    return txn:readyDigest()
  end)
  assert(txn:confirm(), tostring(txn.why))
  P.wait('end of the trade', function() txn:pump(1 / 60); return txn.state ~= 'commit_wait' and txn.state ~= 'saving' end, 60)
  P.say('state', txn.state .. ' ' .. tostring(txn.why))
  finish(P, g)
end

-- He starts the game again after he was killed.
function M.settle(P) local g = game(P); Txn.resumePending(g); finish(P, g) end

return M
