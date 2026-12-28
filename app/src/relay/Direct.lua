-- Emerald 3D, relay: the direct corner, the man at the desk of the Trade Center and the Colosseum. Three ways: find somebody (queue),
-- choose from a list, or wait in an own room, with or without a PIN. Rooms here are listed rooms with an activity. GPL-3.0.
local Protocol2 = require("src.online.Protocol2")

local HOME = { firered = 1, leafgreen = 1, emerald = 2, ruby = 2, sapphire = 2 }

return function(Relay, on)
  local function seatsOf(activity, wanted)
    if activity == "battle_multi" then return 4 end
    return math.min(wanted or 2, Protocol2.GROUP_CAPACITY[activity][2])
  end

  -- Would these two games play? FireRed and Emerald only trade when both can link nationally; otherwise they walk out again.
  local function fits(activity, a, b)
    if Relay.differs(a.profile, b.profile, Protocol2.ACTIVITY_INTENT[activity]) then return false end
    local x, y = a.avatar or {}, b.avatar or {}
    return activity ~= "trade" or HOME[a.profile.version] == HOME[b.profile.version] or x.canLinkNationally == true and y.canLinkNationally == true
  end

  local function hosted(self, activity)                        -- the waiting rooms of this activity, oldest first
    local rooms = {}
    for _, room in pairs(self.rooms) do
      local host = room.activity == activity and room.stage == "waiting" and room.members[1]
      if host and host.s and host.s.conn and #room.members < room.seats then rooms[#rooms + 1] = room end
    end
    table.sort(rooms, function(a, b) return a.id < b.id end)
    return rooms
  end

  local function waiting(self, activity)                       -- who is in the queue, oldest first
    local list = {}
    for _, s in ipairs(self.people) do if s.queue and s.queue.activity == activity and s.conn then list[#list + 1] = s end end
    table.sort(list, function(a, b) return a.queue.no < b.queue.no end)
    return list
  end

  function Relay:unqueue(s, why)
    local activity = s.queue.activity
    s.queue = nil
    self:tell(s, { type = "direct_state", activity = activity, queued = false, why = why or "paired" })
    self:pushDirect(activity)
    self:touch(s)
  end

  -- Puts waiting players together: first into rooms that are open for everybody, then with each other.
  function Relay:pair(activity)
    if not Protocol2.DIRECT_ACTIVITIES[activity or ""] then return end
    for _, room in ipairs(hosted(self, activity)) do
      for _, s in ipairs((not room.pin or room.auto) and waiting(self, activity) or {}) do
        if #room.members < room.seats and fits(activity, { profile = room.profile, avatar = room.members[1].avatar }, s.queue) then
          self:seat(room, s)
          self:seated(room)
        end
      end
    end
    local list, seats = waiting(self, activity), seatsOf(activity)
    for _, first in ipairs(list) do
      local party = { first }
      for _, s in ipairs(first.queue and list or {}) do
        local ok = s.queue and s ~= first and #party < seats
        for _, other in ipairs(ok and party or {}) do ok = ok and fits(activity, other.queue, s.queue) end
        if ok then party[#party + 1] = s end
      end
      if first.queue and #party == seats then
        local room = self:newRoom({ intent = Protocol2.ACTIVITY_INTENT[activity], engine = 3, profile = first.queue.profile, seats = seats, origin = "direct" })
        for _, s in ipairs(party) do self:seat(room, s) end
        self:start(room)
      end
    end
  end

  -- Two friends who both choose SET PIN with the same number: the second one sits down with the first.
  local function samePin(self, s, activity, profile, pin)
    for _, room in ipairs(pin and hosted(self, activity) or {}) do
      if room.pin and not self:wrongPin(room, s.conn.ip, pin) and fits(activity, { profile = room.profile, avatar = room.members[1].avatar }, { profile = profile, avatar = s.avatar }) then return room end
    end
  end

  function on.direct_queue(self, s, msg)
    local activity, profile = msg.activity, msg.profile
    if not Protocol2.DIRECT_ACTIVITIES[activity or ""] then return self:fail(s, "bad_activity") end
    if not profile or profile.engine ~= 3 then return self:fail(s, "bad_profile") end
    if s.room and s.room.origin == "direct" and s.room.stage ~= "waiting" then return end      -- asked twice, and the first time gave him a partner
    self:setAvatar(s, msg.avatar)
    self:leave(s)
    local friend = samePin(self, s, activity, profile, msg.pin)
    if friend then
      s.queue = nil
      self:tell(s, { type = "direct_state", activity = activity, queued = false, why = "paired" })
      self:seat(friend, s)
      self:seated(friend)
    elseif msg.pin or not msg.auto then
      local room = self:newRoom({ intent = Protocol2.ACTIVITY_INTENT[activity], engine = 3, profile = profile, seats = seatsOf(activity, msg.seats), pin = msg.pin, listed = true, auto = msg.auto, origin = "direct", activity = activity })
      s.queue = nil
      self:seat(room, s)
      self:tell(s, { type = "direct_state", activity = activity, queued = false, hosting = room.id })
      self:castRoom(room)
    else
      self.queueNo = (self.queueNo or 0) + 1
      s.queue = { activity = activity, profile = profile, avatar = s.avatar, preview = msg.preview, since = self.wallMs(), no = self.queueNo }
      self:tell(s, { type = "direct_state", activity = activity, queued = true })
      self:touch(s)
    end
    self:pushDirect(activity)
    self:pair(activity)
  end

  function Relay:leaveDirect(s)
    s.directWatch = nil
    if s.queue then self:pushDirect(s.queue.activity) end
    s.queue = nil
    self:touch(s)
  end

  function on.direct_leave(self, s)
    local room = s.room
    self:leaveDirect(s)
    if room and room.origin == "direct" and room.stage == "waiting" then
      self:leave(s)
      self:tell(s, { type = "room_closed", room = room.id, reason = "closed" })
    end
    self:tell(s, { type = "direct_state", queued = false, why = "left" })
  end

  local function list(self, activity, viewer)
    local rows = {}
    for _, s in ipairs(waiting(self, activity)) do
      if s ~= viewer then rows[#rows + 1] = { kind = "player", id = s.id, name = s.name, verified = false, avatar = s.queue.avatar, version = s.queue.profile.version, preview = s.queue.preview, since = s.queue.since } end
    end
    for _, room in ipairs(hosted(self, activity)) do
      local host = room.members[1]
      if host.s ~= viewer then rows[#rows + 1] = { kind = "room", room = room.id, host = host.id, name = host.name, avatar = host.avatar, version = room.profile.version, locked = room.pin ~= nil, auto = room.auto == true, seats = room.seats, players = #room.members, since = room.since } end
    end
    table.sort(rows, function(a, b) return a.since < b.since end)
    return { type = "direct_list", activity = activity, entries = rows }
  end

  function on.direct_list(self, s, msg)
    s.directWatch = Protocol2.DIRECT_ACTIVITIES[msg.activity or ""] and msg.activity or nil
    self:touch(s)
    if s.directWatch then self:tell(s, list(self, s.directWatch, s)) end
  end

  function Relay:pushDirect(activity) if activity then self.staleDirect[activity] = true end end

  function Relay:flushDirect()
    for activity in pairs(self.staleDirect) do
      for _, s in ipairs(self.people) do if s.directWatch == activity and s.conn then self:tell(s, list(self, activity, s)) end end
    end
    self.staleDirect = {}
  end
end
