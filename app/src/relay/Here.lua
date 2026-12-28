-- Emerald 3D, relay: friends who walk in the same world. Trainers on the same map, or on a map beside it, get each other's last step, and one can ask the
-- other for a trade or a battle. Only a picture and a question: no room, no rule and no save knows about it. GPL-3.0.
local Json = require("src.link.Json")
local Limits = require("src.relay.Limits")
local Step = require("src.relay.Step")
local WHAT = { trade = true, battle = true }
local WHY = { no = true, busy = true, cant = true }

return function(Relay, on)
  local function near(a, b)
    local x, y = a.here, b.here
    return x and y and a.conn and b.conn and (x.map == y.map or a.around[y.map] or b.around[x.map])
  end

  local function part(self, a, b)                               -- these two do not see each other any more
    a.sees[b], b.sees[a] = nil, nil
    self:tell(a, { type = "e3d_here", id = b.id })
    self:tell(b, { type = "e3d_here", id = a.id })
  end

  local function pass(self, s)                                  -- tell everybody near where he is
    local text = Json.encode(s.here)
    s.hereLate = nil
    for _, other in ipairs(self.people) do
      if other ~= s and near(s, other) then
        self.out(other.conn, text)
        if not s.sees[other] then
          s.sees[other], other.sees[s] = true, true
          self:tell(s, other.here)
        end
      elseif s.sees and s.sees[other] then part(self, s, other) end
    end
  end

  -- A step without a map = he is not in the world now.
  function on.e3d_here(self, s, _, raw)
    if raw.map == nil then return self:leaveHere(s) end
    local step = Step.read(raw)
    if not step then return end
    s.around, s.sees, s.steps = raw.around and Step.around(raw.around) or s.around or {}, s.sees or {}, s.steps or {}
    step.type, step.id, step.name = "e3d_here", s.id, s.name
    if not s.here and s.pact then                               -- he is back in the world: what they agreed is over
      if s.pact.pact == s then s.pact.pact = nil end
      s.pact = nil
    end
    s.here, s.hereLate = step, true                             -- too fast: the clock sends the last one
    if Limits.take(s.steps, 1, self.limit.STEPS, self.limit.STEPS / 2, self.now()) then pass(self, s) end
  end

  -- ------- "do you want to trade?" One question at a time, from him and to him. asks = { to, what, till }, asked = who waits for him

  local function free(s)                                        -- this question is over
    local to = s.asks and s.asks.to
    s.asks = nil
    if to then to.asked = nil end
    return to
  end

  local function drop(self, s, why)                             -- his question and the one to him
    local to, from = free(s), s.asked
    if to then self:tell(to, { type = "e3d_off", id = s.id }) end
    if from then free(from) self:tell(from, { type = "e3d_answer", id = s.id, why = why or "gone" }) end
  end

  local function agree(self, a, b, what)                        -- the same secret number for both: with it they meet in the direct corner
    local pin, used
    repeat
      pin, used = ("%04d"):format(self.random(10000)), false
      for _, room in pairs(self.rooms) do used = used or room.pin == pin end
    until not used
    drop(self, a, "busy") drop(self, b, "busy")
    a.pact, b.pact = b, a
    self:tell(a, { type = "e3d_answer", id = b.id, what = what, pin = pin })
    self:tell(b, { type = "e3d_answer", id = a.id, what = what, pin = pin })
  end

  local function endPact(self, s)
    local other = s.pact
    s.pact = nil
    if other and other.pact == s then
      other.pact = nil
      self:tell(other, { type = "e3d_off", id = s.id })
    end
  end

  function on.e3d_ask(self, s, _, raw)
    local to, what = self.byId[type(raw.to) == "string" and raw.to or ""], raw.what
    if not WHAT[what] then return end
    local function no(why) self:tell(s, { type = "e3d_answer", id = to and to.id, why = why }) end
    s.askLimit = s.askLimit or {}
    if not Limits.take(s.askLimit, 1, self.limit.ASKS / 10, self.limit.ASKS, self.now()) then return no("busy") end
    if s.asks then self:tell(free(s), { type = "e3d_off", id = s.id }) end
    endPact(self, s)
    if not to or not s.sees or not s.sees[to] then return no("gone") end
    if to.asks and to.asks.to == s then                         -- they asked each other at the same time
      if to.asks.what ~= what then return no("asks") end
      free(to)
      return agree(self, s, to, what)
    end
    if to.asked or to.asks or to.room then return no("busy") end
    s.asks, to.asked = { to = to, what = what, till = self.now() + self.limit.INVITE }, s
    self:tell(to, { type = "e3d_ask", id = s.id, what = what })
  end

  function on.e3d_answer(self, s, _, raw)
    local from = s.asked
    if not from or from.id ~= raw.to then return end
    local what = from.asks.what
    free(from)
    if raw.yes == true then return agree(self, from, s, what) end
    self:tell(from, { type = "e3d_answer", id = s.id, why = WHY[raw.why] and raw.why or "no" })
  end

  function on.e3d_off(self, s)                                  -- he does not want to any more, also after a yes
    local to = free(s)
    if to then self:tell(to, { type = "e3d_off", id = s.id }) end
    endPact(self, s)
  end

  -- ------- leaving, and the clock

  function Relay:leaveHere(s)
    s.here, s.hereLate = nil, nil
    for other in pairs(s.sees or {}) do part(self, s, other) end
    drop(self, s)
  end

  function Relay:resumeHere(s)                                  -- he is back on a new line and starts with an empty world
    for other in pairs(s.sees or {}) do self:tell(s, other.here) end
  end

  function Relay:forgetHere(s) self:leaveHere(s) endPact(self, s) end

  function Relay:tickHere(now)
    for _, s in ipairs(self.people) do
      if s.hereLate and s.conn and Limits.take(s.steps, 1, self.limit.STEPS, self.limit.STEPS / 2, now) then pass(self, s) end
      if s.asks and now > s.asks.till then
        local to = free(s)
        self:tell(s, { type = "e3d_answer", id = to.id, why = "late" })
        self:tell(to, { type = "e3d_off", id = s.id })
      end
    end
  end
end
