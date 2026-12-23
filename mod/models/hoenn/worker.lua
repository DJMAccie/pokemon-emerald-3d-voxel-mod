-- The thread of job.lua: one Pokemon Colosseum disc -> one model file per Pokemon.
require("love.filesystem")
local path, dropped = ... -- false: see resume()
local MOD = "mods/emerald_3d_voxel_mod"
local HERE = MOD .. "/models/hoenn/"
local UNFINISHED = MOD .. "/colosseum/unfinished" -- holds the path of the disc while the job runs
-- A phone cannot open a disc where it is, so the launcher makes this copy (app/src/launcher/Phone.lua). It goes away when the
-- models are there. Its full path is not kept: an update of the app moves the folder on an iPhone.
local COPY = MOD .. "/colosseum/disc.iso"
local ROOT = love.filesystem.getSaveDirectory() .. "/"
local Disc = love.filesystem.load(HERE .. "disc.lua")()
local Hsd = love.filesystem.load(HERE .. "hsd.lua")()
local Pack = love.filesystem.load(HERE .. "colo2dsm.lua")(Hsd)

-- The Pokemon of the first hours of Emerald go first, so that they are ready in time.
local EARLY = { 252, 255, 258, 261, 263, 265, 270, 273, 276, 278, 280, 283, 285, 287, 290, 293, 300, 304 }

local function tell(text)
  love.thread.getChannel("e3d_colosseum_state"):performAtomic(function(channel)
    channel:clear()
    channel:push(text)
  end)
end

-- The disc of a job that was cut off, or, while there are no models yet, the one in baseroms/.
local function resume()
  local fs = love.filesystem
  local last = fs.read(UNFINISHED)
  if last then return last == COPY and ROOT .. COPY or last end
  if #fs.getDirectoryItems(MOD .. "/colosseum/normal") > 0 then return nil end
  for _, name in ipairs(fs.getDirectoryItems(MOD .. "/baseroms")) do
    local extension = name:lower():match("%.(%w+)$")
    if extension == "iso" or extension == "gcm" or extension == "ciso" then
      local disc = MOD .. "/baseroms/" .. name
      return fs.getRealDirectory(disc) .. "/" .. disc
    end
  end
end

-- The game may read at any moment: a file appears under its own name only when it is complete.
local function save(name, bytes)
  local part = name .. ".part"
  local ok, why = love.filesystem.write(part, bytes)
  if ok and not os.rename(ROOT .. part, ROOT .. name) then -- Windows does not replace a file
    ok, why = love.filesystem.write(name, bytes)
    love.filesystem.remove(part)
  end
  if not ok then
    print("[colosseum] " .. tostring(why))
    error("The models could not be saved. Is the disk full?", 0)
  end
end

-- One entry per file to make, with its source names, best first: the plain name wins over
-- forms. A shiny (rare_<name>) is only made when there is a normal model.
local function plan(files)
  local groups, order, planned = { normal = {}, shiny = {} }, {}, {}
  for name, dex in love.filesystem.read(HERE .. "hoenn_names.json"):gmatch('"([%w_]+)"%s*:%s*(%d+)') do
    if files["pkx_" .. name .. ".fsys"] then
      local group = groups[name:find("^rare_") and "shiny" or "normal"]
      dex = tonumber(dex)
      group[dex] = group[dex] or {}
      table.insert(group[dex], name)
    end
  end
  local function add(look, dex)
    local names = groups[look][dex]
    if planned[look .. dex] or not (names and groups.normal[dex]) then return end
    planned[look .. dex] = true
    table.sort(names, function(a, b)
      local formA, formB = a:find("_", 1, true) ~= nil, b:find("_", 1, true) ~= nil
      if formA ~= formB then return formB end
      if #a ~= #b then return #a < #b end
      return a < b
    end)
    order[#order + 1] = { look = look, dex = dex, names = names }
  end
  for _, dex in ipairs(EARLY) do add("normal", dex) end
  for dex = 252, 386 do add("normal", dex) end
  for dex = 252, 386 do add("shiny", dex) end
  return order
end

local resumed, missing = not path, false
local function run()
  love.filesystem.createDirectory(MOD .. "/colosseum/normal")
  love.filesystem.createDirectory(MOD .. "/colosseum/shiny")
  love.filesystem.write(UNFINISHED, path == ROOT .. COPY and COPY or path)
  local file = io.open(path, "rb")
  local disc
  if file then
    disc = Disc.new(function(offset, length) file:seek("set", offset); return file:read(length) end)
  elseif dropped and dropped:open("r") then
    disc = Disc.new(function(offset, length) dropped:seek(offset); return (dropped:read(length)) end)
  else
    missing = true
    error(resumed and "Not finished. Choose the disc again." or "This file could not be read.", 0)
  end
  local categories = {}
  for id, kind in love.filesystem.read(HERE .. "move_categories.json"):gmatch('"(%d+)"%s*:%s*"(%a+)"') do
    categories[tonumber(id)] = kind
  end
  local files = disc:files()
  local order, made = plan(files), 0
  if #order == 0 then error("There are no models on this disc.", 0) end
  for i, item in ipairs(order) do
    if love.thread.getChannel("e3d_colosseum_stop"):pop() then return "stopped" end
    tell(("%d/%d"):format(i - 1, #order))
    for _, name in ipairs(item.names) do
      local ok, bytes = pcall(function()
        local raw = Disc.firstInArchive(disc:read(unpack(files["pkx_" .. name .. ".fsys"])))
        return Pack.convert(Hsd.read(raw, name), item.dex, categories)
      end)
      if ok then
        save(("%s/colosseum/%s/%03d.dsm"):format(MOD, item.look, item.dex), bytes)
        made = made + 1
        break
      end
      print(("[colosseum] %s: %s"):format(name, bytes))
    end
  end
  print(("[colosseum] %d of %d models"):format(made, #order))
  if made < #order then error(("%d models failed. Is the file complete?"):format(#order - made), 0) end
end

path = path or resume()
if not path then return end
local ok, why = pcall(run)
if why == "stopped" then return end
if not (missing and resumed) then love.filesystem.remove(UNFINISHED) end
if path == ROOT .. COPY then love.filesystem.remove(COPY) end
if not ok then print("[colosseum] " .. tostring(why)) end
tell(ok and "done" or "error: " .. tostring(why))
