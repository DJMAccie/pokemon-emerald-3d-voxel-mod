-- Emerald 3D, relay: groups. One player opens a group for an activity, others ask to join, the leader says yes and starts. The desks of
-- Ruby and Sapphire, the wireless minigames, contests, record mixing and battles for four work like this. GPL-3.0.
local Protocol2 = require("src.online.Protocol2")

return function(Relay, on)
  local function find(list, s) for i, p in ipairs(list) do if p.s == s then return i end end end

  local function people(list, seats)
    local out = {}
    for i, p in ipairs(list) do out[i] = { id = p.s.id, name = p.s.name, avatar = p.avatar, seat = seats and i - 1 or nil, online = p.s.conn ~= nil } end
    return out
  end

  local function castGroup(self, g)
    local msg = { type = "group_state", leader = g.leader.id, activity = g.activity, min = g.min, max = g.max, members = people(g.members, true), pending = people(g.pending) }
    for _, list in ipairs({ g.members, g.pending }) do for _, p in ipairs(list) do self:tell(p.s, msg) end end
    self.staleGroups[g.activity] = true
    self:touch(g.leader)
  end

  local function out(self, g, s, why)                          -- this player is not in the group any more
    s.group = nil
    if s.conn then self:tell(s, { type = "group_closed", leader = g.leader.id, why = why }) else s.lostGroup = { type = "group_closed", leader = g.leader.id, why = why } end
  end

  local function endGroup(self, g, memberWhy, pendingWhy)
    self.groups[g] = nil
    for _, p in ipairs(g.pending) do out(self, g, p.s, pendingWhy) end
    for _, p in ipairs(g.members) do out(self, g, p.s, memberWhy) end
    self.staleGroups[g.activity] = true
    self:touch(g.leader)
  end

  function Relay:leaveGroup(s)
    local g = s.group
    if not g then return end
    if g.leader == s then return endGroup(self, g, "leader_left", "leader_left") end
    for _, list in ipairs({ g.members, g.pending }) do
      local i = find(list, s)
      if i then table.remove(list, i) end
    end
    out(self, g, s, "left")
    castGroup(self, g)
  end

  function Relay:groupAway(s) if s.group.leader == s then castGroup(self, s.group) else self:leaveGroup(s) end end

  function Relay:resumeGroup(s)
    if s.lostGroup then self:tell(s, s.lostGroup) end
    s.lostGroup = nil
    if s.group then castGroup(self, s.group) end
  end

  function on.group_open(self, s, msg)
    local size, profile = Protocol2.GROUP_CAPACITY[msg.activity or ""], msg.profile
    if not size then return self:fail(s, "bad_activity") end
    if not profile or profile.engine ~= 3 then return self:fail(s, "bad_profile") end
    self:leaveGroup(s)
    self:setAvatar(s, msg.avatar)
    s.group = { leader = s, activity = msg.activity, min = size[1], max = size[2], profile = profile, members = { { s = s, avatar = s.avatar } }, pending = {} }
    self.groups[s.group] = true
    castGroup(self, s.group)
  end

  function on.group_join(self, s, msg)
    local leader = self.byId[msg.leader or ""]
    local g = leader and leader.group
    if not g or g.leader ~= leader then return self:fail(s, "group_not_found") end
    if s.group == g then return castGroup(self, g) end
    if #g.members >= g.max then return self:fail(s, "group_full") end
    local field = not (msg.profile and msg.profile.engine) and "engine" or Relay.differs(g.profile, msg.profile, Protocol2.ACTIVITY_INTENT[g.activity])
    if field then return self:fail(s, "profile_mismatch", { field = field }) end
    self:leaveGroup(s)
    self:setAvatar(s, msg.avatar)
    s.group = g
    g.pending[#g.pending + 1] = { s = s, avatar = s.avatar }
    self:tell(leader, { type = "group_request", from = s.id, name = s.name, avatar = s.avatar })
    castGroup(self, g)
  end

  function on.group_accept(self, s, msg)
    local g, who = s.group, self.byId[msg.from or ""]
    if not g or g.leader ~= s then return self:fail(s, "not_leader") end
    local i = who and find(g.pending, who)
    if i then
      local p = table.remove(g.pending, i)
      if msg.ok and #g.members < g.max then g.members[#g.members + 1] = p else out(self, g, who, msg.ok and "full" or "declined") end
    end
    castGroup(self, g)
  end

  function on.group_start(self, s)
    local g = s.group
    if not g or g.leader ~= s then return self:fail(s, "not_leader") end
    if #g.members < g.min then return self:fail(s, "group_below_min") end
    local intent = Protocol2.ACTIVITY_INTENT[g.activity]
    local room = self:newRoom({ intent = intent, engine = 3, profile = g.profile, seats = #g.members, origin = "group", leader = intent == "minigame" and 0 or nil, epoch = 1 })
    for _, p in ipairs(g.members) do p.s.group = nil end
    for _, p in ipairs(g.members) do self:seat(room, p.s) end
    self:start(room)
    endGroup(self, g, "started", "full")                       -- after the room: the others read the names from the group first
  end

  function on.group_leave(self, s) self:leaveGroup(s) end

  local function list(self, activity)
    local rows = {}
    for g in pairs(self.groups) do
      if g.activity == activity then rows[#rows + 1] = { leader = g.leader.id, name = g.leader.name, avatar = g.members[1].avatar, version = g.profile.version, joined = #g.members, min = g.min, max = g.max } end
    end
    table.sort(rows, function(a, b) return a.leader < b.leader end)
    return { type = "group_list", activity = activity, groups = rows }
  end

  function on.group_list(self, s, msg)
    s.groupWatch = msg.activity
    if msg.activity then self:tell(s, list(self, msg.activity)) end
  end

  function Relay:flushGroups()
    for activity in pairs(self.staleGroups) do
      local msg = list(self, activity)
      for _, s in ipairs(self.people) do if s.groupWatch == activity then self:tell(s, msg) end end
    end
    self.staleGroups = {}
  end

  -- ------- minigames: the game of one seat, the leader, decides what happens

  function Relay:nextLeader(room)
    local best
    for _, m in ipairs(room.members) do                        -- the next higher seat that is there, else the lowest
      if m.s and m.s.conn and m.seat ~= room.leader and (not best or m.seat > room.leader and best < room.leader) then best = m.seat end
    end
    if not best then return end
    local before = room.leader
    room.leader, room.epoch, room.leaderAway = best, room.epoch + 1, nil
    self:relayInner(room, { type = "game3_mg_leader", seat = best, prev = before, epoch = room.epoch })
    return true
  end

  function Relay:tickLeader(room, now)
    for _, m in ipairs(room.members) do
      if m.seat == room.leader then
        if m.s and m.s.conn then room.leaderAway = nil return end
        room.leaderAway = room.leaderAway or now
        if now - room.leaderAway > self.limit.LEADER and self:nextLeader(room) then self:castRoom(room) end
        return
      end
    end
  end
end
