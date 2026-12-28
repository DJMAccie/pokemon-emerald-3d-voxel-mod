-- Emerald 3D, relay: "do you want to trade / battle / chat?" from one player to another. Yes = the relay makes a room for the two.
-- xg_trade and xg_battle are for games of different generations (Xgen.lua). GPL-3.0.
local Protocol2 = require("src.online.Protocol2")
local Limits = require("src.relay.Limits")

local NATIVE = { battle_single = true, battle_double = true, trade = true, chat = true, card = true }
local FREE = { idle = true, recruiting = true, waiting = true }
local CHAT_SEATS = 5                                           -- a chat starts with two (room.seats), three more may join

return function(Relay, on)
  function Relay:tellInvite(inv)
    local s = inv.from
    self:tell(inv.to, { type = "invite_in", id = inv.id, from = { id = s.id, name = s.name, verified = false, where = self:where(s), avatar = self:where(s) ~= "game" and s.avatar or nil }, activity = inv.activity, detail = inv.detail, expiresAt = inv.expiresAt })
  end

  local function tellSent(self, inv)
    self:tell(inv.from, { type = "invite_sent", id = inv.id, to = inv.to.id, activity = inv.activity, expiresAt = inv.expiresAt })
  end

  -- The end of an invite, for the one who sent it. His game waits for this, so it is kept for when it gets lost with his line.
  local function answer(self, s, id, why, room, to, activity)
    local msg = { type = "invite_closed", id = id, why = why, room = room and room.id, to = to.id, activity = activity }
    table.insert(s.answers, 1, msg)
    s.answers[4] = nil
    self:tell(s, msg)
    return msg
  end

  local function close(self, inv, why, room)
    self.invites[inv.id] = nil
    self:tell(inv.to, answer(self, inv.from, inv.id, why, room, inv.to, inv.activity))
  end

  -- He is back on a new line: the invites that are open, the answers that he may have missed, and an end for an invite that never reached us.
  function Relay:resumeInvites(s)
    for _, inv in pairs(self.invites) do
      if inv.from == s then tellSent(self, inv) elseif inv.to == s then self:tellInvite(inv) end
    end
    for _, msg in ipairs(s.answers) do
      if msg.room and not (s.room and s.room.id == msg.room) then msg.why, msg.room = "target_left", nil end      -- that room is gone already
      self:tell(s, msg)
    end
    self:tell(s, { type = "invite_closed", id = "i" .. self:hex(16), why = "offline" })
  end

  -- Every open invite of this player ends: `mine` for those that he sent, `theirs` for those that he got.
  function Relay:closeInvites(s, mine, theirs)
    for _, inv in pairs(self.invites) do
      if inv.from == s then close(self, inv, mine) elseif inv.to == s then close(self, inv, theirs or mine) end
    end
  end

  function Relay:tickInvites(now)
    for _, inv in pairs(self.invites) do if now > inv.till then close(self, inv, "timeout") end end
  end

  local function profileOf(s, engine)
    if s.plaza then return s.plazaProfile elseif s.queue then return s.queue.profile end
    for _, p in ipairs(s.profiles) do if p.engine == engine then return p end end
  end

  local function accept(self, inv)
    local a, b, xg = inv.from, inv.to, Protocol2.XG_ACTIVITIES[inv.activity]
    if a.room or b.room then return close(self, inv, "busy") end
    if xg and not (a.plaza and a.plaza == b.plaza) then return close(self, inv, "not_plaza") end
    local room = xg and self:newXgRoom(a, b, xg) or self:newRoom({ intent = Protocol2.ACTIVITY_INTENT[inv.activity], engine = 3, profile = inv.profile, seats = 2, origin = "invite" })
    close(self, inv, "accepted", room)                         -- the games wait for this id, so it goes first
    self:seat(room, a)
    self:seat(room, b)
    if xg then self:startXg(room) else self:start(room) end
  end

  -- Walks up to people who already chat.
  local function joinChat(self, s, to, msg, no)
    local room = to.room
    if not room or room.intent ~= "chat" then return no("no_room") end
    if #room.members >= CHAT_SEATS then return no("group_full") end
    answer(self, s, "i" .. self:hex(16), "accepted", room, to, msg.activity)
    local m = self:seat(room, s)
    self:castRoom(room)
    self:matchStart(room, m)
    for _, other in ipairs(room.members) do if other.s then self:touch(other.s) end end
  end

  function on.invite(self, s, msg)
    local to, activity, detail = self.byId[msg.to or ""], msg.activity or "", msg.detail or {}
    local xg = Protocol2.XG_ACTIVITIES[activity]
    local function no(why) self:tell(s, { type = "invite_closed", why = why, to = msg.to, activity = msg.activity }) end
    if not msg.to then return end
    if to == s then return no("self") end
    if not Limits.take(s.invites, 1, self.limit.INVITES / 10, self.limit.INVITES, self.now()) then return no("rate_limited") end
    if not to or not to.conn then return no("offline") end
    if not xg and not NATIVE[activity] then return no("bad_activity") end
    if s.room and #s.room.members == 1 then self:leave(s) end   -- alone in an old room
    if s.room then return no("busy") end
    if xg then
      if not s.plaza or s.plaza ~= to.plaza then return no("not_plaza") end
      if to.room or not FREE[self:status(to)] then return no("busy") end
    else
      local mine, theirs = msg.profile, profileOf(to, 3)
      if not mine or not theirs or mine.engine ~= 3 or Relay.differs(mine, theirs) then return no("profile_mismatch") end
      if activity == "chat" and detail.join then return joinChat(self, s, to, msg, no) end
      if to.room or self:where(to) == "game" then return no("busy") end
    end
    local inv
    for _, other in pairs(self.invites) do
      if other.activity == activity and (other.from == to and other.to == s or other.from == s and other.to == to) then inv = other end
    end
    if inv and inv.from == to then                             -- they asked each other at the same time
      answer(self, s, "i" .. self:hex(16), "crossed", nil, to, activity)
      return accept(self, inv)
    end
    inv = inv or { id = "i" .. self:hex(16), from = s, to = to, activity = activity }      -- asked again: the same invite, fresh
    inv.detail, inv.profile, inv.till, inv.expiresAt = detail, msg.profile, self.now() + self.limit.INVITE, self.wallMs() + self.limit.INVITE * 1000
    self.invites[inv.id] = inv
    if to.queue and to.queue.activity == activity then         -- he waits in the direct corner for just this
      self:unqueue(to)
      return accept(self, inv)
    end
    tellSent(self, inv)
    self:tellInvite(inv)
  end

  function on.invite_reply(self, s, msg)
    local inv = self.invites[msg.id or ""]
    if not inv or inv.to ~= s then return end
    if msg.accept then accept(self, inv) else close(self, inv, "declined") end
  end
end
