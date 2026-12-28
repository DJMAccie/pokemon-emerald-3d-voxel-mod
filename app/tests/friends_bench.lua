-- What friends in the world cost per frame, for the player who sees them: the lines that come in, the walking, the rows for three passes and the names, without the drawing itself.
-- From the project root: luajit app/tests/friends_bench.lua, and with luajit -joff for a phone.
package.path = "app/tests/?.lua;" .. package.path
local W = require("friends_world")
local Json = require("src.link.Json")
local clock, FRAMES = os.clock, 6000
W.start() W.maps = { EM_A = { w = 100, h = 100, near = { { "EM_B", 0, -20 }, { "EM_C", 100, 0 }, { "EM_D", -20, 0 } } }, EM_B = { w = 100, h = 20 }, EM_C = { w = 20, h = 20 }, EM_D = { w = 20, h = 20 } }
local me = W.side("ME", "emerald", "EM_A", 50, 50)
for _, n in ipairs({ 0, 1, 7 }) do
  while #W.sides < n + 1 do
    local s = W.side("P" .. #W.sides, "emerald", "EM_A", 40 + #W.sides, 40)
    local function again() W.go(s, "right", 4, 8) W.go(s, "down", 4) W.go(s, "left", 4, 8) W.go(s, "up", 4) s.asked[#s.asked + 1] = again end
    again()
  end
  me.on = true W.run(120)
  me.F.sprite = function() return 1 end
  local rows, src, lines, total, most, heap = {}, { byVobj = {} }, 0, 0, 0, 0
  me.on = false                                                 -- from here on we do the frames of our own game
  for _ = 1, FRAMES do
    W.frame()
    W.use(me)
    local texts = {} for i, p in ipairs(me.post) do texts[i] = Json.encode(p.msg) me.post[i] = nil end lines = lines + #texts
    collectgarbage("stop")
    local kb, t = collectgarbage("count"), clock()
    for i = 1, #texts do local msg = Json.decode(texts[i]) local fn = me.nearby.on[msg.type] if fn then fn(msg) end end
    me.F.tick()
    for _ = 1, 3 do me.F.rows(rows, 0) end
    me.F.under(0, 0) me.F.tags(src)
    t = (clock() - t) * 1000
    heap = heap + collectgarbage("count") - kb
    collectgarbage("restart")
    while me.out[1] do W.relay:line(me.conn, table.remove(me.out, 1).line) end
    total, most = total + t, math.max(most, t)
  end
  assert(#me.F.list == n and not me.F.broken)
  print(("%d friends, jit %s: %.4f ms per frame, the slowest %.2f ms, %.2f KB of new memory per frame, %.1f lines per second"):format(n, jit and jit.status() and "on" or "off", total / FRAMES, most, heap / FRAMES, lines * 60 / FRAMES))
end
