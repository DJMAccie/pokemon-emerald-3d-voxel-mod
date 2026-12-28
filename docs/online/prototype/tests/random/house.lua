-- 3000 Pokemon of the house: does the engine's own strict check accept every one of them?
local E = require("env")
local House, Swap = require("House"), require("SwapPrep")
local v = E.versions[1]
E.current = E.disk()
local g = E.finish(E.newGame(v, "ANNA", true))
local n, bad, kinds, why, allowed = 0, 0, {}, {}, nil
local s = Swap.new({ link = {}, adapter = E.Txn.newAdapter(g, v), version = v })
for seed = 1, 3000 do
  local rec = House.make(E.data[v], seed * 7001, 5 + seed % 96)
  local r, w, code, detail = s:check(rec, v)
  n = n + 1
  kinds[tostring(rec.species)] = (kinds[tostring(rec.species)] or 0) + 1
  if not r then bad = bad + 1; why[tostring(w) .. ":" .. tostring(code)] = true end
end
local k = {}; for a, b in pairs(kinds) do k[#k + 1] = a .. "=" .. b end
local y = {}; for a in pairs(why) do y[#y + 1] = a end
E.out(("gen %d: %d made, %d refused by the engine's check %s | %s"):format(E.gen, n, bad, table.concat(y, ","), table.concat(k, " ")))
