-- From the project root, luajit app/tests/nearby_outcome_test.lua. A trade that was cut off: who still knows how it ended? Two devices in one process:
-- ours (the manager with the engine's client) and theirs (a worker). Needs luasocket.
package.path = 'app/?.lua;gen1recomp/?.lua;' .. package.path
local ok, socket = pcall(require, 'socket')
if not ok then print('nearby outcome tests: no luasocket, skipped') return end
math.randomseed(math.floor(socket.gettime() * 1000) % 2147483647)
local base = 20000 + math.random(0, 1500) * 16
local disks, who, clock = {ours = {}, theirs = {}}, 'ours', 0      -- each device has its own files
love = {timer = {getTime = function() return socket.gettime() + clock end}, filesystem = {read = function(n) return disks[who][n] end, write = function(n, t) disks[who][n] = t; return true end, getInfo = function() end}}
local Serializer = require('src.core.SaveSerializer')
local Nearby, Client, Connect, Worker = require('src.nearby.Nearby'), require('src.online.Client'), require('src.online.Connect'), require('src.nearby.Worker')
local Outcome = require('src.nearby.Outcome')
Connect.persistName, Connect.storedName = function() end, function() end
Nearby.opts = {port = base, nets = {}}
Nearby.install(); Connect.setName('ANNA')
Outcome.SECONDS = 5

local events, theirs = {}, nil
local function on(what, fn) local old = who; who = what; local a, b = fn(); who = old; return a, b end
local function step()
  if theirs then on('theirs', function() theirs:step(0) end) end
  Connect.update(); Client.update(0); Nearby.update(); socket.sleep(.002)
end
local function wait(seconds, what, test) local over = socket.gettime() + seconds; while not test() do step(); assert(socket.gettime() < over, what) end end
local function ask(room, digest)
  local h = assert(Outcome:send('GET', '/trade/outcome', nil, {noAuth = true, params = {room = room, digest = digest}}))
  local from, res = socket.gettime(), nil
  repeat step(); res = Outcome:poll(h) until res.status ~= 'pending'
  Outcome:release(h)
  return res.status == 'ok' and res.data.outcome or res.status, socket.gettime() - from
end
local function book(instance, rows) return Serializer.encode {instance = instance, ledger = {floor = 1, last = 4294967295, rows = rows}} end
local OURS, THEIRS, D, E = 'r0a0a0a0a00000005', 'r0b0b0b0b00000006', '0123456789abcdef', 'fedcba9876543210'

for _, bad in ipairs {{}, {room = 'x', digest = D}, {room = OURS, digest = 7}, {room = OURS .. '0', digest = D}} do assert(Outcome:send('GET', '', nil, {params = bad}) == nil) end
assert(Outcome:send('GET', '') == nil)
disks.ours['nearby' .. base .. '.lua'] = book('0a0a0a0a0a0a0a0a', {{room = OURS, digest = D, at = 1}})
local said, took = ask(OURS, D); assert(said == 'commit' and took < 1, said)                       -- offline: our own book of an earlier run
assert(ask(OURS, E) == 'abort')                                                                    -- not in the book, and that relay stopped: it did not happen
said, took = ask('r0a0a0a0a00000000', E); assert(said == 'error' and took > 4)                      -- too old, or of somebody else: we do not promise anything
local other = socket.udp4(); assert(other:setsockname('*', base)); assert(ask(OURS, E) == 'error' and ask(OURS, D) == 'commit'); other:close()     -- it still runs in another window
for _ = 1, 3 do clock = clock + 2; step() end
disks.ours['nearby' .. base .. '.lua'] = disks.ours['nearby' .. base .. '.lua']:sub(1, 60)            -- the app was stopped while it wrote the book
assert(ask(OURS, D) == 'error'); disks.ours['nearby' .. base .. '.new'] = book('0a0a0a0a0a0a0a0a', {{room = OURS, digest = D, at = 1}}); assert(ask(OURS, D) == 'commit')
disks.ours = {}; clock = clock + 10; step(); step()

disks.theirs['nearby' .. base .. '.lua'] = book('0b0b0b0b0b0b0b0b', {{room = THEIRS, digest = D, at = 1}})
theirs = on('theirs', function() return Worker.new({engineVersion = require('src.core.Version').engine, port = base, nets = {}}, function(e) events[#events + 1] = e end) end)
assert(ask(THEIRS, D) == 'commit' and ask(THEIRS, E) == 'abort' and ask('r0b0b0b0b00000000', E) == 'error')                                  -- another device that only listens
on('theirs', function() theirs:take {cmd = 'info', info = {name = 'BERT', game = 'red', gen = 1, kind = 'computer', v = require('src.core.Version').engine}}; theirs:take {cmd = 'host'} end); assert(events[#events].ev == 'hosting' and events[#events].port == base)
assert(ask(THEIRS, D) == 'commit' and ask(THEIRS, E) == 'abort')                                    -- it is that relay itself: now a promise
Nearby.go(); wait(6, 'online', function() return Nearby.state().phase == 'online' end); assert(not Nearby.state().hosting)
assert(ask(THEIRS, D) == 'commit' and ask(THEIRS, E) == 'abort' and ask('rffffffff00000001', D) == 'error')
Nearby.stop(); on('theirs', function() theirs:take {cmd = 'leave'} end)                             -- the host stopped, but still knows (we first: one address has one guest port)
assert(ask(THEIRS, D) == 'commit' and ask(THEIRS, E) == 'abort')
Nearby.go(); wait(8, 'we are the host', function() return Nearby.state().hosting and Nearby.state().phase == 'online' end)
assert(ask(THEIRS, D) == 'commit')
local mine = Serializer.decode(disks.ours['nearby' .. base .. '.lua']); assert(#mine.instance == 16 and mine.ledger.last)       -- our own relay has a book from the start
on('theirs', function() theirs:take {cmd = 'quit'} end); assert(theirs.done); theirs = nil
assert(ask(THEIRS, D) == 'error')
assert(not require('src.core.HostShell').canRestart()); require('src.core.SessionLifecycle').endProcess()
assert(Nearby.state().phase == 'off' and Client.state() == 'offline' and require('src.core.HostShell').canRestart())
for _ = 1, 5 do step() end
local port = socket.tcp4(); port:setoption('reuseaddr', true); assert(port:bind('*', base) and port:listen(1)); port:close()                      -- nothing listens any more
print('nearby outcome tests passed')
