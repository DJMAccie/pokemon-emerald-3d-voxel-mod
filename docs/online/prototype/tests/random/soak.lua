-- soak.lua <gen> <seed> <steps> [break]: 6 players + server, crashes and cut lines everywhere; at the end every Pokemon must exist exactly once
local E = require("env")
local seed, steps, broken = tonumber(arg[2]) or 1, tonumber(arg[3]) or 20000, arg[4]
local Pool, Swap = require("SwapPool"), require("SwapPrep")
local Txn, LT, Json = E.Txn, E.LT, E.Json
E.seed(seed)
local R = E.random
local clock = 1000000
Txn.now = function() return clock end
Pool.PER_HOUR, Pool.PER_HOUR_IP, Pool.FULL = 1e9, 1e9, 6
local C = { deals = 0, house = 0, done = 0, crash = 0, scrash = 0, cut = 0, late = 0, boots = 0, resumed = 0, refused = 0, hacked = 0, offers = 0, evolved = 0 }

-- ---- negative controls: the net must catch these
if broken == "nojournal" then local put = Txn.journalPut; function Txn.journalPut(v, e) if e.state == "confirming" then return true end return put(v, e) end end
if broken == "nosave" then local offer = Swap.offer; function Swap:offer(...) local w = self.adapter.write; self.adapter.write = function() return true end; local ok = offer(self, ...); self.adapter.write = w; return ok end end
if broken == "norelease" then local message = Pool.message; function Pool:message(who, m)
  local d = m.type == "e3d_swap_take" and self.deals[m.deal]
  local id, x = d and d.x, d and d.x and self.free[d.x]
  message(self, who, m)
  if x and not self.dead then self.free[id] = x; self.store.apply({ { "put", "m:" .. id, x } }) end end end

-- ---- server
local disk, server, conns, onThrow, onRetire = {}, nil, {}, nil, nil
local store = {}
function store.load() local t = {}; for k, v in pairs(disk) do t[k] = Json.decode(v) end return t end
function store.apply(ops)
  local when = store.crashNext and R(2) or nil
  store.crashNext = nil
  if when == 0 then server.dead = true; return false end
  if broken == "lateswrite" then store.pending = ops; return true end
  for _, op in ipairs(ops) do                                -- which Pokemon does the pool throw away on purpose: hacked ones, or the oldest of somebody who gave many (a deal of the house)
    if op[1] == "del" and disk[op[2]] then
      local e = Json.decode(disk[op[2]])
      if #ops == 1 then onThrow(E.identity(e.mon)) elseif onRetire and e.by == Json.encode(ops[1][3]):match('"by":"(%w+)"') then onRetire(E.identity(e.mon)) end
    end
  end
  for _, op in ipairs(ops) do disk[op[2]] = op[1] == "put" and Json.encode(op[3]) or nil end
  if when == 1 then server.dead = true; return false end       -- written, but nobody hears of it
  return true
end
local function cut(id) if conns[id] then conns[id].open = false; server:closed(conns[id].who); conns[id] = nil end end
local function bootServer()
  for id in pairs(conns) do conns[id].open = false end
  conns = {}
  server = Pool.new({ now = function() return clock end, random = R, instance = "5eed0001", store = store, send = function(who, m)
    if server.dead or not who.conn.open then return end
    if m.type == "e3d_swap_deal" then C.deals = C.deals + 1; if m.house then C.house = C.house + 1 end end
    table.insert(who.conn.down, { at = clock + R(3), text = Json.encode(m) })
  end })
end
local function serverTick()
  if server.dead then C.scrash = C.scrash + 1; bootServer(); return end
  for id, c in pairs(conns) do
    while c.up[1] and c.up[1].at <= clock and not server.dead do server:message(c.who, assert(Json.decode(table.remove(c.up, 1).text))) end
    if server.dead then return end
  end
  if store.pending and R(4) == 0 then for _, op in ipairs(store.pending) do disk[op[2]] = op[1] == "put" and Json.encode(op[3]) or nil end store.pending = nil end
  server:tick()
end

-- ---- players
local devices, durable, hackedId, thrown, retired = {}, {}, {}, {}, {}
local function use(d)                                      -- the module state of the engine belongs to one process = one player
  E.current = d.disk
  Txn._applied, Txn._live, Txn._resolver, LT.outcomeClient = d.applied, d.live, d.resolver, d.http
