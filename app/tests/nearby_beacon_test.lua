-- From the project root, luajit app/tests/nearby_beacon_test.lua. Hosts are found on this computer, and odd or hostile answers do nothing.
package.path = 'app/?.lua;gen1recomp/?.lua;' .. package.path
local ok, socket = pcall(require, 'socket')
if not ok then print('nearby beacon tests: no luasocket, skipped') return end
local Beacon, Json = require('src.nearby.Beacon'), require('src.link.Json')
math.randomseed(math.floor(socket.gettime() * 1000) % 2147483647)
local base = 20000 + math.random(0, 1500) * 16
local ID = '00112233445566aa'
local function card(t)
  local c = {id = ID, name = 'LEAF', game = 'firered', gen = 3, port = base, players = 1, max = 32, kind = 'phone', v = '0.4.20', app = '0.3.2', rules = 1}
  for k, v in pairs(t or {}) do c[k] = v end
  return c
end

local read = Beacon.read                                         -- what the network may send
local h = read('E3D1!' .. Json.encode(card()), '192.168.1.9', base)
assert(h.id == ID and h.name == 'LEAF' and h.game == 'firered' and h.gen == 3 and h.ip == '192.168.1.9' and h.port == base and h.kind == 'phone' and h.door == false)
assert(read('E3D1!' .. Json.encode(card {ip = '8.8.8.8', seen = 9e9, missed = -9}), '192.168.1.9', base).ip == '192.168.1.9')
for _, bad in ipairs {{id = 'x'}, {id = ID .. 'a'}, {id = 7}, {id = {}}, {port = base + 1}, {port = tostring(base)}, {name = {}}, {name = 5}, {players = -1}, {players = 100}, {players = 1.5},
  {players = '1'}, {max = 0}, {max = 1e9}, {v = {}}, {v = ''}, {v = '0.4.20 or 1'}, {v = ('1'):rep(25)}, {rules = 'a'}, {rules = 0}} do
  assert(read('E3D1!' .. Json.encode(card(bad)), '192.168.1.9', base) == nil, Json.encode(bad))
end
for _, key in ipairs {'id', 'name', 'port', 'players', 'max', 'v', 'rules'} do local c = card(); c[key] = nil; assert(read('E3D1!' .. Json.encode(c), '1.1.1.1', base) == nil, key) end
for _, text in ipairs {'', 'E3D1!', 'E3D1?', 'E3D1![]', 'E3D1!7', 'E3D1!{"id":', 'E3D1!' .. ('['):rep(400), 'E3D2!' .. Json.encode(card()), Json.encode(card()), 'E3D1!' .. Json.encode(card {pad = ('x'):rep(400)}), '\0\0\0\0\0\0'} do
  assert(read(text, '1.1.1.1', base) == nil, text)
end
assert(read('E3D1!{"id":"' .. ID .. '","name":"A","port":' .. base .. ',"players":1e999,"max":1,"v":"1","rules":1}', '1.1.1.1', base) == nil)
h = read('E3D1!' .. Json.encode(card {name = '\27[2J<b>&"LEAF\n\200' .. ('x'):rep(40), game = '../x', gen = 9, kind = 'toaster', app = {}, door = 1}), '1.1.1.1', base)
assert(h.name == '[2JbLEAFxxxxxxxx' and h.game == nil and h.gen == nil and h.kind == 'computer' and h.app == nil and h.door == false, h.name)
assert(read('E3D1!' .. Json.encode(card {name = '\1\2'}), '1.1.1.1', base).name == 'TRAINER')

