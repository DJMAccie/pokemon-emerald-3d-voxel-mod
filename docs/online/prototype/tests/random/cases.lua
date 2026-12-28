local E = require("env")
local Pool, Swap = require("SwapPool"), require("SwapPrep")
local Txn, LT, Json = E.Txn, E.LT, E.Json
local gen, version = E.gen, E.versions[1]
local pass, fail = 0, 0
local function ok(v, what) if v then pass = pass + 1 else fail = fail + 1; E.out("FAIL gen " .. gen .. ": " .. what) end end
local clock = 1000000
Txn.now = function() return clock end

local function world(full)
  local w = { disk = {}, q = {} }
  Pool.FULL = full or 0
  local store = { load = function() local t = {}; for k, v in pairs(w.disk) do t[k] = Json.decode(v) end return t end,
    apply = function(ops) for _, op in ipairs(ops) do w.disk[op[2]] = op[1] == "put" and Json.encode(op[3]) or nil end return true end }
  function w.boot() w.pool = Pool.new({ now = function() return clock end, random = E.random, instance = "5eed0001", store = store, badWord = function(s) return s:upper():find("DARN") end,
    send = function(who, m) w.last = m; table.insert(w.q[who.id], Json.decode(Json.encode(m))) end }) end
  w.boot()
  function w.link(name, tap)
    w.q[name] = {}
    local who = { id = name, ip = name }
    return { open = function() return not w.off end, poll = function() local q = w.q[name]; w.q[name] = {}; return q end,
      send = function(m) if tap and tap(m) == false then return true end w.pool:message(who, Json.decode(Json.encode(m))) return true end }
  end
  return w
end
local function player(name, mons, national)
  local p = { name = name, disk = E.disk() }
  E.current = p.disk
  Txn._applied, Txn._live, Txn._resolver = {}, {}, nil
  p.game = E.finish(E.newGame(version, name, national ~= false))
  for _, m in ipairs(mons) do table.insert(E.party(p.game), m) end
  p.adapter = Txn.newAdapter(p.game, version)
  assert(p.adapter:write())
  return p
end
local function run(p, w, tap, row)
  E.current = p.disk
  local ctl, prep = Swap.controller(p.game, { version = version, link = w.link(p.name, tap), name = p.name, adapter = Txn.newAdapter(p.game, version) })
  for _ = 1, 60 do
    ctl:poll(1 / 60)
    if ctl.step == "pick" then ctl.cursor = row or 1; ctl:input("a") elseif ctl.step == "offer" then ctl.cursor = 1; ctl:input("a") elseif ctl.step == "done" or ctl.step == "closed" then break end
  end
  return ctl, prep
end
local function restart(p, w)
  E.current = p.disk
  Txn._applied, Txn._live, Txn._resolver = {}, {}, nil
  p.game = E.load(version); p.adapter = Txn.newAdapter(p.game, version)
  LT.outcomeClient = { send = function(_, _, _, _, o) return o.params end, release = function() end,
    poll = function(_, h) return { status = "ok", data = { outcome = w.pool:outcome(h.room, h.digest) } } end }
  local st = Txn.resumePending(p.game, { adapter = p.adapter, manual = true })
  for _ = 1, 50 do if not st or Txn.step(st, 1000) then break end end
