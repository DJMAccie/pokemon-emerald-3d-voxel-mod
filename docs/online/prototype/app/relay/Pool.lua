-- The random swap: a pool of Pokemon from other players that works like a virtual partner. Give one, get one, also when nobody is online. GPL-3.0
-- Pure state machine, plain Lua 5.1, no love, no io, no bit, NO GAME DATA: a Pokemon is an opaque record here, only its shape is checked.
-- Only one step is written to disk: take(). It moves both Pokemon and writes the outcome in ONE store.apply call. Everything before it lives in memory;
-- when the memory is lost the deal never happened, and because a deal number is never used twice "I do not know this deal" means "it did not happen".
local Pool = {}
Pool.__index = Pool

Pool.HOLD = 60               -- seconds a deal stays open
Pool.FULL = 200               -- below this many Pokemon the house sometimes gives one, so that the pool fills by itself
Pool.OWN = 3                 -- when more than half of the pool (and at least so many) is his, a player gets one of the house and his new one replaces his oldest
Pool.TRIES = 4               -- deals per offer: the app says no when its game can't take the Pokemon
Pool.BAD = 3                 -- so many different players could not read it: throw it away
Pool.KEEP = 90 * 24 * 3600   -- outcome rows; must be much longer than the journal of the app (30 days)
Pool.PER_HOUR = 30           -- swaps per player and hour
Pool.PER_HOUR_IP = 120

local FIELDS = {
  [1] = { species = "s", level = "n", exp = "n", hp = "n", nickname = "s", ot = "s", otId = "n", catchRate = "n", dvs = "t", statExp = "t", moves = "m" },
  [2] = { species = "s", level = "n", experience = "n", hp = "n", nickname = "s", ot = "s", otId = "n", item = "s", happiness = "n", pokerus = "n",
    caughtLevel = "n", caughtTime = "n", caughtLocation = "n", caughtByGender = "n", dvs = "t", statExp = "t", moves = "m" },
  [3] = { species = "n", level = "n", exp = "n", hp = "n", nickname = "s", otName = "s", otId = "n", otSecretId = "n", otGender = "n", personality = "n",
    nature = "n", ability = "n", abilityNum = "n", language = "n", gender = "s", item = "n", friendship = "n", pokerus = "n", metLocation = "n",
    metLevel = "n", metGame = "n", pokeball = "n", ribbons = "n", markings = "n", modernFatefulEncounter = "b", fatefulEncounter = "b",
    ivs = "t", evs = "t", contest = "t", moves = "m" },
}
Pool.FIELDS = FIELDS

local function num(v) return type(v) == "number" and v == v and v >= 0 and v <= 4294967295 and v == math.floor(v) end
local function str(v) return type(v) == "string" and #v <= 40 and not v:find("%c") end

-- a copy with known fields only; nil when it can't be a Pokemon
function Pool.clean(gen, rec)
  local want = FIELDS[gen]
  if not want or type(rec) ~= "table" or rec.isEgg == true or rec.isBadEgg == true or type(rec.mail) == "table" then return nil end
  local out = {}
  for k, kind in pairs(want) do
    local v = rec[k]
    if v ~= nil then
      if kind == "n" then
        if not num(v) then return nil end
        out[k] = v
      elseif kind == "s" then
        if not str(v) then return nil end
        out[k] = v
      elseif kind == "b" then
        out[k] = v == true
      elseif kind == "t" then
        if type(v) ~= "table" then return nil end
        local t = {}
        for name, n in pairs(v) do
          if type(name) ~= "string" or #name > 16 or not num(n) then return nil end
          t[name] = n
        end
        out[k] = t
      else
        if type(v) ~= "table" or #v < 1 or #v > 4 then return nil end
        local list = {}
        for i = 1, #v do
          local m = v[i]
          if type(m) ~= "table" or not (gen == 3 and num(m.id) or gen < 3 and str(m.id)) then return nil end
          if m.pp ~= nil and not num(m.pp) or m.ppUps ~= nil and not num(m.ppUps) then return nil end
          list[i] = { id = m.id, pp = m.pp, ppUps = m.ppUps }
        end
        out[k] = list
      end
    end
  end
  if out.species == nil or out.level == nil or out.moves == nil or out.otId == nil then return nil end
  return out
end

