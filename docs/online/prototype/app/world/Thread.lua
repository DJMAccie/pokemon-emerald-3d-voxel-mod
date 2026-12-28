-- Emerald 3D: the thread that holds the line to the cloud. up: orders from the game, down: what happened. GPL-3.0.
-- orders: { "start" } { "send", text } { "wake" } { "stop" } { "quit" } { "beat" }
local up, down, ends, extra, asleep = ...
require("love.timer") require("love.data") require("love.math") require("love.system")
local Line = require("src.world.Line")
local tls = type(love.system.tlsOpen) == "function" and love.system or nil     -- Android has it; Windows with gen1tls.dll
local line = Line.new({
  ends = ends, extra = extra, socket = require("socket"), now = love.timer.getTime, tls = tls,
  random = function(n) return love.math.random(0, n - 1) end,
  sha1 = function(text) return love.data.hash("sha1", text) end,
})
local beat, busy = love.timer.getTime(), 0
while true do
  local order = up:pop()
  while order do
    local what = order[1]
    beat = love.timer.getTime()
    if what == "send" then line:send(order[2]) busy = beat
    elseif what == "start" then line:start(order[2])
    elseif what == "wake" then line:wake()
    elseif what == "stop" then line:stop()
    elseif what == "quit" then line:stop() return end
    order = up:pop()
  end
  local now = love.timer.getTime()
  -- The game does not run (phone in the background): hang up, so that the others see "away" and not a statue. The place is kept two minutes.
  if line.state ~= "off" and now - beat > (asleep or 20) then line:stop() down:push({ "lost", "asleep" }) end
  local events = line:step(line.state == "off" and 0.05 or now - busy < 3 and 0.004 or 0.015)
  for _, e in ipairs(events) do
    if e[1] == "data" then busy = now end
    down:push(e)
  end
end