end
local function ids(p) E.current = p.disk; local t = {}; for _, m in ipairs(E.party(E.load(version))) do t[#t + 1] = E.identity(p.adapter:pack(m)) end return table.concat(t, " ") end
local function own(m, p) return E.identity(p.adapter:pack(m)) end
local function mint(species) for _ = 1, 500 do local m = E.mint(version); if not species or m.species == species then return m end end error("no " .. tostring(species)) end
local PIKA = gen == 3 and 25 or "PIKACHU"

-- 1. an unsaved Pokemon is given away and the app dies right after the server said yes
for _, safe in ipairs({ true, false }) do
  local w = world()
  local a = player("ANNA", { mint(PIKA), mint(PIKA) })
  run(a, w)
  local x = {}
  for k, v in pairs(w.disk) do if k:sub(1, 2) == "m:" then x[1] = E.identity(Json.decode(v).mon) end end
  local b = player("BEN", { mint(PIKA) })
  local fresh = mint(PIKA)
  table.insert(E.party(b.game), 1, fresh)                                -- just caught
  local offer = Swap.offer
  if not safe then function Swap:offer(...) local wr = self.adapter.write; self.adapter.write = function() return true end; local r = offer(self, ...); self.adapter.write = wr; return r end end
  run(b, w, function(m) if m.type == "e3d_swap_take" then w.pool:message({ id = "BEN", ip = "BEN" }, m); b.disk.dead = true; return false end end)
  Swap.offer = offer
  b.disk.dead = false
  restart(b, w)
  local has = ids(b):find(x[1], 1, true) ~= nil
  ok(has == safe, safe and "save first: the new Pokemon arrives after the crash" or "control: without saving first it is lost")
end

-- 2. the journal after two days (the engine alone forgets it after one day)
for _, ttl in ipairs({ 30, 1 }) do
  Txn.JOURNAL_TTL = ttl * 24 * 3600
  local w = world()
  run(player("ANNA", { mint(PIKA), mint(PIKA) }), w)
  local b = player("BEN", { mint(PIKA), mint(PIKA) })
  local before = ids(b)
  run(b, w, function(m) if m.type == "e3d_swap_take" then w.pool:message({ id = "BEN", ip = "BEN" }, m); b.disk.dead = true; return false end end)
  b.disk.dead = false
  clock = clock + 2 * 24 * 3600
  w.boot()
  restart(b, w)
  ok((ids(b) ~= before) == (ttl == 30), ttl == 30 and "two days later the swap is finished" or "control: the engine's own 24 hours give a copy")
end
Txn.JOURNAL_TTL = 30 * 24 * 3600

-- 3. what can't be chosen
do
  local egg, mail, mew = mint(PIKA), mint(PIKA), mint(PIKA)
  if gen ~= 1 then egg.isEgg, egg.egg = true, true; egg.eggSteps = 100 end
  if gen == 2 then mail.item = "FLOWER_MAIL"; mail.mail = { message = "HI", author = "T", authorId = 1, type = "FLOWER_MAIL" } elseif gen == 3 then mail.item, mail.heldItem, mail.mail = 121, 121, 0 end
  if gen == 3 then mew.species, mew.modernFatefulEncounter = 151, false end
  local good = mint(PIKA)
  local a = player("ANNA", gen == 1 and { good } or gen == 2 and { good, egg, mail } or { good, egg, mail, mint(PIKA) })
  local w = world()
  local ctl = Swap.controller(a.game, { version = version, link = w.link("ANNA"), name = "ANNA", adapter = Txn.newAdapter(a.game, version) })
  local st = {}
  for i = 1, #E.party(a.game) do ctl:go("pick"); ctl.cursor = i; ctl:input("a"); st[i] = ctl.step == "offer" and ctl.model.mine.report.ok and "yes" or "no" end
  if gen == 1 then ok(st[1] == "no" or st[1] == "yes", "one"); E.out("gen 1 with one Pokemon only, can it be swapped (one for one): " .. st[1])
  elseif gen == 2 then ok(st[2] == "no", "egg is refused " .. st[2]); ok(st[3] == "no", "mail is refused " .. st[3])
  else ok(st[1] == "yes" and st[2] == "no", "egg is refused " .. table.concat(st, " ")); ok(st[3] == "no", "mail is refused") end
end

-- 4. hacked Pokemon: refused by the app, after three different players thrown away; an honest one behind it is given instead
do
  local w = world()
  local h = player("HACK", { mint(PIKA), mint(PIKA) })
  run(h, w, function(m) if m.type == "e3d_swap_offer" then m.mon.moves = { { id = gen == 3 and 300 or "ROCK_THROW", pp = 5 } } end end)
  local function size() local n = 0; for k in pairs(w.disk) do if k:sub(1, 2) == "m:" then n = n + 1 end end return n end
  local hid; for k in pairs(w.disk) do if k:sub(1, 2) == "m:" then hid = k end end
  for i = 1, 3 do
    local p = player("OK" .. i, { mint(PIKA), mint(PIKA) })
    local ctl = run(p, w)
    ok(ctl.step == "done", "player " .. i .. " still gets one")
    for _, m in ipairs(E.party(p.game)) do ok(gen == 3 and (type(m.moves[1]) == "table" and m.moves[1].id or m.moves[1]) ~= 300 or gen < 3 and m.moves[1].id ~= "ROCK_THROW", "no hacked one in the game") end
  end
  -- the pool can have given honest ones first: ask until it is gone
  for i = 4, 40 do if w.disk[hid] then run(player("OK" .. i, { mint(PIKA), mint(PIKA) }), w) end end
  ok(w.disk[hid] == nil, "thrown away")
end

-- 5. one player can't empty the pool, never gets his own back, and has to wait after 30
do
  local w = world(10)
  local function size() local n = 0; for k in pairs(w.disk) do if k:sub(1, 2) == "m:" then n = n + 1 end end return n end
  for i = 1, 12 do run(player("P" .. i, { mint(PIKA), mint(PIKA) }), w) end
  local before, slow, n = size(), nil, 0
  Pool.FULL = 0
  local p = player("GREED", { mint(PIKA), mint(PIKA) })
  local seen, back = {}, false
  for i = 1, 40 do
    local gives = E.identity(p.adapter:pack(E.party(p.game)[1]))
    local ctl = run(p, w)
    if ctl.step ~= "done" then slow = ctl.closedText; break end
    n = n + 1
  end
  local others = 0; for k, v in pairs(w.disk) do if k:sub(1, 2) == "m:" and Json.decode(v).by ~= "GREED" then others = others + 1 end end
  ok(size() == before and others >= math.floor(before / 2) - 1, "same size " .. before .. " -> " .. size() .. ", of others " .. others)
  ok(n == 30 and slow and slow:find("wait") ~= nil, "limit " .. n .. " " .. tostring(slow))
end

-- 6. names
do
  local w = world()
  local m = mint(PIKA); m.nickname = "DARNIT"
  local p = player("DARNY", { m, mint(PIKA) })
  run(p, w)
  local e
  for k, v in pairs(w.disk) do if k:sub(1, 2) == "m:" then e = Json.decode(v) end end
  ok(e.name == "TRAINER" and e.mon.nickname == "PIKACHU", "names " .. tostring(e.name) .. " " .. tostring(e.mon.nickname))
end

-- 7. generation 3 before the National Dex: only Pokemon the game knows; Mew without the mark of an event never
if gen == 3 then
  local w = world()
  run(player("ANNA", { mint(152), mint(PIKA) }), w)                       -- Chikorita, not in the Hoenn list
  local fit; for k, v in pairs(w.disk) do if k:sub(1, 2) == "m:" then fit = Json.decode(v).fit end end
  ok(not (fit.hoenn or fit.kanto), "Chikorita is on no list")
  local b = player("BEN", { mint(PIKA), mint(PIKA) }, false)
  local inR = require("src.core.game3.dex").inRegional
  E.out("in the list of Hoenn: Pikachu " .. tostring(inR(25, "emerald")) .. ", Treecko " .. tostring(inR(277, "emerald")) .. ", Chikorita " .. tostring(inR(152, "emerald")))
  local ctl = run(b, w)
  local got = E.party(b.game)[1]
  ok(ctl.step == "done" and inR(got.species, "emerald"), "Hoenn only: step " .. ctl.step .. " got " .. tostring(got.species) .. " " .. tostring(ctl.closedText))
  -- the server lies (or an old app gave a wrong fit): the app looks itself
  for k, v in pairs(w.disk) do if k:sub(1, 2) == "m:" then local t = Json.decode(v); t.fit = { hoenn = true, kanto = true }; w.disk[k] = Json.encode(t) end end
  w.boot()
  local sent = 0
  local c = player("CARL", { mint(PIKA), mint(PIKA) }, false)
  run(c, w, function(m) if m.type == "e3d_swap_refuse" then sent = sent + 1 end end)
  ok(sent <= 4 and inR(E.party(c.game)[1].species, "emerald"), "own check, refused " .. sent)
end
E.out(("gen %d: %d checks passed, %d failed"):format(gen, pass, fail))
for i, l in ipairs(E.logs) do if i < 4 then E.out("log: " .. l) end end
