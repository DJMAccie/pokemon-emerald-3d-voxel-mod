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

-- Once per frame. Left to itself LuaJIT clears the garbage of a whole build slice in one frame (50-100 ms);
-- here one small step per 2 KB of growth, for at most 3 ms. "stop" only lasts until the next step call.
local owed, last = 0, 0
function B.collect()
  owed = owed + math.max(0, collectgarbage("count") - last) / 2
  local stop = clock() + .003 * math.max(1, owed / 40000)
  while owed > 0 and clock() < stop do
    for _ = 1, 8 do collectgarbage("step", 0) end
    owed = owed - 8
  end
  last = collectgarbage("count")
  collectgarbage("stop")
end

return B
