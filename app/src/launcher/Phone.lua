-- Emerald 3D on a phone: a ROM comes in through the file picker of iOS or Android. The native side copies the file into
-- our own folder and then writes a small file, a flag, that says how it went. This module waits for that flag. GPL-3.0.
local Phone = {}
local MOD = "mods/emerald_3d_voxel_mod"
local COPY = MOD .. "/baseroms/e3d_pick.bin"               -- the native side only accepts mods/<name>/baseroms/<file>
local DISC = MOD .. "/colosseum/disc.iso"                  -- models/hoenn/worker.lua knows this name and removes the file
local UNFINISHED = MOD .. "/colosseum/unfinished"
local DONE, FAILED = "pick_complete.flag", "pick_error.flag"

local os_name = love.system.getOS()
Phone.on = os_name == "iOS" or os_name == "Android" or os.getenv("E3D_PHONE") == "1"   -- E3D_PHONE: try it on a computer

local function real(name) return love.filesystem.getSaveDirectory() .. "/" .. name end

-- The default places of the buttons keep the text of the game free; the engine puts L and R (standing) and START and
-- SELECT (lying) on top of it. The player can still move them. The picture of the game is 3:2, in the middle.
local TouchControls = require("src.core.TouchControls")
local places = TouchControls.defaultLayout
local function clearOfText(ww, wh, ox, oy, scale, shoulders)
  local L = places(ww, wh, ox, oy, scale, shoulders)
  local pad, l, r, ss = L.dpad, L.l, L.r, L.start.w
  local top = pad.cy - pad.w / 2
  if ww > wh then                                          -- one above the other in the side bars
    local y = l.cy - l.h / 2 - ss * 1.05
    L.select.cx, L.select.cy, L.start.cx, L.start.cy = l.cx, y, r.cx, y
  else
    local w, h = love.graphics.getDimensions()
    l.cy = math.max(l.cy, math.min(h / 2 + w / 3 + l.h * 0.8, top - l.h * 0.8))
    r.cy = l.cy
  end
  return L
end

function Phone.clear() love.filesystem.remove(COPY) end

-- What an earlier start left behind. A file that arrived while Android had closed the app is still welcome.
function Phone.start()
  local fs = love.filesystem
  TouchControls.defaultLayout = clearOfText
  if not fs.getInfo(DONE) then Phone.clear() end
  local part = fs.getInfo(COPY .. ".part")
  if part and os.time() - (part.modtime or 0) > 60 then fs.remove(COPY .. ".part") end
  if not fs.getInfo(UNFINISHED) then fs.remove(DISC) end
end

-- Opens the picker. false: this phone has none.
local asked                                                -- in this run of the app: then the native side always answers
function Phone.pick()
  love.filesystem.remove(DONE); love.filesystem.remove(FAILED)
  local ok, opened = pcall(love.system.pickFile, "required_import", COPY)
  asked = ok and opened ~= false
  return asked
end

-- The size of what has been copied, while a copy is on its way. The copy of an earlier run can still be busy; when it does
-- not grow it is dead, nobody will answer, and it must not keep the player from choosing again.
local STALLED = 15                                         -- seconds; a file from the cloud comes in with pauses
local size, since
function Phone.copying()
  local part, now = love.filesystem.getInfo(COPY .. ".part"), love.timer.getTime()
  if not part then size = nil return end
  if part.size ~= size then size, since = part.size, now
  elseif not asked and now - since > STALLED then
    size = nil
    love.filesystem.remove(COPY .. ".part")
    return
  end
  return part.size
end

-- Once per file: the path of the copy, or nil and a text for the player. A cancelled choice is no news.
function Phone.poll()
  local fs = love.filesystem
  if fs.getInfo(DONE) then
    fs.remove(DONE)
    if fs.getInfo(COPY) then return real(COPY) end
  end
  local failed = fs.read(FAILED)
  if not failed then return end
  fs.remove(FAILED)
  if failed:find("^cancelled") then return end
  return nil, "Copying failed. Is there room for it?"
end

-- The models are made while the player plays, so the disc must outlive the next choice.
function Phone.keepDisc()
  love.filesystem.createDirectory(MOD .. "/colosseum")
  return os.rename(real(COPY), real(DISC)) and real(DISC) or nil
end

return Phone
