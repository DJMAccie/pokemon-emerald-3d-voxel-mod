-- For roms_test and pages_test: the launcher without LOVE and without a ROM. The save folder is a table, unpacking is a thread that
-- the test finishes by hand. T.start(phone) gives a new launcher; T.files, T.nearby, T.booted and T.jobs show what it did. GPL-3.0.
package.path = "app/?.lua;gen1recomp/?.lua;" .. package.path
local T = { W = 1024, H = 768 }
local function nothing() end

-- a file = its text; a folder = the names that begin with it
local fs = {}
local function kids(path)
  local seen, list = {}, {}
  for name in pairs(T.files) do
    local kid = name:sub(1, #path + 1) == path .. "/" and name:sub(#path + 2):match("^[^/]+")
    if kid and not seen[kid] then seen[kid] = true; list[#list + 1] = kid end
  end
  return list
end
function fs.getInfo(path) if T.files[path] then return { type = "file", size = #T.files[path] } elseif #kids(path) > 0 then return { type = "directory" } end end
function fs.getDirectoryItems(path) return kids(path) end
function fs.read(path) return T.files[path] end
function fs.write(path, data) T.files[path] = data return true end
function fs.remove(path) T.files[path] = nil end
function fs.getSaveDirectory() return "/save" end
fs.createDirectory = function() return true end

local font = { getWidth = function(_, text) return #text:gsub("[\128-\191]", "") * 6 end, setFilter = nothing }      -- the real one is 6 wide for every letter
function font:getWrap(text, width)
  local lines, line, most = {}, "", math.floor(width / 6)
  for word in text:gmatch("%S+") do
    if line ~= "" and #line + 1 + #word > most then lines[#lines + 1] = line; line = "" end
    line = line == "" and word or line .. " " .. word
  end
  if line ~= "" then lines[#lines + 1] = line end
  return width, lines
end

local function channel()
  local list = {}
  return { push = function(_, v) list[#list + 1] = v end, pop = function() return table.remove(list, 1) end, clear = function() list = {} end }
end

function T.start(phone, opts)
  for name in pairs(package.loaded) do if name:match("^src%.launcher%.") or name:match("^src%.import%.RomImporter") then package.loaded[name] = nil end end
  T.files["mods/emerald_3d_voxel_mod/manifest.json"] = '{"version":"0.3.2"}'
  T.files["emerald-3d.started"], T.files["emerald-3d.started-all"] = "1", "1"
  T.clock, T.down, T.booted, T.jobs, T.log, T.channels = 0, {}, nil, {}, {}, {}
  love = {
    filesystem = fs, window = { setTitle = nothing }, event = { quit = function(code) T.quit = code or 0 end },
    timer = { getTime = function() T.clock = T.clock + 1 return T.clock end },
    keyboard = { isDown = function(...) for _, key in ipairs({ ... }) do if T.down[key] then return true end end return false end },
    system = { getOS = function() return phone and "Android" or "OS X" end, openURL = function(url) T.url = url end, getClipboardText = function() return T.clip end,
      setClipboardText = function(text) T.clip = text end, pickFile = function() T.picked = true return true end },
    graphics = { newFont = function() return font end, getDPIScale = function() return T.dots or 1 end },
    data = { hash = function(_, data) return data end, encode = function(_, _, data) return data:match("sha1=(%x+)") or "00" end },
    thread = { getChannel = function(name) T.channels[name] = T.channels[name] or channel() return T.channels[name] end,
      newThread = function() return { getError = nothing, start = function(_, version, prefix, data) T.jobs[#T.jobs + 1] = { version = version, prefix = prefix, data = data } end } end },
  }
  package.loaded["src.core.SafeArea"] = { windowRect = function() return 0, 0, T.W, T.H end }
  package.loaded["src.core.TouchControls"] = {}
  package.loaded["src.core.FilePicker"] = { open = function(_, kind) T.asked = kind return T.path end }
  package.loaded["src.core.SaveData"] = { persistenceFs = function(real) return real or fs end, isPortable = function() return false end }
  package.loaded["src.core.Logger"] = { warn = nothing, info = nothing, error = nothing }
  package.loaded["src.mods.RequiredImports"] = { inspect = function() return { { present = T.files.stadium ~= nil } } end, importData = function(_, _, data) T.files.stadium = data return true end }
  package.loaded["src.import.CacheContract"] = { MARKER_PATH = "rom-cache.complete", isReady = function(version) return T.files[version .. "/rom-cache.complete"] ~= nil end,
    publish = function(version) if T.broken then return false, "broken" end T.files[version .. "/rom-cache.complete"] = "yes" return true end }
  package.loaded["src.net.Fetch"] = { get = function() end }
  package.loaded["mods.emerald_3d_voxel_mod.models.hoenn.job"] = { EXTENSIONS = { "iso" }, state = function() return T.models end, start = nothing,
    progress = function() local made, all = (T.models or ""):match("^(%d+)/(%d+)$") return made and made / all end }
  T.state = { phase = "off", players = {}, hosts = {}, door = "closed" }
  local function log(name, result) return function(...) T.log[#T.log + 1] = table.concat({ name, ... }, " ") return result end end
  T.nearby = { install = log("install"), go = log("go"), join = log("join", true), stop = log("stop"), openDoor = log("door"), closeDoor = log("shut"), setGame = log("game"),
    kept = function() return T.kept end, keep = function(on) T.kept = on end,
    joinCode = function(text) T.log[#T.log + 1] = "code " .. text return not text:find("X") or nil, "This code is not right. Check each letter and number." end,
    setName = function(text) T.name = text return #text > 2 or nil, "Names are 3 to 16 characters." end, name = function() return T.name or "RED#042" end, state = function() return T.state end }
  package.loaded["src.nearby.Nearby"] = T.nearby
  local I = require("src.import.RomImporter").new(function(version) T.booted = version end, opts or { launcher = true })
  T.I = I
  T.look()
  return I
end

function T.look() T.I.screen:layout(require("src.launcher.Pages")[T.I.page](T.I)) return T.I.screen end
function T.update(n) for _ = 1, n or 1 do T.I:update(1 / 30); T.look() end end
function T.finish(err) T.channels.e3d_result:push({ ok = not err, error = err }) T.update() end
function T.press(id) T.I:press(id) return T.look() end
-- a key of the keyboard, down and up again
function T.key(key) T.down[key] = true; T.I:keypressed(key); T.down[key] = nil; T.update() end

-- ROMs of our own making, with the start of a real one. The sha1 stands in the text, because no real ROM has our bytes.
local MB = 1024 * 1024
function T.gb(title, sha1, size) return ("\0"):rep(0x104) .. "\206\237\102\102" .. ("\0"):rep(0x134 - 0x108) .. (title .. ("\0"):rep(32)):sub(1, 32) .. "sha1=" .. (sha1 or "00") .. ("\1"):rep((size or MB) - 0x154 - 5 - #(sha1 or "00")) end
function T.gba(code, sha1) return ("\0"):rep(0xAC) .. code .. "01\150" .. ("\0"):rep(0x200 - 0xAC - #code - 3) .. "sha1=" .. (sha1 or "00") .. ("\1"):rep(16 * MB - 0x200 - 5 - #(sha1 or "00")) end
-- drop a file on the window
function T.drop(data, name)
  local at = 1
  T.I:filedropped({ open = function() return true end, close = nothing, getFilename = function() return name or "game" end, getSize = function() return #data end,
    read = function(_, n) local part = data:sub(at, at + n - 1); at = at + n return part end })
  T.look()
end
return T
