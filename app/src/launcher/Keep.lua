-- Never lose your adventure: where you stopped when the app went away without SAVE, and the last saves of earlier days.
-- Both stand beside the save, in saves/<game>/back/. The save itself is only written when the player asks for it in the launcher. GPL-3.0.
local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local Keep = { MOST = 5 }                       -- so many copies of each slot
-- seconds: between two times of leaving; nobody has to go on 20 s after a SAVE; so long after CONTINUE an older "Go on" stays
local PAUSE, FRESH, BACK = 5, 20, 300
local wrote                                     -- when we wrote the last time

local function sum(text) return love.data.encode("string", "hex", love.data.hash("sha1", text)) end
local function whole(text) return text ~= nil and text:sub(-8):find("}%s*$") ~= nil end      -- a file that was cut off has no end
local function read(fs, name) return fs.getInfo(name) and fs.read(name) or nil end
local function savedAt(text) return tonumber(text:match("\n +savedAt = (%d+)")) end

-- Name and number of the trainer, without reading the whole file: a save is 1 MB.
local function trainer(text) return text:match('\n  name = "([^"\n]*)"') or "?", text:match("\n  trainerId = (%d+)") end

-- The first save of a new player stands in save_emerald.lua: the engine makes it slot1 at the next start, so its files are those of slot1.
local function place(main)
  return "saves/" .. (main:match("^saves/([^/]+)/") or main:match("^save_(%w+)%.lua$") or GameVersion.get()) .. "/back", main:match("(slot%d+)%.lua$") or "slot1"
end