-- store = { load = function() -> { [key] = row }, apply = function(ops) -> true }; ops = { { "put", key, row } | { "del", key } }, all or nothing
function Pool.new(o)
  local self = setmetatable({ now = o.now, random = o.random, instance = o.instance, store = o.store, send = o.send, word = o.badWord, set = setmetatable(o.set or {}, { __index = Pool }),
    free = {}, last = tonumber((o.last or ""):sub(-8), 16) or 0, deals = {}, held = {}, byWho = {}, used = {} }, Pool)
  for key, row in pairs(o.store.load() or {}) do self.free[key:sub(3)] = row end
  return self
end

function Pool:id()                                        -- tenths of a second since 2026, also after a restart: no number is used twice
  self.last = math.max(self.last + 1, math.floor((self.now() - 1767225600) * 10))
  return ("r%s%08x"):format(self.instance, self.last)
end

function Pool:count(gen)
  local n = 0
  for id, e in pairs(self.free) do if e.gen == gen and not self.held[id] then n = n + 1 end end
  return n
end

local function sorry(self, who, d, why) self.send(who, { type = "e3d_swap_no", n = d and d.n, deal = d and d.id, why = why }) end

function Pool:drop(d)
  if d.x then self.held[d.x] = nil end
  if d.id then self.deals[d.id] = nil end
  if self.byWho[d.who.id] == d then self.byWho[d.who.id] = nil end
end

-- limit: which Pokemon the game of this player can take: nil = all, or a name of a list ("kanto", "hoenn"); the giver's app says in fit which lists it is on
local function fits(e, d)
  return e.gen == d.gen and e.by ~= d.who.id and not d.no[e.id] and (d.limit == nil or type(e.fit) == "table" and e.fit[d.limit] == true)
end

function Pool:own(d)                                      -- the oldest one of this player when he has as many as he may have
  local n, size, old = 0, 0, nil
  for id, e in pairs(self.free) do
    if e.gen == d.gen then size = size + 1 end
    if e.gen == d.gen and e.by == d.who.id then
      n = n + 1
      if not self.held[id] and (not old or e.at < self.free[old].at or e.at == self.free[old].at and id < old) then old = id end
    end
  end
  return n >= self.set.OWN and n * 2 > size and old or nil
end

