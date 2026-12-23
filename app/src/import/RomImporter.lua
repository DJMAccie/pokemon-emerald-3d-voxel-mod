-- Emerald 3D launcher: take the player's ROMs, check them, unpack Emerald in the worker thread, start the game.
-- Own code on the GPL import parts of the engine; main.lua calls it under this name. Looks: src/launcher/Screen.lua. GPL-3.0.
io.stdout:setvbuf("line")
local CacheContract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local GameVersion = require("src.core.GameVersion")
local FilePicker = require("src.core.FilePicker")
local RequiredImports = require("src.mods.RequiredImports")
local RomArchive = require("src.import.RomArchive")
local RomSources = require("src.import.RomSources")
local Newer = require("src.launcher.Newer")
local Phone = require("src.launcher.Phone")
local MOD = "mods/emerald_3d_voxel_mod"
local Colosseum = require("mods.emerald_3d_voxel_mod.models.hoenn.job")
local MB = 1024 * 1024
local KINDS = {
  emerald = { label = "Pokemon Emerald", exts = { "gba", "zip", "7z" }, tempName = "e3d_pick" },
  stadium = { label = "Pokemon Stadium 2", exts = { "z64", "n64", "v64", "zip", "7z" }, tempName = "e3d_pick" },
  colosseum = { label = "Pokemon Colosseum", exts = Colosseum.EXTENSIONS, tempName = "e3d_pick" },
}
local Importer = {}
Importer.__index = Importer

function Importer.isReady(version) return CacheContract.isReady(version, CacheFs) end

-- opts.launcher: a player looks at it. Without it a script waits for onDone as soon as the ROM is unpacked.
function Importer.new(onDone, opts)
  local self = setmetatable({ onDone = onDone, opts = opts or {}, progress = 0, jobs = {}, wrong = {} }, Importer)
  self.manifest = require("src.link.Json").decode(love.filesystem.read(MOD .. "/manifest.json"))
  self.manifest.path = MOD
  love.window.setTitle("Emerald 3D")
  self.screen = require("src.launcher.Screen").new()
  if self.opts.launcher then
    local n = require("src.launcher.OldSave").copy()
    if n > 0 then print("[old save] " .. n .. " files") end
    if Phone.on then Phone.start() end
  end
  self:look()
  if self.opts.launcher then
    if not self.ready then self:again() end
    Colosseum.start()                       -- goes on with a disc that was not finished
    Newer.ask()
  end
  return self
end

-- We keep a copy of the ROM. It is unpacked again when a new version needs that, or when the last time was cut off.
function Importer:again()
  local path = RomSources.keptPath("emerald")
  local data = RomSources.readKept(path)
  if data and not self:startData(data, true) then RomSources.removeKept(path) end
end

function Importer:look()
  self.ready = not self.opts.forceImport and Importer.isReady("emerald")
  self.stadium = RequiredImports.inspect(self.manifest)[1].present
  self.hoenn = 0
  for _, name in ipairs(love.filesystem.getDirectoryItems(MOD .. "/colosseum/normal")) do
    if name:match("^%d+%.dsm$") then self.hoenn = self.hoenn + 1 end
  end
end

local function withPrefix(prefix, fn)
  local old = CacheFs.prefix
  CacheFs.prefix = prefix
  local ok, a, b = pcall(fn)
  CacheFs.prefix = old
  if not ok then return nil, a end
  return a, b
end

function Importer:fail(id, text, detail)
  self.wrong[id] = text
  print("[import] " .. text .. (detail and " (" .. tostring(detail) .. ")" or ""))
  if not self.opts.launcher then love.event.quit(1) end
end

-- Which ROM is this? The header tells it, so a file may be dropped anywhere.
local function kindOf(head, size)
  local b = { head:byte(1, 4) }
  local disc = head:sub(1, 4)               -- a disc, or one that Dolphin packed (ciso, rvz, gcz)
  if head:sub(29, 32) == "\194\51\159\61" or disc == "CISO" or disc == "RVZ\1" or disc == "\1\192\11\177" then return "colosseum" end
  local n64 = b[1] == 0x80 or b[1] == 0x37 or b[1] == 0x40
  if n64 and size >= 4 * MB then return "stadium" end
  if #head >= 0xB0 and size <= 32 * MB and head:byte(0xB3) == 0x96 then return "emerald" end
end

local function emeraldError(data)
  local code = data:sub(0xAD, 0xB0)
  if code == "BPEE" then return "This Emerald ROM was changed. Use the original." end
  if code:sub(1, 3) == "BPE" then return "This is not the USA/Europe version." end
  return "This is a different GBA game."
