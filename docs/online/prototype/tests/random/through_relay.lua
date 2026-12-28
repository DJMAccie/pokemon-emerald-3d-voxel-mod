-- the pool behind the REAL relay (a copy with 2 more lines): every byte goes through Relay:line and its limits
local E = require("env")
package.path = E.W .. "/snap/app/?.lua;" .. package.path
local Pool, Swap = require("SwapPool"), require("SwapPrep")
local Relay, Protocol2, Json = require("src.relay.Relay"), require("src.online.Protocol2"), E.Json
local clock, version = 1000, E.versions[1]
local rows, wire, most = {}, {}, 0
local relay = Relay.new({ now = function() return clock end, wallMs = function() return 1798000000000 + clock * 1000 end, random = E.random, instance = "a1b2c3d4", engineVersion = "0.4.20",
  send = function(conn, line) most = math.max(most, #line); table.insert(conn.q, line) end, drop = function() end, log = function(t) E.out("RELAY LOG " .. t) end })
relay.swap = Pool.new({ now = function() return clock end, random = E.random, instance = "a1b2c3dF", send = function(s, m) relay:tell(s, m) end,
  store = { load = function() return rows end, apply = function(ops) for _, o in ipairs(ops) do rows[o[2]] = o[1] == "put" and o[3] or nil end return true end } })
local n, done = 0, 0
for i = 1, 30 do
  local name = "P" .. (i % 6)
  E.current = E.disk()
  local g = E.finish(E.newGame(version, name, true))
  for _ = 1, 2 do table.insert(E.party(g), E.mint(version)) end
  local conn = relay:open({ ip = "10.0.0." .. i }); conn.q = {}
  local bytes = 0
  local function say(m) local t = Json.encode(m); bytes = bytes + #t; relay:line(conn, t) return true end
  say({ type = "lobby_hello", protocol = Protocol2.PROTOCOL, engineVersion = "0.4.20", name = name, profiles = { { engine = E.gen, version = version, engineVersion = "0.4.20", apiVersion = 3, fingerprint = "aa", rulesetId = "union", kind = "vanilla", rule = {} } } })
  local link = { open = function() return not conn.gone end, send = say, poll = function() local out = {}; for _, l in ipairs(conn.q) do bytes = bytes + #l; local m = Json.decode(l); if m.type:sub(1, 9) == "e3d_swap_" then out[#out + 1] = m end end conn.q = {}; return out end }
  local ctl = Swap.controller(g, { version = version, link = link, name = name })
  for _ = 1, 50 do clock = clock + 0.02; relay:tick(); ctl:poll(0.02)
    if ctl.step == "pick" then ctl.cursor = 1; ctl:input("a") elseif ctl.step == "offer" then ctl.cursor = 1; ctl:input("a") elseif ctl.step == "done" then done = done + 1; break end end
  n = n + bytes
  -- the question after a crash, on the same line
  local key; for k, v in pairs(rows) do if k:sub(1, 2) == "l:" and v.at == clock then key = k end end
  relay:line(conn, Json.encode({ type = "e3d_outcome", room = "ra1b2c3dF00000000", digest = "0123456789abcdef" }))
  assert(Json.decode(conn.q[#conn.q]).outcome == "abort")
  relay:closed(conn)
end
E.out(("gen %d through the real relay: %d of 30 swaps done, %d bytes per swap both ways, longest line %d"):format(E.gen, done, n / 30, most))
