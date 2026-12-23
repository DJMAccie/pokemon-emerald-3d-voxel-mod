-- Voxel world mode

local B = { n = 0 }

local clock = (love and love.timer and love.timer.getTime) or os.clock

local deadline = math.huge
local buildCo = nil
local tickEvery = 32

function B.begin(co, seconds, pollEvery)
  buildCo = co
  deadline = clock() + seconds
  tickEvery = pollEvery == 4 and 4 or 32
  B.n = 0
end

function B.finish()
  buildCo = nil
  deadline = math.huge
  tickEvery = 32
end


function B.tick()
  local n = B.n + 1
  B.n = n
  if n % tickEvery ~= 0 then return end
  if buildCo and coroutine.running() == buildCo and clock() > deadline then
    coroutine.yield("budget")
  end
end

-- For slow loops: tick() only samples the clock 1 in 32 calls.
function B.check()
  if buildCo and coroutine.running() == buildCo and clock() > deadline then
    coroutine.yield("budget")
  end
end

-- Once per frame: the garbage collector. Left to itself LuaJIT clears the garbage of a whole build slice in one
-- frame (50-100 ms), so it stays stopped and runs in rounds that this function pays for, in KB of heap:
--   live     what was left after the last round
--   startAt  below this nothing happens at all (the pause)
--   finishAt the round is spread over the growth up to here
--   hardAt   the promise: past this the round is finished at once, so the heap stays under
--            max(256 MB, 1.5 * live + 64 MB) plus the garbage of one frame
-- "step" n does n+1 small steps (about 2 KB of marking each) and is true when a round ends. It also switches the
-- collector on again, hence the "stop" after it.
local MB = 1024
local STEP, KB_PER_STEP = 16, 20
local live, startAt, finishAt, hardAt
local running, done, work, last, flow = false, 0, 0, 0, 0
local idle, wrapped = 0, false
local sweeping, fresh = false, 0 -- new objects made while the old ones are cleared are not yet known to be garbage
B.gc = { rounds = 0 }

local function plan(kb)
  live = kb
  startAt = kb * 1.15 + 8 * MB
  finishAt = kb * 1.35 + 32 * MB
  hardAt = math.max(256 * MB, kb * 1.5 + 64 * MB)
  B.gc.live, B.gc.hard, B.gc.work = live, hardAt, work
end

-- The engine steps the collector too, after every update, and does a full collect past 256 MB (over a second on a
-- phone). It only gets its turn back when no world has been drawn for a while (battle, menu).
local function takeOver()
  wrapped = true
  local ok, Game3 = pcall(require, "src.core.Game3")
  local own = ok and type(Game3) == "table" and Game3.stepGC
  if type(own) ~= "function" then return end
  Game3.stepGC = function(...)
    idle = idle + 1
    if idle < 30 then return end
    if idle == 30 then
      Game3._gcNextKB = math.max(Game3._gcNextKB or 0, hardAt)
      collectgarbage("restart")
    end
    return own(...)
  end
end

function B.collect()
  local kb = collectgarbage("count")
  if not live then plan(kb); last = kb end
  if not wrapped then takeOver() end
  idle = 0
  local grown = math.max(0, kb - last)
  if sweeping then fresh = fresh + grown end
  flow = math.max(grown, flow + (grown - flow) / 16)
  if not running and kb > startAt then
    running, done, sweeping, fresh = true, 0, false, 0
    work = math.max(work, kb / KB_PER_STEP)
  end
  if running then
    local hard = kb > hardAt
    local left = math.max(work - done, work * .05)
    local steps = math.max(1, flow * left / math.max(finishAt - kb, 4 * MB))
    local late = love and love.timer and love.timer.getDelta and love.timer.getDelta() > 1 / 55
    local limit = (late and .001 or .002) + math.max(0, grown / MB - 1) * .001 -- a build slice pays for its own garbage
    if kb > finishAt then
      steps = math.huge
      limit = limit + .02 * (kb - finishAt) / math.max(1, hardAt - finishAt)
    end
    local stop = clock() + limit
    repeat
      done, steps = done + 1, steps - 1
      if collectgarbage("step", STEP) then
        running, work = false, done
        B.gc.rounds = B.gc.rounds + 1
        plan(math.max(1, collectgarbage("count") - fresh))
        sweeping = false
        break
      end
    until not hard and (steps <= 0 or clock() >= stop)
  end
  collectgarbage("stop")
  last = collectgarbage("count")
  if running and last < kb then sweeping = true end
end

return B
