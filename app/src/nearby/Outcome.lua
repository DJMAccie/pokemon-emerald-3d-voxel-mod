-- Emerald 3D: a trade was cut off between "both agree" and "done": did it happen? The engine asks this until it gets an answer (app/assemble.sh
-- puts it in src/core/game3/link/trade.lua). We ask the relay that we are connected to, our own books, and every device near us. GPL-3.0.
local Outcome = { SECONDS = 120 }                               -- how long one question may take: the host is often back after a minute, and the engine waits longer after each answer that failed
local Nearby = require("src.nearby.Nearby")
local KNOWN = { commit = true, abort = true, open = true }
local jobs = {}
local worker, idle                                              -- our own worker, when we are not online

local now = love and love.timer and love.timer.getTime or require("socket").gettime

local function ask(job)
  job.again = now() + 4
  if not Nearby.worker() and not worker then worker = Nearby.spawn() end
  (Nearby.worker() or worker).tell({ cmd = "outcome", room = job.room, digest = job.digest })
  local target = Nearby.target()
  if not target or job.target == target and job.net and not job.net.closed then return end
  if job.net then job.net:close() end
  job.target, job.net = target, Nearby.dial(target)
  if job.net then job.net:send({ type = "e3d_outcome", room = job.room, digest = job.digest }) end
end

local function settle(e)
  for job in pairs(jobs) do if job.room == e.room and job.digest == e.digest and KNOWN[e.outcome] then job.outcome = job.outcome or e.outcome end end
end
Outcome.heard = settle

function Outcome:send(_, _, _, opts)
  local p = opts and opts.params or {}
  local room, digest = tostring(p.room):lower(), tostring(p.digest):lower()
  if not (room:match("^r%x+$") and #room == 17 and digest:match("^%x+$") and #digest == 16) then return nil, "no trade" end
  local job = { room = room, digest = digest, over = now() + Outcome.SECONDS }
  jobs[job] = true
  ask(job)
  return job
end

function Outcome:poll(job)
  local net = job.net
  if net and not net.closed then
    net:update()
    for _, msg in ipairs(net:poll()) do if type(msg) == "table" and msg.type == "e3d_outcome" then settle(msg) end end
  end
  if job.outcome then return { status = "ok", code = 200, data = { outcome = job.outcome } } end
  if now() > job.over then return { status = "error", err = "nobody knows" } end      -- the engine asks again later
  if now() > job.again then ask(job) end
  return { status = "pending" }
end

function Outcome:release(job)
  if job.net then job.net:close() end
  jobs[job] = nil
end

function Outcome.update()                                       -- every frame
  if not worker then return end
  if worker.step then worker.step() end
  for _ = 1, 100 do
    local e = worker.next()
    if not e then break end
    if e.ev == "outcome" then settle(e) end
  end
  if next(jobs) then idle = now() elseif now() - idle > 3 then worker.tell({ cmd = "quit" }); worker = nil end
end

return Outcome
