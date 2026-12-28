-- From the project root, luajit app/tests/roms_test.lua. Only Emerald: which file is it, the kept copy, the cleaning. No ROM is needed.
local T = dofile("app/tests/launcher_stand_in.lua")
T.files = {}
T.start()
local GameVersion, Roms = require("src.core.GameVersion"), require("src.launcher.Roms")
local MB = 1024 * 1024
local function sha(version) return GameVersion.revisions(version)[1].sha1 end

-- which file is it: only Emerald is for this app, every other game gets a text that fits beside the key
local rom = T.gba("BPEE", sha("emerald"))
assert(#rom == 16 * MB and Roms.isSize(#rom) and Roms.identify(rom, sha("emerald")) == "emerald")
local others = { { "red", 1, "POKEMON RED" }, { "blue", 1, "POKEMON BLUE" }, { "yellow", 1, "POKEMON YELLOW" }, { "gold", 2, "POKEMON_GLDAAUE" }, { "silver", 2, "POKEMON_SLVAAXE" }, { "crystal", 2, "PM_CRYSTAL" }, { "ruby", 16, "AXVE" }, { "sapphire", 16, "AXPE" }, { "firered", 16, "BPRE" }, { "leafgreen", 16, "BPGE" } }
for _, o in ipairs(others) do
  o.rom = o[2] == 16 and T.gba(o[3], sha(o[1])) or T.gb(o[3], sha(o[1]), o[2] * MB)
  for _, revision in ipairs(GameVersion.revisions(o[1])) do local none, text = Roms.identify(o.rom, revision.sha1); assert(none == nil and text == "This is another game.", o[1]) end
end
local function why(data) local none, text = Roms.identify(data, "00") assert(none == nil and #text <= 38) return text end
assert(why(T.gba("BPEP")) == "This is not the USA/Europe version." and why(T.gba("BPEE")) == "This Emerald ROM was changed." and why(T.gba("AGBE")) == "This is another game." and why("x") == "This is another game.")
assert(Roms.header(("\0"):rep(28) .. "\194\51\159\61" .. ("\0"):rep(480), 1459 * MB) == "colosseum" and Roms.header("CISO" .. ("\0"):rep(508), 900 * MB) == "colosseum")
assert(Roms.header("\128\55\18\64" .. ("\0"):rep(508), 64 * MB) == "stadium" and Roms.header(("\0"):rep(512), 5000) == nil and Roms.header("x", 1) == nil)
assert(Roms.isName("a/x.GBA") and Roms.isName("x.z64") and not Roms.isName("x.gb") and not Roms.isName("x.gbc") and not Roms.isName("x.txt") and not Roms.isName("gba"))

-- an empty launcher: nothing is ready and the first key is for Emerald
local I = T.start()
assert(not I.ready and I.page == "home" and T.log[1] == "install" and #T.log == 1)       -- no network action
T.press("play"); T.key("return"); assert(not T.booted)
-- another game: a clear text, nothing is kept and nothing is unpacked
for _, o in ipairs(others) do I.taken = nil; T.drop(o.rom); T.update(4); assert(I.wrong.emerald and #T.jobs == 0 and not next(I.jobs), o[1]) end
for name in pairs(T.files) do assert(not name:find("^roms/"), name) end

-- Emerald: it is kept, unpacked once, and the game waits for that
I.taken = nil; T.drop(rom); assert(not I.wrong.emerald and T.files["roms/emerald.gba"] == rom)
T.update(4); assert(#T.jobs == 1 and T.jobs[1].version == "emerald" and T.jobs[1].prefix == "emerald/" and T.jobs[1].data == rom)
T.drop(rom); T.update(4); assert(#T.jobs == 1 and not I.next)                  -- it is busy with that one
T.channels.e3d_progress:push({ progress = 1, total = 4 }); T.update(); assert(I.progress == .25 and not I.ready)
T.press("play"); assert(not T.booted)
I.taken = nil; T.drop(T.gba("AGBE")); assert(I.wrong.emerald)                    -- a wrong one while it is busy: gone when it is ready
T.finish(); assert(I.ready and not I.wrong.emerald); T.press("play"); assert(T.booted == "emerald" and T.log[#T.log] == "game emerald"); T.booted = nil
I.taken = nil; T.drop(T.gba("AGBE")); assert(not I.wrong.emerald and I.wrong.stadium == "This is another game.")      -- Emerald stays ready, and so does "Go on where you stopped"
-- the next start: ready at once. A new version that has to unpack again does that by itself, from the kept copy
I = T.start(); T.update(4); assert(I.ready and #T.jobs == 0)
T.files["emerald/rom-cache.complete"] = nil; I = T.start(); assert(not I.ready and I.next.again); T.update(4); assert(#T.jobs == 1 and T.jobs[1].data == rom); T.finish(); assert(I.ready)

-- cleaning: only the generated files of the game
for name in pairs({ ["emerald/data/generated/old.lua"] = 1, ["emerald/data/generated/gba/deep/old.json"] = 1, ["emerald/assets/generated/a.png"] = 1, ["emerald/keep.txt"] = 1, ["saves/emerald/slot1.lua"] = 1, ["data/generated/x.lua"] = 1 }) do T.files[name] = "x" end
T.files["emerald/rom-cache.complete"], T.files["roms/emerald.gba"] = nil, nil
I = T.start(); T.drop(rom); T.update(4)
assert(not T.files["emerald/data/generated/old.lua"] and not T.files["emerald/data/generated/gba/deep/old.json"] and not T.files["emerald/assets/generated/a.png"])
assert(T.files["emerald/keep.txt"] and T.files["saves/emerald/slot1.lua"] and T.files["data/generated/x.lua"] and T.files["roms/emerald.gba"])

-- it goes wrong: a text in the row, and the player can try again
T.finish("no room"); assert(I.wrong.emerald == "Unpacking failed. Try again." and not I.ready and not next(I.jobs))
T.broken = true; T.drop(rom); assert(not I.wrong.emerald); T.update(4); T.finish(); assert(I.wrong.emerald and not I.ready); T.broken = nil
T.drop(rom); T.update(4); T.finish(); assert(I.ready and not I.wrong.emerald)
T.files = {}; I = T.start(); T.drop("short"); assert(I.wrong.emerald == "This file could not be read.")
I.taken = nil; T.drop(("\7"):rep(MB)); assert(I.wrong.emerald == "This is a different file.")
-- a copy that was damaged on the disk
T.files["roms/emerald.gba"] = rom:sub(1, 300) .. "broken"; I = T.start(); T.update(5); assert(not T.files["roms/emerald.gba"] and #T.jobs == 0 and not next(I.wrong))

-- Stadium 2 and its row
T.drop("\128\55\18\64" .. ("\0"):rep(64 * MB - 4)); assert(I.page == "home" and I.jobs.stadium); T.update(4); assert(I.stadium and not next(I.jobs))

-- a computer asks for a file with the endings of Emerald
local file = os.tmpname(); local f = assert(io.open(file, "wb")); f:write(rom); f:close()
T.path = file; T.press("emerald"); os.remove(file)
assert(T.asked.exts[1] == "gba" and #T.asked.exts == 3 and T.files["roms/emerald.gba"] == rom and I.next)
T.files = {}; I = T.start(); T.press("emerald"); assert(I.wrong.emerald == "This file could not be read.")

-- a script without a launcher: no copy, and it ends with onDone
T.files = {}; T.booted = nil; I = T.start(false, {}); T.drop(rom); T.update(4); assert(T.jobs[1].version == "emerald" and not T.files["roms/emerald.gba"]); T.finish(); assert(T.booted == "emerald" and not T.quit)
I = T.start(false, {}); T.drop(T.gba("BPEP")); assert(T.quit == 1); T.quit = nil
-- main.lua: --game emerald --rom file, and a mod update that we do not have
T.files = {}; I = T.start(false, { launcher = true, initialTab = "emerald" }); assert(I.page == "home")
f = assert(io.open(file, "wb")); f:write(rom); f:close()
local done; I:startLaunchRom(file, "emerald", function() done = true end); os.remove(file); T.update(4); assert(not done); T.finish(); assert(done)
I:autoUpdateAll(function(result) assert(result.skipped); done = 2 end); assert(done == 2)
I = T.start(false, { launcher = true, initialTab = "online" }); assert(I.page == "online" and T.log[2] == "game emerald" and T.log[3] == "go")

-- a phone: the picker brings the file later
T.files = {}; I = T.start(true); T.press("emerald"); assert(T.picked and I.picked == "emerald")
local real = io.open
io.open = function(path, mode) if path:sub(1, 6) ~= "/save/" then return real(path, mode) end
  local data, at = T.files[path:sub(7)], 0
  return data and { seek = function(_, how) return how == "end" and #data or 0 end, read = function(_, size) local part = data:sub(at + 1, at + size); at = at + size return part end, close = function() end } or nil, "missing" end
T.files["mods/emerald_3d_voxel_mod/baseroms/e3d_pick.bin"], T.files["pick_complete.flag"] = rom, "v1"
T.update(5); assert(T.jobs[1].version == "emerald" and not T.files["mods/emerald_3d_voxel_mod/baseroms/e3d_pick.bin"]); T.finish(); assert(I.ready)
T.files["pick_error.flag"] = "no room"; T.update(); assert(I.wrong.emerald == "Copying failed. Is there room for it?")
io.open = real

-- our mod is for Emerald only
local loaded = real("mod/manifest.json"):read("*a")
assert(loaded:match('"games"%s*:%s*%[%s*"emerald"%s*%]'))
print("roms tests passed")
