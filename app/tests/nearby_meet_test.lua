-- From the project root, luajit app/tests/nearby_meet_test.lua [rounds]; without a number the short version, with 30 the real thing (5 minutes). Real processes with the real online client on this computer: they go online at
-- any moment and must end in one Union Room; the host is killed and the others meet again; a friend comes in with a code. Needs luasocket.
-- E3D_PEER = another command that runs this file, to test with threads: LÖVE and a folder with both src folders and a main.lua that loads this file.
package.path = 'app/?.lua;gen1recomp/?.lua;' .. package.path
local ok, socket = pcall(require, 'socket')
if not ok or package.config:sub(1, 1) == '\\' then print('nearby meet tests: no luasocket or no sh, skipped') return end
local Json = require('src.link.Json')

if arg[1] == 'peer' then                                        -- one player: peer <name> <port of the test> <first port> <folder> <seconds to wait> [engine version, - = ours] [desk: auto or a PIN, deaf = behind a firewall, newer = other rules]
  local name, boss, port, dir, wait = arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5], tonumber(arg[6])
  local slept = 0
  love = love or {timer = {getTime = function() return socket.gettime() end}, filesystem = {
    read = function(n) local f = io.open(dir .. '/' .. n, 'rb'); if not f then return nil end local t = f:read('*a'); f:close(); return t end,
    write = function(n, t) local f = assert(io.open(dir .. '/' .. n, 'wb')); f:write(t); f:close(); return true end, getInfo = function() end}}
  if arg[8] == 'newer' then require('src.relay.Relay').RULES = 99 end
  local Nearby, Client, Connect = require('src.nearby.Nearby'), require('src.online.Client'), require('src.online.Connect')
  Connect.persistName, Connect.storedName = function() end, function() end
  if arg[7] and arg[7] ~= '-' then require('src.core.Version').engine = arg[7] end
  if arg[8] == 'deaf' then require('src.nearby.Beacon').answer = function() end end
  Nearby.opts = {port = port, nets = {}, gateways = {'127.0.0.1'}, ssdp = boss, pmp = boss}         -- the test is the router too
  Nearby.install(); if name ~= 'NONAME' then assert(Connect.setName(name)) end; Nearby.setGame('emerald')
  local u = socket.udp4(); u:settimeout(0); u:setpeername('127.0.0.1', boss)
  local profile = {engine = 3, version = 'emerald', rulesetId = 'g3_link', engineVersion = '1', apiVersion = 3, fingerprint = 'aa', kind = 'vanilla', rule = {}}
  local start, said, online, last, stall = socket.gettime(), 0, false, socket.gettime(), 0
  local errors = {}; Client.on('error', function(e) errors[#errors + 1] = tostring(e.text) end)
  while true do
    local t = socket.gettime()
    if t - start > wait and not online then
      online = true; Nearby.go(); Client.joinPlaza('union', profile, {name = name, trainerId = 7, gender = 0, version = 'emerald', style = 'g3:1'}, 40, {xgen = true})
      if arg[8] and (arg[8] == 'auto' or tonumber(arg[8])) then Client.queueDirect({activity = 'trade', profile = profile, avatar = {name = name, version = 'emerald'}, auto = arg[8] == 'auto', pin = arg[8]:match('^%d+$')}) end
    end
    local before = socket.gettime()
    Connect.update(); Client.update(1 / 60); Nearby.update(1 / 60)
    stall = math.max(stall, socket.gettime() - before)
    local cmd = u:receive()
    if cmd == 'quit' then Nearby.stop() u:send(Json.encode({name = name, bye = true})) os.exit(0) end
    if cmd == 'door' then Nearby.openDoor() end
    for _, inv in ipairs(Client.invites()) do Client.replyInvite(inv.id, true) end
    if cmd and cmd:match('^trade ') then for _, m in ipairs(Client.plaza().members) do if m.name == cmd:sub(7) then Client.invite(m.id, 'trade', {}, profile) end end end
    if cmd == 'off' then Nearby.stop() end
    if cmd == 'on' then Nearby.go(); Client.joinPlaza('union', profile, {name = name, trainerId = 7, gender = 0, version = 'emerald', style = 'g3:1'}, 40, {xgen = true}) end
    if cmd and cmd:match('^name ') then assert(Nearby.setName(cmd:sub(6))) end
    if cmd and cmd:match('^code ') then local good, why = Nearby.joinCode(cmd:sub(6)); if not good then errors[#errors + 1] = why end end
    if cmd and cmd:match('^join ') then for _, h in ipairs(Nearby.state().hosts) do if h.name == cmd:sub(6) then Nearby.join(h.id) end end end
    if t - said > .05 then
      said = t
      local s, plaza, here = Nearby.state(), Client.plaza(), {}
      for i, m in ipairs(plaza and plaza.members or {}) do if m.online ~= false then here[#here + 1] = m.name end end
      table.sort(here)
      u:send(Json.encode({name = name, phase = s.phase, state = Client.state(), hosting = s.hosting, here = table.concat(here, ','), n = #s.players, room = Client.room() ~= nil, sits = Client.room() and #Client.room().players or 0, me = s.players[1] and Connect.name(), hosts = #s.hosts, why = s.hosts[1] and s.hosts[1].why, code = s.code, door = s.door,
        text = s.text, error = errors[#errors], stall = stall, dropped = Client.dropped()}))
    end
    socket.sleep(1 / 60)
  end
end

local long, rounds = arg[1] ~= nil, tonumber(arg[1]) or 1
math.randomseed(math.floor(socket.gettime() * 1000) % 2147483647)
local boss = socket.udp4(); boss:settimeout(0); boss:setsockname('127.0.0.1', 0)
local _, bossPort = boss:getsockname()
local dir = os.tmpname(); os.remove(dir); os.execute('mkdir -p ' .. dir)
local base = 20000 + math.random(0, 1500) * 16
local peers, stall = {}, 0
local function start(name, wait, version, how)
  os.execute('mkdir -p ' .. dir .. '/' .. name)
  local f = io.popen(('XDG_DATA_HOME=%s/%s exec %s peer %s %s %d %s/%s %s %s >>%s/log 2>&1 & echo $!'):format(dir, name, os.getenv('E3D_PEER') or 'luajit ' .. arg[0], name, bossPort, base, dir, name, wait or 0, (version or '-') .. ' ' .. (how or ''), dir))
  peers[name] = {pid = f:read('*l'), at = socket.gettime() + (wait or 0)}; f:close()
end
local function two(n) return string.char(math.floor(n / 256), n % 256) end
local function pump()
  for _ = 1, 200 do
    local text, ip, port = boss:receivefrom()
    if not text then break end
    if text == '\0\0' then boss:sendto('\0\128\0\0\0\0\0\1\84\12\3\4', ip, port) end                  -- a router with NAT-PMP
    if text:sub(1, 4) == '\0\2\0\0' then boss:sendto('\0\130\0\0\0\0\0\1' .. text:sub(5, 6) .. text:sub(5, 6) .. text:sub(9), ip, port) end
    local t = text:sub(1, 1) == '{' and Json.decode(text) or {}; local p = peers[t.name]
    if p then p.is, p.port = t, port; stall = math.max(stall, t.stall or 0); assert(t.dropped == 0 or t.bye, 'the client did not understand a message') end
  end
end
local function tell(name, text) boss:sendto(text, '127.0.0.1', peers[name].port) end
local function show() local out = {} for n, p in pairs(peers) do out[#out + 1] = n .. ' ' .. (p.is and Json.encode(p.is) or 'silent') end return table.concat(out, '\n') end
local function wait(seconds, what, test)
  local from = socket.gettime()
  while true do
    pump()
    if test() then return socket.gettime() - from end
    if socket.gettime() - from > seconds then os.execute('tail -n 20 ' .. dir .. '/log'); error(('after %d s not: %s\n%s'):format(seconds, what, show())) end
    socket.sleep(.01)
  end
end
local function together(names)                                  -- all of them, and nobody else, in one Union Room at one host
  table.sort(names); local all, hosts = table.concat(names, ','), 0
  for _, n in ipairs(names) do
    local s = peers[n].is
    if not s or s.phase ~= 'online' or s.here ~= all or s.n ~= #names then return false end
    if s.hosting then hosts = hosts + 1 end
  end
  return hosts == 1
end
local function clear()
  for n, p in pairs(peers) do os.execute('kill -9 ' .. p.pid .. ' 2>/dev/null') end
  socket.sleep(.05); peers = {}; pump()
end
local NAMES = {'ANNA', 'BERT', 'CARL', 'DORA'}
local good, err = xpcall(function()
  local slowest, again = 0, 0
  for round = 1, rounds do
    local n, apart = 2 + round % 3, ({0, .05, 1.5, 3})[1 + math.floor(round / 3) % 4]
    local names, late = {}, 0
    for i = 1, n do names[i] = NAMES[i]; local w = .3 + math.random() * apart; late = math.max(late, w); start(NAMES[i], w) end
    local took = wait(late + 12, 'together', function() return together(names) end) - late
    slowest = math.max(slowest, took)
    wait(3, 'still together', function() return together(names) end)
    local host; for _, name in ipairs(names) do if peers[name].is.hosting then host = name end end
    if round % 2 == 0 then os.execute('kill -9 ' .. peers[host].pid) else tell(host, 'quit') end      -- the app is gone, or stopped
    peers[host] = nil; for i, name in ipairs(names) do if name == host then table.remove(names, i) break end end
    local back = wait(14, 'together again', function() return together(names) end)
    again = math.max(again, back)
    print(('round %d: %d players, together after %.1f s, again after %.1f s'):format(round, n, took, back))
    clear()
  end

  for round = 1, long and rounds or 2 do                          -- both go to the desk at the same moment, often two hosts that must become one: AUTO, or the same PIN
    local how = round % 2 == 0 and 'auto' or '1234'
    start('ANNA', .3, nil, how); start('BERT', .3 + math.random() * .3, nil, how)
    wait(12, how .. ': both at one desk', function() local a, b = peers.ANNA.is, peers.BERT.is; return a and b and a.sits == 2 and b.sits == 2 and together({'ANNA', 'BERT'}) end)
    wait(1, 'still there', function() return peers.ANNA.is.sits == 2 and peers.BERT.is.sits == 2 end); clear()
  end

  if long then
  start('BERT', 0, nil, 'deaf'); wait(6, 'a host that nobody can find', function() return together({'BERT'}) end)      -- he ranks higher, but the others never see him: he has to go
  start('ANNA', 0); wait(5, 'another host', function() return peers.ANNA.is and peers.ANNA.is.hosting end)
  print(('a host behind a firewall comes after %.1f s'):format(wait(30, 'the one behind the firewall comes', function() return together({'ANNA', 'BERT'}) end))); clear()
  start('ANNA', 0); start('BERT', 0); start('CARL', 0)             -- the host falls asleep without a goodbye (a phone in the pocket) and wakes up later
  local all = {'ANNA', 'BERT', 'CARL'}; wait(12, 'together', function() return together(all) end)
  local host, rest = nil, {}; for _, name in ipairs(all) do if peers[name].is.hosting then host = name else rest[#rest + 1] = name end end
  os.execute('kill -STOP ' .. peers[host].pid)
  local asleep = wait(25, 'together without the one who sleeps', function() return together(rest) end)
  os.execute('kill -CONT ' .. peers[host].pid)
  local awake = wait(25, 'together with the one who slept', function() return together(all) end)
  tell(host, 'off'); wait(3, 'off', function() return peers[host].is.phase == 'off' and peers[host].is.state == 'offline' end)
  tell(host, 'on'); wait(10, 'on again', function() return together(all) end)
  start('OLD', 0, '0.0.1'); wait(8, 'another version stays apart and says why', function() local o = peers.OLD.is; return o and o.phase == 'online' and o.hosting and o.hosts == 1 and (o.why or ''):find('version') end)
  assert(together(all)); clear()
  print(('asleep: %.1f s, awake: %.1f s'):format(asleep, awake))
  end

  start('ANNA', 0); wait(6, 'a host', function() return together({'ANNA'}) end)                      -- two guests trade, and the host is gone
  start('BERT', 0); start('CARL', 0); wait(8, 'three', function() return together({'ANNA', 'BERT', 'CARL'}) end)
  tell('BERT', 'trade CARL'); wait(3, 'a room', function() return peers.BERT.is.room and peers.CARL.is.room end)
  os.execute('kill -9 ' .. peers.ANNA.pid); peers.ANNA = nil
  local over = wait(25, 'both out of the room and together', function() return not peers.BERT.is.room and not peers.CARL.is.room and together({'BERT', 'CARL'}) end)
  tell('BERT', 'trade CARL'); wait(3, 'a new room', function() return peers.BERT.is.room and peers.CARL.is.room end)
  print(('host gone during a trade: together again after %.1f s'):format(over)); clear()

  start('ANNA', 0); wait(6, 'a host alone', function() return together({'ANNA'}) end)                -- a friend far away: first port of his own, so he finds nobody
  tell('ANNA', 'door'); wait(6, 'a code', function() return peers.ANNA.is.code end)
  local Code = require('src.nearby.Code'); local t = Code.decode(peers.ANNA.is.code); assert(t.ip == '84.12.3.4' and t.port >= 7894)
  local near, far = base, base + 8 * 16; base = far; start('FARA', 0); base = near
  wait(6, 'the friend alone', function() return together({'FARA'}) end)
  tell('FARA', 'code ' .. Code.encode({ip = '127.0.0.1', port = t.port, key = (t.key + 1) % 65536}))
  wait(8, 'a wrong key', function() local f = peers.FARA.is; return f.phase == 'error' and f.text:find('code') end)
  assert(together({'ANNA'}))
  start('NEWA', 0, nil, 'newer'); wait(8, 'other rules: apart, and he knows why', function() local o = peers.NEWA.is; return o and o.phase == 'online' and o.hosting and (o.why or ''):find('Update') end)
  tell('NEWA', 'code ' .. Code.encode({ip = '127.0.0.1', port = t.port, key = t.key})); wait(8, 'also with a code', function() local o = peers.NEWA.is; return o.phase == 'error' and o.text:find('Update') end)
  socket.sleep(1.5); pump(); assert(peers.NEWA.is.phase == 'error' and together({'ANNA'}), 'he does not try again and again'); os.execute('kill -9 ' .. peers.NEWA.pid); peers.NEWA = nil
  tell('FARA', 'code ' .. Code.encode({ip = '127.0.0.1', port = t.port, key = t.key}))
  wait(6, 'the right key', function() return peers.FARA.is.n == 2 and peers.ANNA.is.n == 2 end)
  tell('FARA', 'on'); wait(3, 'both in one room', function() return together({'ANNA', 'FARA'}) end)
  start('BERT', 0); wait(8, 'somebody near comes too', function() return together({'ANNA', 'BERT', 'FARA'}) end)
  tell('BERT', 'name ROBERT'); wait(4, 'a new name', function() return peers.ANNA.is.here == 'ANNA,FARA,ROBERT' end)
  tell('BERT', 'door'); wait(4, 'a guest who opens a door becomes the host', function() return peers.BERT.is.hosting and peers.BERT.is.code end)
  if long then
  tell('ANNA', 'quit'); peers.ANNA = nil
  wait(40, 'the far friend hears that the host is gone', function() return peers.FARA.is.phase == 'error' and peers.FARA.is.text:find('friend') end)
  end
  clear()
  print(('slowest: together %.1f s, again %.1f s; longest frame %.0f ms'):format(slowest, again, stall * 1000))
end, debug.traceback)
clear(); os.execute('rm -rf ' .. dir); boss:close()
if not good then error(err, 0) end
print('nearby meet tests passed')
