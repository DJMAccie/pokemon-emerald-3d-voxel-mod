-- Emerald 3D: check a ROM, unpack it in the worker thread, then boot. Own code on the GPL import parts. GPL-3.0.
io.stdout:setvbuf("line")
local CacheContract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local GameVersion = require("src.core.GameVersion")
local Importer = {}
Importer.__index = Importer

function Importer.isReady(version) return CacheContract.isReady(version, CacheFs) end

function Importer.new(onDone, opts)
  return setmetatable({ onDone = onDone, opts = opts or {}, status = "Drop your Emerald ROM here", progress = 0 }, Importer)
end

local function withPrefix(prefix, fn)
  local old = CacheFs.prefix
  CacheFs.prefix = prefix
  local ok, a, b = pcall(fn)
  CacheFs.prefix = old
  if not ok then return nil, a end
  return a, b
end

function Importer:fail(text) self.job = nil; self.status = tostring(text); print("[import] " .. self.status); if os.getenv("POKEPORT_IMPORT_ONLY") == "1" then love.event.quit(1) end end

function Importer:startPath(path)
  local f, err = io.open(path, "rb")
  if not f then return self:fail(err) end
  local data = f:read("*a"); f:close()
  self:startData(data)
end

function Importer:startData(data)
  local sha1 = love.data.encode("string", "hex", love.data.hash("sha1", data))
  local version = GameVersion.forSha1(sha1)
  if version ~= "emerald" then return self:fail("This is not a Pokemon Emerald ROM (" .. sha1 .. ")") end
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
  self.job = { thread = thread, version = version, prefix = prefix, sha1 = sha1, progress = progress, result = result }
end

function Importer:update()
  local job = self.job
  if not job then return end
  local m = job.progress:pop()
  while m do self.status, self.progress = m.stage, m.progress / m.total; m = job.progress:pop() end
  local res = job.result:pop()
  if not res then
    local err = job.thread:getError()
    if err then self:fail(err) end
    return
  end
  if not res.ok then return self:fail(res.error) end
  local ok, err = withPrefix(job.prefix, function() return CacheContract.publish(job.version, CacheFs, job.sha1) end)
  if not ok then return self:fail(err) end
  self.job = nil
  self.onDone(job.version)
end

function Importer:draw()
  local w, h = love.graphics.getDimensions()
  love.graphics.clear(.05, .07, .06)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(self.status, 0, h / 2 - 20, w, "center")
  love.graphics.rectangle("line", w * .25, h / 2 + 10, w * .5, 8)
  love.graphics.rectangle("fill", w * .25, h / 2 + 10, w * .5 * self.progress, 8)
end

function Importer:filedropped(file)
  if self.job then return end
  file:open("r"); local data = file:read(); file:close()
  self:startData(data)
end

for _, name in ipairs({ "keypressed", "textinput", "mousepressed", "mousereleased", "mousemoved", "touchpressed",
  "touchmoved", "touchreleased", "gamepadpressed", "gamepadreleased", "gamepadaxis", "joystickpressed",
  "joystickreleased", "joystickaxis", "joystickhat", "wheelmoved", "focus" }) do
  Importer[name] = Importer[name] or function() end
end
return Importer