function Pool:propose(d)
  if d.tries >= Pool.TRIES then self:drop(d); return sorry(self, d.who, d, "none") end
  d.tries = d.tries + 1
  if d.x then self.held[d.x] = nil end
  if d.id then self.deals[d.id] = nil end
  d.id, d.x, d.house, d.till = self:id(), nil, nil, self.now() + Pool.HOLD
  local list, size = {}, 0
  for id, e in pairs(self.free) do
    if e.gen == d.gen then size = size + 1 end
    if not self.held[id] and fits(e, d) then list[#list + 1] = id end
  end
  table.sort(list)
  if self:own(d) then list = {} end
  self.deals[d.id], self.byWho[d.who.id] = d, d
  if #list == 0 or size < self.set.FULL and self.random(#list + 1) == 0 then      -- one real one to choose from: half of the time; ten: one in eleven is of the house, so the pool grows
    d.house = self.random(2147483646) + 1
    return self.send(d.who, { type = "e3d_swap_deal", n = d.n, deal = d.id, house = d.house })
  end
  d.x = list[self.random(#list) + 1]
  self.held[d.x] = d.id
  local e = self.free[d.x]
  self.send(d.who, { type = "e3d_swap_deal", n = d.n, deal = d.id, name = e.name, version = e.version, mon = e.mon })
end

local function hour(self, key, most)
  local t, list = self.now(), {}
  for _, at in ipairs(self.used[key] or {}) do if t - at < 3600 then list[#list + 1] = at end end
  self.used[key] = list
  return #list < most
end

function Pool:offer(who, m)
  local old = self.byWho[who.id]
  if old then self:drop(old) end
  local d = { n = m.n, who = who, gen = m.gen, version = m.version, name = m.name, tries = 0, no = {} }
  local info = FIELDS[m.gen] and str(m.version) and str(m.name)
  d.mon = info and Pool.clean(m.gen, m.mon) or nil
  if not d.mon then return sorry(self, who, d, "bad") end
  if not hour(self, "p" .. who.id, self.set.PER_HOUR) or who.ip and not hour(self, "i" .. who.ip, self.set.PER_HOUR_IP) then return sorry(self, who, d, "slow") end
  if m.limit ~= nil then d.limit = str(m.limit) and m.limit or "?" end
  d.fit = {}
  for k, v in pairs(type(m.fit) == "table" and m.fit or {}) do if (k == "kanto" or k == "hoenn") and v == true then d.fit[k] = true end end
  -- names of strangers: the nickname becomes the plain name of the species, a bad trainer name becomes TRAINER
  if self.word then
    d.mon.nickname = d.mon.nickname and str(m.plain) and m.plain or nil            -- nobody gets the nickname of a stranger
    local ot = m.gen == 3 and "otName" or "ot"
    if d.mon[ot] and self.word(d.mon[ot]) then d.mon[ot] = "TRAINER" end
    if self.word(d.name) then d.name = "TRAINER" end
  end
  self:propose(d)
end

function Pool:refuse(who, m)
  local d = self.deals[m.deal]
  if not d or d.who.id ~= who.id then return end
  local e = d.x and self.free[d.x]
  if e then
    d.no[d.x] = true
    if m.why == "bad" then
      e.bad = e.bad or {}
      local key, n = tostring(who.ip or who.id), 0
      e.bad[key] = true
      for _ in pairs(e.bad) do n = n + 1 end
      if n >= Pool.BAD and self.store.apply({ { "del", "m:" .. d.x } }) then self.free[d.x] = nil end
    end
  end
  self:propose(d)
end

function Pool:take(who, m)
  if type(m.deal) ~= "string" or m.deal:sub(1, 9) ~= "r" .. self.instance or #m.deal ~= 17 then return end
  local row = self.store.find("l:" .. m.deal)
  if row then                                            -- asked again after a cut line
    if row.digest == m.digest then self.send(who, { type = "e3d_swap_done", deal = m.deal, digest = m.digest }) end
    return
  end
  local d = self.deals[m.deal]
  if not d or d.who.id ~= who.id or type(m.digest) ~= "string" or #m.digest > 64 then
    return self.send(who, { type = "e3d_swap_no", deal = m.deal, why = "gone" })
  end
  local id = d.id:sub(2)
  local entry = { id = id, gen = d.gen, version = d.version, name = d.name, by = who.id, fit = d.fit, mon = d.mon, at = self.now() }
  local done = { digest = m.digest, at = self.now() }
  local ops = { { "put", "m:" .. id, entry }, { "put", "l:" .. d.id, done } }
  local x = d.x or self:own(d)
  if x then ops[3] = { "del", "m:" .. x } end
  if self.store.apply(ops) ~= true then                  -- nothing was written
    self:drop(d)
    return self.send(who, { type = "e3d_swap_no", deal = m.deal, why = "gone" })
  end
  if x then self.free[x] = nil end
  self.free[id] = entry
  self:drop(d)
  for _, key in ipairs({ "p" .. who.id, who.ip and "i" .. who.ip }) do self.used[key] = self.used[key] or {}; table.insert(self.used[key], self.now()) end
  self.send(who, { type = "e3d_swap_done", deal = d.id, digest = m.digest })
end

-- the same question as for a live trade (e3d_outcome)
function Pool:outcome(room, digest)
  if type(room) ~= "string" or room:sub(2, 9) ~= self.instance then return "unknown" end
  local row = self.store.find("l:" .. room)
  if row then return row.digest == digest and "commit" or "abort" end           -- one number, one swap: another digest was written, so his was not
  return self.deals[room] and "open" or "abort"
end

function Pool:stop(who) self:closed(who) end

function Pool:asked(who, m)
  local room, digest = tostring(m.room):lower(), tostring(m.digest):lower()
  if room:match("^r%x+$") and #room == 17 and #digest <= 64 then self.send(who, { type = "e3d_outcome", room = room, digest = digest, outcome = self:outcome(room, digest) }) end
end

local KIND = { e3d_swap_stop = Pool.stop, e3d_swap_offer = Pool.offer, e3d_swap_refuse = Pool.refuse, e3d_swap_take = Pool.take }
function Pool:message(who, m)
  local fn = KIND[m.type]
  if m.type == "e3d_outcome" and tostring(m.room):lower():sub(2, 9) == self.instance then fn = Pool.asked end
  if fn then fn(self, who, m) end
  return fn ~= nil
end

function Pool:closed(who)
  local d = self.byWho[who.id]
  if d then self:drop(d) end
end

function Pool:tick()
  local t = self.now()
  for _, d in pairs(self.deals) do if t > d.till then self:drop(d); sorry(self, d.who, d, "late"); return end end
end

return Pool
