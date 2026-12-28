-- From the project root, luajit app/tests/nearby_meet_test.lua [rounds]; without a number the short version, with 30 the real thing (5 minutes). Real processes with the real online client on this computer: they go online at
-- any moment and must end in one Union Room; the host is killed and the others meet again; a friend comes in with a code. Needs luasocket.
-- E3D_PEER = another command that runs this file, to test with threads: LÖVE and a folder with both src folders and a main.lua that loads this file.
local P = os.getenv('PATHDIR')
package.path = P .. '/ovl/?.lua;gen1recomp/?.lua;' .. package.path
local ok, socket = pcall(require, 'socket')
if not ok or package.config:sub(1, 1) == '\\' then print('nearby meet tests: no luasocket or no sh, skipped') return end
local Json = require('src.link.Json')

if arg[1] == 'peer' then                                        -- one player: peer <name> <port of the test> <first port> <folder> <seconds to wait>
  local name, boss, port, dir, wait = arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5], tonumber(arg[6])
  local slept = 0
  love = love or {timer = {getTime = function() return socket.gettime() end}, filesystem = {
    read = function(n) local f = io.open(dir .. '/' .. n, 'rb'); if not f then return nil end local t = f:read('*a'); f:close(); return t end,
    write = function(n, t) local f = assert(io.open(dir .. '/' .. n, 'wb')); f:write(t); f:close(); return true end, getInfo = function() end}}
  local Nearby, Client, Connect = require('src.nearby.Nearby'), require('src.online.Client'), require('src.online.Connect')
  Connect.persistName, Connect.storedName = function() end, function() end
  if arg[7] then require('src.core.Version').engine = arg[7] end
  Nearby.opts = {port = port, nets = {}, gateways = {'127.0.0.1'}, ssdp = boss, pmp = boss}         -- the test is the router too
  local World, Safe, Link = require('src.world.World'), require('src.world.Safe'), require('src.world.Link')
  local rnd = io.open('/dev/urandom', 'rb'); local function random(n) return (rnd:read(1):byte() * 256 + rnd:read(1):byte()) % n end
  local wf = io.open(P .. '/lib/world/words.txt'); require('src.world.Words').load(wf:read('*a')); wf:close()
  Safe.open({read = function() return love.filesystem.read('safe.json') end, write = function(t) love.filesystem.write('safe.json', t) end}, random)
  local line = require('src.world.Line').new({ends = {}, socket = socket, now = socket.gettime, random = random, extra = 'X-E3D: 1\r\nX-E3D-Who: ' .. ('%02x'):format(#name + name:byte() + name:byte(2)):rep(16) .. '\r\n'})
  local q = {}
  World.setup({doors = os.getenv('WORLDPORT') ~= '0' and {{host = '127.0.0.1', port = tonumber(os.getenv('WORLDPORT')), path = '/play'}} or {}, transport = {
    push = function(o) if o[1] == 'send' then line:send(o[2]) elseif o[1] == 'start' then line:start(o[2]) elseif o[1] == 'wake' then line:wake() elseif o[1] == 'stop' then line:stop() end end,
    pop = function() if #q == 0 then for _, e in ipairs(line:step(0)) do q[#q + 1] = e end end return table.remove(q, 1) end}})
  line.ends = World.DOORS
  local notes = {}; Safe.note = function(t) notes[#notes + 1] = t end
  Nearby.install(); assert(Connect.setName(name)); Nearby.setGame('emerald')
  local u = socket.udp4(); u:settimeout(0); u:setpeername('127.0.0.1', boss)
  local profile = {engine = 3, version = 'emerald', rulesetId = 'g3_link', engineVersion = '1', apiVersion = 3, fingerprint = 'aa', kind = 'vanilla', rule = {}}
  local start, said, online, last, stall = socket.gettime(), 0, false, socket.gettime(), 0
  local errors = {}; Client.on('error', function(e) errors[#errors + 1] = tostring(e.text) end)
  while true do
    local t = socket.gettime()
    if t - start > wait and not online then online = true; Nearby.go(); Client.joinPlaza('union', profile, {name = name, trainerId = 7, gender = 0, version = 'emerald', style = 'g3:1'}, 40, {xgen = true}) end
    local before = socket.gettime()
    Connect.update(); Client.update(1 / 60); Nearby.update(1 / 60)
    stall = math.max(stall, socket.gettime() - before)
    local cmd = u:receive()
    if cmd == 'quit' then Nearby.stop() u:send(Json.encode({name = name, bye = true})) os.exit(0) end
    if cmd == 'world' then local good, why = Nearby.world(); if not good then notes[#notes + 1] = why end end
    if cmd and cmd:match('^world ') then local good, why = Nearby.world(cmd:sub(7)); if not good then notes[#notes + 1] = why end end
    if cmd == 'near' then Nearby.near() end
    Link.pump()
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
      u:send(Json.encode({name = name, phase = s.phase, state = Client.state(), hosting = s.hosting, here = table.concat(here, ','), n = #s.players, room = Client.room() ~= nil, hosts = #s.hosts, why = s.hosts[1] and s.hosts[1].why, code = s.code, door = s.door,
        text = s.text, note = s.note, says = notes[#notes], world = s.world, friend = s.friend, near = s.hosts[1] and s.hosts[1].name, error = errors[#errors], stall = stall, dropped = Client.dropped()}))
    end
    socket.sleep(1 / 60)
  end
end

local long, rounds = arg[1] ~= nil, tonumber(arg[1]) or 1
math.randomseed(math.floor(socket.gettime() * 1000) % 2147483647)
local boss = socket.udp4(); boss:settimeout(0); boss:setsockname('127.0.0.1', 0)
local _, bossPort = boss:getsockname()
local dir = P .. '/test/work2'; os.execute('rm -rf ' .. dir); os.execute('mkdir -p ' .. dir)
local base = 20000 + math.random(0, 1500) * 16
local peers, stall = {}, 0
local function start(name, wait, version)
  os.execute('mkdir -p ' .. dir .. '/' .. name)
  local f = io.popen(('XDG_DATA_HOME=%s/%s exec %s peer %s %s %d %s/%s %s %s >>%s/log 2>&1 & echo $!'):format(dir, name, os.getenv('E3D_PEER') or 'luajit ' .. arg[0], name, bossPort, base, dir, name, wait or 0, version or '', dir))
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

local dl = P .. '/test/work3'; os.execute('rm -rf ' .. dl .. '; mkdir -p ' .. dl)
local pids = {}
local function run(cmd) local f = io.popen('exec ' .. cmd .. ' & echo $!'); pids[#pids + 1] = f:read('*l'); f:close(); return pids[#pids] end
local function port(file) for _ = 1, 100 do local f = io.open(file); local n = f and f:read('*a') if f then f:close() end if n and #n > 0 then return n end socket.sleep(.05) end error(file) end
run('env -C gen1recomp WORLD=1 luajit ' .. P .. '/poc/relay_world.lua 0 ' .. dl .. '/world > ' .. dl .. '/world.log 2>&1')
run('env -C gen1recomp WORLD=0 luajit ' .. P .. '/poc/relay_world.lua 0 ' .. dl .. '/room > ' .. dl .. '/room.log 2>&1')
local function real(listen) return run(("node %s/tool/wan.js '{\"listen\":%s,\"to\":%s,\"ws\":false,\"delay\":60}' %s/cloud > %s/cloud.log 2>&1 < /dev/null"):format(P, listen, os.getenv('CLOUD'), dl, dl)) end
local function cloud(listen, more) return run(("node %s/tool/wan.js '{\"listen\":%s,\"to\":%s,\"room\":%s,\"ws\":true,\"delay\":60%s}' %s/cloud > %s/cloud.log 2>&1 < /dev/null"):format(P, listen, port(dl .. '/world'), port(dl .. '/room'), more or '', dl, dl)) end
local front = real(0); local cp = port(dl .. '/cloud')
local ffi = require('ffi'); ffi.cdef('int setenv(const char *, const char *, int);'); ffi.C.setenv('WORLDPORT', cp, 1)
local function is(n) return peers[n].is or {} end
local function step(what, took) print(('ok   %-86s %5.1f s'):format(what, took)) end
local good, err = xpcall(function()
  start('ANNA', 0); start('BERT', 0); step('ANNA and BERT find each other near', wait(12, 'near', function() return together({'ANNA', 'BERT'}) end))
  start('CARL', 99); start('DORA', 99); wait(5, 'alive', function() return peers.CARL.is and peers.DORA.is end)
  tell('CARL', 'on'); tell('DORA', 'on'); wait(12, 'all near', function() return together({'ANNA', 'BERT', 'CARL', 'DORA'}) end)
  tell('CARL', 'world'); tell('DORA', 'world')
  step('CARL and DORA go to the world, straight from near', wait(8, 'world', function() return is('CARL').world and is('CARL').here == 'CARL,DORA' and is('DORA').here == 'CARL,DORA' and is('CARL').phase == 'online' end))
  local host, guest = 'ANNA', 'BERT'; if is('BERT').hosting then host, guest = guest, host end
  if not is(host).hosting then host, guest = 'ANNA', 'BERT'; wait(12, 'a new host', function() return together({'ANNA', 'BERT'}) end); if is('BERT').hosting then host, guest = guest, host end end
  wait(8, 'still near', function() return together({'ANNA', 'BERT'}) end)
  tell(host, 'world'); local all = {'CARL', 'DORA', host}; table.sort(all); all = table.concat(all, ',')
  step('the host of near goes to the world too: he meets them', wait(8, 'host in the world', function() return is(host).here == all end))
  local t = socket.gettime(); wait(9, '6 s', function() assert(is(guest).phase == 'online' and is(guest).here == guest and not is(guest).hosting, 'the guest lost his host ' .. show()); return socket.gettime() - t > 6 end)
  step('... and his guest stays online in the relay that he left behind', socket.gettime() - t)
  step('in the world he sees who is near', wait(20, 'near row', function() return is(host).hosts >= 0 and is('CARL').hosts > 0 end))
  tell(guest, 'off'); wait(4, 'off', function() return is(guest).phase == 'off' end); socket.sleep(1.5); tell(guest, 'on')
  step('the guest leaves, that relay ends, the next time he is his own host', wait(8, 'own host', function() return is(guest).hosting end))
  tell(host, 'near'); step('back from the world: near again', wait(8, 'near again', function() return together({'ANNA', 'BERT'}) end))
  tell(host, 'world BCDFGH'); tell(guest, 'world BCDFGH')
  local from = socket.gettime(); while socket.gettime() - from < .3 do pump(); socket.sleep(.01) end
  step('both with one code: a private place, the others do not see them', wait(10, 'code', function() return is(host).friend == 'BCDFGH' and is(host).phase == 'online' and is(guest).phase == 'online' and is(host).n == 2 and is(guest).n == 2 and is(host).here == 'ANNA,BERT' and is(guest).here == 'ANNA,BERT' and is('CARL').here == 'CARL,DORA' end))
  tell(host, 'near'); tell(guest, 'near'); wait(12, 'near', function() return together({'ANNA', 'BERT'}) end)
  tell('CARL', 'off'); tell('DORA', 'off'); os.execute('kill ' .. front); socket.sleep(.3)
  tell(guest, 'world'); step('the cloud is down: back near with a clear text', wait(12, 'home', function() return is(guest).note and together({'ANNA', 'BERT'}) end)); print('       "' .. is(guest).note .. '"')
  for _, say in ipairs({'portal', 'full', 'old'}) do
    local pid = cloud(cp, ',"say":"' .. say .. '"'); socket.sleep(.4); local before = is(guest).note
    tell(guest, 'world'); step('the cloud says ' .. say, wait(12, say, function() return is(guest).note and is(guest).note ~= before and together({'ANNA', 'BERT'}) end)); print('       "' .. is(guest).note .. '"')
    os.execute('kill ' .. pid); socket.sleep(.2)
  end
  ffi.C.setenv('WORLDPORT', '0', 1); start('EMMA', 0); wait(10, 'emma', function() return together({'ANNA', 'BERT', 'EMMA'}) end)
  tell('EMMA', 'world'); step('no cloud in this build: the button says so, near goes on', wait(4, 'not yet', function() return is('EMMA').says and together({'ANNA', 'BERT', 'EMMA'}) end)); print('       "' .. is('EMMA').says .. '"')
  
end, debug.traceback)
clear(); for _, p in ipairs(pids) do os.execute('kill ' .. p .. ' 2>/dev/null') end
print(good and 'ALL OK' or err); os.exit(good and 0 or 1)
