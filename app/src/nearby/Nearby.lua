-- Emerald 3D: play with everybody who is near, without a server. Who goes online first looks for a host on the own network and joins it; when there is
-- none, this device becomes the host. The relay, the search and the router door run in a thread (Worker.lua). The game keeps using the engine's own
-- online client: it gets a Line from us, which waits for a relay and then passes everything on. GPL-3.0.
local socket = require("socket")
local Beacon = require("src.nearby.Beacon")
local Client = require("src.online.Client")
local Code = require("src.nearby.Code")
local Connect = require("src.online.Connect")
local GameVersion = require("src.core.GameVersion")
local Net = require("src.link.Net")
local Relay = require("src.relay.Relay")
local Version = require("src.core.Version")
local Nearby = { opts = {}, on = {} }                           -- opts, for tests: options of Worker.new; on: who hears a message of the relay too, by its type
local KEEP = "emerald-3d.online"                                -- this file is there while the player wants to be online, also the next time
local MOD = "mods/emerald_3d_voxel_mod/manifest.json"
local LIVE = { online = true, connecting = true, reconnecting = true }
local ALONE, GUEST = { .4, .8, 1.5, 2.5, 3, 3, 3, 3, 3, 3, 10 }, { .8, 2, 4, 8, 15 }   -- seconds between two looks around: often at first, then rarely

local N                                                         -- everything of this time online
local installed, game, app, seed
local threads = {}                                              -- also the ones that are still closing the door

local now = love and love.timer and love.timer.getTime or socket.gettime
local function fresh() return { phase = "off", hosts = {}, bad = {}, count = 0, door = "closed", step = 0, crashes = 0, woke = now() } end
N = fresh()
local function chance()                                         -- 0..1. Two devices that start at the same moment must not draw the same
  if not seed then
    seed = 0
    for c in (tostring({}) .. tostring(socket.dns.gethostname()) .. ("%.6f"):format(socket.gettime())):gmatch(".") do seed = (seed * 31 + c:byte()) % 2147483647 end
  end
  seed = (seed * 16807 + math.floor(socket.gettime() * 1e6)) % 2147483647
  return seed / 2147483647
end
local function phone()
  local name = love and love.system and love.system.getOS and love.system.getOS()
  return name == "Android" or name == "iOS", name
end

-- ------------------------------------------------------------------ the worker

