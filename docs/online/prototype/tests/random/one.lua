-- one swap from start to end, shown page by page
local E = require("env")
local Pool, Swap = require("SwapPool"), require("SwapPrep")
E.seed(tonumber(arg[2]) or 3)
local version = E.versions[1]
local clock = 0
local store = { rows = {}, load = function() return {} end }
function store.apply(ops) for _, op in ipairs(ops) do store.rows[op[2]] = op[1] == "put" and op[3] or nil end return true end
local queues = {}
local pool = Pool.new({ now = function() return clock end, random = E.random, instance = "0badc0de", store = store,
  send = function(who, m) local t = E.Json.encode(m); if arg[3] then E.out("   server -> " .. who.id .. " " .. t) end; table.insert(queues[who.id], E.Json.decode(t)) end })
for i, name in ipairs({ "ANNA", "BEN" }) do
  E.current = E.disk()
  local g = E.finish(E.newGame(version, name, true))
  for _ = 1, 2 do table.insert(E.party(g), E.mint(version)) end
  queues[name] = {}
  local who = { id = name, ip = "10.0.0." .. i }
  local link = { open = function() return true end, poll = function() local q = queues[name]; queues[name] = {}; return q end,
    send = function(m) local t = E.Json.encode(m); if arg[3] then E.out("   " .. name .. " -> server " .. t) end; pool:message(who, E.Json.decode(t)) return true end }
  if i == 2 then Pool.FULL = 0 end                                   -- the second player gets the Pokemon of the first one for sure
  local ctl, prep = Swap.controller(g, { version = version, link = link, name = name })
  local step
  for _ = 1, 40 do
    ctl:poll(1 / 60)
    local pg = ctl:page()
    if pg.step ~= step then
      step = pg.step
      local it = {}
      for _, x in ipairs(pg.items) do it[#it + 1] = (x.disabled and "(" or "[") .. x.label .. (x.disabled and ")" or "]") end
      E.out(("%s  %-8s %s   %s"):format(name, pg.step, table.concat(pg.lines, " "), table.concat(it, " ")))
      if pg.step == "pick" then ctl.cursor = 1; ctl:input("a") elseif pg.step == "offer" then ctl.cursor = 1; ctl:input("a") elseif pg.step == "done" or pg.step == "closed" then break end
    end
  end
  local got = E.party(g)[1]
  E.out(("%s  now has: species=%s level=%s nickname=%s OT=%s/%s hp=%s  journal=%d  save file agrees: %s"):format(name, tostring(got.species), tostring(got.level), tostring(got.nickname),
    tostring(got.otName or got.ot), tostring(got.otId), tostring(got.hp), #E.Txn.readJournal(version), tostring(E.identity(ctl.adapter:pack(E.party(E.load(version))[1])) == E.identity(ctl.adapter:pack(got)))))
end
for k, v in pairs(store.rows) do E.out("   server disk: " .. k .. " = " .. E.Json.encode(v):sub(1, 230)) end
for _, l in ipairs(E.logs) do E.out("log: " .. l) end