-- ------------------------------------------------------------------ copies of earlier saves
-- Newest first. An x in the name: another adventure took the place of this one.
local function copies(fs, main)
  local dir, slot = place(main)
  local out = {}
  for _, file in ipairs(fs.getDirectoryItems(dir) or {}) do
    local at, other = file:match("^" .. slot .. "%-(%d+)(x?)%.lua$")
    if at then out[#out + 1] = { at = tonumber(at), other = other == "x", file = dir .. "/" .. file } end
  end
  table.sort(out, function(a, b) return a.at > b.at end)
  return out
end

-- `all`: the list may be one longer for a moment, because the chosen copy goes away after this (Keep.goBack).
local function copy(fs, main, text, other, all)
  local dir, slot = place(main)
  local at = savedAt(text) or os.time()
  local name = ("%s/%s-%d%s.lua"):format(dir, slot, at, other and "x" or "")
  if read(fs, name) == text then return true end
  fs.createDirectory(dir)
  if not fs.write(name, text) or read(fs, name) ~= text then fs.remove(name); return false end
  local list, last = copies(fs, main), nil
  for _, c in ipairs(list) do last = last or c.other and c end
  while not all and #list > Keep.MOST do        -- the oldest goes, but never the last one of somebody else or this one
    local i = #list
    while list[i] == last or list[i].file == name do i = i - 1 end
    fs.remove(table.remove(list, i).file)
  end
  return true
end

-- The engine calls this when `new` is about to take the place of the save `old` (app/assemble.sh). Kept: the last save of each earlier day, and
-- the save of another adventure; `always` = in any case. False = `old` is damaged and may not become the .bak. A full disk is no reason to stop the
-- SAVE: the second answer tells it.
function Keep.before(fs, main, old, new, always)
  if not whole(old) then return false end
  local ok, kept = pcall(function()
    local id = type(new.meta) == "table" and new.meta.playthroughId
    local name, number = trainer(old)
    local same = type(id) == "string" and id ~= "" and old:find(id, 1, true) or name == new.name and number == tostring(new.trainerId)
    local at = savedAt(old)
    if always or not same or at and os.date("%Y%j", at) ~= os.date("%Y%j") then return copy(fs, main, old, not same, always) end
    return true
  end)
  return true, ok and kept
end

-- ------------------------------------------------------------------ leaving without SAVE
local function journal(fs, version)
  local path = require("src.online.union.TradeTxn").journalPath(version)
  return path and fs.getInfo(path) ~= nil
end

-- Does somebody really play, and is this a moment at which the game itself may save? Not with others in a room or with a trade that is not finished: that belongs to two players.
local function plays(game, version, fs)
  if type(game) ~= "table" or not game.quickSaveAllowed or SaveData.getCart() then return false end
  local client, link = package.loaded["src.online.Client"], package.loaded["src.core.game3.link"]
  if client and client.roomSession and client.roomSession() then return false end
  link = type(link) == "table" and link.link
  if link and link.isOpen and link:isOpen() then return false end
  return not journal(fs, version) and game:quickSaveAllowed() == true
end

-- The app goes away: the game saves itself, but into a file of our own. The note beside it says to which save it belongs. As soon as that save
-- changes, by a SAVE, a trade or a repair, the file is worth nothing any more: so a traded Pokemon never comes back this way.
function Keep.leave(game)
  local now, version, fs = love.timer.getTime(), GameVersion.get(), SaveData.persistenceFs()
  if wrote and now - wrote < PAUSE or not plays(game, version, fs) then return false end
  local main = SaveData.saveFilename(version)
  local old, dir, slot = read(fs, main), place(main)
  local at = old and savedAt(old)
  if at and math.abs(os.time() - at) < FRESH then return false end
  local began = game.sessionStartedAt or 0      -- he chose Play instead of "Go on": for five minutes he may still change his mind
  local was = os.time() - began < BACK and Keep.left(version)
  if was and was.at <= began then return false end
  wrote = now
  local left = dir .. "/" .. slot .. "-left.lua"
  fs.createDirectory(dir)
  fs.remove(left .. ".of"); fs.remove(left)
  local function to(name) return type(name) == "string" and name:sub(1, #main) == main and left .. name:sub(#main + 1) or name end
  local ours = setmetatable({}, { __index = function(_, key)
    local f = fs[key]
    return type(f) == "function" and function(name, ...) return f(to(name), ...) end or f
  end })
  local real = SaveData.portableFs
  SaveData.portableFs = function() return ours end
  local ok, done = pcall(game.saveGame, game)
  SaveData.portableFs = real
  local text = ok and done ~= false and read(fs, left)
  if not text then fs.remove(left); fs.remove(left .. ".tmp"); return false end
  return fs.write(left .. ".of", ("%s %s %d"):format(old and sum(old) or "none", sum(text), os.time())) and true or false
end

-- Where he stopped: { at, name } and the text, or nil.
function Keep.left(version)
  local fs, main = SaveData.persistenceFs(), SaveData.saveFilename(version)
  local dir, slot = place(main)
  local left = dir .. "/" .. slot .. "-left.lua"
  local of, own, at = (read(fs, left .. ".of") or ""):match("^(%w+) (%w+) (%d+)$")
  if not of or journal(fs, version) then return nil end
  local old, text = read(fs, main), read(fs, left)
  if of ~= (old and sum(old) or "none") or not text or own ~= sum(text) then return nil end
  return { at = tonumber(at), name = (trainer(text)) }, text
end

-- ------------------------------------------------------------------ what the player chooses in the launcher
-- `text` becomes the save, in the order of the engine: at every moment there is a whole file that it can find. `always` = keep the old one as a copy.
local function put(version, text, always)
  local fs, main = SaveData.persistenceFs(), SaveData.saveFilename(version)
  local new, old = SaveData.decode(text), read(fs, main)
  if not new then return false, "This copy is damaged." end
  -- the engine's own note of a trade that nobody knows the end of; leaving and going on may go on with it
  if journal(fs, version) or always and fs.getInfo((main:gsub("%.lua$", "_trade.lua"))) then return false, "A trade is still open. Press Play." end
  if whole(old) then
    local _, kept = Keep.before(fs, main, old, new, always)
    if always and not kept then return false, "There is no room on this device." end
    fs.write(main .. ".bak", old)
  end
  if not fs.write(main .. ".tmp", text) or read(fs, main .. ".tmp") ~= text then
    fs.remove(main .. ".tmp"); return false, "There is no room on this device."
  end
  fs.remove(main)
  if fs.write(main, text) and read(fs, main) == text then fs.remove(main .. ".tmp"); return true end
  fs.remove(main); return true                  -- the engine takes the .tmp
end

function Keep.goOn(version)
  local left, text = Keep.left(version)
  if not left then return false, "This is not there any more." end
  return put(version, text)
end

-- The save of now and its copies, newest first: { at, name, now = true or nil, file }.
function Keep.list(version)
  local fs, main = SaveData.persistenceFs(), SaveData.saveFilename(version)
  local out, text = {}, read(fs, main)
  if whole(text) then out[1] = { at = savedAt(text), name = (trainer(text)), now = true } end
  for _, c in ipairs(copies(fs, main)) do
    local old = read(fs, c.file)
    if whole(old) and old ~= text then c.name = trainer(old); out[#out + 1] = c end
  end
  return out
end

function Keep.goBack(version, file)
  local text = read(SaveData.persistenceFs(), file)
  if not text then return false, "This is not there any more." end
  local ok, why = put(version, text, true)
  local fs = SaveData.persistenceFs()
  if ok and read(fs, SaveData.saveFilename(version)) == text then fs.remove(file) end      -- they changed places
  return ok, why
end

-- "today 14:32"
function Keep.when(at)
  if not at then return "an unknown day" end
  local function day(t) return os.date("%Y%j", t) end
  if day(at) == day(os.time()) then return os.date("today %H:%M", at) end
  if day(at) == day(os.time() - 86400) then return os.date("yesterday %H:%M", at) end
  return (os.date("%d %b %Y %H:%M", at):gsub("^0", ""))
end

return Keep
