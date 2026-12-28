-- Emerald 3D, relay: rooms. Who sits where, when a match starts, who left.
-- A member is one seat: { s = session or nil when he left but his row stays, seat, id, name, avatar, his message stream }. GPL-3.0.
local Json = require("src.link.Json")
local Protocol2 = require("src.online.Protocol2")

local INTENTS = { battle = true, trade = true }                -- what room_create may make; the rest starts from an invite, a group or the direct corner

-- May these two play together? Nothing, or the field that differs. Red, Blue and Yellow need the same data; the games of
-- generation 3 check that themselves, only two copies of the same game may not differ.
local function differs(a, b, intent)
  if a.engine ~= b.engine then return "engine" end
  if a.engineVersion ~= b.engineVersion then return "engineVersion" end
  if a.kind ~= b.kind then return "kind" end
  if a.engine < 3 then
    if a.apiVersion ~= b.apiVersion then return "apiVersion" end
    if a.rulesetId ~= b.rulesetId then return "rulesetId" end
    if a.fingerprint ~= b.fingerprint then return "fingerprint" end
  else
    if intent == "battle" and a.rulesetId ~= b.rulesetId then return "rulesetId" end
    if a.version == b.version and a.fingerprint ~= b.fingerprint then return "fingerprint" end
  end
  local x, y = a.cart or {}, b.cart or {}
  for _, key in ipairs({ "id", "version", "hash" }) do if x[key] ~= y[key] then return "cart" end end
end

