-- option V: does the digest of a normal trade need game data? run with nothing but the engine's plain modules
local Protocol = require("src.link.Protocol")
local mon = { species = 25, level = 5, exp = 135, personality = 7, otId = 1, otSecretId = 2, otName = "A", nickname = "PIKA", moves = { { id = 84, pp = 30, ppUps = 0 } }, ivs = { hp = 1 }, evs = { hp = 0 } }
print("canonical", pcall(Protocol.canonical, mon)); print("digest", pcall(Protocol.tradeDigest, mon, mon)); print("unpackMon3", pcall(Protocol.unpackMon3, nil, mon, { strict = true }))
local t = {}; for k in pairs(package.loaded) do if k:find("^src") then t[#t + 1] = k end end; print("loaded", table.concat(t, " "))
