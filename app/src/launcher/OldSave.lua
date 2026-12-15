-- The first start of Emerald 3D: copy what a player of the mod in gen1recomp already has. It only reads the old folder. GPL-3.0.
local OldSave = {}
local MOD = "mods/emerald_3d_voxel_mod/"        -- only ROM data from here: old mod files would hide the ones in the app

local function files()
  local list = {}
  for n = 1, 9 do list[n] = "saves/emerald/slot" .. n .. ".lua" end       -- the engine finds the slots on the disk itself
  list[#list + 1] = MOD .. "baseroms/stadium2.z64"
  for _, look in ipairs({ "normal", "shiny" }) do
    for dex = 252, 386 do list[#list + 1] = ("%scolosseum/%s/%d.dsm"):format(MOD, look, dex) end
  end
  return list
end

-- Returns the number of copied files. `from` is for tests.
function OldSave.copy(from)
  local fs = love.filesystem
  if fs.getInfo("emerald-3d.started") then return 0 end
  from = from or fs.getSaveDirectory():gsub("[/\\]+$", ""):gsub("[^/\\]+$", "pokemon-love2d")
  local n = 0
  for _, name in ipairs(files()) do
    local f = not fs.getInfo(name) and io.open(from .. "/" .. name, "rb")
    if f then
      local data = f:read("*a"); f:close()
      fs.createDirectory(name:match("^(.*)/"))
      local ok, err = fs.write(name, data)
      if not ok then fs.remove(name); print("[old save] " .. name .. ": " .. tostring(err)); return n end   -- again at the next start
      n = n + 1
    end
  end
  fs.write("emerald-3d.started", "1")
  return n
end

return OldSave
