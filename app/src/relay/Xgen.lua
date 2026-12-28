-- Emerald 3D, relay: rooms for two games of different generations (or of generation 1 and 2 with each other), made in the Union Room.
-- First "prep": both say what they can do, show their team or their offer, and say ready. `rev` counts every change, so nobody can
-- say yes to something that he has not seen. Then xg_go: a battle, or a trade that needs both digests (Trades.lua). GPL-3.0.
local Json = require("src.link.Json")

local DEX = { { 151, 165 }, { 251, 251 }, { 386, 354 } }       -- highest species and move of a generation
local MODE = { xg_roster = "battle", xg_size_req = "battle", xg_counter = "battle", xg_offer = "trade" }
local BYTES = { g3u_table = 16384, g3u_party = 4096, g3u_action = 128, g3u_replace = 96, g3u_hash = 96, g3u_bye = 128, xg_offer = 16384 }
local BATTLE = { party = true, action = true, hash = true, replace = true, bye = true, forfeit = true, hello = true, records = true }
local LAST = { g3u_bye = true, bye = true, forfeit = true }    -- after one of these he is done with the battle

return function(Relay)
  local function sidesOf(values, make)                         -- a pair for JSON: false = nothing, for null would move the second one
    local out = {}
    for i = 1, 2 do out[i] = values[i] ~= nil and make(values[i]) or false end
    return out
  end
  local function yes() return true end

  function Relay:xgSnapshot(x)
    return { mode = x.mode, rev = x.rev, gens = x.gens, rules = x.rules, blocked = x.blocked, size = x.size, caps = sidesOf(x.caps, yes),
      rosters = sidesOf(x.rosters, function(r) return { size = r.size, digest16 = r.digest16 } end), sizeReq = sidesOf(x.sizeReq, function(n) return n end),
      offers = sidesOf(x.offers, function(o) return { offerRev = o.offerRev, digest16 = o.digest16 } end), ready = sidesOf(x.ready, yes) }
  end

  function Relay:newXgRoom(a, b, mode)
    local p, q = a.plazaProfile, b.plazaProfile
    return self:newRoom({ intent = "xg", engine = p.engine, profile = p, seats = 2, origin = "invite", stage = "prep",
      xg = { mode = mode, gens = { p.engine, q.engine }, prints = { p.fingerprint, q.fingerprint }, rev = 0, caps = { a.caps, b.caps }, rosters = {}, sizeReq = {}, offers = {}, ready = {} } })
  end

  local function bump(x) x.rev, x.ready = x.rev + 1, {} end

  -- What will they play? Two of the same generation play that game, others by the rules of the lowest generation.
  local function rules(x)
    local a, b, g, h = x.caps[1], x.caps[2], x.gens[1], x.gens[2]
    if a.proto ~= b.proto then return nil, "proto" end
    if x.mode == "trade" then
      if a.policy ~= b.policy then return nil, "policy_mismatch" end
      return { mode = "trade", gens = x.gens, policy = a.policy }
    end
    if g == h then
      if g < 3 and x.prints[1] ~= x.prints[2] then return nil, "fingerprint" end
      return { mode = "battle", ruleset = "native", gen = g, gens = x.gens }
    end
    local low = math.min(g, h, x.counter or 3)
    return { mode = "battle", ruleset = "g3u", dexMax = DEX[low][1], moveMax = DEX[low][2], moveGen = low, gens = x.gens }
  end

  local function resolve(self, room, bumped)
    local x = room.xg
    if not (x.caps[1] and x.caps[2]) then return end
    local new, blocked = rules(x)
    local text = blocked or table.concat({ new.ruleset or "trade", new.moveGen or 0, new.policy or 0 }, " ")
    if text == x.rulesText then return end
    x.rules, x.blocked, x.rulesText = new, blocked, text
    if not bumped then bump(x) end
    if blocked then return self:relayInner(room, { type = "xg_blocked", rev = x.rev, why = blocked }) end
    local msg = { type = "xg_rules", rev = x.rev }
    for k, v in pairs(new) do msg[k] = v end
    self:relayInner(room, msg)
  end

  function Relay:startXg(room)
    self:castRoom(room)
    resolve(self, room)
  end

  function Relay:xgCaps(room, m, caps)
    if room.stage ~= "prep" then return end
    room.xg.caps[m.seat + 1] = caps
    resolve(self, room)
  end

  local function nack(self, room, m, of, why, rev)             -- only for him, and without a number: it is not part of the stream
    if m.s then self:tell(m.s, { type = "room_msg", seat = -1, relay = true, msg = { type = "xg_nack", of = of, why = why, rev = rev, current = room.xg.rev } }) end
  end

  local function go(self, room)
    local x = room.xg
    room.matchNo = room.matchNo + 1
    room.match, room.seed = room.id .. "-m" .. room.matchNo, self.random(2147483646) + 1
    local msg = { type = "xg_go", rev = x.rev, seed = room.seed, match = room.match, mode = x.mode, ruleset = "trade" }
    if x.mode == "battle" then
      local r = x.rules
      msg.ruleset, msg.gen, msg.dexMax, msg.moveMax, msg.moveGen, msg.size = r.ruleset, r.gen, r.dexMax, r.moveMax, r.moveGen, x.size
      room.engine, room.stage = r.gen or 3, "battling"
    else
      x.agreed, room.stage = x.ready[1], "trading"
    end
    self:relayInner(room, msg)
    self:castRoom(room)
  end

  -- One message in the prep. Returns a reason when it is refused.
  local function prep(self, room, m, inner)
    local x, i, kind = room.xg, m.seat + 1, inner.type
    if inner.rev ~= x.rev then return inner.rev and "stale_rev" or "bad" end
    if MODE[kind] and MODE[kind] ~= x.mode then return "mode" end
    if kind == "xg_ready" then
      if not inner.digest16 then return "bad" end
      if not x.rules then return "no_rules" end
      if x.mode == "battle" and not x.size then return "no_roster" end
      if x.mode == "trade" and not (x.offers[1] and x.offers[2]) then return "no_offer" end
      if x.ready[i] then return end
      x.ready[i] = inner.digest16
      self:forward(room, m, inner)
      if not (x.ready[1] and x.ready[2]) then return end
      if x.mode == "battle" or x.ready[1] == x.ready[2] then return go(self, room) end
      x.ready = {}
      for _, both in ipairs(room.members) do nack(self, room, both, kind, "digest", x.rev) end
      return
    elseif kind == "xg_roster" then
      if not (inner.size and inner.digest16) then return "bad" end
      x.rosters[i] = { size = inner.size, digest16 = inner.digest16 }
    elseif kind == "xg_size_req" then
      if not inner.size then return "bad" end
      x.sizeReq[i] = inner.size
    elseif kind == "xg_counter" then
      local low = math.min(x.gens[1], x.gens[2])
      if x.gens[1] == x.gens[2] then return "same_gen" end
      if not inner.gen or inner.gen > low then return "bad" end
      x.counter = inner.gen < low and inner.gen or nil
    elseif kind == "xg_offer" then
      if not (inner.offerRev and inner.payload and inner.digest16) then return "bad" end
      if x.offers[i] and inner.offerRev <= x.offers[i].offerRev then return "stale_offer" end
      x.offers[i] = { offerRev = inner.offerRev, digest16 = inner.digest16 }
    else
      return
    end
    bump(x)
    self:forward(room, m, inner)
    self:relayInner(room, { type = "xg_rev", rev = x.rev, seat = m.seat, cause = kind })
    if kind == "xg_counter" then resolve(self, room, true) end
    local a, b, want = x.rosters[1], x.rosters[2], x.sizeReq[1]
    if (kind == "xg_roster" or kind == "xg_size_req") and a and b then
      x.size = math.min(a.size, b.size)
      if want and want == x.sizeReq[2] and want < x.size then x.size = want end
      self:relayInner(room, { type = "xg_size", rev = x.rev, size = x.size })
    end
  end

  function Relay:xgMessage(room, m, inner)
    local x, kind = room.xg, inner.type
    local text = Json.encode(inner)
    if #text > (BYTES[kind] or self.limit.INNER) then return end
    room.touched = self.now()
    if kind == "xg_cancel" then
      if room.stage ~= "battling" then self:closeRoom(room, "cancel", m.seat, inner.why) end
    elseif room.stage == "prep" then
      if kind == "xg_caps" then
        if not Relay.goodCaps(inner.caps) then return nack(self, room, m, kind, "bad") end
        self:forward(room, m, inner, text)
        return self:xgCaps(room, m, inner.caps)
      end
      local why = prep(self, room, m, inner)
      if why then nack(self, room, m, kind, why, inner.rev) end
    elseif room.stage == "trading" then
      if kind ~= "trade_confirm" then return end
      if inner.digest ~= x.agreed then return nack(self, room, m, kind, "digest_unagreed") end
      self:confirm(room, m, inner)
    else
      local ok = BATTLE[kind]
      if x.rules.ruleset == "g3u" then
        ok = BYTES[kind] and kind:sub(1, 4) == "g3u_" and (kind ~= "g3u_table" or x.gens[m.seat + 1] < x.gens[2 - m.seat]) or kind == "bye" or kind == "forfeit"
      elseif x.rules.gen == 3 then
        ok = kind:sub(1, 6) == "game3_" or kind == "bye" or kind == "forfeit"
      end
      if not ok then return end
      self:forward(room, m, inner, text)
      if LAST[kind] then self:xgDone(room, m) end
    end
  end

  -- After a trade, or one that failed: back to the prep for the next one.
  function Relay:xgRound(room, cause)
    if room.stage ~= "trading" then return end
    local x = room.xg
    room.stage, x.offers, x.agreed = "prep", {}, nil
    bump(x)
    self:relayInner(room, { type = "xg_rev", rev = x.rev, seat = -1, cause = cause })
    self:castRoom(room)
  end

  -- This player is done with the battle. The other one may still see the last turn, so nothing closes yet.
  function Relay:xgDone(room, m) if room.stage == "battling" then m.done = true end end

  local function other(room, m) return room.members[1] == m and room.members[2] or room.members[1] end

  function Relay:xgLeave(room, m)
    local peer = other(room, m)
    m.s, m.queue, m.leftAt = nil, {}, self.now()
    if not peer or not peer.s then self.rooms[room.id] = nil return end
    if room.stage == "battling" and m.done and not peer.done then return self:castRoom(room) end      -- tickXg closes it
    self:closeRoom(room, "left", m.seat)
  end

  function Relay:tickXg(room, now)
    if room.stage == "prep" and now - room.touched > self.limit.IDLE then return self:closeRoom(room, "idle") end
    if room.stage == "trading" then self:tickRound(room, now) end
    for _, m in ipairs(room.members) do
      if not m.s then
        local peer = other(room, m)
        if peer.done or now - m.leftAt > self.limit.XG_GHOST then return self:closeRoom(room, "left", m.seat) end
      end
    end
  end
end
