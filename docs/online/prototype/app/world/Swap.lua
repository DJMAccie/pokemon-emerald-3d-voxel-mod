-- The random swap on the side of the player. GPL-3.0
-- The engine has a complete trade screen for the games of all three generations (src/ui/union/prep/OpenTrade.lua) with a journal that survives a crash
-- (src/online/union/TradeTxn.lua). It talks to a "prep" object, normally a room with another player. This file is such an object with the pool behind it.
-- link = { send = function(message), poll = function() -> list of messages, open = function() -> bool }
local Model = require("src.online.union.TradePrepModel")
local Open = require("src.ui.union.prep.OpenTrade")
local Txn = require("src.online.union.TradeTxn")
local House = require("src.link3d.House")

local Swap = {}
Swap.__index = Swap
Swap.TTL = 30 * 24 * 3600     -- the engine forgets an open trade after one day: too short for somebody who plays once a week (assemble.sh lets an entry have its own time)

local TEXT = {
  none = "No POKéMON found that your game can take. Please try again later.", bad = "This POKéMON can't be swapped.",
  slow = "That was a lot of swaps. Please wait a little.", late = "That took too long. Please try again.",
  save = "The game couldn't be saved, so nothing was swapped.", gone = "The swap didn't happen. Your POKéMON is still here.",
}

local function family() return require("src.core.game3.link.family") end

-- rules of the story for the games of generation 3; nil = everything is allowed
local function limitOf(version, session)
  local F = family()
  if F.isRubySapphire(version) or F.nationalDex(session, version) then return nil end
  return F.of(version) == "frlg" and "kanto" or "hoenn"
end

local function legal3(rec)          -- Mew and Deoxys only with the mark of an event, like on the cartridge
  local n = tonumber(rec.species)
  return not ((n == 151 or n == 410) and rec.modernFatefulEncounter == false)
end

function Swap.new(o)
  local self = setmetatable({ link = o.link, adapter = o.adapter, version = o.version, gen = Model.genOf(o.version), name = o.name or "PLAYER",
    state = "prep", mode = "trade", ttl = Swap.TTL, rev = 0, round = 0, offerRev = 0, mine = {}, peer = {}, events = {}, inbox = {}, n = 0 }, Swap)
  self.session = {
    snapshot = function() return nil, { room = self.deal } end,
    open = function() return self.link.open() end,
    send = function(m)
      if m.type == "trade_confirm" then self.digest = m.digest; return self.link.send({ type = "e3d_swap_take", deal = self.deal, digest = m.digest }) ~= false end
      return true
    end,
    take = function(want) for i, m in ipairs(self.inbox) do if want(m) then return table.remove(self.inbox, i) end end end,
  }
  return self
end

