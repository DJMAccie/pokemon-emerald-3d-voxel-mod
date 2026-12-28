-- The first start of Emerald 3D: copy what a player of the mod in gen1recomp already has. It only reads the old folder. GPL-3.0.
local OldSave = {}
local MOD = "mods/emerald_3d_voxel_mod/"        -- only ROM data from here: old mod files would hide the ones in the app

local function saves(list, version)
  for n = 1, 9 do list[#list + 1] = ("saves/%s/slot%d.lua"):format(version, n) end       -- the engine finds the slots on the disk itself
end

local function emerald()
  local list = {}
  saves(list, "emerald")
  list[#list + 1] = MOD .. "baseroms/stadium2.z64"
  for _, look in ipairs({ "normal", "shiny" }) do
    for dex = 252, 386 do list[#list + 1] = ("%scolosseum/%s/%d.dsm"):format(MOD, look, dex) end
  end
  return list
end

local function others()
  local list = {}
  for _, version in ipairs({ "red", "blue", "yellow", "gold", "silver", "crystal", "firered", "leafgreen", "ruby", "sapphire" }) do saves(list, version) end
  return list
end

local copied = {}                               -- the games that got a save just now
-- Copies what is not there yet and then writes `mark`, so it happens once. Returns the number of files and true, or not true: try again next time.
local function once(mark, list, from)
  local fs, n = love.filesystem, 0
  if fs.getInfo(mark) then return 0, true end
  for _, name in ipairs(list) do
    if not fs.getInfo(name) then
      local f, openErr, code = io.open(from .. "/" .. name, "rb")
      if not f and code ~= 2 then
        print("[old save] " .. name .. ": " .. tostring(openErr)); return n
      end
      if f then
        local data, readErr = f:read("*a"); f:close()
        if not data then print("[old save] " .. name .. ": " .. tostring(readErr)); return n end
        local made, dirErr = fs.createDirectory(name:match("^(.*)/"))
        if not made then print("[old save] " .. name .. ": " .. tostring(dirErr)); return n end
        local ok, err = fs.write(name, data)
        if not ok then fs.remove(name); print("[old save] " .. name .. ": " .. tostring(err)); return n end
        n = n + 1; copied[name:match("^saves/(%l+)/") or ""] = true
      end
    end
  end
  fs.write(mark, "1")
  return n, true
end

-- The engine finds the slots itself, but starts the first one: tell it which one he was playing.
local function active(from)
  local f = io.open(from .. "/options.lua", "rb")
  if not f then return end
  local SaveData = require("src.core.SaveData")
  local old = SaveData.decode(f:read("*a") or ""); f:close()
  for version, slots in pairs(type(old) == "table" and type(old.saveSlots) == "table" and old.saveSlots or {}) do
    local id = type(slots) == "table" and slots.active
    if copied[version] and type(id) == "string" and love.filesystem.getInfo(("saves/%s/%s.lua"):format(version, id)) then
      pcall(SaveData.listSlots, version)        -- first: without it the engine forgets the other slots
      pcall(SaveData.setActiveSlot, version, id)
    end
  end
end

-- Returns the number of copied files. `from` is for tests. The other games came later, so they have a mark of their own.
function OldSave.copy(from)
  from = from or love.filesystem.getSaveDirectory():gsub("[/\\]+$", ""):gsub("[^/\\]+$", "pokemon-love2d")
  local n, ok = once("emerald-3d.started", emerald(), from)
  if not ok then return n end
  n = n + once("emerald-3d.started-all", others(), from)
  active(from)
  return n
end

return OldSave
