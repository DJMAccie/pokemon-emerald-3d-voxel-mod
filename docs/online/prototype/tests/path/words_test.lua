local P = arg[0]:match("^(.*)/test/")
local Words = dofile(P .. "/lib/world/Words.lua")
local f = io.open(P .. "/lib/world/words.txt") Words.load(f:read("*a")) f:close()
local wrong, n = 0, 0
local function good(name) n = n + 1 if Words.bad(name, true) then wrong = wrong + 1 io.write(name, " ") end end
for _, l in ipairs({ "en", "de", "fr" }) do local g = io.open(P .. "/dl/x_pokemon-3.3.1/package/data/" .. l .. ".json") local i = 0 for name in g:read("*a"):gmatch('"([^"]+)"') do i = i + 1 if i <= 386 then good(name) good(name:upper()) end end g:close() end
print("\nPokemon names wrongly blocked: " .. wrong .. " of " .. n)
wrong, n = 0, 0
for _, file in ipairs({ ... }) do local g = io.open(file) for name in g:read("*a"):gmatch("[^\r\n]+") do good(name) end g:close() end
print("\nfirst names wrongly blocked: " .. wrong .. " of " .. n)
wrong = 0
for _, w in ipairs({ "RED", "ASH#482", "JACK", "GOLD", "MAY", "BRENDAN", "RED#123", "Dickens", "Scunthorpe", "Nosepass", "ASSANTE", "PIKA", "BOY", "LEO", "Sven 2011", "MIKE88", "KATIE!" }) do good(w) end
print("\nordinary names wrongly blocked: " .. wrong)
local missed = 0
for _, w in ipairs({ "FUCK", "fuuuck", "F.U.C.K", "FVCK", "Sh1t", "5H1T", "a$$hole", "KUT", "KANKER", "HOER", "Hitler", "N4ZI", "call0612345678", "0612345678", "nigg3r", "PUTA", "ARSCHLOCH", "MERDE", "snapchat me", "PÊNIS" }) do if not Words.bad(w, true) then missed = missed + 1 io.write(w, " ") end end
print("\nbad ones that pass: " .. missed .. " of 20")
local t = os.clock() for i = 1, 2000 do Words.bad("PIKACHU" .. i, true) end print(("%.0f us for one name"):format((os.clock() - t) / 2000 * 1e6))