local clock, asked, gone = 0, 0, {}
local function now() return socket.gettime() + clock end
local TRADE = 'r00112233445566aa.0123456789abcdef'
local function host(info) return Beacon.new {now = now, port = base, nets = function() return {} end, info = function() asked = asked + 1; return info end,
  outcome = function(room, digest) return room .. '.' .. digest == TRADE and 'commit' or nil end, gone = function(id) gone[#gone + 1] = id end} end
local a, b, guest = host(card()), host(card {id = 'ffffffffffffffff', port = base + 3, name = 'RED'}), host(nil)
assert(a:listen(base) and b:listen(base + 3) and guest:listen(base + Beacon.GUEST))
local taken, why = host(card()):listen(base); assert(taken == nil and why)
local function meet(what, seconds, more)
  local found, over = {}, socket.gettime() + (seconds or .4)
  what:sweep(more)
  repeat for _, x in ipairs(what:step()) do found[#found + 1] = x end a:step(); b:step(); guest:step(); socket.sleep(.002) until socket.gettime() > over
  return found
end
local me = host(nil)
local found = meet(me); table.sort(found, function(x, y) return x.port < y.port end)
assert(#found == 2 and found[1].name == 'LEAF' and found[2].name == 'RED' and found[1].ip == '127.0.0.1', #found)
found = meet(me, .4, 'E3D1=' .. TRADE); assert(#found == 3 and found[1].outcome == 'commit' and found[1].room .. '.' .. found[1].digest == TRADE)
assert(#meet(me, .3, 'E3D1=r00112233445566aa.ffffffffffffffff') == 0)
for _, t in ipairs {'E3D1=', 'E3D1=' .. TRADE .. '0', 'E3D1=' .. TRADE .. ' commit', 'E3D1=r.', 'E3D1', 'hello', 'E3D1-', 'E3D1-' .. ID .. '0', 'E3D1-' .. ID:upper() .. 'g', ('E3D1?'):rep(100)} do assert(#meet(me, .1, t) == 0, t) end

assert(#gone == 0); me:ask('127.0.0.1', base, 'E3D1-' .. ID); meet(me, .1, 'E3D1=r.'); assert(#gone == 1 and gone[1] == ID, 'a host says goodbye')

local u = socket.udp4(); u:settimeout(0); u:setsockname('127.0.0.1', 0)          -- somebody who asks 500 times gets 20 answers in a second
clock = clock + 5; local whole = math.ceil(now()); while now() < whole do socket.sleep(.001) end
asked = 0; for _ = 1, 500 do u:sendto('E3D1?', '127.0.0.1', base); a:step() end; for _ = 1, 20 do a:step() end
assert(asked == 20, asked)
local n = 0; while u:receivefrom() do n = n + 1 end; assert(n == 20, n)
clock = clock + 1; assert(#meet(me) == 2)

-- a wrong port cannot answer, and a flood of answers does not hold us up
local evil = socket.udp4(); evil:settimeout(0); evil:setsockname('127.0.0.1', base + 5)
me:sweep(); local flood = 0
for _ = 1, 100 do
  local text, ip, port = evil:receivefrom()
  if text then for i = 1, 500 do evil:sendto('E3D1!' .. Json.encode(card {id = ('%016x'):format(i), port = base + 5}), ip, port) end evil:sendto(('x'):rep(3000), ip, port); u:sendto('E3D1!' .. Json.encode(card()), ip, port) end
  local got = me:step(); assert(#got <= 64 * #me.asks); flood = flood + #got
  for _, g in ipairs(got) do assert(g.port == base + 5) end
  socket.sleep(.001)
end
assert(flood > 50)
clock = clock + 5; me:step(); assert(#me.asks == 0)              -- old sockets are closed
local big = Beacon.new {now = now, port = base, nets = function() return {{ip = '127.0.9.9', first = 2130708737, last = 2130708990}} end, info = function() end, outcome = function() end}
big:sweep(); local longest = 0; for _ = 1, 10 do local t = socket.gettime(); big:step(); longest = math.max(longest, socket.gettime() - t) end
assert(#big.queue == 0 and longest < .1, longest)
for _, x in ipairs {a, b, guest, me, big} do x:close() end; u:close(); evil:close()
print('nearby beacon tests passed')