local function spawn()
  local opts = { engineVersion = Version.engine }
  for k, v in pairs(Nearby.opts) do opts[k] = v end
  if love and love.thread then
    local inbox, outbox = love.thread.newChannel(), love.thread.newChannel()
    local thread = love.thread.newThread("src/nearby/Worker.lua")
    thread:start(inbox, outbox, opts)
    for i = #threads, 1, -1 do if not threads[i]:isRunning() then table.remove(threads, i) end end
    threads[#threads + 1] = thread
    local told
    return { tell = function(c) inbox:push(c) end, next = function()
      local e = outbox:pop()
      if e or told then return e end
      local err = thread:getError()
      if err then told = true; print("[nearby] " .. err); return { ev = "failed", dead = true, text = "Nearby play stopped by an error." } end
    end }
  end
  local events = {}                                             -- no threads: it works a little in every frame
  local worker = require("src.nearby.Worker").new(opts, function(e) events[#events + 1] = e end)
  return { tell = function(c) worker:take(c) end, next = function() return table.remove(events, 1) end, step = function() worker:step(0) end }
end

Nearby.spawn = spawn
function Nearby.worker() return N.worker end

local function tellInfo()
  if not N.worker then return end
  local ok, gen = pcall(GameVersion.generation, game)
  N.worker.tell { cmd = "info", info = { name = Connect.name() or "TRAINER", game = game, gen = game and ok and gen or nil, kind = phone() and "phone" or "computer", v = Version.engine, app = app } }
end

-- ------------------------------------------------------------------ the line that the client talks over

local Line = {}
Line.__index = Line

-- A connection that never waits; Net does the rest. (Net:connectTCP would wait for a second try.)
function Nearby.dial(target)
  local tcp = socket.tcp4()
  tcp:settimeout(0)
  local ok, err = tcp:connect(target.ip, target.port)
  if not ok and err ~= "timeout" and not tostring(err):find("in progress", 1, true) then tcp:close() return nil, err end
  pcall(tcp.setoption, tcp, "tcp-nodelay", true)
  local net = Net.new()
  net:beginTCP(tcp, target.ip, target.port, not ok)
  if target.key then net:send({ type = "e3d_key", key = target.key }) end
  return net
end

function Line:dial(target)
  if self.net then self.net:close() end
  self.net = Nearby.dial(target)
  self.over = now() + (target.far and 7 or 2.5)
  self.heard = now()
  for _, msg in ipairs(self.net and self.first or {}) do self.net:send(msg) end
end

function Line:send(msg)
  if self.closed then return end
  if msg.type == "lobby_hello" then N.hello, msg.name, msg.r = msg, Connect.name(), Relay.RULES end
  if not self.welcome then                                      -- keep the first words: they are said again when we have to dial again
    if self.moved and msg.type ~= "lobby_hello" then return end -- after the welcome of the new relay the client says these again by itself
    if msg.type == "lobby_hello" or msg.type == "resume" then self.first = {} end
    self.first[#self.first + 1] = msg
  end
  if self.net then self.net:send(msg) end
end

function Line:update()
  local net = self.net
  if self.closed or not net then return end
  net:update()
  for _, msg in ipairs(net:poll()) do
    self.heard = now()
    if type(msg) == "table" then
      if msg.type == "upgrade_required" and not N.target.far then   -- it is full, or it said something else about itself: look for another
        N.bad[N.target.id or 0], net.closed = now() + 30, true
        break
      end
      if msg.type == "lobby_welcome" then self.welcome, self.moved, self.first = true, nil, {} end
      if msg.type == "room_state" then self.sits = msg.room end
      if Nearby.on[msg.type or 0] then Nearby.on[msg.type](msg) end
      if type(msg.type) ~= "string" or msg.type:sub(1, 4) ~= "e3d_" then self.inbox[#self.inbox + 1] = msg end      -- the engine's client never sees ours
    end
  end
  if not self.welcome and now() > self.over then net.closed, net.error = true, "no answer" end
  if N.leaving and net.closed then net:close(); self.net = nil    -- our own relay, on our own wish: the next one is known
  elseif net.closed or net.error then self:drop(net.error) end
end

-- The connection is gone. The client only hears it when it had a relay; before that we just dial again.
function Line:drop(why)
  local net = self.net
  self.net = nil
  if net and not net.connecting and not self.welcome then self.refused = (self.refused or 0) + 1 end    -- it took the call and hung up
  if net then net.txBuf = ""; net:close() end
  if self.welcome then self.closed, self.error = true, why or "The host is gone." end
end

function Line:poll() local list = self.inbox; self.inbox = {}; return list end
function Line:close() if self.net then self.net:close() end self.net, self.closed = nil, true end

local look
local function connect()                                        -- the client asks for a connection (Client.configure)
  if N.phase == "off" or N.phase == "error" then
    local target = N.target
    N = fresh()
    N.target, N.phase = target, "connecting"
    Nearby.keep(true)
  end
  if not N.worker then
    local ok, made = pcall(spawn)
    if not ok then N.phase, N.error = "error", "Nearby play does not work here."; print("[nearby] " .. tostring(made)) return nil, N.error end
    N.worker = made
    tellInfo()
  end
  N.line = setmetatable({ inbox = {}, first = {}, paired = false, closed = false, mode = "onlineLobby" }, Line)
  if N.target then N.line:dial(N.target) elseif not N.look and not N.asked then look(.6) end
  return N.line
end

-- This is our relay from now on. A client that was online only notices a new welcome: after that it takes its place in the Union Room again by itself.
local function switch(target)
  local line = N.line
  N.target, N.lost, N.look, N.asked, N.settle, N.nextSweep, N.nextAsk, N.nextDial, N.step = target, nil, nil, nil, nil, nil, nil, nil, 0
  if line.closed then return end                                -- the client makes a new line in a moment
  if line.welcome then line.welcome, line.moved, line.first = nil, true, { N.hello } end
  line.refused = 0
  line:dial(target)
end
local function placeOf(h) return { ip = h.ip, port = h.port, id = h.id, name = h.name } end

-- ------------------------------------------------------------------ who is the host?

local function better(a, b)                                     -- everybody must come to the same answer
  if (a.door or false) ~= (b.door or false) then return a.door end     -- a friend far away waits at that door
  local pa, pb = a.players > 1 and a.players or 0, b.players > 1 and b.players or 0
  if pa ~= pb then return pa > pb end
  if a.kind ~= b.kind then return a.kind == "computer" end
  if a.port ~= b.port then return a.port < b.port end            -- the others only look at the first two ports of a device
  return a.id < b.id
end

local function judge(h)                                         -- may we join this host? If not, why not
  if h.rules ~= Relay.RULES then return false, "Update the app on both devices." end
  if h.v ~= Version.engine then return false, ("Another version of the app%s. Both need the same one."):format(h.app and " (" .. h.app .. ")" or "") end
  if h.players >= h.max then return false, "Full" end
  if (N.bad[h.id] or 0) > now() then return false, "It did not let us in" end
  return true
end

local function best(since)
  local top
  for _, h in pairs(N.hosts) do if h.seen >= since and judge(h) and (not top or better(h, top)) then top = h end end
  return top
end

local function sweep()
  for id, h in pairs(N.hosts) do
    h.missed = h.missed + 1
    if h.missed > 3 and now() - h.seen > 4 then N.hosts[id] = nil end
  end
  N.worker.tell { cmd = "sweep" }
end

-- Look for a host. `extra` = a random part of the time, so that not everybody becomes the host at once.
look = function(extra)
  if N.line and N.line.net then N.line.net:close(); N.line.net = nil end
  N.target, N.lost, N.pinned, N.asked, N.phase = nil, nil, nil, nil, "looking"
  N.look = { from = now(), next = now(), over = now() + 1.2 + chance() * extra + (phone() and .5 or 0) }
end

local function looking(t)
  local l = N.look
  if t >= l.next then sweep(); l.next = t + .5 end
  local h = best(l.from)
  if h and not l.found then l.found = t + .25 end               -- wait a moment for the others, then take the best
  if h and t >= l.found then N.phase = "connecting" return switch(placeOf(h)) end
  if t > l.over and not h then
    N.look, N.asked = nil, t
    N.worker.tell { cmd = "host" }
  end
end

-- In a room, or somebody is asked for one: not the moment to go somewhere else. An own room at the desk where nobody came yet may move: the client opens it again.
local function busy()
  local room, desk = Client.room(), Client.direct()
  local empty = room and desk and desk.hosting == room.room and room.stage == "waiting" and #room.players == 1
  return room ~= nil and not empty or #Client.invites() > 0 or #Client.outgoing() > 0 or Client.group() ~= nil
end

local function me()
  if N.hosting then return { door = N.door ~= "closed" and N.door ~= "failed", players = N.count, kind = phone() and "phone" or "computer", port = N.port, id = N.id } end
  return N.hosts[N.target.id]
end

local function leave(target, alone)                             -- stop our own relay and go there
  local hosts = {}
  for _, h in pairs(N.hosts) do hosts[#hosts + 1] = { ip = h.ip, port = h.port } end
  N.leaving = target
  N.worker.tell { cmd = "leave", alone = alone, hosts = hosts }
end

-- Two hosts must become one: the one that is alone goes to the other, and a guest goes to where most people are.
local function merge(t)
  local watched = N.watched and t - N.watched < 2               -- somebody looks at the list
  if N.target.far or N.hosting and N.count > 1 and not watched then return end
  local pause = N.hosting and ALONE or GUEST
  pause = watched and N.step > 3 and 3 or pause[math.min(N.step + 1, #pause)]
  if not N.nextSweep then N.nextSweep = t + pause * (.8 + .4 * chance()) end
  if t >= N.nextSweep then
    N.step, N.nextSweep = N.step + 1, nil
    sweep()
  end
  if not N.settle or t < N.settle then return end
  N.settle = nil
  if N.hosting and (N.count > 1 or N.door == "opening" or N.door == "open") or N.pinned or busy() then return end
  local mine, h = me(), best(t - 3)                             -- an answer over bad Wi-Fi comes late, or only the next time
  if not h or not mine or h.id == mine.id then return end
  local late = N.hosting and t - h.first > N.patience           -- he should have come to us: a firewall keeps him from finding us, so we go to him
  if not better(h, mine) and not late then return end
  if N.hosting then leave(placeOf(h), true) else switch(placeOf(h)) end
end

-- ------------------------------------------------------------------ keep the connection

function Nearby.fail(text)
  local line, state = N.line, Client.state()
  if N.worker then N.worker.tell { cmd = "quit" } end
  N = fresh()
  N.phase, N.error = "error", text
  if line and not line.closed then line:drop(text); line.closed, line.error = true, text end     -- a client that waits for its first relay shows the text
  if state == "online" or state == "reconnecting" then Connect.disconnect() end
end

local SILENT = "The host does not answer."

local function watch(t)
  local line, target = N.line, N.target
  local h = N.hosts[target.id]
  if line.welcome and not line.closed then
    N.lost, N.phase = nil, "online"
    if line.sits and not Client.room() then                     -- he left while the line was cut, perhaps the relay does not know that yet
      line:send({ type = "room_leave", room = line.sits })
      line.sits = nil
    end
    if not N.hosting and not target.far then                    -- does the host still live? A phone that falls asleep does not say goodbye
      if t > (N.nextAsk or 0) then N.nextAsk = t + 2; N.worker.tell { cmd = "ask", ip = target.ip, port = target.port } end
      if t - math.max(line.heard, h and h.seen or 0, N.woke) > 8 then line:drop(SILENT) end
    end
    return
  end
  N.phase = "connecting"
  if not N.lost then                                            -- a battle waits longer: it cannot go on at another host
    local wait = target.far and (line.closed and 25 or 12) or Client.room() and 15 or line.error == SILENT and 4 or 1.5
    N.lost = { at = t, over = t + wait, last = t + math.max(wait, 8) }
  end
  local lost = N.lost
  if not N.hosting then
    if not target.far and t > (N.nextAsk or 0) then N.nextAsk = t + .3; N.worker.tell { cmd = "ask", ip = target.ip, port = target.port } end
    if h and h.seen > lost.at then lost.over = math.max(lost.over, h.seen + 1.2) end      -- it lives: go on trying
    if t > lost.last and h and h.seen > lost.at then N.bad[target.id] = t + 30 end        -- it lives and does not let us in
    if t > math.min(lost.over, lost.last) or (N.bad[target.id] or 0) > t then
      if target.far then return Nearby.fail("Your friend does not answer. Is the app still open there? Ask for a new code.") end
      return look(line.welcome and 1.5 or .6)
    end
    if target.far and (line.refused or 0) > 1 then return Nearby.fail("This code does not work any more. Ask your friend for a new one.") end
  end
  if not line.net and not line.closed and t > (N.nextDial or 0) then N.nextDial = t + (target.far and 1.5 or .3); line:dial(target) end
end

local heard = {}
function heard.host(e)
  e.seen, e.missed, e.ev = now(), 0, nil
  local n, known = 0, N.hosts[e.id]
  for _ in pairs(N.hosts) do n = n + 1 end
  e.first = known and known.first or e.seen
  if known or n < 32 then N.hosts[e.id] = e end
  N.settle = N.settle or now() + .35                            -- wait a moment for the others, then compare
end
function heard.gone(e) N.hosts[e.id] = nil end
function heard.nets(e) N.nets = e.n end
function heard.count(e) N.count = e.n; if e.n <= 1 then N.step, N.nextSweep = 0, nil end end
function heard.hosting(e)
  N.asked, N.hosting, N.port, N.id, N.step, N.count, N.since, N.patience = nil, true, e.port, e.id, 0, 0, now(), 8 + chance() * 6
  switch({ ip = "127.0.0.1", port = e.port, id = e.id })
end
function heard.failed(e)                                        -- a relay that stops is not the end: the network may still be there
  N.crashes = N.crashes + 1
  if N.crashes > 2 or not (e.dead or N.hosting) then return Nearby.fail(e.text) end
  if e.dead then N.worker = spawn(); tellInfo() end
  N.hosting, N.leaving, N.door, N.code = nil, nil, "closed", nil
  N.line:drop(e.text)
  look(1.5)
end
function heard.kept() N.leaving = nil end
function heard.left()
  local h = N.leaving
  N.hosting, N.leaving, N.door, N.code = nil, nil, "closed", nil
  if h then switch(h) end
end
function heard.door(e)
  N.door, N.doorText = e.state, e.text
  N.code = e.state == "open" and Code.encode({ ip = e.ip, port = e.port, key = e.key }) or nil
end
function heard.outcome(e) require("src.nearby.Outcome").heard(e) end

function Nearby.update()
  require("src.nearby.Outcome").update()
  if Nearby.frame then Nearby.frame() end
  if N.phase == "off" or N.phase == "error" then return end
  local t = now()
  if t - (N.last or t) > 5 then N.woke = t; if N.lost then N.lost = nil end end     -- we slept, not the others
  N.last = t
  if N.worker.step then N.worker.step() end
  local mine = N
  for _ = 1, 100 do
    local e = N.worker.next()
    if not e then break end
    if heard[e.ev] then heard[e.ev](e) end
    if N ~= mine then return end
  end
  local state = Client.state()
  if state == "offline" then return Nearby.stop() end           -- the player or the game has had enough
  if state == "error" then return Nearby.fail(Connect.error() or "The connection was lost.") end
  if N.look then return looking(t) end
  if N.asked and t - N.asked > 10 then return Nearby.fail("This device cannot host.") end
  if N.asked or N.leaving then return end
  watch(t)
  if N ~= mine or N.phase ~= "online" then return end
  if N.wantDoor and N.hosting then N.wantDoor = nil; N.worker.tell { cmd = "door" }
  elseif N.wantDoor and not busy() then N.asked = t; N.worker.tell { cmd = "host" } return end   -- only a host has a door: we become one, and everybody near follows to it
  merge(t)
end

-- ------------------------------------------------------------------ what the pages and the game use

-- For our own messages (src/link3d/Friends.lua). True = it is on its way.
function Nearby.say(msg)
  local line = N.line
  if N.phase ~= "online" or not line or line.closed or not line.welcome then return false end
  if msg then N.line:send(msg) end
  return true
end

-- Online stays on until the player goes offline himself, also the next time that the app starts.
function Nearby.keep(on)
  local files = love and love.filesystem
  if not files or not files.getInfo or on == (files.getInfo(KEEP) ~= nil) then return end
  if on then files.write(KEEP, "1") else files.remove(KEEP) end
end
function Nearby.kept() return love ~= nil and love.filesystem ~= nil and love.filesystem.getInfo(KEEP) ~= nil end

function Nearby.install()
  if installed then return end
  installed = true
  local text = love and love.filesystem and love.filesystem.read(MOD)
  app = type(text) == "string" and text:match('"version"%s*:%s*"([%w%.%-]+)"') or nil
  local _, name = phone()
  Client.configure({ engineVersion = Version.engine, relayAddress = "nearby", platform = name and name:lower():gsub("%s", "") or nil, connect = connect })
  Connect.linked = function() return false end                  -- no sign-in at the sync service of the engine's makers
  local HostShell = require("src.core.HostShell")
  local real = HostShell.canRestart
  HostShell.canRestart = function() return N.phase == "off" and real() end      -- a restart of the app would end the relay and every connection
  require("src.core.SessionLifecycle").registerProcessShutdown(function()
    Nearby.stop()
    for _, thread in ipairs(threads) do thread:wait() end       -- LÖVE cannot start again while a thread runs
  end)
end

function Nearby.name()
  if not Connect.name() then
    local trainer = function(version)
      local SaveData = require("src.core.SaveData")
      for _, slot in ipairs(SaveData.listSlots(version)) do if slot.id == SaveData.activeSlot(version) then return slot.name end end
    end
    local ok, known = pcall(trainer, game)
    local stored = Connect.storedName()
    Connect.setName(Connect.nameValid(stored) and stored or Connect.defaultName(ok and known or nil, ("%03d"):format(math.floor(chance() * 1000))))
  end
  return Connect.name()
end

function Nearby.setName(text)
  if Client.room() then return nil, "Finish your battle or trade first." end
  local ok, why = Connect.setName(text)
  if not ok then return nil, why end
  tellInfo()
  if N.hello then N.hello.name = Connect.name() end
  if N.line and N.line.welcome and not N.leaving and not N.asked then switch(N.target) end      -- say hello again
  return true
end

function Nearby.setGame(version)
  game = version
  tellInfo()
  local ok, gen = pcall(GameVersion.generation, version)
  if Client.state() == "online" then Client.setPresence({ version = version, engine = ok and gen or nil }) end
end

function Nearby.go()
  Nearby.install()
  if LIVE[Client.state()] then return true end
  Nearby.name()
  local ok, gen = pcall(GameVersion.generation, game)
  return Connect.start({ source = "launcher", version = game, profiles = {}, presence = { where = "launcher", status = "idle", version = game, engine = game and ok and gen or nil } })
end

local function goElsewhere(target)
  Nearby.install()
  if Client.room() then return nil, "Finish your battle or trade first." end
  if not LIVE[Client.state()] then
    N.target = target
    return Nearby.go()
  end
  N.look, N.asked, N.wantDoor = nil, nil, nil
  if N.hosting then leave(target) else switch(target) end
  return true
end

function Nearby.join(id)
  local h = N.hosts[id]
  if not h then return nil, "This trainer is not here any more." end
  local ok, why = judge(h)
  if not ok then return nil, why end
  local done, text = goElsewhere(placeOf(h))
  if done then N.pinned = true end
  return done, text
end

function Nearby.joinCode(text)
  local t, why = Code.decode(text)
  if not t then return nil, why end
  return goElsewhere({ ip = t.ip, port = t.port, key = t.key, far = true, id = "far" })
end

function Nearby.openDoor()
  if N.door == "opening" or N.door == "open" or N.target and N.target.far then return end
  Nearby.go()
  N.door, N.doorText, N.wantDoor = "opening", nil, true
end

function Nearby.closeDoor()
  if N.worker and N.hosting then N.worker.tell { cmd = "shut" } end
  N.door, N.doorText, N.code, N.wantDoor = "closed", nil, nil, nil
end

function Nearby.stop()
  local old = N
  N = fresh()
  if old.worker then old.worker.tell { cmd = "quit" } end
  if Client.state() ~= "offline" then Connect.disconnect() end
end

function Nearby.focus(f)
  if not f or N.phase == "off" or N.phase == "error" then return end
  N.woke = now()
  N.worker.tell { cmd = "check" }
end

function Nearby.target() return N.target end

local function text(phase, others)
  if phase == "off" then return "You are offline." end
  if phase == "error" then return N.error end
  if phase == "looking" then return "Looking for trainers near you..." end
  if phase == "connecting" then return N.target and N.target.name and "Connecting to " .. N.target.name .. "..." or "Connecting..." end
  if others > 0 then return (others == 1 and "One other trainer is here." or ("%d other trainers are here."):format(others)) .. (N.hosting and not phone() and " Keep this app open: they play through it." or "") end
  if N.nets == 0 then return "No network. Turn on Wi-Fi, or let one phone make a hotspot." end
  if N.hosting and now() - N.since > 20 then
    local _, name = phone()
    if name == "Windows" then return "Nobody here yet. Can they not find you? Allow this app in the Windows Firewall." end
    if name == "iOS" then return "Nobody here yet. Can you not find them? Settings, Privacy, Local Network: allow this app." end
    return "Nobody here yet. Is everybody on the same Wi-Fi? The hotspot of a phone works too."
  end
  return "You are online. Nobody else is here yet."
end

function Nearby.state()
  N.watched = now()
  local phase, players, hosts, you, others = N.phase, {}, {}, Client.you(), 0
  for _, row in ipairs(phase == "online" and Client.lobby() or {}) do
    local mine = you ~= nil and row.id == you.id
    if not mine and row.online ~= false then others = others + 1 end
    if mine or row.online ~= false then players[#players + 1] = { id = row.id, name = row.name or "TRAINER", version = row.version, me = mine } end
  end
  for _, h in pairs(N.hosts) do
    if not (N.target and N.target.id == h.id) then
      local ok, why = judge(h)
      hosts[#hosts + 1] = { id = h.id, name = h.name, game = h.game, players = h.players, ok = ok, why = why, rank = h }
    end
  end
  table.sort(hosts, function(a, b) return better(a.rank, b.rank) end)
  return { phase = phase, hosting = N.hosting == true, hostName = N.target and N.target.name or nil, text = text(phase, others), error = N.error, players = players, hosts = hosts,
    code = N.code, door = N.door, doorText = N.doorText or N.door == "opening" and "Asking your router..." or nil }
end

return Nearby
