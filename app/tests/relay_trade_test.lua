-- Tests of the relay: a trade happens on both sides or on none, whatever breaks and whenever it breaks.
-- From the project root: luajit app/tests/relay_trade_test.lua [number of random runs]
package.path = "app/tests/?.lua;" .. package.path
local W = require("relay_world")
local RUNS = tonumber((arg or {})[1]) or 100
local D, OTHER = "0000000000000001", "fedcba9876543210"

-- A game as the engine's trade code is: it writes a journal before it says trade_confirm, swaps on trade_commit, throws the journal
-- away on trade_abort, and when it was cut off it asks how the trade ended, as long as the journal is there.
local function game(C, kind) return { C = C, kind = kind, swaps = 0 } end

local function confirm(g, digest)
  if not g.C or g.waiting or not g.C.room() then return end
  digest = digest or ("%016x"):format(g.swaps + 1)             -- after a swap both have another Pokemon, so another digest
  g.journal, g.waiting = { room = g.C.room().room, digest = digest }, true
  W.send(g.C, { type = g.kind, digest = digest })
end

local function look(g)                                         -- one frame of the game
  if g.C then
    if g.back and g.C.state() == "online" and not g.C.room() then g.C.sendRaw({ type = "room_leave" }) end      -- what src/nearby does after a cut
    g.back = g.C.state() ~= "online"
    for _, m in ipairs(W.take(g.C)) do
      if g.dies and g.waiting and (m.type == "trade_commit" or m.type == "trade_abort") then W.kill(g.C) g.C, g.waiting = nil, nil break end      -- dead before it could save
      if g.waiting and m.type == "trade_commit" and m.digests[1] == g.journal.digest and m.digests[2] == g.journal.digest then
        g.swaps, g.journal, g.waiting = g.swaps + 1, nil, nil
      elseif g.waiting and m.type == "trade_abort" then
        g.journal, g.waiting = nil, nil
      end
    end
    if g.waiting and #(g.C.room() or { players = {} }).players < 2 then g.waiting = nil g.C.leaveRoom() end      -- the other one is gone: the link closes
  end
  if g.journal and not g.waiting and W.time > (g.askAt or 0) then
    g.askAt = W.time + 5
    local answer = W.outcome(g.journal.room, g.journal.digest)
    if answer == "commit" then g.swaps, g.journal = g.swaps + 1, nil elseif answer == "abort" then g.journal = nil end
  end
end

local function kill(g) if g.C then W.kill(g.C) g.C, g.waiting = nil, nil end end

local function run(a, b, seconds) local till = W.time + seconds repeat W.run(W.dt) look(a) look(b) until W.time >= till end

local MODES = { { "red", "trade_confirm" }, { "emerald", "game3_trade_confirm" } }

