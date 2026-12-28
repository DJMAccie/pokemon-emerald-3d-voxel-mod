-- AUTO in the direct corner: the relay's choice against the rule of the engine, for every pair of the five games of generation 3
local W = require("relay_world")
local Family = require("src.core.game3.link.family")
-- app/assemble.sh:68 changes the engine: Emerald, Ruby and Sapphire trade at once
for i = 1, 20 do local n, v = debug.getupvalue(Family.tradeAcrossVersionTooSoon, i); if n == "HOME_VERSIONS" then v.rse[Family.VERSION.RUBY], v.rse[Family.VERSION.SAPPHIRE] = true, true end end
local V = { "emerald", "firered", "leafgreen", "ruby", "sapphire" }
W.start()
local function P(v) return W.profile(v) end
local function A(v, name, nat) local a = W.avatar(v, name); a.canLinkNationally = nat and v ~= "ruby" and v ~= "sapphire"; return a end
local bad, both, no, late = 0, 0, 0, 0
for i, a in ipairs(V) do for j = i, #V do for n = 0, 3 do
  local b = V[j]
  local na, nb = n % 2 == 1, n >= 2
  local x, y = W.player("AAA", P(a)), W.player("BBB", P(b))
  x.queueDirect({ activity = "trade", ruleset = "g3_link", profile = P(a), avatar = A(a, "AAA", na), auto = true }) W.run()
  y.queueDirect({ activity = "trade", ruleset = "g3_link", profile = P(b), avatar = A(b, "BBB", nb), auto = true }) W.run()
  local paired = x.room() ~= nil and y.room() ~= nil
  -- what the two games do with it (specialSaveWarpFlags: the Champion bit comes with the same event as "can link nationally")
  local function agrees(me, my, other, his)
    return Family.tradeAcrossVersionTooSoon(Family.of(me), { trading = true, partnerVersion = Family.cartVersion(other), specialSaveWarpFlags = my and 0x80 or 0, partnerCanLinkNationally = his and other ~= "ruby" and other ~= "sapphire" }) == Family.UR_TRADE.READY
  end
  local want = agrees(a, na, b, nb) and agrees(b, nb, a, na)
  if paired then both = both + 1 else no = no + 1 end
  if paired ~= want then bad = bad + 1; print("DIFFERENT", a, na, b, nb, "relay", paired, "games", want) end
  for _, c in ipairs({ x, y }) do if c.room() then c.leaveRoom() end c.leaveDirect() end W.run()
  W.start() W.clients = {}
end end end
print(("pairs tried %d: put together %d, kept apart %d, relay and games disagree %d"):format(both + no, both, no, bad))
W.start() W.clients = {}
-- somebody who fits nobody must not block the others
local e, f, g = W.player("EEE", P("emerald")), W.player("FFF", P("firered")), W.player("GGG", P("leafgreen"))
e.queueDirect({ activity = "trade", ruleset = "g3_link", profile = P("emerald"), avatar = A("emerald", "EEE", false), auto = true }) W.run()
f.queueDirect({ activity = "trade", ruleset = "g3_link", profile = P("firered"), avatar = A("firered", "FFF", false), auto = true }) W.run()
g.queueDirect({ activity = "trade", ruleset = "g3_link", profile = P("leafgreen"), avatar = A("leafgreen", "GGG", false), auto = true }) W.run()
print("Emerald waits, FireRed + LeafGreen together: ", e.direct().queued, f.room() and g.room() and f.room().room == g.room().room)
W.run(600)
print("Emerald alone after 10 more minutes: still waiting =", e.direct().queued, "state", e.state())
