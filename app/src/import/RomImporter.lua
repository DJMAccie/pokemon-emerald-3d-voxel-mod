-- Emerald 3D launcher: take the player's ROMs, check them, unpack the games one after the other in the worker thread, start a game.
-- Own code on the GPL import parts of the engine; main.lua calls it under this name. What is on a page: src/launcher/Pages.lua. GPL-3.0.
io.stdout:setvbuf("line")
local CacheContract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local GameVersion = require("src.core.GameVersion")
local FilePicker = require("src.core.FilePicker")
local RequiredImports = require("src.mods.RequiredImports")
local RomArchive = require("src.import.RomArchive")
local RomSources = require("src.import.RomSources")
local Keep = require("src.launcher.Keep")
local Newer = require("src.launcher.Newer")
local Pages = require("src.launcher.Pages")
local Phone = require("src.launcher.Phone")
local Roms = require("src.launcher.Roms")
local Nearby = require("src.nearby.Nearby")
Nearby.install()                            -- before anything can go online; this only makes it ready
local MOD = "mods/emerald_3d_voxel_mod"
local CHOSEN = "emerald-3d.game"            -- the game that Play starts
local Colosseum = require("mods.emerald_3d_voxel_mod.models.hoenn.job")
local MB = 1024 * 1024
local GAME = { label = "game", exts = { "gba", "gbc", "gb", "zip", "7z" }, tempName = "e3d_pick" }
local KINDS = {
  stadium = { label = "Pokemon Stadium 2", exts = { "z64", "n64", "v64", "zip", "7z" }, tempName = "e3d_pick" },
  colosseum = { label = "Pokemon Colosseum", exts = Colosseum.EXTENSIONS, tempName = "e3d_pick" },
}
local Importer = { nearby = Nearby }
Importer.__index = Importer

function Importer.isReady(version) return CacheContract.isReady(version, CacheFs) end

-- opts.launcher: a player looks at it. Without it a script waits for onDone as soon as the ROM is unpacked.
function Importer.new(onDone, opts)
  local self = setmetatable({ onDone = onDone, opts = opts or {}, page = "home", have = {}, lefts = {}, olds = {}, progress = 0, jobs = {}, queue = {}, wrong = {} }, Importer)
  self.manifest = require("src.link.Json").decode(love.filesystem.read(MOD .. "/manifest.json"))
  self.manifest.path = MOD
  love.window.setTitle("Emerald 3D")
  self.screen = require("src.launcher.Screen").new()
  if self.opts.launcher then
    local n = require("src.launcher.OldSave").copy()
    if n > 0 then print("[old save] " .. n .. " files") end
    if Phone.on then Phone.start() end
    self.chosen = love.filesystem.read(CHOSEN)
  end
  if not self.opts.forceImport then
    for _, version in ipairs(GameVersion.ORDER) do self.have[version] = Importer.isReady(version) or nil end
  end
  self:look()
  if self.opts.launcher then
    self:again()
    Colosseum.start()                       -- goes on with a disc that was not finished
    Newer.ask()
    if Nearby.kept() and self:playable() then self:online() end      -- he never chose "Go offline"
    local tab = self.opts.initialTab        -- main.lua: "online" after an online battle, or the game that a shortcut asked for
    if tab == "online" then self:go("online")
    elseif GameVersion.VERSIONS[tab] then
      self.chosen = tab
      if not self.have[tab] then self:show(tab) end
    end
  end
  return self
end

function Importer:look()
  self.ready = self.have.emerald
  self.stadium = RequiredImports.inspect(self.manifest)[1].present
  self.hoenn = 0
  for _, name in ipairs(love.filesystem.getDirectoryItems(MOD .. "/colosseum/normal")) do
    if name:match("^%d+%.dsm$") then self.hoenn = self.hoenn + 1 end
  end
end