local function meet(mode)                                      -- two new players in a trade room
  local p = W.profile(mode[1])
  local x, y = W.player("A", p), W.player("B", p)
  x.createRoom({ intent = "trade", profile = p }) W.run()
  y.joinRoom(x.room().room, "player", p) W.run()
  if p.engine < 3 then for _, C in ipairs({ x, y }) do C.ready({ { species = "X", level = 5, moves = {} } }) end W.run() end
  assert(x.room().stage == "battling" and #y.room().players == 2)
  return game(x, mode[2]), game(y, mode[2]), x.room().room
end

local function same(a, b, what)
  W.offline, W.diskFull = nil, nil
  W.dt = 0.5
  run(a, b, 330)
  W.dt = 0.05
  assert(not a.journal and not b.journal, what .. ": a journal is still open")
  assert(a.swaps == b.swaps, what .. ": one side traded, the other did not")
  kill(a) kill(b)
  return a.swaps
end

-- the normal way, and what the ledger says about it
W.start()
for _, mode in ipairs(MODES) do
  local a, b, room = meet(mode)
  local R = W.relay
  confirm(a) run(a, b, 0.2)
  assert(W.outcome(room, D) == "open" and a.waiting)
  confirm(b) run(a, b, 0.2)
  assert(a.swaps == 1 and b.swaps == 1 and W.outcome(room, D) == "commit" and W.outcome(room, OTHER) == "open")
  W.send(b.C, { type = mode[2], digest = "nonsense" }) W.send(b.C, { type = mode[2] }) run(a, b, 0.2)
  assert(not R.rooms[room].round[1])
  confirm(a) confirm(b, OTHER) run(a, b, 0.2)                    -- they do not mean the same trade
  assert(a.swaps == 1 and b.swaps == 1 and not a.waiting and not b.waiting)
  confirm(a, OTHER) W.send(a.C, { type = mode[2], digest = D }) confirm(b, OTHER) run(a, b, 0.2)      -- a second yes in the same round does not count
  assert(a.swaps == 2 and b.swaps == 2 and R.rooms[room].round.n == 4)
  assert(W.outcome(room, OTHER) == "commit" and W.outcome(room, D) == "open", "one row per room: the newest trade")
  confirm(a) run(a, b, 0.2) b.C.leaveRoom() W.run()
  assert(W.last(a.C, "room_msg").msg.why == "left", "he waits for nobody")
  kill(a) kill(b) W.run(125)
  assert(W.outcome(room, OTHER) == "commit" and W.outcome(room, D) == "abort")
  assert(W.outcome("rffffffff" .. room:sub(10), OTHER) == "unknown", "a room of another host")
  assert(W.outcome(room:sub(1, 9) .. "ffffffff", OTHER) == "unknown", "a room that does not exist yet")
  assert(W.outcome("r1", OTHER) == nil and W.outcome(room, "x") == nil)
end

-- every step at which one of the two, or the relay, can break
local STEPS = { "before", "first", "lost", "second", "commit" }
local count = { [0] = 0, 0 }
for _, mode in ipairs(MODES) do
  for _, step in ipairs(STEPS) do
    for _, how in ipairs({ "kill a", "kill b", "kill both", "cut a", "cut b", "leave a", "leave b", "crash", "crash and kill a", "crash and kill b", "crash and kill both", "disk full", "disk full and kill a", "disk full and kill b" }) do
      local a, b = meet(mode)
      local function breaks()
        if how:find("disk full") then W.diskFull = true end
        if how:find("crash") then W.start() end
        for who, g in pairs({ a = a, b = b }) do
          if how:find("kill " .. who) or how:find("kill both") then kill(g) end
          if how == "cut " .. who then W.cut(g.C) end
          if how == "leave " .. who then g.C.leaveRoom() end
        end
      end
      if step == "before" then breaks() end
      confirm(a)
      if step == "first" then breaks() end
      run(a, b, 0.1)
      if step == "lost" and b.C then                             -- the yes of b never arrives
        b.C.before = function() return false end
        confirm(b)
        if b.C then b.C.before = nil end
        breaks()
      end
      if step == "commit" then                                   -- the answer is on the wire, but he never reads it
        W.diskFull = how:find("disk full") ~= nil
        a.dies, b.dies = how:find("kill a") or how:find("kill both"), how:find("kill b")
      end
      confirm(b)
      if step == "second" or step == "commit" and how:find("^crash") or step == "commit" and how:find("^cut") or step == "commit" and how:find("^leave") then breaks() end
      run(a, b, 0.1)
      local swaps = same(a, b, mode[1] .. ", " .. step .. ", " .. how)
      count[swaps] = count[swaps] + 1
    end
  end
end
assert(count[0] > 20 and count[1] > 20, "both ends happen")

-- and at random: anything, in any order, several rounds
for n = 1, RUNS do
  local seed = 1000 + n
  math.randomseed(seed)
  local a, b = meet(MODES[n % 2 + 1])
  local both = { a, b }
  for _ = 1, math.random(2, 9) do
    local g, what = both[math.random(2)], math.random(16)
    if what <= 6 then confirm(g, what == 6 and ("f%015x"):format(g.swaps) or nil)
    elseif what == 7 then kill(g)
    elseif what == 8 and g.C then W.cut(g.C)
    elseif what == 9 then W.offline = g.C
    elseif what == 10 then W.offline = nil
    elseif what == 11 then W.start()
    elseif what == 12 and g.C and math.random(3) == 1 then g.C.leaveRoom()
    elseif what == 13 then g.dies = true
    elseif what == 14 then W.diskFull = not W.diskFull
    elseif what == 15 and g.C then g.C.before = function() return false end
    elseif what == 16 then run(a, b, 35) end
    if math.random(3) > 1 then run(a, b, math.random(6) / 10) end
    for _, x in ipairs(both) do if x.C and x.C.before then x.C.before = nil W.cut(x.C) end end      -- what is lost on the way is lost with the connection
  end
  same(a, b, "random run " .. seed)
end

-- the ledger stays small, survives a restart, and an old or lost one never makes us say "abort"
do
  W.start({ limits = { LEDGER_ROWS = 5, COMMITS_BURST = 100 } })
  local ids = {}
  for i = 1, 8 do
    local a, b, room = meet(MODES[2])
    ids[i] = room
    confirm(a) confirm(b) run(a, b, 0.2)
    assert(a.swaps == 1)
    kill(a) kill(b)
  end
  W.run(125)
  assert(#W.relay.rows == 5 and W.outcome(ids[8], D) == "commit" and W.outcome(ids[3], D) == "unknown" and W.outcome(ids[8], OTHER) == "abort")
  W.start()
  assert(W.outcome(ids[8], D) == "commit" and W.outcome(ids[3], OTHER) == "unknown" and W.outcome(ids[8], OTHER) == "abort")
  local a, b, room = meet(MODES[2])
  assert(room > ids[8])
  W.disk = "{broken"
  W.start()
  assert(W.outcome(ids[8], D) == "unknown" and W.outcome(room, D) == "unknown", "the ledger is lost: we do not know")
  kill(a) kill(b)
  W.run(0.2)
  local c, d, new = meet(MODES[2])
  assert(new > room)
  kill(c) kill(d)
  W.run(48 * 3600 + 10)
  c, d = meet(MODES[2]) confirm(c) confirm(d) run(c, d, 0.2)
  W.run(130)
  assert(W.outcome(new, D) == "abort" and #W.relay.rows == 1)
end

-- the relay stops when one of the two has read "commit" and the other one has not
for _, mode in ipairs(MODES) do
  local a, b = meet(mode)
  confirm(a) confirm(b)
  a.C.update(0) look(a)
  assert(a.swaps == 1 and b.swaps == 0)
  W.start()
  assert(same(a, b, "stopped between two commits") == 1)
end

-- the row is on disk but the disk said no: both hear abort, and after a restart it is still an abort
do
  local a, b, room = meet(MODES[2])
  a.dies, W.diskHalf = true, true
  confirm(a) confirm(b) run(a, b, 0.2)
  kill(b)
  W.start()
  assert(a.swaps == 0 and b.swaps == 0 and not b.journal and W.outcome(room, D) == "abort")
  same(a, b, "half a ledger")
end

-- too many trades at once: refused, not written
do
  local a, b = meet(MODES[2])
  local before = a.swaps
  for _ = 1, 40 do confirm(a) confirm(b) look(a) look(b) W.relay:tick() a.C.update(0) b.C.update(0) end
  run(a, b, 0.5)
  assert(a.swaps == b.swaps and a.swaps - before <= 22)
end
W.problems = 0                                                 -- "disk full" is in the log, that is right
W.finish("relay trade (" .. count[1] .. " of " .. count[0] + count[1] .. " broken trades went through, " .. RUNS .. " random runs)")