end

-- One way in for a chosen, dropped or scripted file. `want` = the row the player used, nil for a drop.
-- All ROMs may be dropped at once: Emerald unpacks in its thread while Stadium 2 is checked here.
function Importer:take(name, size, read, want, file)
  local now = love.timer.getTime()
  if now - (self.taken or -9) > .5 then self.wrong = {} end      -- files of one drop keep each other's message
  self.taken = now
  local row = want or ((self.ready or self.jobs.emerald) and "stadium" or "emerald")
  local data = read(512)
  if not data or #data < 512 then return self:fail(row, "This file could not be read.", name) end
  if kindOf(data, size) == "colosseum" then return self:startColosseum(name, file) end
  if size > 80 * MB then return self:fail(row, "This is a different file.", name) end
  data = data .. (read(size - 512) or "")
  if RomArchive.kind(data) then
    local inside, why = RomArchive.unwrap(data, name, {
      isRomName = function(n) n = n:lower(); return n:match("%.gba$") or n:match("%.[znv]64$") end,
      acceptedSize = function(n) return n == 16 * MB or n == 64 * MB end })
    if not inside then return self:fail(row, "There is no ROM in this file.", why) end
    data = inside
  end
  local kind = kindOf(data:sub(1, 512), #data)
  if self.jobs[kind] then return end
  if kind == "emerald" then self:startData(data)
  elseif kind == "stadium" then self:startStadium(data)
  else self:fail(row, "This is a different file.", name) end
end

function Importer:startPath(path, want)
  local f, err = io.open(path, "rb")
  if not f then return self:fail(want or "emerald", "This file could not be read.", err) end
  local size = f:seek("end"); f:seek("set")
  self:take(path, size, function(n) return f:read(n) end, want)
  f:close()
end

function Importer:filedropped(file)
  if not file:open("r") then return end
  self:take(file:getFilename(), file:getSize(), function(n) return (file:read(n)) end, nil, file)
  file:close()
end

function Importer:startStadium(data)
  self.jobs.stadium = { wait = 2, run = function()
    self.jobs.stadium = nil
    local ok, err = RequiredImports.importData(self.manifest, "stadium2_rom", data)
    if not ok then return self:fail("stadium", "This is not Stadium 2 (USA or Europe).", err) end
    self:look()
  end }
end

-- The models are made in a thread that goes on when the game starts. That thread opens the disc by itself, so first let go of it.
function Importer:startColosseum(path, file)
  self.wrong.colosseum = nil
  if Phone.on and not Colosseum.progress() then
    path = Phone.keepDisc()
    if not path then return self:fail("colosseum", "This file could not be read.") end
  end
  self.disc = not Colosseum.progress() and function() return Colosseum.start(path, file) end
end

function Importer:startData(data, kept)
  local sha1 = love.data.encode("string", "hex", love.data.hash("sha1", data))
  local version = GameVersion.forSha1(sha1)
  if version ~= "emerald" then return not kept and self:fail("emerald", emeraldError(data), sha1) end
  if self.opts.launcher and not kept then RomSources.keep(version, data) end
  local prefix = GameVersion.info(version).cachePrefix
  withPrefix(prefix, function()
    CacheFs.removeTree("data/generated"); CacheFs.removeTree("assets/generated")
    CacheFs.remove(CacheContract.MARKER_PATH)
  end)
  local progress, result = love.thread.getChannel("e3d_progress"), love.thread.getChannel("e3d_result")
  progress:clear(); result:clear()
  local thread = love.thread.newThread("src/import/ExtractThread.lua")
  print("[import] start " .. love.filesystem.getSaveDirectory())
  thread:start(version, prefix, data, "e3d_progress", "e3d_result", sha1)
  self.ready, self.progress = false, 0
  self.jobs.emerald = { thread = thread, version = version, prefix = prefix, sha1 = sha1, progress = progress, result = result, again = kept }
  return true
end

-- On a phone the chosen file comes later: first the picker, then a copy. The copy is only needed while we read it.
function Importer:updatePhone()
  local path, why = Phone.poll()
  if path then self:startPath(path, self.chosen); Phone.clear()
  elseif why then self:fail(self.chosen or "emerald", why) end
  self.copied = Phone.copying()
end

function Importer:update(dt)
  self.screen:update(dt or 0)
  if Phone.on then self:updatePhone() end
  if self.touched then                     -- a finger that is gone points at nothing (when the file picker opens, nobody tells us that it left)
    self.touched = self.touched - (dt or 0)
    if self.touched < 0 then self.touched, self.screen.focus = nil, nil end
  end
  local stadium, job = self.jobs.stadium, self.jobs.emerald
  if stadium then                           -- heavy work on this thread: first let the screen show it
    stadium.wait = stadium.wait - 1
    if stadium.wait < 0 then stadium.run() end
  end
  if self.disc and self.disc() then self.disc = nil end
  self.newer = self.newer or Newer.version(self.manifest.version)
  local models = Colosseum.state()
  if models ~= self.models then
    self.models = models
    self:look()
    local err = models and models:match("^error: (.*)")
    if err then self:fail("colosseum", err) end
  end
  if not job then return end
  local m = job.progress:pop()
  while m do self.progress = m.progress / m.total; m = job.progress:pop() end
  local res = job.result:pop()
  local err = not res and job.thread:getError() or res and not res.ok and res.error
  if not res and not err then return end
  self.jobs.emerald = nil
  local ok = not err
  if ok then ok, err = withPrefix(job.prefix, function() return CacheContract.publish(job.version, CacheFs, job.sha1) end) end
  if not ok then return self:fail("emerald", "Unpacking failed. Try again.", err) end
  self.opts.forceImport = nil
  self:look()
  if not self.opts.launcher then self.onDone(job.version) end
end

function Importer:draw()
  local busy, models = self.jobs, Colosseum.progress()
  local function state(id, have) return busy[id] and "busy" or have and "ready" or "missing" end
  local rows = {
    { id = "emerald", name = "Pokemon Emerald", needed = not self.ready, state = state("emerald", self.ready),
      status = busy.emerald and ("Unpacking %d%%"):format(self.progress * 100) or "Ready",
      hint = busy.emerald and (busy.emerald.again and "Getting ready for this version." or "This is needed only once.") or "USA/Europe version. You need this one." },
    { id = "stadium", name = "Pokemon Stadium 2", state = state("stadium", self.stadium),
      status = busy.stadium and "Checking" or "Ready", hint = "Optional: 3D models for Kanto and Johto." },
    { id = "colosseum", name = "Pokemon Colosseum", state = models and "busy" or self.hoenn > 0 and not self.wrong.colosseum and "ready" or "missing",
      status = models and ("%d%%"):format(models * 100) or "Ready",
      hint = models and "You can play while this goes on." or "Optional: 3D models for Hoenn." },
  }
  for _, row in ipairs(rows) do
    row.wrong = self.wrong[row.id]
    if self.copied and row.id == self.chosen and row.state == "missing" then
      row.state, row.status, row.hint = "busy", ("%d MB"):format(self.copied / MB), "Copying the file."
    end
  end
  self.screen:draw(rows, self.ready and 1 or busy.emerald and self.progress or 0, self.ready and not next(busy), self.ready and self.stadium and (models or self.hoenn > 0), self.newer)
end

function Importer:press(id)
  if not id or self.jobs[id] then return end
  if id == "newer" then return love.system.openURL(Newer.PAGE) end
  if id == "play" then return self.ready and not next(self.jobs) and self.onDone("emerald") end
  if Phone.on then
    if not KINDS[id] or self.copied then return end
    self.chosen, self.wrong[id] = id, nil
    return Phone.pick() or self:fail(id, "This phone cannot open a file.")
  end
  local path = KINDS[id] and FilePicker.open("Choose your " .. KINDS[id].label .. " ROM", KINDS[id])
  if path then self:startPath(path, id) end
end

function Importer:mousemoved(x, y) if not Phone.on then self.screen.focus = self.screen:at(x, y) end end
function Importer:mousepressed(x, y, button)
  if button ~= 1 then return end
  if Phone.on then self.screen.focus, self.touched = self.screen:at(x, y), .25 end
  self:press(self.screen:at(x, y))
end
function Importer:keypressed(key)
  self.touched = nil
  if key == "down" or key == "tab" then self.screen:move(1)
  elseif key == "up" then self.screen:move(-1)
  elseif key == "return" or key == "kpenter" or key == "space" then self:press(self.screen.focus or self.ready and "play" or nil) end
end
function Importer:gamepadpressed(_, button)
  self:keypressed(({ dpdown = "down", dpup = "up", a = "return", start = "return" })[button])
end

for _, name in ipairs({ "mousereleased", "textinput", "touchpressed", "touchmoved", "touchreleased", "gamepadreleased",
  "gamepadaxis", "joystickpressed", "joystickreleased", "joystickaxis", "joystickhat", "wheelmoved", "focus" }) do
  Importer[name] = Importer[name] or function() end
end
return Importer
