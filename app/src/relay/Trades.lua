-- Emerald 3D, relay: a trade happens on both sides or on none. Both games send a digest of the trade; when they are the same, the
-- trade is first written in the ledger (on disk) and then both hear trade_commit. A game that was cut off asks later with
-- e3d_outcome. "abort" is a promise that the other side did not trade either, so we only say it when it is certain. GPL-3.0.
local Limits = require("src.relay.Limits")

local EPOCH = 1767225600000                                    -- 1 January 2026 in ms
local DIGEST, ROOM = "^" .. ("%x"):rep(16) .. "$", "^r" .. ("%x"):rep(16) .. "$"

return function(Relay)
  -- ------- room numbers and the ledger

  -- A room id is "r", 8 signs of this installation and 8 signs that only go up (tenths of a second), also after a restart.
  local function clock(self) return math.min(4294967295, math.max(0, math.floor((self.wallMs() - EPOCH) / 100))) end

  function Relay:roomId()
    self.last = math.max(self.last + 1, clock(self))
    return ("r%s%08x"):format(self.instance, self.last)
  end

  -- ledger = { floor = first room that we know everything about, last = highest room, rows = { { room, digest, at }, ... } }
  function Relay:openLedger(file)
    self.file, self.floor, self.rows = file, 0, {}
    local old = file and file.load()
    if type(old) == "table" and tonumber(old.floor) and tonumber(old.last) and type(old.rows) == "table" then
      self.floor, self.last = tonumber(old.floor), math.max(tonumber(old.last), clock(self))
      for _, row in ipairs(old.rows) do
        if type(row) == "table" and tostring(row.room):match(ROOM) and tostring(row.digest):match(DIGEST) then self.rows[#self.rows + 1] = { room = row.room, digest = row.digest, at = tonumber(row.at) or 0 } end
      end
    else
      self.last = clock(self)
      self.floor = self.last + 1                               -- no ledger: we know nothing about older rooms
      self:saveLedger()
    end
  end

  function Relay:saveLedger()
    if not self.file then return true end
    local ok, saved, err = pcall(self.file.save, { floor = self.floor, last = self.last, rows = self.rows })
    if ok and saved then return true end
    self.log("the trade ledger was not saved: " .. tostring(ok and err or saved))
    return false
  end

  local function number(room) return tonumber(room:sub(10), 16) end

  -- One row per room: the next trade in a room proves that both games are done with the one before.
  local function record(self, room, digest)
    local before, rows, now = self.rows, {}, self.wallMs()
    for i, row in ipairs(before) do
      if #before - i >= self.limit.LEDGER_ROWS - 1 or now - row.at > self.limit.LEDGER_MS then
        self.floor = math.max(self.floor, number(row.room) + 1)
      elseif row.room ~= room.id then
        rows[#rows + 1] = row
      end
    end
    rows[#rows + 1] = { room = room.id, digest = digest, at = now }
    self.rows = rows
    if self:saveLedger() then return true end
    self.rows = before
    self:saveLedger()                                          -- half of it may be on disk: try to take it back
    return false
  end

  function Relay:outcome(room, digest)
    for _, row in ipairs(self.rows) do if row.room == room and row.digest == digest then return "commit" end end
    local n, live = number(room), self.rooms[room]
    if room:sub(2, 9) ~= self.instance or n < self.floor or n > self.last then return "unknown" end
    if not live then return "abort" end
    local a, b = live.members[1], live.members[2]
    local both = a and b and a.s and b.s and b.seat == 1       -- both still sit there: his confirm may be on its way
    if both or live.round[0] == digest or live.round[1] == digest then return "open" end
    return "abort"
  end

  function Relay:tellOutcome(conn, msg)
    local room, digest = tostring(msg.room):lower(), tostring(msg.digest):lower()
    if not (room:match(ROOM) and digest:match(DIGEST)) then return end
    self:say(conn, { type = "e3d_outcome", room = room, digest = digest, outcome = self:outcome(room, digest) })
  end

  -- ------- one round: room.round = { n = number, [0] = digest of seat 0, [1] = digest of seat 1, at = time of the first one }

  local function close(self, room, msg)
    msg.n = room.round.n
    room.round = { n = msg.n + 1 }
    self:relayInner(room, msg)
    if room.xg then self:xgRound(room, msg.type) else self:reopen(room) end
  end

  function Relay:confirm(room, m, inner)
    local round = room.round
    if room.intent ~= "trade" and not room.xg or m.seat > 1 or round[m.seat] or not inner.digest then return end
    round[m.seat], round.at = inner.digest, self.now()
    self:forward(room, m, inner)
    if not (round[0] and round[1]) then return end
    if round[0] ~= round[1] then
      close(self, room, { type = "trade_abort", why = "digest" })
    elseif Limits.take(self.commits, 1, self.limit.COMMITS, self.limit.COMMITS_BURST, self.now()) and record(self, room, round[0]) then
      close(self, room, { type = "trade_commit", digests = { round[0], round[1] } })
    else
      close(self, room, { type = "trade_abort", why = "save" })
    end
  end

  function Relay:abortRound(room, why)
    if room.round[0] or room.round[1] then close(self, room, { type = "trade_abort", why = why }) end
  end

  -- He left. When he had confirmed, the other one may still do it too: then both have the trade, and he hears it later.
  function Relay:leaveRound(room, m)
    if m.seat > 1 or not room.round[m.seat] then self:abortRound(room, "left") end
  end

  function Relay:tickRound(room, now)
    local round = room.round
    if not (round[0] or round[1]) then return end
    for _, m in ipairs(room.members) do if m.s and not m.s.conn then round.at = now end end      -- he is away and may come back
    if now - round.at > self.limit.ROUND then self:abortRound(room, "timeout") end
  end
end