return function(Relay, on)
  Relay.differs = differs

  local function fail(self, s, reason, extra)
    local msg = extra or {}
    msg.type, msg.reason = "join_error", reason
    self:tell(s, msg)
  end
  Relay.fail = fail

  -- ------- rooms and seats

  -- fields: intent, engine, profile, seats, origin, and what the caller needs more (pin, listed, auto, activity)
  function Relay:newRoom(room)
    local now = self.now()
    room.id, room.members, room.stage, room.matchNo = self:roomId(), {}, room.stage or "waiting", 0
    room.reports, room.setups, room.round, room.pinFails, room.since, room.touched = {}, {}, { n = 1 }, {}, self.wallMs(), now
    self.rooms[room.id] = room
    return room
  end

  -- Puts a player on the lowest free chair. Chairs never change their number.
  function Relay:seat(room, s)
    self:leave(s)
    if s.queue then self:unqueue(s) end
    self:closeInvites(s, "busy", "busy")
    if s.group then self:leaveGroup(s) end
    local seat, at = 0, 1
    while room.members[at] and room.members[at].seat == seat do seat, at = seat + 1, at + 1 end
    local m = { s = s, id = s.id, name = s.name, avatar = s.avatar, seat = seat, ready = false, clientSeq = 0, out = 0, low = 1, queue = {}, bytes = 0 }
    if room.xg then m.gen = room.xg.gens[seat + 1] end
    table.insert(room.members, at, m)
    s.room, s.member, s.lost, s.result = room, m, nil, nil
    room.host = room.host or s.id
    self:touch(s)
    return m
  end

  function Relay:roomState(room)
    local players = {}
    for i, m in ipairs(room.members) do
      players[i] = { id = m.id, name = m.name, verified = false, role = Protocol2.SEAT_ROLES[m.seat], ready = m.ready, online = m.s ~= nil and m.s.conn ~= nil, seat = m.seat, gen = m.gen, avatar = (room.engine == 3 or room.xg) and m.avatar or nil }
    end
    return { type = "room_state", room = room.id, intent = room.intent, engine = room.engine, profile = room.profile, rule = room.profile.rule, seats = room.seats,
      locked = room.pin ~= nil, listed = room.listed == true, auto = room.auto == true, origin = room.origin, players = players, spectators = {}, stage = room.stage, host = room.host,
      seed = room.seed, match = room.match, maxSpectators = 0, deadlines = {}, leader = room.leader, mode = room.xg and room.xg.mode, xg = room.xg and self:xgSnapshot(room.xg) }
  end

  function Relay:cast(room, msg)                               -- to everybody in the room
    local text = Json.encode(msg)
    for _, m in ipairs(room.members) do if m.s and m.s.conn then self.out(m.s.conn, text) end end
  end

  function Relay:castRoom(room)
    room.touched = self.now()
    self:cast(room, self:roomState(room))
  end

  -- ------- start

  function Relay:matchStart(room, m)
    local players, peer, host, guest = {}, nil, room.members[1], room.members[2]
    for i, other in ipairs(room.members) do
      players[i] = { id = other.id, name = other.name, seat = other.seat }
      if other ~= m then peer = peer or other end
    end
    local msg = { type = "match_start", role = Protocol2.SEAT_ROLES[m.seat], seat = m.seat, room = room.id, match = room.match, seats = room.seats, engine = room.engine, seed = room.seed, ruleset = room.profile.rulesetId, rule = room.profile.rule, players = players }
    if room.engine < 3 then                                    -- generation 3 sends its teams itself
      msg.peerName, msg.theirParty, msg.hostName, msg.hostParty, msg.guestName, msg.guestParty = peer.name, peer.party, host.name, host.party, guest.name, guest.party
    end
    if m.s then self:tell(m.s, msg) end
  end

  function Relay:start(room)
    self:abortRound(room, "left")
    room.matchNo = room.matchNo + 1
    room.match, room.seed, room.stage = room.id .. "-m" .. room.matchNo, self.random(2147483646) + 1, "battling"
    room.reports, room.setups, room.settled, room.reportAt = {}, {}, false, nil
    room.fight = nil
    if room.engine < 3 and room.intent == "battle" then
      room.fight = {}
      for _, m in ipairs(room.members) do room.fight[m.seat] = true end
    end
    self:castRoom(room)
    for _, m in ipairs(room.members) do
      self:matchStart(room, m)
      if m.s then self:touch(m.s) end
    end
  end

  -- After somebody sat down. The games of generation 3 start as soon as every chair is taken.
  function Relay:seated(room)
    if room.engine == 3 and #room.members >= room.seats then self:start(room) else self:castRoom(room) end
    if room.listed then self:pushDirect(room.activity) end
  end

  -- ------- leaving

  local function without(room, m)
    for i, other in ipairs(room.members) do if other == m then table.remove(room.members, i) return end end
  end

  local function alive(room)                                   -- the first player who is really there
    for _, m in ipairs(room.members) do if m.s then return m end end
  end

  -- how = "disconnect" when he did not leave himself but was away for too long
  function Relay:leave(s, how)
    local room, m = s.room, s.member
    if not room then return end
    s.room, s.member = nil, nil
    self:touch(s)
    if room.xg then return self:xgLeave(room, m) end
    m.s, m.queue = nil, {}
    self:leaveRound(room, m)
    if self:othersFight(room) then
      m.leftAt = self.now()                                    -- his row stays: without it the other game stops before its last turn
      if room.fight[m.seat] then self:walkOut(room, m, how or "forfeit") end
    else
      without(room, m)
    end
    local first = alive(room)
    if not first then
      self.rooms[room.id] = nil
    else
      if room.host == m.id then room.host = first.id end
      if room.leader == m.seat then self:nextLeader(room) end
      self:reopen(room)
      self:castRoom(room)
      for _, other in ipairs(room.members) do if other.s then self:touch(other.s) end end
    end
    if room.listed then self:pushDirect(room.activity) end
  end

  -- A room of generation 1 or 2 can take a new player again. Rooms of generation 3 end with their players.
  function Relay:reopen(room)
    if room.engine == 3 or room.stage ~= "battling" or room.fight or #room.members >= room.seats or room.round[0] or room.round[1] then return end
    room.stage, room.seed = "waiting", nil
    for _, m in ipairs(room.members) do m.ready = false end
  end

  -- The rows of players who left go when nobody fights any more.
  function Relay:sweep(room, now)
    local gone
    for i = #room.members, 1, -1 do
      local m = room.members[i]
      if not m.s and (not self:othersFight(room) or now - m.leftAt > self.limit.GHOST) then
        table.remove(room.members, i)
        gone = true
      end
    end
    if not gone then return end
    self:reopen(room)
    self:castRoom(room)
  end

  -- Ends the room for everybody. xg rooms say it in their own way first.
  function Relay:closeRoom(room, why, seat, detail)
    if self.rooms[room.id] ~= room then return end
    self:abortRound(room, "left")
    if room.xg then self:relayInner(room, { type = "xg_closed", why = why, seat = seat, detail = detail }) end
    self.rooms[room.id] = nil
    for _, m in ipairs(room.members) do
      local s = m.s
      if s then
        s.room, s.member = nil, nil
        if s.conn then self:tell(s, { type = "room_closed", room = room.id, reason = why }) else s.lost = { id = room.id, why = why, member = m } end
        self:touch(s)
      end
    end
    if room.listed then self:pushDirect(room.activity) end
  end

  function Relay:resumeRoom(s, ack)
    local lost, m = s.lost, s.member
    if m and (ack or 0) < m.low - 1 then self:leave(s) end     -- his count began again: he left the room while his line was cut
    if s.room then
      if s.result then self:tell(s, s.result) end
      self:tell(s, self:roomState(s.room))
      if s.room.stage == "battling" and not s.room.settled and #s.room.members > 1 then self:matchStart(s.room, s.member) end      -- lost with the line? His client takes it once
      self:replay(s, s.member, ack, true)
      s.result = nil
      self:castRoom(s.room)
    elseif lost then
      self:replay(s, lost.member, ack, false)
      self:tell(s, { type = "room_closed", room = lost.id, reason = lost.why })
      s.lost = nil
    end
  end

  -- ------- messages

  function on.room_create(self, s, msg)
    local profile = msg.profile
    if not (profile and profile.engine) then return fail(self, s, "bad_profile") end
    if msg.private and not msg.pin then return fail(self, s, "bad_pin") end
    if not INTENTS[msg.intent or "battle"] then return fail(self, s, "bad_activity") end
    local room = self:newRoom({ intent = msg.intent or "battle", engine = profile.engine, profile = profile, seats = profile.engine == 3 and profile.rulesetId == "g3_multi" and 4 or 2, pin = msg.private and msg.pin or nil, listed = true, auto = msg.auto, origin = "create" })
    self:seat(room, s)
    self:castRoom(room)
  end

  -- Nil = the PIN is right. Else the reason and what the client shows with it. Five tries per address, then ten minutes nothing.
  function Relay:wrongPin(room, ip, pin)
    local fails, now = room.pinFails[ip], self.now()
    if not fails or fails.till and now >= fails.till then fails = { n = 0 } end
    if not fails.till then
      if not pin then return "pin_required" end
      if pin == room.pin then return end
      fails.n, room.pinFails[ip] = fails.n + 1, fails
      if fails.n < self.limit.PIN_TRIES then return "bad_pin", { triesLeft = self.limit.PIN_TRIES - fails.n } end
      fails.till = now + self.limit.PIN_LOCK
    end
    return "pin_locked", { retryAt = self.wallMs() + math.floor((fails.till - now) * 1000) }
  end

  function on.room_join(self, s, msg)
    local room = self.rooms[msg.room or ""]
    if not msg.room then return fail(self, s, "bad_room") end
    if not room or not room.listed then return fail(self, s, "not_found") end
    if s.room == room then return self:tell(s, self:roomState(room)) end
    local wrong, more
    if room.pin then wrong, more = self:wrongPin(room, s.conn.ip, msg.pin) end
    if wrong then return fail(self, s, wrong, more) end
    if not (msg.profile and msg.profile.engine) then return fail(self, s, "bad_profile") end
    local field = differs(room.profile, msg.profile, room.intent)
    if field then return fail(self, s, "profile_mismatch", { field = field, detail = "The two games do not match (" .. field .. ")." }) end
    if msg.as == "spectator" then return fail(self, s, "spectators_full") end
    if #room.members >= room.seats or room.stage == "battling" then return fail(self, s, "full") end
    self:seat(room, s)
    self:seated(room)
  end

  function on.room_ready(self, s, msg)                         -- only generation 1 and 2; an empty team = not ready any more
    local room, m = s.room, s.member
    if not room or room.xg or room.engine == 3 or room.stage == "battling" then return end
    m.party = msg.party or {}
    m.ready = #m.party > 0
    local ready = 0
    for _, other in ipairs(room.members) do if other.ready then ready = ready + 1 end end
    if ready >= room.seats then return self:start(room) end
    room.stage = ready > 0 and "ready" or "waiting"
    self:castRoom(room)
  end

  -- `room` comes only from our own app: he left that room while his line was cut (src/nearby/Nearby.lua).
  function on.room_leave(self, s, _, raw) if raw.room == nil or s.room and s.room.id == raw.room then self:leave(s) end end

  -- The host's client sends this before it leaves a battle room, also when the other one still sees the last turn.
  function on.room_close(self, s)
    local room = s.room
    if not room or room.xg or room.host ~= s.id then return end
    if room.engine == 3 or self:othersFight(room, s.member) then return self:leave(s) end
    self:closeRoom(room, "closed")
  end

  function Relay:tickRooms(now)
    for _, room in pairs(self.rooms) do
      for _, m in ipairs(room.members) do if m.full and m.s then self:kickSlow(m) break end end
    end
    for _, room in pairs(self.rooms) do
      if room.xg then
        self:tickXg(room, now)
      elseif (room.stage == "waiting" or room.stage == "ready") and now - room.touched > self.limit.IDLE then
        self:closeRoom(room, "idle")
      else
        self:tickRound(room, now)
        self:tickReport(room, now)
        self:sweep(room, now)
        if room.leader then self:tickLeader(room, now) end
      end
    end
  end
end
