-- luajit line_test.lua : one line against good and bad doors. The real sockets of this computer, no love.
io.stdout:setvbuf("line")
local P = arg[0]:match("^(.*)/test/")
package.path = P .. "/lib/?.lua;" .. (os.getenv("LUA_PATH_EXTRA") or "") .. package.path
for _, m in ipairs({ "Ws", "Steady", "Line" }) do package.preload["src.world." .. m] = loadfile(P .. "/lib/world/" .. m .. ".lua") end
local socket = require("socket")
local Line = require("src.world.Line")
math.randomseed(os.time())
local W = P .. "/test/work"
os.execute("rm -rf " .. W .. "; mkdir -p " .. W)
local pids = {}
local function sh(cmd) local f = io.popen(cmd) local s = f:read("*a") f:close() return s end
local function port(file) for _ = 1, 100 do local f = io.open(file) local n = f and f:read("*a") if f then f:close() end if n and #n > 0 then return tonumber(n) end socket.sleep(0.05) end error("no port " .. file) end
local function start(name, cmd) pids[#pids + 1] = sh(cmd .. " > " .. W .. "/" .. name .. ".log 2>&1 <> " .. (name == "echo" and "/dev/null" or W .. "/" .. name .. ".ctl") .. " & echo $!"):match("%d+") end
start("echo", "node " .. P .. "/frames/echo.js " .. W .. "/echo.port")
local echo = port(W .. "/echo.port")
local ctl = {}
local function door(name, opts)
  os.execute("mkfifo " .. W .. "/" .. name .. ".ctl")
  start(name, ([[node %s/tool/wan.js '{"to":%d,"ws":true,%s}' %s/%s.port]]):format(P, echo, opts, W, name))
  ctl[name] = io.open(W .. "/" .. name .. ".ctl", "w")
  return port(W .. "/" .. name .. ".port")
end
local function tell(name, text) ctl[name]:write(text .. "\n") ctl[name]:flush() end
local function new(ends, more)
  local o = { ends = ends, socket = socket, now = socket.gettime, random = function(n) return math.random(0, n - 1) end }
  for k, v in pairs(more or {}) do o[k] = v end
  return Line.new(o)
end
local function run(line, seconds, stop)                        -- { {what, ..., t = seconds after the start} }
  local t0, seen = socket.gettime(), {}
  while socket.gettime() - t0 < seconds do
    for _, e in ipairs(line:step(0.004)) do e.t = socket.gettime() - t0 seen[#seen + 1] = e if e[1] == stop then return seen end end
  end
  return seen
end
local function find(list, what) for _, e in ipairs(list) do if e[1] == what then return e end end end
local bad = 0
local function check(name, ok, note) if not ok then bad = bad + 1 end print((ok and "ok   " or "FAIL ") .. name .. (note and "  (" .. note .. ")" or "")) end
local function at(p) return { host = "127.0.0.1", port = p, path = "/play" } end

for say, want in pairs({ portal = "portal", full = "full", closed = "closed", old = "old" }) do
  local l = new({ at(door(say, '"delay":40,"say":"' .. say .. '"')) }) l:start()
  local e = find(run(l, 12, "fail"), "fail")
  check("the door says " .. say, e and e[2] == want, e and ("%s after %.2f s"):format(e[2], e.t)) l:stop()
end
local hang = door("hang", '"delay":40,"say":"hang"')
do local l = new({ at(hang) }) l:start() local e = find(run(l, 12, "fail"), "fail") check("the door never answers", e and e[2] == "slow", e and ("%s after %.2f s"):format(e[2], e.t)) l:stop() end
do local l = new({ at(1) }) l:start() local e = find(run(l, 12, "fail"), "fail") check("nothing listens there", e and e[2] == "slow", e and ("%s after %.2f s"):format(e[2], e.t)) l:stop() end
do local l = new({ { host = "no.such.name.invalid", port = 80, path = "/" } }, { ownAddress = function() return "10.0.0.1" end }) l:start() local e = find(run(l, 12, "fail"), "fail") check("the name is unknown", e and e[2] == "dns", e and e[2]) end
do local l = new({ { host = "no.such.name.invalid", port = 80, path = "/" } }, { ownAddress = function() end }) l:start() local e = find(run(l, 12, "fail"), "fail") check("no network", e and e[2] == "offline", e and e[2]) end

local good = door("good", '"delay":75')
do -- one bad way in (a port that a router eats), one good: the good one is used after NEXT, and first the next time
  local l = new({ at(hang), at(good) }) l:start()
  local e = find(run(l, 12, "open"), "open")
  check("second way in beside a dead first one", e ~= nil, e and ("open after %.2f s"):format(e.t))
  l:stop() l:start() e = find(run(l, 12, "open"), "open")
  check("the good way goes first the next time", e and e.t < 0.6, e and ("open after %.2f s"):format(e.t)) l:stop()
end
local function talk(l, n) l:send(('{"type":"echo","n":%d}'):format(n)) end
do -- Wi-Fi -> mobile: the own address changes
  local me = "10.0.0.1"
  local l = new({ at(good) }, { ownAddress = function() return me end }) l:start() run(l, 5, "open")
  talk(l, 1) check("an echo", find(run(l, 3, "data"), "data") ~= nil)
  me = "10.99.0.1" talk(l, 2)
  local seen = run(l, 6, "back") local weak, back = find(seen, "weak"), find(seen, "back")
  check("another network: back on the new one, nobody noticed", weak and weak[2] == "moved" and back ~= nil, back and ("moved seen after %.2f s, back %.2f s later"):format(weak.t, back.t - weak.t))
  local got = find(seen, "data") or find(run(l, 2, "data"), "data")
  check("the message of that moment is not lost", got ~= nil) l:stop()
end
local hole = door("hole", '"delay":75,"hole":true')
do -- the phone slept: the line is dead without a goodbye; wake() finds out quickly
  local l = new({ at(hole) }) l:start() run(l, 5, "open") tell("hole", "cut") run(l, 0.5)
  l:wake() talk(l, 3)
  local seen = run(l, 10, "back") local weak, back = find(seen, "weak"), find(seen, "back")
  check("dead line after sleep", weak and weak[2] == "silent" and back ~= nil, back and ("seen after %.2f s, back after %.2f s"):format(weak.t, back.t))
  check("... and the message arrives", find(run(l, 2, "data"), "data") ~= nil)
  tell("hole", "cut") talk(l, 4) seen = run(l, 25, "back") weak, back = find(seen, "weak"), find(seen, "back")
  check("dead line without a sign (nobody calls wake)", back ~= nil, back and ("seen after %.2f s, back after %.2f s"):format(weak.t, back.t)) l:stop()
end
do -- gone for longer than GRACE: the client hears it
  local l = new({ at(good) }) l:start() run(l, 5, "open") tell("good", "say closed") tell("good", "cut")
  local seen = run(l, 24, "lost") local e = find(seen, "lost")
  check("a break of more than 20 s is told", e and e.t > 19 and e.t < 22, e and ("%s after %.1f s"):format(tostring(e[2]), e.t))
  l:stop()
end
do -- how much does an idle line cost?
  local l = new({ at(hole) }) l:start() run(l, 5, "open")
  local c, t = os.clock(), socket.gettime()
  while socket.gettime() - t < 5 do l:step(0.015) end
  check("CPU of an idle line", (os.clock() - c) / 5 < 0.02, ("%.2f%% of one core"):format((os.clock() - c) / 5 * 100)) l:stop()
end
for _, f in pairs(ctl) do f:close() end
os.execute("kill " .. table.concat(pids, " "))
print(bad == 0 and "ALL OK" or bad .. " WRONG") os.exit(bad == 0 and 0 or 1)
