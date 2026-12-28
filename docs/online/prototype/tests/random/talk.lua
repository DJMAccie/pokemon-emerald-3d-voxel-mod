-- talk.lua <gen> <port>: the row WONDER TRADE itself (Wonder.talk) with a made-up screen, first without a world, then with the real one, then with one that is down
local E = require("env") print2 = function(...) io.stdout:write(table.concat((function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end return t end)(...), " "), "\n") end
local D = "PROTOTYPE"
package.path = D .. "/app/?.lua;" .. package.path
local socket = require("socket") love.timer.getTime = socket.gettime
love.math = love.math or {} love.math.random = function(a, b) if b then return math.random(a, b) end return math.random(a) end
math.randomseed(os.time())
local Line, World, Link, Wonder = require("src.world.Line"), require("src.world.World"), require("src.world.Link"), require("src.link3d.Wonder")
local port, Txn = tonumber(arg[2]), E.Txn
local function world(p) Link.quit()
  local doors = p and { { host = "127.0.0.1", port = p } } or {}
  local line = Line.new({ ends = (function() local l = {} for i, e in ipairs(doors) do l[i] = { host = e.host, port = e.port, path = "/play" } end return l end)(), socket = socket, now = socket.gettime,
    random = function(n) return math.random(0, n - 1) end, extra = "X-E3D: 1\r\nX-E3D-Who: " .. ("%x"):format(math.random(1, 15)):rep(16) .. ("%016x"):format(math.random(2 ^ 31)) .. "\r\n" })
  local q = {}
  World.setup({ doors = doors, transport = {
    push = function(o) if o[1] == "send" then line:send(o[2]) elseif o[1] == "start" then line:start(o[2]) elseif o[1] == "wake" then line:wake() elseif o[1] == "stop" then line:stop() end end,
    pop = function() if #q == 0 then for _, e in ipairs(line:step(0)) do q[#q + 1] = e end end return table.remove(q, 1) end } })
end
local function visit(name, title)
  local disk = E.disk() E.current = disk Txn._applied, Txn._live, Txn._resolver = {}, {}, nil
  local v = E.versions[1]
  local game = E.finish(E.newGame(v, name, true)) for _ = 1, 3 do table.insert(E.party(game), E.mint(v)) end
  local adapter = Txn.newAdapter(game, v) assert(adapter:write())
  local ui, said, t0 = {}, {}, socket.gettime()
  function ui.say(text) said[#said + 1] = text:gsub("[\f\n]", " / ") end
  function ui.sure(text) ui.say(text .. " YES") return true end
  local n = 0 function ui.choose() n = n + 1 return n end
  function ui.no() end
  function ui.play(t) said[#said + 1] = "(animation: " .. tostring(t.trainer) .. ")" assert(t.sent and t.received and t.name) end
  function ui.wait(text, fn) ui.say(text) while true do Link.pump() if fn(1 / 60) then return end coroutine.yield() end end
  local co, before = coroutine.create(function() Wonder.talk(ui, adapter) end), #E.party(game)
  while coroutine.status(co) ~= "dead" do local ok, err = coroutine.resume(co) if not ok then error(debug.traceback(co, err)) end socket.sleep(1 / 60) end
  assert(#E.party(E.load(v)) == before and #Txn.readJournal(v) == 0)
  E.out(("%s  [%.1f s]"):format(title, socket.gettime() - t0)) for i, s in ipairs(said) do if i > 1 or title:find("^1") or title:find("^2") then print2("    " .. s) end end
end
world(nil) visit("ANNA", "1. no world in this app")
for i, n in ipairs({ "BERT", "CARL", "DORA", "FINN", "GINA", "HUGO" }) do world(port) visit(n, i + 1 .. ". the world") socket.sleep(0.2) end
world(1) visit("EMMA", "5. the world is down")
