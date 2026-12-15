-- Makes the 3D models of #252-386 from the player's own Pokemon Colosseum disc, in a thread
-- (worker.lua) that goes on while the player is already in the game. The launcher of the app
-- starts it with the disc it was given. The mod itself starts it without one: the worker then
-- looks for a job that was cut off, and for a disc image in baseroms/.
-- The models go to colosseum/normal|shiny/<dex>.dsm, next to baseroms/; see lib/colosseum.lua.
local Job = { EXTENSIONS = { "iso", "gcm", "ciso" } }

-- Channels, because the launcher and the game each load this file for themselves.
local function channel(name) return love.thread.getChannel("e3d_colosseum_" .. name) end

-- nil (nothing to do), "12/151", "done" or "error: <text for the player>".
function Job.state()
  return love.thread and channel("state"):peek()
end

function Job.progress()
  local made, all = (Job.state() or ""):match("^(%d+)/(%d+)$")
  return made and tonumber(made) / tonumber(all)
end

-- A thread that still runs keeps the game from closing well, so wait for it: one model at most.
local function stop()
  local thread = channel("thread"):peek()
  if not thread then return end
  channel("stop"):push(true)
  thread:wait()
end

-- `file` (a dropped File) is only used where the path cannot be opened.
function Job.start(path, file)
  local running = channel("thread"):peek()
  if running and running:isRunning() then return false end
  for _, name in ipairs({ "thread", "stop", "state" }) do channel(name):clear() end
  if path then channel("state"):push("0/1") end
  local thread = love.thread.newThread("mods/emerald_3d_voxel_mod/models/hoenn/worker.lua")
  channel("thread"):push(thread)
  thread:start(path or false, file)
  require("src.core.SessionLifecycle").registerProcessShutdown(stop)
  return true
end

return Job