end
local function leave(d) d.resolver = Txn._resolver; E.current = nil end
local function idOf(d, rec) return E.identity(rec) end
local function saved(d) return E.party(E.load(d.version)) end
local function note(d)                                     -- what is in the save file now may never get lost again
  if d.disk.dead then return end
  for _, m in ipairs(saved(d)) do durable[idOf(d, d.pack(m))] = true end
end
local function connect(d)
  local c = { up = {}, down = {}, open = true }
  c.who = { id = d.name, ip = d.name, conn = c }
  if conns[d.name] then cut(d.name) end
  conns[d.name], d.conn = c, c
end
local function boot(d)
  C.boots = C.boots + 1
  d.disk.dead, d.applied, d.live, d.resolver, d.ctl = false, {}, {}, nil, nil
  use(d)
  d.game = E.load(d.version)
  d.adapter = Txn.newAdapter(d.game, d.version)
  d.pack = function(m) return d.adapter:pack(m) end
  if #Txn.readJournal(d.version) > 0 then C.resumed = C.resumed + 1 end
  Txn.resumePending(d.game, { adapter = d.adapter, manual = true })
  if conns[d.name] then cut(d.name) end
  leave(d)
end
local function newDevice(i)
  local d = { name = "P" .. i, version = E.versions[(i - 1) % #E.versions + 1], disk = E.disk(), applied = {}, live = {} }
  d.http = {
    send = function(_, _, path, _, o) if d.disk.dead then error("dead") end return { at = clock + R(4), room = o.params.room, digest = o.params.digest, fail = R(5) == 0 } end,
    poll = function(_, h) if clock < h.at then return { status = "pending" } end
      if h.fail or server.dead then return { status = "error" } end
      return { status = "ok", data = { outcome = server:outcome(h.room, h.digest) } } end,
    release = function() end }
  use(d)
  d.game = E.finish(E.newGame(d.version, d.name, true))
  for _ = 1, 3 do table.insert(E.party(d.game), E.mint(d.version)) end
  d.adapter = Txn.newAdapter(d.game, d.version)
  d.pack = function(m) return d.adapter:pack(m) end
  assert(d.adapter:write())
  note(d)
  leave(d)
  devices[i] = d
end
local function start(d)
  connect(d)
  local c = d.conn
  local link = { open = function() return c.open and not d.disk.dead end,
    send = function(m) if d.disk.dead or not c.open then return false end
      if m.type == "e3d_swap_offer" then C.offers = C.offers + 1 elseif m.type == "e3d_swap_refuse" then
        C.refused = C.refused + 1
        local x = server.deals[m.deal]; x = x and x.x and server.free[x.x]
        if x and not hackedId[E.identity(x.mon)] then C.wrong = (C.wrong or 0) + 1; E.logs[#E.logs + 1] = "honest one refused: " .. tostring(d.prep.lastRefusal) .. " " .. Json.encode(x.mon):sub(1, 200) end
      end
      if R(400) == 0 then cut(d.name); C.cut = C.cut + 1; return true end                                      -- the line breaks and this one is lost, the player doesn't know yet
      if m.type == "e3d_swap_offer" and R(25) == 0 then m.mon.level = 100; m.mon.moves = { { id = E.gen == 3 and 300 or "ROCK_THROW", pp = 5 } }; C.hacked = C.hacked + 1; hackedId[E.identity(m.mon)] = true end
      table.insert(c.up, { at = clock + R(3), text = Json.encode(m) }); return true end,
    poll = function() local out = {}; while c.down[1] and c.down[1].at <= clock and c.open do out[#out + 1] = Json.decode(table.remove(c.down, 1).text) end return out end }
  d.ctl, d.prep = Swap.controller(d.game, { version = d.version, link = link, name = d.name, adapter = Txn.newAdapter(d.game, d.version) })
end
local function pickRow(ctl, id) for i, it in ipairs(ctl:page().items) do if it.id == id and not it.disabled then ctl.cursor = i; ctl:input("a"); return true end end end
local function act(d)
  local ctl = d.ctl
  if not ctl then
    local r = R(30)
    if r == 0 then local p = E.party(d.game); if #p < 6 then table.insert(p, E.mint(d.version)) end                       -- caught something, not saved yet
    elseif r == 1 then assert(d.adapter:write())
    elseif r < 12 then start(d) end
    return
  end
  ctl:poll(1 / 2)
  if d.disk.dead then return end
  local step = ctl.step
  if step == "pick" then
    local items, live = ctl:page().items, {}
    for i, it in ipairs(items) do if not it.disabled and i < #items then live[#live + 1] = i end end
    if #live == 0 then d.ctl = nil; cut(d.name) else ctl.cursor = live[R(#live) + 1]; ctl:input("a") end
  elseif step == "offer" then ctl.cursor = 1; ctl:input("a")
  elseif step == "wait" and R(60) == 0 then ctl:input("b")
  elseif step == "done" then C.done = C.done + 1; note(d); if R(3) == 0 or not pickRow(ctl, "again") then d.ctl = nil; cut(d.name) end
  elseif step == "closed" then if ctl.closed or R(3) == 0 then d.ctl = nil; cut(d.name) end end
end

onThrow = function(id) thrown[id] = true end
onRetire = function(id) retired[id] = true end
bootServer()
for i = 1, 6 do newDevice(i) end
for step = 1, steps do
  clock = clock + (R(2000) == 0 and 40000 or 0) + 0.5
  serverTick()
  local d = devices[R(#devices) + 1]
  if d.off then d.off = d.off - 1; if d.off <= 0 then d.off = nil; boot(d) end
  else
    use(d)
    if R(120) == 0 then d.disk.crashAt = d.disk.ops + 1 + R(12) end
    if R(300) == 0 then d.disk.dead = true end                                                                          -- between two frames
    if not d.disk.dead then act(d) end
    if not d.disk.dead and Txn._resolver and Txn.step(Txn._resolver, 1) then Txn._resolver = nil end
    if not d.disk.dead and not Txn._resolver and R(20) == 0 then Txn.resumePending(d.game, { adapter = d.adapter, manual = true }) end
    leave(d)
    if d.disk.dead then C.crash = C.crash + 1; d.ctl = nil; d.off = 1 + R(R(4) == 0 and 60 or 3); if R(2) == 0 then cut(d.name) end end      -- sometimes the server notices only later
  end
  if R(400) == 0 then cut(devices[R(#devices) + 1].name); C.cut = C.cut + 1 end
  if R(150) == 0 then store.crashNext = true end
  if R(3000) == 0 then server.dead = true end
end

for id in pairs(thrown) do if not hackedId[id] then E.out("AN HONEST ONE WAS THROWN AWAY", id) end end
-- ---- everybody starts again and waits until all questions are answered
store.crashNext = nil
if server.dead then bootServer() end
for _, d in ipairs(devices) do d.disk.crashAt = nil; cut(d.name) end
for _, d in ipairs(devices) do
  boot(d); use(d)
  for _ = 1, 2000 do clock = clock + 1; server:tick(); if #Txn.readJournal(d.version) == 0 then break end; if not Txn._resolver then Txn.resumePending(d.game, { adapter = d.adapter, manual = true }) end; if Txn._resolver and Txn.step(Txn._resolver, 5) then Txn._resolver = nil end end
  if #Txn.readJournal(d.version) > 0 then E.out("journal still open", d.name) end
  leave(d)
end
local where, lost, copies = {}, 0, 0
for _, d in ipairs(devices) do E.current = d.disk; for _, m in ipairs(saved(d)) do local id = idOf(d, d.pack(m)); where[id] = (where[id] or "") .. " " .. d.name end end
for k, v in pairs(disk) do if k:sub(1, 2) == "m:" then local e = Json.decode(v); local id = E.identity(e.mon); where[id] = (where[id] or "") .. " pool"; durable[id] = durable[id] or "pool" end end
local total = 0
for id in pairs(durable) do total = total + 1; if not where[id] and not (thrown[id] and hackedId[id]) and not retired[id] then lost = lost + 1; if lost < 4 then E.out("LOST", id) end end end
for id, w in pairs(where) do if select(2, w:gsub(" ", "")) > 1 then copies = copies + 1; if copies < 4 then E.out("COPY", id, w) end end end
for _, l in ipairs(E.logs) do if not l:find("aborted") then C.late = C.late + 1; if C.late < 3 then E.out("log:", l) end end end
E.out(("gen %d seed %d%s: %d swaps finished on screen, %d offers, %d deals (%d house), %d refused (%d honest), %d hacked, %d retired | crashes app %d, server %d, cut lines %d | open trades after a restart %d | %d Pokemon: lost %d, copies %d")
  :format(E.gen, seed, broken and " BROKEN:" .. broken or "", C.done, C.offers, C.deals, C.house, C.refused, C.wrong or 0, C.hacked, (function() local n = 0; for _ in pairs(retired) do n = n + 1 end return n end)(), C.crash, C.scrash, C.cut, C.resumed, total, lost, copies))
os.exit((lost + copies) == 0 and 0 or 1)
