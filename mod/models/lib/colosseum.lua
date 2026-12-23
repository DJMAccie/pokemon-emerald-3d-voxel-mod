-- Pokemon Colosseum models for #252-386. hoenn/job.lua makes them from the
-- player's own Colosseum disc, also while the game already runs, as DSM5 packs in
-- this mod folder: colosseum/<variant>/<dex>.dsm. They flow through the
-- same Pack.parse -> Renderer path as the Stadium 2 packs, so the
-- Gen 3 stage draws Hoenn Pokemon with no further special casing.
local Job = require("mods.emerald_3d_voxel_mod.models.hoenn.job")
local Colosseum = {}
local modRef
local cache = {}
local present
local made -- the state of the job when `present` was read
Colosseum.FIRST, Colosseum.LAST = 252, 386

function Colosseum.bind(mod)
  modRef = mod
  cache, present = {}, nil
  if love and love.filesystem then Job.start() end
  return Colosseum
end

local function readOwn(path)
  if not (modRef and type(modRef.read) == "function") then return nil end
  local ok, bytes = pcall(modRef.read, modRef, path)
  if ok and type(bytes) == "string" and bytes ~= "" then return bytes end
  return nil
end

local function scan()
  local state = love and Job.state()
  if present ~= nil and state == made then return present end
  present, cache, made = {}, {}, state
  local ok, names = pcall(function() return modRef and modRef.list and modRef:list("colosseum/normal") end)
  if ok and type(names) == "table" then
    for _, name in ipairs(names) do
      local dex = tonumber(tostring(name):match("^(%d+)%.dsm$"))
      if dex then present[dex] = true end
    end
  end
  return present
end

function Colosseum.has(species)
  species = math.floor(tonumber(species) or 0)
  if species < Colosseum.FIRST or species > Colosseum.LAST then return false end
  local seen = scan()
  if next(seen) ~= nil then return seen[species] == true end
  -- no directory listing available: probe the file itself once
  if cache[species] == nil then
    cache[species] = readOwn(("colosseum/normal/%03d.dsm"):format(species)) or false
  end
  return cache[species] ~= false
end

function Colosseum.available()
  local seen = scan()
  if next(seen) ~= nil then return true end
  return Colosseum.has(Colosseum.FIRST) or Colosseum.has(255) or Colosseum.has(384)
end

function Colosseum.max()
  return Colosseum.available() and Colosseum.LAST or 251
end

-- Bytes of one pack; shiny falls back to the normal model when no rare_*
-- Colosseum model exists for the species. The second value is true then: the
-- model still needs its shiny colours (lib/shiny.lua).
function Colosseum.read(species, variant)
  species = math.floor(tonumber(species) or 0)
  if species < Colosseum.FIRST or species > Colosseum.LAST then return nil end
  local own = variant == "shiny" and readOwn(("colosseum/shiny/%03d.dsm"):format(species))
  if own then return own, false end
  return readOwn(("colosseum/normal/%03d.dsm"):format(species)), variant == "shiny"
end

return Colosseum
