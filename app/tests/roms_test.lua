-- From the project root, luajit app/tests/roms_test.lua. All eleven games: which file is it, the queue, the kept copies, the cleaning. No ROM is needed.
local T = dofile("app/tests/launcher_stand_in.lua")
T.files = {}
T.start()
local GameVersion, Roms, Pages = require("src.core.GameVersion"), require("src.launcher.Roms"), require("src.launcher.Pages")
local MB = 1024 * 1024
local function sha(version) return GameVersion.revisions(version)[1].sha1 end

-- which file is it
local TITLES = { red = "POKEMON RED", blue = "POKEMON BLUE", yellow = "POKEMON YELLOW", gold = "POKEMON_GLDAAUE", silver = "POKEMON_SLVAAXE", crystal = "PM_CRYSTAL" }
local CODES = { firered = "BPRE", leafgreen = "BPGE", ruby = "AXVE", sapphire = "AXPE", emerald = "BPEE" }
local rom, n = {}, 0
for _, version in ipairs(GameVersion.ORDER) do
  local size = GameVersion.info(version).romSize
  rom[version] = TITLES[version] and T.gb(TITLES[version], sha(version), size) or T.gba(CODES[version], sha(version))
  assert(#rom[version] == size and Roms.isSize(size), version)
  local kind, says = Roms.header(rom[version]:sub(1, 512), size)
  assert(kind == "game" and says == version, version)
  for _, revision in ipairs(GameVersion.revisions(version)) do assert(Roms.identify(rom[version], revision.sha1) == version) end
  local none, row, text = Roms.identify(rom[version], "00")
  assert(none == nil and row == version and #text <= 38, version)            -- 38 signs fit beside the key
  assert(#Roms.short(version) <= 9); n = n + 1
end
assert(n == 11 and #Pages.GAMES == 11 and Pages.GAMES[1] == "emerald")
local function why(data) return select(3, Roms.identify(data, "00")) end
assert(why(T.gba("BPEP")) == "This is not the USA/Europe version." and why(T.gba("BPEE")) == "This Emerald ROM was changed.")
assert(why(T.gba("AGBE")) == "This is another game." and why(T.gb("TETRIS")) == "This is another game.")
assert(Roms.header(("\0"):rep(28) .. "\194\51\159\61" .. ("\0"):rep(480), 1459 * MB) == "colosseum" and Roms.header("CISO" .. ("\0"):rep(508), 900 * MB) == "colosseum")
assert(Roms.header("\128\55\18\64" .. ("\0"):rep(508), 64 * MB) == "stadium" and Roms.header(("\0"):rep(512), 5000) == nil and Roms.header("x", 1) == nil)
assert(Roms.isName("a/Red.GB") and Roms.isName("x.gbc") and Roms.isName("x.gba") and Roms.isName("x.z64") and not Roms.isName("x.txt") and not Roms.isName("gb"))

-- an empty launcher: nothing is ready and the first key is for Emerald
local I = T.start()
assert(not I.ready and not I:playable() and #I.screen.boxes == 5 and I.page == "home" and T.log[1] == "install" and #T.log == 1)       -- no network action
T.press("play"); T.key("return"); assert(not T.booted)

-- three games in one drop: they are kept, wait for each other and the page shows them
T.drop(rom.red); T.drop(rom.firered); T.drop(rom.emerald); T.drop(rom.red)
assert(I.page == "games" and #I.queue == 3 and I.queue[1].version == "emerald" and T.files["roms/red.gb"] == rom.red and T.files["roms/firered.gba"] == rom.firered)
table.insert(I.queue, table.remove(I.queue, 1))                              -- Emerald goes first; here it has to be the last
T.update(4); assert(#T.jobs == 1 and T.jobs[1].version == "red" and T.jobs[1].prefix == "red/" and T.jobs[1].data == rom.red and #I.queue == 2)
T.drop(rom.red); assert(#I.queue == 2)                                        -- it is busy with that one
T.channels.e3d_progress:push({ progress = 1, total = 4 }); T.update(); assert(I.progress == .25)
T.update(9); assert(#T.jobs == 1)                                             -- one at a time
T.finish(); T.update(4)
assert(I.have.red and not I.ready and I:playable() == "red" and #T.jobs == 2 and T.jobs[2].version == "firered")
-- a game that is ready waits for the one that is being unpacked, and then the queue waits for the next start of the app
T.press("red"); assert(not T.booted and I.starts == "red"); T.press("red"); assert(not I.starts); T.press("red")
T.finish(); assert(T.booted == "red" and #T.jobs == 2 and T.files["emerald-3d.game"] == "red" and T.log[#T.log] == "game red")

-- the next start: the kept copy of Emerald is unpacked, Play is for the game of last time
I = T.start()
assert(#I.queue == 1 and I.queue[1].again and I:playable() == "red")
T.update(4); assert(T.jobs[1].version == "emerald" and T.jobs[1].data == rom.emerald); T.finish()
assert(I.ready and I:playable() == "red"); T.press("play"); assert(T.booted == "red")
I = T.start(); assert(#I.queue == 0 and I.ready); T.press("games"); T.press("emerald"); assert(T.booted == "emerald" and T.files["emerald-3d.game"] == "emerald")

-- cleaning: only the generated files of that one game
for name in pairs({ ["ruby/data/generated/old.lua"] = 1, ["ruby/data/generated/gba/deep/old.json"] = 1, ["ruby/assets/generated/a.png"] = 1, ["ruby/rom-cache.complete"] = 1,
  ["ruby/keep.txt"] = 1, ["sapphire/data/generated/a.lua"] = 1, ["saves/ruby/slot1.lua"] = 1, ["data/generated/x.lua"] = 1 }) do T.files[name] = "x" end
T.files["ruby/rom-cache.complete"] = nil
I = T.start(); T.drop(rom.ruby); T.update(4)
assert(not T.files["ruby/data/generated/old.lua"] and not T.files["ruby/data/generated/gba/deep/old.json"] and not T.files["ruby/assets/generated/a.png"])
assert(T.files["ruby/keep.txt"] and T.files["sapphire/data/generated/a.lua"] and T.files["saves/ruby/slot1.lua"] and T.files["data/generated/x.lua"] and T.files["roms/ruby.gba"])

-- it goes wrong: a text in the right row, and the player can try again
T.finish("no room"); assert(I.wrong.ruby == "Unpacking failed. Try again." and not I.have.ruby and not next(I.jobs))
T.broken = true; T.drop(rom.ruby); assert(not I.wrong.ruby); T.update(4); T.finish(); assert(I.wrong.ruby and not I.have.ruby); T.broken = nil
T.drop(rom.ruby); T.update(4); T.finish(); assert(I.have.ruby and not I.wrong.ruby)
T.drop(T.gba("AGBE")); assert(I.wrong.rom == "This is another game.")
I.taken = nil; T.drop(T.gb("PM_CRYSTAL", "00", 2 * MB)); assert(I.wrong.crystal and not I.wrong.rom)
I.taken = nil; T.drop("short"); assert(I.wrong.rom == "This file could not be read.")
I.taken = nil; T.drop(("\7"):rep(MB)); assert(I.wrong.rom == "This is a different file.")
-- a copy that was damaged on the disk
T.files["roms/gold.gbc"] = rom.gold:sub(1, 300) .. "broken"; I = T.start(); T.update(5); assert(not T.files["roms/gold.gbc"] and #T.jobs == 0 and not next(I.wrong))

-- Stadium 2 and its row on the first page
T.press("games"); T.drop("\128\55\18\64" .. ("\0"):rep(64 * MB - 4)); assert(I.page == "home" and I.jobs.stadium); T.update(4); assert(I.stadium and not next(I.jobs))

-- a computer asks for a file with every ending of a game
local file = os.tmpname(); local f = assert(io.open(file, "wb")); f:write(rom.yellow); f:close()
T.press("games"); T.path = file; T.press("crystal"); os.remove(file)
assert(T.asked.exts[1] == "gba" and T.asked.exts[3] == "gb" and I:waiting("yellow") and T.files["roms/yellow.gbc"] == rom.yellow)
T.press("silver"); assert(I.wrong.silver == "This file could not be read.")

-- a script without a launcher: every game, no copy, and it ends with onDone
T.files = {}
for _, version in ipairs({ "crystal", "sapphire", "emerald" }) do
  I = T.start(false, {}); T.drop(rom[version]); T.update(4); assert(T.jobs[1].version == version and not T.files["roms/" .. version .. ".gba"])
  T.finish(); assert(T.booted == version and not T.quit)
end
I = T.start(false, {}); T.drop(T.gba("BPEP")); assert(T.quit == 1); T.quit = nil
-- main.lua: --game blue --rom file, and a mod update that we do not have
T.files = {}; I = T.start(false, { launcher = true, initialTab = "blue" }); assert(I.page == "games" and I.chosen == "blue")
f = assert(io.open(file, "wb")); f:write(rom.blue); f:close()
local done; I:startLaunchRom(file, "blue", function() done = true end); os.remove(file); T.update(4); assert(not done); T.finish(); assert(done)
I:autoUpdateAll(function(result) assert(result.skipped); done = 2 end); assert(done == 2)
I = T.start(false, { launcher = true, initialTab = "online" }); assert(I.page == "online" and T.log[3] == "go" and T.log[2] == "game blue")

-- a phone: the picker brings the file later, for any game
T.files = {}; I = T.start(true); T.press("games"); T.press("leafgreen"); assert(T.picked and I.picked == "leafgreen")
local real = io.open
io.open = function(path, mode) if path:sub(1, 6) ~= "/save/" then return real(path, mode) end
  local data, at = T.files[path:sub(7)], 0
  return data and { seek = function(_, how) return how == "end" and #data or 0 end, read = function(_, size) local part = data:sub(at + 1, at + size); at = at + size return part end, close = function() end } or nil, "missing" end
T.files["mods/emerald_3d_voxel_mod/baseroms/e3d_pick.bin"], T.files["pick_complete.flag"] = rom.leafgreen, "v1"
T.update(5); assert(T.jobs[1].version == "leafgreen" and not T.files["mods/emerald_3d_voxel_mod/baseroms/e3d_pick.bin"]); T.finish(); assert(I.have.leafgreen)
T.files["pick_error.flag"] = "no room"; T.update(); assert(I.wrong.leafgreen == "Copying failed. Is there room for it?")
io.open = real

-- our mod is for Emerald only; the engine skips it in the other ten
local loaded = real("mod/manifest.json"):read("*a")
assert(loaded:match('"games"%s*:%s*%[%s*"emerald"%s*%]'))
print("roms tests passed")
