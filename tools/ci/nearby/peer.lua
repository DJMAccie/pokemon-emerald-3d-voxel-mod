-- One player of tools/ci/nearby_e2e.sh. The online client, src/nearby, src/relay and the battle and trade code are those of the assembled app; the ROM data, the walking and the screen are made up. No ROM. GPL-3.0.
-- luajit peer.lua <app folder> <first port> <own folder> <first|second> <battle|trade|desk_battle|desk_trade|settle> <game> <game of the other>, started in gen1recomp/
-- E3D_KILL = when the first player (he hosts) is killed: battle = in the fight, confirm = one of the two has agreed to the trade, book = the trade is only in the book of the host, one = only the host has heard of it
-- E3D_CUT = after this many messages of the second player his connection is cut once
local app, port, dir, first, play, mine, theirs = arg[1], tonumber(arg[2]), arg[3], arg[4] == 'first', arg[5], arg[6], arg[7]
package.path = app .. '/?.lua;' .. app .. '/?/init.lua;./?.lua;./?/init.lua;' .. arg[0]:match('^(.*)/') .. '/?.lua;' .. package.path
love = require('tests.love_stub')
local socket, ffi = require('socket'), require('ffi')
love.timer.getTime = socket.gettime
local kill, name = first and os.getenv('E3D_KILL') ~= '' and os.getenv('E3D_KILL'), first and 'RED' or 'BLUE'
local P = {first = first, name = name, mine = mine, theirs = theirs, kill = kill}

-- a real folder for what is saved, because a player who was killed must find it back
local stub = love.filesystem
local function path(n) return dir .. '/' .. n:gsub('/', '_') end
local function whole(n) local f = io.open(path(n), 'rb'); if f then local t = f:read('*a'); f:close(); return t end end
love.filesystem = setmetatable({read = function(n, ...) return whole(n) or stub.read(n, ...) end, getInfo = function(n, ...) local t = whole(n); return t and {type = 'file', size = #t} or stub.getInfo(n, ...) end,
  write = function(n, t) local f = assert(io.open(path(n), 'wb')); f:write(t); f:close(); return true end, remove = function(n) return os.remove(path(n)) ~= nil or stub.remove(n) end}, {__index = stub})

local out = assert(io.open(dir .. '/out', 'a'))
function P.say(k, v) out:write(k, '=', tostring(v), '\n'); out:flush() end      -- a key that starts with "same." must be equal for both players
function P.die() P.say('killed', 'yes'); ffi.cdef('int getpid(void); int kill(int, int);'); ffi.C.kill(ffi.C.getpid(), 9) end

local Client, Connect, Nearby, Relay = require('src.online.Client'), require('src.online.Connect'), require('src.nearby.Nearby'), require('src.relay.Relay')
P.Client, P.Nearby = Client, Nearby
local again = 0
Client.on('state', function(st) if (type(st) == 'table' and st.status or st) == 'reconnecting' then again = again + 1 end end)
Nearby.opts = {port = port, nets = {}, gateways = {'127.0.0.1'}, ssdp = 9, pmp = 9}
Nearby.install(); Connect.persistName, Connect.storedName = function() end, function() end; assert(Connect.setName(name)); Nearby.setGame(mine)

-- the relay runs in this process, so here it can be stopped at an exact moment
local dies
local confirm, save, tell, handle = Relay.confirm, Relay.saveLedger, Relay.relayInner, Relay.handle
function Relay:confirm(room, ...) confirm(self, room, ...); if kill == 'confirm' and (room.round[0] or room.round[1]) then P.die() end end
function Relay:saveLedger() local ok = save(self); if kill == 'book' and #self.rows > 0 then P.die() end return ok end
function Relay:relayInner(room, inner)
  local send = self.out
  if kill == 'one' and inner.type == 'trade_commit' then self.out = function(conn, line) if conn.s.name == name then send(conn, line) end end end
  tell(self, room, inner); self.out = send; if kill == 'one' and inner.type == 'trade_commit' then dies = dies or socket.gettime() + .5 end      -- half a second: he has the Pokemon and it is saved
end
local cut, heard = tonumber(os.getenv('E3D_CUT')), 0
function Relay:handle(conn, ...)
  if cut and conn.s and conn.s.name ~= name and conn.s.room then heard = heard + 1; if heard == cut then self.cut(conn); return end end
  return handle(self, conn, ...)
end

function P.step() if dies and socket.gettime() > dies then P.die() end Connect.update(1 / 60); Client.update(1 / 60); Nearby.update(1 / 60); require('src.core.game3.task').update(1 / 60); require('src.core.DeferredWrite').tick() end
-- 60 times per second, like the game: some limits of the engine count frames
function P.try(fn, seconds) local over = socket.gettime() + seconds; repeat local t = socket.gettime(); P.step(); local v = fn(); if v then return v end; socket.sleep(math.max(.001, t + 1 / 60 - socket.gettime())) until socket.gettime() > over end
function P.wait(what, fn, seconds) return P.try(fn, seconds or 20) or error('no ' .. what .. '; ' .. Client.state() .. '; ' .. tostring(Nearby.state().text), 2) end
function P.link() return Client.state() == 'online' end
P.now = socket.gettime

local good, trace = xpcall(function()
  local kit = require((play:find('desk') or play:find('board')) and 'desk' or play == 'settle' and require('src.core.GameVersion').generation(mine) == 3 and os.getenv('E3D_DESK') and 'desk' or 'union')
  Nearby.go(); P.wait('meeting', function() local s = Nearby.state(); return P.link() and (play == 'settle' or s.hosting == first) and s end)
  P.say('meets', 'yes')
  local began = P.now(); kit[play](P); P.say('seconds', ('%.1f'):format(P.now() - began))
  P.try(P.link, 30); P.try(function() return false end, .7)      -- the last messages go out
  P.say('dropped', Client.dropped()); P.say('reconnects', again); P.say('messages', heard)
  if first then                                                  -- he goes last: the other may still need his relay or his book
    if play == 'settle' then P.try(function() return #Nearby.state().players > 1 end, 30) end
    P.try(function() return #Nearby.state().players < 2 end, 120)
  end
  Nearby.stop()
end, function(e) return tostring(e) .. '\n' .. debug.traceback() end)
P.say('ok', good); if not good then P.say('error', trace) end
os.exit(good and 0 or 1)
