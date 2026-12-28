-- run from the engine folder: luajit peers/restart.lua <port> <rounds> <hard|early>. Kills workerd (kill -9) around a trade and starts it again.
local HERE = arg[0]:match("^(.*)/[^/]+$")
package.path = "./?.lua;./?/init.lua;" .. HERE .. "/../shim/?.lua;" .. package.path
love = require("tests.love_stub")
local socket = require("socket")
love.timer.getTime = socket.gettime
require("src.core.Logger").warn = function() end
local Ws = require("Ws2")
local port, rounds, how = tonumber(arg[1]), tonumber(arg[2]), arg[3]
local STATE = HERE .. "/../run/restart-" .. how
os.execute("rm -rf " .. STATE)
math.randomseed(os.time())
local pid
local function up()
  local p = io.popen(("PORT=%d; %s/../../meet/tools/workerd.sh %d %s > %s/../run/restart.log 2>&1 & echo $!"):format(port, HERE, port, STATE, HERE))
  p:read("*l") p:close()
  for _ = 1, 200 do
    local s = socket.tcp() s:settimeout(0.2)
    if s:connect("127.0.0.1", port) then s:close() break end
    socket.sleep(0.02)
  end
  p = io.open(HERE .. "/../run/pid-" .. port) pid = tonumber(p:read("*l")) p:close()
end
local function kill() print("KILL", pid) os.execute("ps -eo pid,ppid,args | grep [w]orkerd.serve.tools/bare-" .. port .. " | cut -c1-30; cat " .. HERE .. "/../run/pid-" .. port) os.execute("kill -9 " .. pid) end
local function client(name, id)
  package.loaded["src.online.Client"] = nil
  local C = require("src.online.Client")
  C.reset()
  C.configure({ relayAddress = "cloud", engineVersion = "0.4.20", platform = "test", connect = function() return Ws.new({ host = "127.0.0.1", port = port, path = "/play" }) end })
  C.ev = {}
  for _, e in ipairs({ "match_start", "trade_commit", "trade_abort", "error" }) do C.on(e, function(x) C.ev[#C.ev + 1] = { e, x } end) end
  local P = { engine = 3, version = "emerald", engineVersion = "0.4.20", apiVersion = 3, fingerprint = "abc", rulesetId = "g3_link", kind = "vanilla", rule = {} }
  C.connect({ name = name, profiles = { P }, presence = { where = "game", status = "idle", version = "emerald" } })
  C.avatar, C.P = { name = name, trainerId = id, gender = 0, version = "emerald", canLinkNationally = true }, P
  return C
end
local function saw(C, e) for _, x in ipairs(C.ev) do if x[1] == e then return x[2] end end end
local function wait(list, what, fn, sec)
  local stop = socket.gettime() + (sec or 8)
  while true do
    for _, C in ipairs(list) do C.update(0) end
    if fn() then return true end
    if socket.gettime() > stop then error("timeout: " .. what .. " " .. tostring(list[1].state()) .. " " .. tostring(list[1].error())) end
    socket.sleep(0.001)
  end
end
local function ask(room, digest)
  local w = Ws.new({ side = true, host = "127.0.0.1", port = port, path = "/play" })
  w:send({ type = "e3d_outcome", room = room, digest = digest })
  local stop = socket.gettime() + 3
  while socket.gettime() < stop do w:update() for _, m in ipairs(w:poll()) do if m.type == "e3d_outcome" then w:close() return m.outcome end end socket.sleep(0.001) end
end
local tally, old = {}, {}
for i = 1, rounds do
  if i == 1 then up() end
  local A, B = client("RED", 1), client("BLUE", 2)
  local both = { A, B }
  wait(both, "online", function() return A.state() == "online" and B.state() == "online" end)
  for _, C in ipairs(both) do C.queueDirect({ activity = "trade", auto = true, profile = C.P, avatar = C.avatar, preview = { 1 } }) end
  wait(both, "pair", function() return saw(A, "match_start") and saw(B, "match_start") end)
  local room, digest = A.room().room, ("%016x"):format(math.random(2 ^ 31))
  local a, b = A.roomSession(), B.roomSession()
  local sidA, sidB = A.sessionId(), B.sessionId()
  a:send({ type = "game3_trade_confirm", digest = digest })
  wait(both, "B hears A", function() return b:take("game3_trade_confirm") end)
  if how == "hard" then
    b:send({ type = "game3_trade_confirm", digest = digest }) B.update(0) B.update(0)       -- B says yes and is deaf from now on
    wait({ A }, "commit at A", function() return a:take("trade_commit") end)
  end
  kill()
  assert(not saw(B, "trade_commit"))
  local t0, seen = socket.gettime(), {}
  up()
  wait(both, "both see it", function() for i, C in ipairs(both) do if C.state() == "reconnecting" then seen[i] = true end end return seen[1] and seen[2] end, 15)
  wait(both, "back", function() return A.state() == "online" and B.state() == "online" end, 20)
  local back = socket.gettime() - t0
  assert(A.sessionId() ~= sidA and B.sessionId() ~= sidB and A.room() == nil and B.room() == nil, "a new hello, no room")
  local answer = ask(room, digest)
  tally[answer or "nothing"] = (tally[answer or "nothing"] or 0) + 1
  old[#old + 1] = { room, digest }
  if i == rounds then print(("back online %.2f s after the restart"):format(back)) end
  A.disconnect() B.disconnect()
end
local all = {}
for _, x in ipairs(old) do local o = ask(x[1], x[2]) or "nothing" all[o] = (all[o] or 0) + 1 end
local function show(t) local o = {} for k, v in pairs(t) do o[#o + 1] = k .. " x" .. v end return table.concat(o, ", ") end
print(how .. ": answers after each restart: " .. show(tally) .. "; all of them asked again at the end: " .. show(all) .. "; other digest: " .. tostring(ask(old[1][1], "00000000000000ff")) .. "; room of another host: " .. tostring(ask("r0123456789abcdef", old[1][2])))
kill()
