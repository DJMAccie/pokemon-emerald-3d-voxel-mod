-- Helper of the tests of friends in the world: some games in one program, each with its own src/link3d/Friends.lua and Meet.lua, and a line between them that is
-- late, sometimes more and sometimes less. The maps and the walking are made up, there is no ROM. GPL-3.0.
package.path = "app/?.lua;app/tests/?.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;" .. package.path
local World = { now = 0, sides = {}, wait = { 2, 6 }, maps = {} }
love = love or { timer = { getTime = function() return World.now / 60 end } }
local Relay, Json = require("src.relay.Relay"), require("src.link.Json")
local DX, DY = { left = -1, right = 1 }, { up = -1, down = 1 }

-- the relay with our clock; who = a side
function World.start()
  World.relay = Relay.new({ now = function() return World.now / 60 end, wallMs = function() return World.now * 16 end, random = function(n) return math.random(0, n - 1) end, instance = "a1b2c3d4e5f60718", engineVersion = "0.4.20",
    log = function(text) error(text) end, drop = function(conn) conn.side.conn = nil end, ledger = { load = function() end, save = function() return true end },
    send = function(conn, line) local s = conn.side s.post[#s.post + 1] = { at = World.late(s, "arrives"), msg = Json.decode(line), conn = conn } end })
end
function World.late(s, key)                                     -- a time to arrive, never before the one before
  s[key] = math.max(s[key] or 0, World.now + math.random(World.wait[1], World.wait[2]))
  return s[key]
end

local function put(name, m) package.loaded[name] = m return m end
local function use(s) for name, m in pairs(s.mods) do package.loaded[name] = m end return s end
World.use = use

-- maps[id] = { w, h, near = { { id, ox, oy } } }
local function look(s, id)                                      -- like Map.load: the map, and what lies around it
  local map, M = World.maps[id], s.map
  M.current, M.world, M.neighborList, M._worldRoot = id, {}, {}, id
  for _, e in ipairs(map.near or {}) do
    M.world[#M.world + 1] = { id = e[1], ox = e[2], oy = e[3], def = s.game.data.maps[e[1]] }
    M.neighborList[#M.neighborList + 1] = { map = e[1] }
  end
end

function World.side(name, version, map, x, y)
  local P = { cellX = x, cellY = y, facing = "down", elevation = 3, stepFrames = 16 }
  local s = { name = name, post = {}, out = {}, P = P, said = {}, saves = 0, asked = {}, on = true, mods = {} }
  s.session = { version = version, gender = 0, party = { { species = 25, personality = 1, otId = 1 } } }
  s.game = { _frameSpeed = 1, data = { maps = setmetatable({}, { __index = function(_, id) local m = World.maps[id] return m and { id = id, width = m.w, height = m.h, midLayout = { width = m.w, height = m.h } } end }) } }
  s.map = { currentDef = function() return s.game.data.maps[s.map.current] end }
  s.nearby = { on = {}, say = function(msg)
    if not s.conn then return false end
    if msg then s.said[#s.said + 1] = msg s.out[#s.out + 1] = { at = World.late(s, "leaves"), line = Json.encode(msg), conn = s.conn } end
    return true
  end }
  local mods = s.mods
  mods["src.nearby.Nearby"] = s.nearby
  mods["src.core.game3.runtime"] = { _game = s.game, getSession = function() return s.session end }
  mods["src.core.game3.map"], mods["src.core.game3.player"] = s.map, P
  mods["src.core.game3.warp"] = { isBusy = function() return s.warping == true end }
  mods["src.core.game3.battle"] = { isActive = function() return s.battle == true end }
  mods["src.core.game3.collision"] = { isWalkable = function(cx) return cx ~= s.wall end, isWater = function() return false end, warpAt = function() end }
  mods["src.core.game3.ow_sprites"] = { avatars = function() return version ~= "firered" and version ~= "leafgreen" and {} or nil end, avatarGraphicsId = function(state, girl) return state .. (girl and "F" or "M") end,
    avatarState = function(p) return p.surfing and "SURFING" or p.underwater and "UNDERWATER" or p.biking and (p.bikeType == "acro" and "ACRO_BIKE" or "MACH_BIKE") or "NORMAL" end }
  mods["src.ui.game3.hud"] = { busy = function() return s.menu == true or s.battle == true end, startButtonAllowed = function() return not s.script and not s.warping end }
  mods["src.ui.game3.map_name_popup"] = { isActive = function() return s.popup == true end }
  look(s, map)
  use(s)
  for _, name in ipairs({ "Friends", "Meet", "Field3" }) do package.loaded["src.link3d." .. name] = nil end
  for _, name in ipairs({ "Friends", "Meet", "Field3" }) do mods["src.link3d." .. name] = require("src.link3d." .. name) end
  s.F, s.M, s.f3 = mods["src.link3d.Friends"], mods["src.link3d.Meet"], mods["src.link3d.Field3"]
  World.sides[#World.sides + 1] = s
  World.connect(s)
  return s
end

function World.connect(s)
  s.conn, s.post, s.out = nil, {}, {}
  local conn = World.relay:open({ ip = "10.0.0.1" })
  conn.side, s.conn = s, conn
  World.relay:line(conn, Json.encode({ type = "lobby_hello", protocol = 3, engineVersion = "0.4.20", name = s.name, profiles = {} }))
end
function World.cut(s) local conn = s.conn s.conn, s.post, s.out = nil, {}, {} if conn then World.relay:closed(conn) end end

-- keys: a list of steps { dir, frames, cells } or "wait N"; done while walking like the engine: a step ends and the next one begins in the same frame
function World.walk(s, list) for _, k in ipairs(list) do s.asked[#s.asked + 1] = k end end
function World.go(s, dir, n, frames) for _ = 1, n do s.asked[#s.asked + 1] = { dir, frames or 16 } end end
local function step(s)
  local P = s.P
  if P.moving then
    P.progress = P.progress + 1
    if P.progress >= P.stepFrames then
      P.cellX, P.cellY, P.moving, P.running, P.jumping = P.targetX, P.targetY, false, false, false
      if s.onStep then s.onStep(s) end
    end
  end
  local part = P.moving and P.progress / P.stepFrames or 0
  P.px, P.py = P.cellX * 16 + ((P.targetX or P.cellX) - P.cellX) * 16 * part, P.cellY * 16 + ((P.targetY or P.cellY) - P.cellY) * 16 * part
  local k = s.asked[1]
  if P.moving or not k then return end
  if type(k) == "number" then
    s.asked[1] = k > 1 and k - 1 or nil
    if k <= 1 then table.remove(s.asked, 1) end
    return
  end
  table.remove(s.asked, 1)
  if type(k) == "function" then return k(s) end
  P.facing = k[1]
  if k[2] == 0 then return end                                  -- only turns
  local n = k[3] or 1
  P.targetX, P.targetY, P.stepFrames, P.progress, P.moving = P.cellX + (DX[k[1]] or 0) * n, P.cellY + (DY[k[1]] or 0) * n, k[2], 0, true
  P.jumping, P.running = n > 1, k[2] == 8
end

-- the player goes on to another map: he stands on (x, y) there
function World.move(s, map, x, y) look(s, map) s.P.cellX, s.P.cellY, s.P.moving = x, y, false end

function World.frame(only)
  World.now = World.now + 1
  for _, s in ipairs(World.sides) do
    if s.on and (not only or only == s) then
      use(s)
      while s.out[1] and s.out[1].at <= World.now do local m = table.remove(s.out, 1) if m.conn == s.conn then World.relay:line(m.conn, m.line) end end
      while s.post[1] and s.post[1].at <= World.now and not World.stopped do
        local m = table.remove(s.post, 1)
        local fn = m.conn == s.conn and s.nearby.on[m.msg.type]
        if fn then fn(m.msg) end
      end
      local times = s.game._frameSpeed
      for _ = 1, times do s.F.tick() step(s) end
      s.nearby.frame()
      assert(not s.F.broken, "a mistake in Friends.lua, see above")
    end
  end
  if World.now % 3 == 0 then World.relay:tick() end
  if World.each then World.each() end
end
function World.run(n) for _ = 1, n do World.frame() end end

-- what s sees of the others, as rows: name -> row, and the number of rows
function World.see(s)
  use(s)
  local out, all = {}, {}
  local n = s.F.rows(all, 0)
  for i = 1, n do local r = all[i] if not r.mon then for _, f in ipairs(s.F.list) do if f.row == r then out[f.name] = r end end end end
  return out, n, all
end
return World