function Swap:seat() return 0 end
function Swap:open() return self.state ~= "closed" end
function Swap:leave() end
function Swap:emit(kind, t) t = t or {}; t.kind = kind; self.events[#self.events + 1] = t end

function Swap:fail(why)
  self.state, self.closed = "closed", { why = "swap" }
  if self.onFail then self.onFail(TEXT[why] or TEXT.none) end
end

function Swap:offer(payload, digest)
  -- first save: a Pokemon that is not in the save file yet would be in the pool AND nowhere after a crash
  if not self.adapter:write() then self:fail("save"); return false end
  self.offerRev, self.n = self.offerRev + 1, self.n + 1
  self.mine = { offer = { offerRev = self.offerRev, payload = payload, digest16 = digest } }
  self.peer, self.deal, self.state = {}, nil, "prep"
  local rec, data = Model.fromWire(payload).source, Model.datasetFor(self.version)
  local view = require("src.online.xgen.Project").read(rec, data)
  self.given = { national = view.national, level = rec.level }
  local fit, limit = nil, nil
  if self.gen == 3 then
    limit = limitOf(self.version, self.adapter:save())
    fit = { kanto = view.national <= 151, hoenn = family().of(self.version) == "rse" and require("src.core.game3.dex").inRegional(rec.species, self.version) or nil }
  end
  self.limit = limit
  return self.link.send({ type = "e3d_swap_offer", n = self.n, gen = self.gen, version = self.version, name = self.name, mon = rec,
    plain = data.species[view.national].name, limit = limit, fit = fit }) ~= false
end

function Swap:allowed()
  if self.limit == "kanto" then return function(sp) return sp.national <= 151 end end
  if self.limit == "hoenn" then return function(sp) return require("src.core.game3.dex").inRegional(sp.localKey, self.version) end end
end

-- can MY game take it? The answer never depends on what the server or the other player says about it
function Swap:check(rec, from)
  if type(rec) ~= "table" then return nil, "bad" end
  local report = Model.convert(from, self.version, rec)
  if not report.ok then
    local code = report.blocks[1] and report.blocks[1].code
    local known = report.datasets and report.datasets.source == from and code ~= "missing_import"
    return nil, known and "bad" or "no", code
  end
  if self.gen == 3 then
    if not legal3(report.final) then return nil, "bad" end
    local ok = self:allowed()
    if ok and not ok({ national = report.national, localKey = report.final.species }) then return nil, "no" end
  end
  local ok, code, detail = self.adapter:validate(report.final)
  if not ok then return nil, "bad", code, detail end
  return report
end

function Swap:onDeal(m)
  if m.n ~= self.n or not self.mine.offer or self.peer.offer then return end
  local rec, from, name = m.mon, m.version, m.name
  if m.house then from = self.version; rec, name = House.make(Model.datasetFor(self.version), self.given, self:allowed(), Swap.random) end
  if Model.genOf(from) ~= self.gen then from = self.version end
  local report, why, code = self:check(rec, from)
  self.lastRefusal = code
  if not report then return self.link.send({ type = "e3d_swap_refuse", deal = m.deal, why = why }) end
  local wire = Model.toWire({ v = Model.PAYLOAD_VERSION, policy = require("src.online.xgen.Policy").VERSION, src = from, dst = self.version,
    source = rec, adjust = {}, preview = report.final })
  self.deal = m.deal
  if self.onPeer then self.onPeer(name, from) end
  self.peer.offer = { offerRev = 1, payload = wire, digest16 = m.deal }
end

function Swap:finish(kind, why)
  self.inbox[#self.inbox + 1] = kind == "done" and { type = "trade_commit", n = self.round + 1, digests = { self.digest, self.digest } } or { type = "trade_abort", why = why }
  self.mine, self.peer, self.digest, self.state, self.round = {}, {}, nil, "prep", self.round + 1
end

function Swap:poll()
  for _, m in ipairs(self.link.poll()) do
    if m.type == "e3d_swap_deal" then self:onDeal(m)
    elseif m.type == "e3d_swap_done" and self.digest and m.deal == self.deal and m.digest == self.digest then self:finish("done")
    elseif m.type == "e3d_swap_no" then
      if self.digest then if m.deal == self.deal then self:finish("no", m.why) end
      elseif self.mine.offer and (m.n == self.n or m.deal and m.deal == self.deal) then self:fail(m.why) end
    end
  end
  if self.state == "prep" and not self.link.open() then self.state, self.closed = "closed", { why = "gone" }; self:emit("closed", self.closed) end
  local out = self.events
  self.events = {}
  return out
end

function Swap:ready(digest)
  if self.state ~= "prep" or not (self.mine.offer and self.peer.offer) then return false end
  self.mine.ready, self.state = { digest16 = digest }, "go"
  self:emit("go")
  return true
end

function Swap:cancel()
  if self.state == "closed" or self.digest then return false end
  self.link.send({ type = "e3d_swap_stop" })
  self.state, self.closed = "closed", { why = "cancel" }
  return true
end

-- the engine's own screen with the pool as the partner
function Swap.controller(game, o)
  local adapter = o.adapter or Txn.newAdapter(game, o.version)
  local prep = Swap.new({ link = o.link, adapter = adapter, version = o.version, name = o.name })
  local owned = adapter.owned
  function adapter:owned()
    local list = owned(self)
    if self.gen == 3 then
      local s = self:save()
      for _, e in ipairs(list) do
        local code = family().canTradeSelectedMon(o.version, s.party, e.ref.index - 1, { session = s })
        if not e.locked and (code ~= 0 or not legal3(e.rec)) then e.locked = "not_ready" end
      end
    end
    return list
  end
  local ctl = Open.controller(game, nil, prep, { version = o.version, adapter = adapter, opponent = { name = "somebody", version = o.version } })
  prep.onPeer = function(name, version) ctl.opponent.name, ctl.opponent.version, ctl.model.peerVersion, ctl.txn.peerName, adapter.peerName = name, version, version, name, name end
  prep.onFail = function(text) ctl.failed, ctl.closedText, ctl.closedReason = text, text, nil; ctl:go("closed") end
  local poll, page = ctl.poll, ctl.page
  function ctl:poll(dt)
    local out = poll(self, dt)
    if self.step == "confirm" then self:choose({ id = "trade" }) end                -- a random swap: no second look at what comes
    return out
  end
  function ctl:page()
    local pg = page(self)
    if self.step == "pick" then pg.lines = { "Give a POKéMON and get a random one from another player.", "Choose a POKéMON to give away." }
    elseif self.step == "offer" and self.model.mine and self.model.mine.report.ok then pg.lines = { "Give " .. tostring(self.model.mine.report.sourceName) .. " away?", "You can't get it back." }
    elseif self.step == "wait" then pg.lines, pg.items = { "Looking for a POKéMON for you…" }, { pg.items[#pg.items] } end
    pg.title = "Random Swap"
    return pg
  end
  return ctl, prep
end

function Swap.random(n) return love.math.random(n) - 1 end

-- One swap without a screen, for the row WONDER TRADE (src/link3d/Wonder.lua owns the pictures and the texts). Call step(dt) every frame until it gives:
--   "done", { sent, received, trainer, name, evolved }   swapped and saved
--   "home"    the world did not answer and nothing was given: make one yourself, as without internet
--   "no"      text: nothing was traded and the player should know why
--   "later"   it was said yes, the answer is still on its way: the journal finishes it, now or at a next start
Swap.PATIENCE, Swap.LONG = 6, 20
function Swap.once(game, o)
  local job, ctl = { t = 0 }, nil
  local sent = o.adapter:save().party[o.index]
  function job.step(dt)
    job.t = job.t + dt
    if not ctl then
      if not o.link.open() then return job.t > Swap.PATIENCE and "home" or nil end
      ctl = Swap.controller(game, o)
      for i, e in ipairs(ctl.model.owned) do if e.ref.where == "party" and e.ref.index == o.index and not e.locked then ctl.model:choose(i); ctl:go("offer"); job.t = 0 end end
      if ctl.step ~= "offer" then return "no", TEXT.bad end
      ctl:choose({ id = "offer" })
    end
    ctl:poll(dt)
    local entry = ctl.txn.entry
    if ctl.step == "done" then
      local e, r = job.entry, ctl.result
      return "done", { sent = sent, received = o.adapter:native(e.incoming), trainer = ctl.opponent.name, name = r.species, evolved = r.evolvedName }
    elseif entry then
      if not job.entry then job.entry, job.t = entry, 0 end
      if ctl.step == "closed" and ctl.txn.state == "aborted" then return "no", TEXT.gone end
      if ctl.step == "closed" or job.t > Swap.LONG then return "later" end
    elseif ctl.step == "closed" then return ctl.failed and ctl.failed ~= TEXT.none and "no" or "home", ctl.failed
    elseif job.t > Swap.PATIENCE then ctl.prep:cancel(); return "home" end
  end
  return job
end

return Swap