-- The queue of games to unpack. The game that Play starts goes first.
function Importer:enqueue(item)
  table.insert(self.queue, item.version == (self.chosen or "emerald") and 1 or #self.queue + 1, item)
end

-- We keep a copy of each ROM. It is unpacked again when a new version needs that, or when the last time was cut off.
function Importer:again()
  for _, version in ipairs(Pages.GAMES) do
    if not self.have[version] and RomSources.keptExists(RomSources.keptPath(version)) then
      self:enqueue({ version = version, again = true })
    end
  end
end

-- The game that Play starts: the one of last time, else Emerald, else the first that is there.
function Importer:playable()
  if self.have[self.chosen or "emerald"] then return self.chosen or "emerald" end
  for _, version in ipairs(Pages.GAMES) do if self.have[version] then return version end end
end

-- Where he stopped without a save in this game, and does it have a save at all? Looked up once: these are files.
local function once(list, version, look)
  if list[version] == nil then
    local ok, found = pcall(look, version)
    list[version] = ok and found or false
  end
  return list[version]
end
function Importer:left(version) return once(self.lefts, version, Keep.left) end
function Importer:saved(version) return once(self.olds, version, function(v) return Keep.list(v)[1] ~= nil end) end

function Importer:showSaves(version, done)
  self.saves, self.wrong.saves = { version = version, list = Keep.list(version), done = done }, nil
  if self.page ~= "saves" then self:go("saves") end
end

function Importer:waiting(version)
  for _, item in ipairs(self.queue) do if item.version == version then return true end end
end

local function withPrefix(prefix, fn)
  local old = CacheFs.prefix
  CacheFs.prefix = prefix
  local ok, a, b = pcall(fn)
  CacheFs.prefix = old
  if not ok then return nil, a end
  return a, b
end

-- The files of an older version of the engine go away before a game is unpacked again. CacheFs.removeTree only knows a portable
-- folder, so the save folder is done here: only the generated files of this one game, never a save or a ROM.
local function clearCache(prefix)
  assert(prefix:match("^%l+/$"), prefix)
  withPrefix(prefix, function()
    CacheFs.remove(CacheContract.MARKER_PATH)
    CacheFs.removeTree("data/generated"); CacheFs.removeTree("assets/generated")
  end)
  local fs = love.filesystem
  local function remove(path)
    local info = fs.getInfo(path)
    if info and info.type == "directory" then
      for _, name in ipairs(fs.getDirectoryItems(path)) do remove(path .. "/" .. name) end
    end
    if info then fs.remove(path) end
  end
  remove(prefix .. "data/generated"); remove(prefix .. "assets/generated")
end

-- A text for the player, in the row of that file.
function Importer:fail(id, text, detail)
  self.wrong[id] = text
  print("[import] " .. text .. (detail and " (" .. tostring(detail) .. ")" or ""))
  if not self.opts.launcher then love.event.quit(1) end
end

-- The same for a file that the player gives right now: he has to see it.
function Importer:refuse(id, text, detail)
  self:fail(id, text, detail)
  self:show(id)
end

-- Go to the page that has this row, and make sure that it is in view.
function Importer:show(id)
  if self.page == "home" and (KINDS[id] or id == "emerald") then return end
  if self.page ~= "games" or KINDS[id] then self:go(KINDS[id] and "home" or "games") end
  self.screen.wanted = id
end

function Importer:go(page)
  self.page, self.field = page, nil
  self.screen:reset()
  if page == "online" and self:playable() then self:online() end
end

function Importer:online()
  Nearby.setGame(self:playable())
  local phase = Nearby.state().phase
  if phase == "off" or phase == "error" then Nearby.go() end
end

-- One way in for a chosen, dropped or scripted file. `want` = the row the player used, nil for a drop.
-- All ROMs may be dropped at once: the games wait for each other, Stadium 2 is checked here.
function Importer:take(name, size, read, want, file)
  local now = love.timer.getTime()
  if now - (self.taken or -9) > .5 then self.wrong = {} end      -- files of one drop keep each other's message
  self.taken = now
  local row = want or self.page ~= "home" and "rom" or self.ready and "stadium" or "emerald"
  local head = read(512)
  if not head or #head < 512 then return self:refuse(row, "This file could not be read.", name) end
  if Roms.header(head, size) == "colosseum" then return self:startColosseum(name, file) end
  if size > 80 * MB then return self:refuse(row, "This is a different file.", name) end
  local data = head .. (read(size - 512) or "")
  if RomArchive.kind(data) then
    local inside, why = RomArchive.unwrap(data, name, { isRomName = Roms.isName, acceptedSize = Roms.isSize })
    if not inside then return self:refuse(row, "There is no ROM in this file.", why) end
    data = inside
  end
  local kind = Roms.header(data:sub(1, 512), #data)
  if kind == "game" then self:addGame(data, want)
  elseif kind == "stadium" then self:startStadium(data)
  else self:refuse(row, "This is a different file.", name) end
end

function Importer:startPath(path, want)
  local f, err = io.open(path, "rb")
  if not f then return self:refuse(want or "rom", "This file could not be read.", err) end
  local size = f:seek("end"); f:seek("set")
  self:take(path, size, function(n) return f:read(n) end, want)
  f:close()
end

-- main.lua: start with --game X --rom <file>. `done` is called when that game can start.
function Importer:startLaunchRom(path, version, done)
  self.launch = { version = version, done = done }
  self:startPath(path, version)
end

-- main.lua: update the mods first. This app has one mod and a new version of it is a new app.
function Importer:autoUpdateAll(done) done({ skipped = true }) end

function Importer:filedropped(file)
  if not file:open("r") then return end
  self:take(file:getFilename(), file:getSize(), function(n) return (file:read(n)) end, nil, file)
  file:close()
end

function Importer:startStadium(data)
  if self.jobs.stadium then return end
  self:show("stadium")
  self.jobs.stadium = { wait = 2, run = function()
    self.jobs.stadium = nil
    local ok, err = RequiredImports.importData(self.manifest, "stadium2_rom", data)
    if not ok then return self:refuse("stadium", "This is not Stadium 2 (USA or Europe).", err) end
    self:look()
  end }
end

-- The models are made in a thread that goes on when the game starts. That thread opens the disc by itself, so first let go of it.
function Importer:startColosseum(path, file)
  self.wrong.colosseum = nil
  self:show("colosseum")
  if Phone.on and not Colosseum.progress() then
    path = Phone.keepDisc()
    if not path then return self:refuse("colosseum", "This file could not be read.") end
  end
  self.disc = not Colosseum.progress() and function() return Colosseum.start(path, file) end
end

local function sha1(data) return love.data.encode("string", "hex", love.data.hash("sha1", data)) end

-- A game joins the queue. We keep a copy of the ROM, so the queue only has to remember the name.
function Importer:addGame(data, want)
  local hash = sha1(data)
  local version, says, text = Roms.identify(data, hash)
  if not version then return self:refuse(want or says or self.page == "home" and not self.ready and "emerald" or "rom", text, hash) end
  self.wrong[version] = nil
  if self.opts.launcher then
    self:show(version)
    if self.have[version] or self:waiting(version) or self.jobs.game and self.jobs.game.version == version then return end
  end
  local kept = self.opts.launcher and RomSources.keep(version, data)
  self:enqueue({ version = version, data = not kept and data or nil })
end

-- The next game of the queue. Only one at a time: unpacking takes all the memory and the processor it can get.
function Importer:nextGame()
  local item = table.remove(self.queue, 1)
  local version = item.version
  local job = { version = version, again = item.again, wait = 2 }
  job.run = function()
    local path = RomSources.keptPath(version)
    local data = item.data or RomSources.readKept(path)
    job.sha1 = data and sha1(data)
    if not data or GameVersion.forSha1(job.sha1) ~= version then      -- our copy is damaged: the player has to choose the ROM again
      self.jobs.game = nil
      RomSources.removeKept(path)
      return not item.again and self:fail(version, "This file could not be read.")
    end
    job.prefix = GameVersion.info(version).cachePrefix
    clearCache(job.prefix)
    job.news, job.result = love.thread.getChannel("e3d_progress"), love.thread.getChannel("e3d_result")
    job.news:clear(); job.result:clear()
    job.thread = love.thread.newThread("src/import/ExtractThread.lua")
    print("[import] " .. version .. " " .. love.filesystem.getSaveDirectory())
    job.thread:start(version, job.prefix, data, "e3d_progress", "e3d_result", job.sha1)
  end
  self.jobs.game, self.progress = job, 0
end

-- Is the thread ready?
function Importer:updateGame(job)
  local m = job.news:pop()
  while m do self.progress = m.progress / m.total; m = job.news:pop() end
  local res = job.result:pop()
  local err = not res and job.thread:getError() or res and not res.ok and res.error
  if not res and not err then return end
  self.jobs.game = nil
  local ok = not err
  if ok then ok, err = withPrefix(job.prefix, function() return CacheContract.publish(job.version, CacheFs, job.sha1) end) end
  if not ok then return self:fail(job.version, "Unpacking failed. Try again.", err) end
  print("[import] " .. job.version .. " is ready")
  self.have[job.version] = true
  self:look()
  if not self.opts.launcher then return self.onDone(job.version) end
  local launch = self.launch
  if launch and launch.version == job.version then self.launch = nil; launch.done() end
end

-- An unpacking thread cannot be stopped, so a game waits until it is ready; the rest of the queue goes on the next time.
function Importer:start(version)
  if not self.have[version] then return end
  if next(self.jobs) then self.starts = self.starts ~= version and version or nil return end
  love.filesystem.write(CHOSEN, version)
  Nearby.setGame(version)
  self.onDone(version)
end

-- On a phone the chosen file comes later: first the picker, then a copy. The copy is only needed while we read it.
function Importer:updatePhone()
  local path, why = Phone.poll()
  if path then self:startPath(path, self.picked); Phone.clear()
  elseif why then self:refuse(self.picked or "rom", why) end
  self.copied = Phone.copying()
end

function Importer:update(dt)
  dt = dt or 0
  self.screen:update(dt)
  self:updateHeld(dt)
  if self.field then self.field.open = true end
  if Phone.on then self:updatePhone() end
  if self.touched then                     -- a finger that is gone points at nothing
    self.touched = self.touched - dt
    if self.touched < 0 then self.touched, self.screen.focus = nil, nil end
  end
  if self.disc and self.disc() then self.disc = nil end
  self.newer = self.newer or Newer.version(self.manifest.version)
  local models = Colosseum.state()
  self.models = Colosseum.progress()
  if models ~= self.modelState then
    self.modelState = models
    self:look()
    local err = models and models:match("^error: (.*)")
    if err then self:fail("colosseum", err) end
  end
  if not self.jobs.game and self.queue[1] and not self.starts then self:nextGame() end
  for _, job in pairs({ self.jobs.stadium, self.jobs.game }) do
    if job.wait then                        -- heavy work on this thread: first let the screen show it
      job.wait = job.wait - 1
      if job.wait < 0 then job.wait = nil; job.run() end
    elseif job.thread then self:updateGame(job) end
  end
  if self.starts and not next(self.jobs) then
    local version = self.starts
    self.starts = nil
    self:start(version)
  end
end

function Importer:draw() self.screen:draw(Pages[self.page](self)) end

-- What a key on the screen does.
function Importer:press(id)
  if not id then return end
  if self.field then return self:type(id) end
  self.note = nil
  local join = id:match("^join:(.*)")
  if join then
    local ok, why = Nearby.join(join)
    self.note = not ok and tostring(why or "That did not work.") or nil
  elseif id == "games" or id == "online" then self:go(id)
  elseif id == "with" or id == "mixed" then self:go("games")
  elseif id == "back" then if self.page ~= "home" then self:go(self.page == "saves" and "games" or "home") end
  elseif id == "left" then
    local version = self:playable()
    local ok, why = Keep.goOn(version)
    self.wrong.left = not ok and why or nil
    if ok then self.lefts[version] = nil; self:start(version) end
  elseif id:match("^saves:") then self:showSaves(id:match(":(.*)"))
  elseif id:match("^save:") then
    local version = self.saves.version
    local ok, why = Keep.goBack(version, self.saves.list[tonumber(id:match("%d+"))].file)
    self.lefts[version] = nil
    if ok then self:showSaves(version, true) else self.wrong.saves = why end
  elseif id == "up" then self.screen:scroll(self.screen.first - self.screen.last - 1)
  elseif id == "down" then self.screen:scroll(self.screen.last - self.screen.first + 1)
  elseif id == "newer" then love.system.openURL(Newer.PAGE)
  elseif id == "play" then self:start(self:playable())
  elseif id == "go" then Nearby.go()
  elseif id == "stop" then Nearby.stop(); Nearby.keep(false); self.screen:reset()
  elseif id == "door" then Nearby.openDoor()
  elseif id == "shut" then Nearby.closeDoor(); self.didCopy = nil
  elseif id == "copy" then love.system.setClipboardText(Nearby.state().code or ""); self.didCopy = true
  elseif id == "name" then self.field = { kind = "name", text = (Nearby.name() or ""):sub(1, 16) }; self.page = "field"; self.screen:reset()
  elseif id == "code" then self.field = { kind = "code", text = "" }; self.page = "field"; self.screen:reset()
  elseif self.have[id] and (self.page == "games" or self.page == "saves") and not self.wrong[id] then self:start(id)
  else self:choose(id) end
end

-- Ask for a file for this row.
function Importer:choose(id)
  if Phone.on then
    if self.copied then return end
    self.picked, self.wrong[id] = id, nil
    return Phone.pick() or self:fail(id, "This phone cannot open a file.")
  end
  local kind = KINDS[id] or GAME
  local path = FilePicker.open("Choose your " .. (kind == GAME and GameVersion.VERSIONS[id] and GameVersion.info(id).displayName or kind.label) .. " ROM", kind)
  if path then self:startPath(path, id) end
end

-- The page with keys: `id` is one of the drawn keys.
function Importer:type(id)
  local f = self.field
  local sign = id:match("^key:(.)$")
  if sign then self:write(sign)
  elseif id == "del" then f.text, f.wrong = f.text:sub(1, -2), nil
  elseif id == "paste" then
    local text = (love.system.getClipboardText() or ""):sub(1, 500)
    if f.kind == "code" then f.text = ""; text = text:match("%w%w%w%w%-%w%w%w%w%-%w%w%w%w") or text end      -- perhaps a whole message
    self:write(text)
  elseif id == "back" then self:back()
  elseif id == "ok" then
    local ok, why
    if f.kind == "name" then ok, why = Nearby.setName(f.text)
    elseif #f.text < 12 then why = "A code has 12 letters and numbers."
    else ok, why = Nearby.joinCode(f.text) end
    if ok then self:back() else f.wrong = tostring(why or "That did not work.") end
  end
end

function Importer:back()
  if self.field then self.field, self.page = nil, "online"; self.screen:reset()
  else self:press("back") end
end

function Importer:write(text)
  local f = self.field
  f.wrong = nil
  text = f.kind == "code" and text:upper():gsub("[^%w]", "") or text:gsub("[^\32-\126]", ""):gsub("[<>&\"']", "")
  f.text = ((f.text .. text):gsub("^ +", "")):sub(1, f.kind == "code" and 12 or 16)
end

function Importer:textinput(text)
  if not self.field or not self.field.open then return end          -- not yet: this is the space that opened the page
  self.screen.focus = nil
  self:write(text)
end

-- KEYS AND STICKS. Every way to steer ends in act(): up down left right return back del start.
local STEPS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
function Importer:act(key)
  self.touched = nil
  local step = STEPS[key]
  if step then self.screen:move(step[1], step[2])
  elseif key == "return" then self:press(self.screen.focus or self.field and "ok" or self.page == "home" and self:playable() and "play" or nil)
  elseif key == "start" then self:press(self.field and "ok" or self.page ~= "games" and self:playable() and "play" or nil)
  elseif key == "back" then self:back()
  elseif key == "del" and self.field then
    if self.field.text == "" then self:back() else self:type("del") end
  elseif key == "pageup" then self:press(not self.field and "up" or nil)
  elseif key == "pagedown" then self:press(not self.field and "down" or nil) end
end

-- A key that is held: the steps go on, every other key counts once. `down` tells whether it is still held.
function Importer:hold(key, down)
  local held = self.held
  if held and held.key == key and held.down() then return end
  self.held = { key = key, down = down, wait = .4 }
  self:act(key)
end

function Importer:updateHeld(dt)
  local held = self.held
  if not held then return end
  if not held.down() then self.held = nil return end
  held.wait = held.wait - dt
  if held.wait < 0 and (STEPS[held.key] or held.key == "del" and self.field and self.field.text ~= "") then held.wait = .1; self:act(held.key) end
end

local KEYS = { up = "up", down = "down", left = "left", right = "right", tab = "down", ["return"] = "return", kpenter = "return",
  space = "return", escape = "back", appback = "back", backspace = "del", pageup = "pageup", pagedown = "pagedown" }
function Importer:keypressed(key)
  if self.field and key == "space" then return end
  if self.field and key == "v" and love.keyboard.isDown("lctrl", "rctrl", "lgui", "rgui") then return self:type("paste") end
  if KEYS[key] then self:hold(KEYS[key], function() return love.keyboard.isDown(key) end) end
end

local PAD = { dpup = "up", dpdown = "down", dpleft = "left", dpright = "right", a = "return", b = "back", start = "start" }
function Importer:gamepadpressed(pad, button)
  local key = PAD[button]
  if key == "back" and self.field then key = "del" end
  if key then self:hold(key, function() return pad:isGamepadDown(button) end) end
end

function Importer:gamepadaxis(pad, axis, value)
  if axis ~= "leftx" and axis ~= "lefty" or math.abs(value) < .5 then return end
  local key = axis == "leftx" and (value < 0 and "left" or "right") or axis == "lefty" and (value < 0 and "up" or "down")
  self:hold(key, function() return pad:getGamepadAxis(axis) * value > 0 and math.abs(pad:getGamepadAxis(axis)) > .4 end)
end

-- main.lua: we come back from a game. The Enter that closed it may still be down and must not press a key here.
function Importer:ignoreReturningPointer()
  self.held = { key = "return", wait = 0, down = function() return love.keyboard.isDown("return", "kpenter", "space") end }
end

-- MOUSE AND FINGER. A mouse presses at once. A finger may also pull the list, so it presses when it leaves the glass.
function Importer:mousemoved(x, y)
  local finger, screen = self.finger, self.screen
  if not Phone.on then screen.focus = screen:at(x, y)
  elseif finger then
    local far = (y - finger.y) / (screen.scale or 1)
    if math.abs(far) > 10 or math.abs(x - finger.x) / (screen.scale or 1) > 20 then finger.id, screen.focus = nil, nil end
    if not finger.id and screen.high then screen.first = finger.first; screen:scroll(math.floor(-far / screen.high + .5)) end
  end
end

function Importer:mousepressed(x, y, button)
  if button ~= 1 then return end
  local id = self.screen:at(x, y)
  if not Phone.on then return self:press(id) end
  self.finger = { x = x, y = y, id = id, first = self.screen.first or 1 }
  self.screen.focus, self.touched = id, nil
end

function Importer:mousereleased(x, y, button)
  local finger = self.finger
  if button ~= 1 or not finger then return end
  self.finger, self.touched = nil, .15
  if finger.id then self:press(finger.id) end
end

function Importer:wheelmoved(_, y)
  self.wheel = (self.wheel or 0) + y                     -- a trackpad gives small parts of a step
  local steps = self.wheel < 0 and math.ceil(self.wheel) or math.floor(self.wheel)
  self.wheel = self.wheel - steps
  self.screen:scroll(-steps)
end

for _, name in ipairs({ "touchpressed", "touchmoved", "touchreleased", "gamepadreleased", "joystickpressed", "joystickreleased", "joystickaxis", "joystickhat", "focus" }) do
  Importer[name] = function() end
end
return Importer
