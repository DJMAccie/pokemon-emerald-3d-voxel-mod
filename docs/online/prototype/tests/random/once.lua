-- real.lua <gen> <seed> <seconds> <port>: 6 players, our real line, the real workerd that is killed again and again; at the end every Pokemon exists once
package.preload["src.online.union.TradeTxn"] = function(...)       -- the two small changes that assemble.sh makes: an entry can have its own time to live
  local f = io.open("src/online/union/TradeTxn.lua") local s = f:read("*a") f:close()
  local n, m
  s, n = s:gsub("%(tonumber%(e%.at%) or 0%) > Txn%.JOURNAL_TTL", "(tonumber(e.at) or 0) > (tonumber(e.ttl) or Txn.JOURNAL_TTL)")
  s, m = s:gsub("digest = digest, at = now%(%),", "digest = digest, at = now(), ttl = self.prep and self.prep.ttl,")
  assert(n == 1 and m == 1, n .. " " .. m)
  return assert(loadstring(s, "@TradeTxn"))(...)
end
local E = require("env")
local seed, seconds, port = tonumber(arg[2]) or 1, tonumber(arg[3]) or 30, tonumber(arg[4])
local D = "PROTOTYPE"
package.path = D .. "/app/?.lua;" .. package.path
for _, m in ipairs({ "Ws", "Steady", "Line" }) do package.preload["src.world." .. m] = loadfile(D .. "/app/src/world/" .. m .. ".lua") end
local socket, Line, Swap = require("socket"), nil, nil
love.timer.getTime = socket.gettime
Line, Swap = require("src.world.Line"), dofile(D .. "/app/src/world/Swap.lua")
local Txn, LT, Json = E.Txn, E.LT, E.Json
E.seed(seed) math.randomseed(seed)
local R = E.random
local C = { home = 0, no = 0, later = 0, offers = 0, done = 0, crash = 0, kills = 0, cut = 0, resumed = 0 }
local devices, durable = {}, {}
local STATE = D .. "/run/swap-" .. port
local function sh(c) local f = io.popen(c) local s = f:read("*a") f:close() return s end
local function up() os.execute(("cd %s/meet && LIMITS='%s' setsid tools/workerd.sh %d %s >> %s.log 2>&1 &"):format(D, '{"SWAP":{"PER_HOUR":100000,"PER_HOUR_IP":100000,"OWN":100000,"FULL":8}}', port, STATE, STATE)) end
local function down() local f = io.open(D .. "/run/pid-" .. port) local p = f:read("*l") f:close() sh("kill -9 " .. p) for _ = 1, 50 do if not io.open("/proc/" .. p .. "/exe") then return true end socket.sleep(0.01) end end
local function use(d) E.current = d.disk Txn._applied, Txn._live, Txn._resolver, LT.outcomeClient = d.applied, d.live, d.resolver, d.http end
local function leave(d) d.resolver = Txn._resolver E.current = nil end
local function note(d) if not d.disk.dead then for _, m in ipairs(E.party(E.load(d.version))) do durable[E.identity(d.pack(m))] = true end end end
local function newLine(d)                                      -- one app = one Link with its own line
  if d.line then d.line:stop() end
  local Link = dofile(D .. "/app/src/world/Link.lua")
  local line = Line.new({ ends = { { host = "127.0.0.1", port = port, path = "/play" } }, socket = socket, now = socket.gettime, random = function(n) return math.random(0, n - 1) end,
    extra = "X-E3D: 1\r\nX-E3D-Who: " .. ("%x"):format(d.i):rep(32) .. "\r\n" })
  local q = {}
  Link.setup({ ends = line.ends, transport = {
    push = function(o) if o[1] == "send" then line:send(o[2]) elseif o[1] == "start" then line:start(o[2]) elseif o[1] == "wake" then line:wake() elseif o[1] == "stop" then line:stop() end end,
    pop = function() if #q == 0 then for _, e in ipairs(line:step(0)) do q[#q + 1] = e end end return table.remove(q, 1) end } })
  d.link, d.line = Link, line
end
local function boot(d)
  d.disk.dead, d.applied, d.live, d.resolver, d.ctl = false, {}, {}, nil, nil
  newLine(d) use(d)
  d.game = E.load(d.version)
  d.adapter = Txn.newAdapter(d.game, d.version)
  if #Txn.readJournal(d.version) > 0 then C.resumed = C.resumed + 1 end
  Txn.resumePending(d.game, { adapter = d.adapter, manual = true })
  leave(d)
end
local function newDevice(i)
  local d = { i = i, name = "P" .. i, version = E.versions[(i - 1) % #E.versions + 1], disk = E.disk(), applied = {}, live = {} }
  d.http = {                                                   -- how did it end? The same question on the same line
    send = function(_, _, _, _, o) local side = d.link.side() side:send({ type = "e3d_outcome", room = o.params.room, digest = o.params.digest }) return { side = side, over = socket.gettime() + 6, p = o.params } end,
    poll = function(_, h)
      for _, m in ipairs(h.side:poll()) do if m.type == "e3d_outcome" and m.room == h.p.room and m.outcome ~= "unknown" then return { status = "ok", data = { outcome = m.outcome } } end end
      return { status = (socket.gettime() > h.over or not h.side:open()) and "error" or "pending" } end,
    release = function(_, h) h.side:close() end }
  use(d)
  d.game = E.finish(E.newGame(d.version, d.name, true))
  for _ = 1, 3 do table.insert(E.party(d.game), E.mint(d.version)) end
  d.adapter = Txn.newAdapter(d.game, d.version)
  d.pack = function(m) return d.adapter:pack(m) end
  assert(d.adapter:write()) note(d) leave(d) newLine(d)
  devices[i] = d
end
local function start(d)
  local side = d.link.side()
  local send = side.send
  function side.send(self, m) if d.disk.dead then return false end if m.type == "e3d_swap_offer" then C.offers = C.offers + 1 end return send(side, m) end
  d.side = side
  local link = { open = function() return side:open() and not d.disk.dead end, send = function(m) return side:send(m) end, poll = function() return side:poll() end }
  d.side0 = link
end
local function stop(d) d.ctl = nil if d.side then d.side:close() d.side = nil end end
local why = {}
local function act(d)
  if not d.ctl then
    if R(20) ~= 0 then return end
    start(d)
    local party, able = E.party(d.game), {}
    for i, e in ipairs(d.adapter:owned()) do if e.ref.where == "party" and not e.locked then able[#able + 1] = e.ref.index end end
    if #able == 0 then return stop(d) end
    if not d.adapter:write() then return end                       -- Wonder.swap does this first
    d.job = Swap.once(d.game, { version = d.version, link = d.side0, name = d.name, adapter = Txn.newAdapter(d.game, d.version), index = able[R(#able) + 1] })
    d.ctl, d.had = true, #party
    return
  end
  local what, info = d.job.step(1 / 60)
  if d.disk.dead or not what then return end
  if what == "done" then
    C.done = C.done + 1 note(d)
    assert(info.sent and info.received and info.trainer and info.name, "incomplete answer")
    assert(#E.party(d.game) == d.had)
  else C[what] = C[what] + 1 if info then why[info] = (why[info] or 0) + 1 end end
  stop(d)
end
sh("rm -rf " .. STATE) up() socket.sleep(1)
for i = 1, 6 do newDevice(i) end
local stopAt, nextKill = socket.gettime() + seconds, socket.gettime() + 2
while socket.gettime() < stopAt do
  local t = socket.gettime()
  if t > nextKill then if down() then C.kills = C.kills + 1 end up() nextKill = t + 1.5 + R(3) end
  for _, d in ipairs(devices) do
    if d.off then if t > d.off then d.off = nil boot(d) end
    else
      use(d)
      if R(250) == 0 then d.disk.crashAt = d.disk.ops + 1 + R(12) end
      if not d.disk.dead then act(d) end
      if d.line.pipe and R(600) == 0 then C.cut = C.cut + 1 d.line.pipe.sock:setoption("linger", { on = true, timeout = 0 }) d.line.pipe.sock:close() end
      d.link.pump()
      if not d.disk.dead and Txn._resolver and Txn.step(Txn._resolver, 1 / 60) then Txn._resolver = nil end
      if not d.disk.dead and not Txn._resolver and R(50) == 0 then Txn.resumePending(d.game, { adapter = d.adapter, manual = true }) end
      leave(d)
      if d.disk.dead then C.crash = C.crash + 1 d.ctl, d.side = nil, nil d.link.T.sides = {} d.off = t + 0.3 end
    end
  end
  socket.sleep(0.004)
end
socket.sleep(0.5)
for _, d in ipairs(devices) do d.disk.crashAt = nil boot(d) end
local over = socket.gettime() + 120
for _, d in ipairs(devices) do
  use(d)
  while #Txn.readJournal(d.version) > 0 and socket.gettime() < over do
    d.link.pump()
    if not Txn._resolver then Txn.resumePending(d.game, { adapter = d.adapter, manual = true }) end
    if Txn._resolver and Txn.step(Txn._resolver, 0.02) then Txn._resolver = nil end
    socket.sleep(0.01)
  end
  if #Txn.readJournal(d.version) > 0 then E.out("journal still open", d.name) end
  leave(d)
end
local where, lost, copies, total, ledger, pool = {}, 0, 0, 0, 0, 0
for _, d in ipairs(devices) do use(d) for _, m in ipairs(E.party(E.load(d.version))) do local id = E.identity(d.pack(m)) where[id] = (where[id] or "") .. d.name .. " " end leave(d) end
for _, row in ipairs(assert(Json.decode(sh(("curl -s --noproxy '*' http://127.0.0.1:%d/debug/rows"):format(port)), 1e8))) do
  if row[1]:sub(1, 2) == "m:" then local id = E.identity(Json.decode(row[2]).mon) pool = pool + 1 where[id] = (where[id] or "") .. "pool " elseif row[1]:sub(1, 2) == "l:" then ledger = ledger + 1 end
end
for id in pairs(durable) do total = total + 1 if not where[id] then lost = lost + 1 E.out("LOST", id) end end
for id, w in pairs(where) do if select(2, w:gsub(" ", "")) > 1 then copies = copies + 1 E.out("COPY", id, w) end end
E.out(("gen %d seed %d, %d s: %d swaps in the ledger of workerd, %d finished on screen, %d offers | workerd killed %d times, app crashes %d, lines cut %d, open trades after a start %d | %d in the pool, %d Pokemon: lost %d, copies %d")
  :format(E.gen, seed, seconds, ledger, C.done, C.offers, C.kills, C.crash, C.cut, C.resumed, pool, total, lost, copies))
E.out("home " .. C.home .. ", no " .. C.no .. ", later " .. C.later) for k, v in pairs(why) do E.out("   " .. v .. " x " .. k) end
down()
os.exit(lost + copies == 0 and 0 or 1)
