-- Emerald 3D, relay: the Union Room (kind "union": rooms of 40 places with visible trainers) and the counters of the
-- Pokemon Center's wireless screen (kind "wireless"). GPL-3.0.
local Json = require("src.link.Json")
local Protocol2 = require("src.online.Protocol2")
local Limits = require("src.relay.Limits")

local FAMILY = { red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2, firered = 3, leafgreen = 3, emerald = 3, ruby = 3, sapphire = 3 }

return function(Relay, on)
  -- The avatar that others see: a name that can be drawn and the generation, that the relay knows best.
  function Relay:setAvatar(s, avatar, engine)
    if not avatar then return end
    avatar.name, avatar.gen = Limits.name(avatar.name) or s.name:sub(1, 10), engine or 3
    s.avatar = avatar
  end

  -- What a game can do with the other generations. Nil = the client sent something wrong.
  function Relay.goodCaps(caps)
    if not caps then return end
    for gen, list in pairs(caps.gens) do
      for _, entry in ipairs(list) do if FAMILY[entry.version] ~= tonumber(gen) then return end end
    end
    return caps
  end

  local function row(self, s)
    local room, g = s.room, s.group
    local out = { id = s.id, name = s.name, verified = false, slot = s.slot, online = s.conn ~= nil, status = self:status(s), avatar = s.avatar, caps = s.caps, board = s.presence.board }
    if g and g.leader == s then out.recruiting = { activity = g.activity, joined = #g.members, min = g.min, max = g.max } end
    if room and room.intent == "chat" then                     -- others may walk up to a chat and join it
      local ids = {}
      for i, m in ipairs(room.members) do ids[i] = m.id end
      out.group = { leader = ids[1], members = ids, activity = "chat" }
    end
    return out
  end

  local function tellPlaza(self, plaza, delta, but)
    self.plazaRev = self.plazaRev + 1
    local text = Json.encode({ type = "plaza_delta", kind = "union", instance = plaza.n, rev = self.plazaRev, joined = delta.joined or {}, left = delta.left or {}, changed = delta.changed or {} })
    for _, s in pairs(plaza.members) do if s ~= but and s.conn then self.out(s.conn, text) end end
  end

  function Relay:plazaState(s)
    local rows = {}
    for slot = 1, Protocol2.PLAZA_CAP do if s.plaza.members[slot] then rows[#rows + 1] = row(self, s.plaza.members[slot]) end end
    return { type = "plaza_state", kind = "union", instance = s.plaza.n, cap = Protocol2.PLAZA_CAP, rev = self.plazaRev, you = s.slot, members = rows }
  end

  -- Tells the Union Room about everybody who changed since the last line.
  function Relay:flushPlaza()
    if not next(self.restale) then return end
    local changed = {}
    for s in pairs(self.restale) do
      if s.plaza then
        local one = row(self, s)
        local text = Json.encode(one)
        if text ~= s.plazaText then
          s.plazaText = text
          changed[s.plaza] = changed[s.plaza] or {}
          table.insert(changed[s.plaza], one)
        end
      end
    end
    self.restale = {}
    for plaza, rows in pairs(changed) do tellPlaza(self, plaza, { changed = rows }) end
  end

  function Relay:leavePlaza(s)
    local plaza = s.plaza
    if not plaza then return end
    plaza.members[s.slot], plaza.count = nil, plaza.count - 1
    s.plaza, s.slot, s.plazaText, s.presence.board = nil, nil, nil, nil
    self:closeInvites(s, "sender_left", "target_left")
    tellPlaza(self, plaza, { left = { s.id } })
    if plaza.count == 0 then for i, other in ipairs(self.plazas) do if other == plaza then table.remove(self.plazas, i) break end end end
    self:touch(s)
  end

  local function enter(self, s)                                -- the fullest Union Room that has a place, else a new one
    local best, used = nil, {}
    for _, plaza in ipairs(self.plazas) do
      used[plaza.n] = true
      if plaza.count < Protocol2.PLAZA_CAP and (not best or plaza.count > best.count) then best = plaza end
    end
    if not best then
      best = { n = 1, members = {}, count = 0 }
      while used[best.n] do best.n = best.n + 1 end
      self.plazas[#self.plazas + 1] = best
    end
    s.slot, s.plaza, best.count = 1, best, best.count + 1
    while best.members[s.slot] do s.slot = s.slot + 1 end
    best.members[s.slot] = s
    local mine = row(self, s)
    s.plazaText = Json.encode(mine)
    tellPlaza(self, best, { joined = { mine } }, s)
  end

  function on.plaza_join(self, s, msg)
    if msg.kind == "wireless" then
      s.wireless, self.countsText = true, nil
      return
    elseif msg.kind ~= "union" then
      return
    end
    local profile, avatar = msg.profile or {}, msg.avatar
    if (msg.cap or 0) < Protocol2.PLAZA_CAP then return self:refuse(s.conn, "This app is too old for the Union Room. Please update it.") end
    if FAMILY[profile.version] ~= profile.engine or not profile.engine or profile.engine < 3 and profile.rulesetId ~= "union" then return self:fail(s, "bad_profile") end
    if not avatar or FAMILY[avatar.version] ~= profile.engine then return self:fail(s, "bad_avatar") end
    if msg.caps and not Relay.goodCaps(msg.caps) then return self:fail(s, "bad_caps") end
    avatar.style = avatar.style or "player"
    s.caps, s.plazaProfile = msg.caps, profile
    self:setAvatar(s, avatar, profile.engine)
    self:touch(s)
    if not s.plaza then enter(self, s) end
    self:tell(s, self:plazaState(s))
  end

  function on.plaza_leave(self, s, msg)
    if msg.kind == "wireless" then s.wireless = nil elseif msg.kind == "union" then self:leavePlaza(s) end
  end

  function on.set_caps(self, s, msg)
    if not Relay.goodCaps(msg.caps) then return self:fail(s, "bad_caps") end
    s.caps = msg.caps
    self:touch(s)
    if s.room and s.room.xg then self:xgCaps(s.room, s.member, msg.caps) end
  end

  -- How many trainers do what, for the wireless screen.
  function Relay:tickCounts(now)
    if now - self.countsAt < self.limit.COUNTS then return end
    local counts = { type = "plaza_counts", union = 0, trade = 0, battle = 0, chat = 0, minigame = 0, link = 0 }
    for _, s in ipairs(self.people) do
      local what = s.room and (s.room.xg and s.room.xg.mode or s.room.intent) or s.plaza and "union"
      if counts[what or ""] then counts[what] = counts[what] + 1 end
    end
    counts.total = counts.trade + counts.battle + counts.union
    local text = table.concat({ counts.union, counts.trade, counts.battle, counts.chat, counts.minigame, counts.link }, " ")
    if text == self.countsText and now - self.countsAt < self.limit.COUNTS_ALWAYS then return end
    self.countsAt, self.countsText = now, text
    for _, s in ipairs(self.people) do if s.wireless then self:tell(s, counts) end end
  end
end
