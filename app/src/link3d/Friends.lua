-- Emerald 3D: friends who play near you walk in your world too, on your map and on the maps beside it, with their first POKéMON behind them.
-- Only a picture. They are added to the list of what is drawn, never to the objects of the game: nobody bumps into them, no trainer sees them, no save has them.
-- The relay passes their steps on (src/relay/Here.lua). The mod gives the POKéMON their sprites (mod/lib/Gen3Friends.lua). GPL-3.0.
local Limits = require("src.relay.Limits")
local Meet = require("src.link3d.Meet")
local Nearby = require("src.nearby.Nearby")
local Step = require("src.relay.Step")
require("src.ui.game3.link_tags")                               -- the engine only draws names when this is there
local Friends = { list = {}, now = 0 }                          -- now: 1/60 seconds that have passed, also when the game runs faster
local BUFFER, FAR, SHOWN, MOST, WAITING = 9, 4, 8, 32, 40       -- 1/60 s that he walks behind; cells; friends on the screen; friends; steps that may wait
local HERE, STAND, LOST = 300, 4, 600                           -- 1/60 s: say again where we are, he stands still, wait for him after the host changed
local LEGS = { walk = 16, run = 8, mach = 4, acro = 6, surf = 16, dive = 16 }      -- frames of one step of the legs
local STATE = { walk = "NORMAL", run = "NORMAL", mach = "MACH_BIKE", acro = "ACRO_BIKE", surf = "SURFING", dive = "UNDERWATER" }
local KANTO = { walk = 0, run = 0, mach = 1, acro = 1, surf = 2, dive = 2 }
local GO = { SURFING = "surf", UNDERWATER = "dive", ACRO_BIKE = "acro", MACH_BIKE = "mach" }
local DX, DY = { left = -1, right = 1 }, { up = -1, down = 1 }

local list, near, number = Friends.list, {}, 0
local sent, bucket, beat, still = {}, {}, 0, 0                  -- what the others know of us; frames without a tick; frames that we stand
local lead = { at = -1e9 }

local function engine(name) return package.loaded["src.core.game3." .. name] end
local function game() local s = engine("runtime").getSession() return s and s.version or "" end

-- ------------------------------------------------------------------ places

-- Emerald, Ruby and Sapphire share a land, FireRed and LeafGreen another. A key names the same map in all games of one land.
local function keyOf(map)
  if game() == "firered" or game() == "leafgreen" then return "K_" .. map end
  return "H_" .. map:gsub("^%u%u_", "")
end
local function mapOf(key)
  if game() == "firered" or game() == "leafgreen" then return key:match("^K_(.+)$") end
  local name = key:match("^H_(.+)$")
  return name and engine("map").current:sub(1, 3) .. name
end

-- Where a map lies, seen from ours, in cells; nil = not in sight. The engine's list starts at the map where it was made, that can be the one before.
local function lies(map)
  local Map = engine("map")
  if not map or map == Map.current then return map and 0, map and 0 end
  local root, x, y, hx, hy = Map._worldRoot or Map.current, nil, nil, nil, nil
  if map == root then x, y = 0, 0 elseif Map.current == root then hx, hy = 0, 0 end
  for _, e in ipairs(Map.world or {}) do
    if e.id == map then x, y = e.ox, e.oy elseif e.id == Map.current then hx, hy = e.ox, e.oy end
  end
  if x and hx then return x - hx, y - hy end
end

local function gap(a, b)                                        -- cells between two steps; nil = no way that we can see
  if a.map == b.map then return math.abs(b.x - a.x) + math.abs(b.y - a.y) end
  local ax, ay = lies(a.map)
  local bx, by = lies(b.map)
  return ax and bx and math.abs(b.x + bx - a.x - ax) + math.abs(b.y + by - a.y - ay) or nil
end

-- ------------------------------------------------------------------ what we hear

local function row(id) return { virtualId = id, friend = true, visible = true, passable = true, elevation = 3, facing = "down", stepFrames = 16, animClock = 0 } end

local function gfx(m)
  local Ow, Family = require("src.core.game3.ow_sprites"), require("src.core.game3.link.family")
  local avatars = Ow.avatars()
  if not avatars then return KANTO[m.go] + (m.girl and 7 or 0) end
  if STATE[m.go] == "NORMAL" and game() == "emerald" and m.game ~= "emerald" then return (Family.linkPlayerGfx("emerald", m.game, m.girl and 1 or 0)) end      -- the clothes of RUBY and SAPPHIRE
  return Ow.avatarGraphicsId(STATE[m.go], m.girl, avatars)
end

local function remove(f)
  for i, other in ipairs(list) do if other == f then table.remove(list, i) break end end
  for i = #near, 1, -1 do near[i] = nil end
  if f.m and Friends.now - (sent.moved or 0) > 120 then Meet.left(f.name) end      -- not when we are the one who went away
end

local function clean(name) return ((Limits.name(name) or ""):gsub("[^\32-\126]", ""):gsub("[{}\\]", ""):sub(1, 16)) end

function Nearby.on.lobby_welcome()                              -- another host, or back at this one: everybody says hello again
  sent.map = nil
  for _, f in ipairs(list) do
    f.id, f.lost = nil, Friends.now + LOST
    for i = f.first, f.last do f.q[i] = nil end
    f.first, f.last = 1, 0
  end
end

local function push(f, m)
  if f.last - f.first >= WAITING then for i = f.first, f.last do f.q[i] = nil end f.first = f.last + 1 end      -- the last one is enough
  f.last = f.last + 1
  f.q[f.last] = m
end

function Nearby.on.e3d_here(msg)
  local id, f = msg.id, nil
  if type(id) ~= "string" or #id > 16 then return end
  for _, other in ipairs(list) do if other.id == id then f = other end end
  if msg.map == nil then
    if f then push(f, { gone = true }) end
    return
  end
  local m, name = Step.read(msg), clean(msg.name)
  if not m or name == "" or not engine("map") or not engine("map").current then return end
  m.map, m.at = mapOf(m.map), Friends.now
  if not m.map then return end
  for _, other in ipairs(f and {} or list) do if other.lost and other.name == name then f = other end end      -- the same friend at a new host
  if not f then
    if #list >= MOST then return end
    number = number + 1
    f = { name = name, q = {}, first = 1, last = 0, row = row("friend" .. number), pet = row("friendpet" .. number), tag = {}, flip = false, rest = 0 }
    f.pet.mon = f
    list[#list + 1] = f
  end
  f.id, f.lost, f.name, f.tag.name = id, nil, name, name
  push(f, m)
end

-- ------------------------------------------------------------------ how he walks

local function dress(f, m)                                      -- what he looks like from this step on
  local r, p = f.row, f.pet
  r.graphicsId, r.elevation, r.stepFrames, f.tag.kind = gfx(m), m.z, LEGS[m.go], m.busy
  p.elevation = m.z
  if m.mon ~= f.mon or m.shiny ~= f.shiny or m.form ~= f.form then f.mon, f.shiny, f.form, f.asked = m.mon, m.shiny, m.form, nil end
  f.m, f.go, f.still = m, m.go, not m.n
end

local function put(f, m)                                        -- he is there at once, or one step before it when he walks; his POKéMON comes out when he walks
  dress(f, m)
  local x, y = m.x, m.y
  if m.n then x, y = x - (DX[m.face] or 0), y - (DY[m.face] or 0) end
  f.cx, f.cy, f.x, f.y, f.px, f.py, f.len, f.pace = x, y, x * 16, y * 16, x * 16, y * 16, nil, 1
  f.row.facing, f.pet.facing, f.row.raiseY = m.face, m.face, 0
end

local function take(f)                                          -- the next word of him; false = we have to wait
  local q, m = f.q, f.m
  local new = q[f.first]
  if not new then return false end
  if new.gone then
    if f.last > f.first then q[f.first], f.first = nil, f.first + 1 return true end      -- and he is back already
    remove(f)
    return false
  end
  local age = Friends.now - new.at
  if (not m or f.still and new.n) and age < BUFFER then return false end      -- he starts: wait a little, so that the next step is here in time
  local cells, time, before, last = 0, 0, m, f.first
  for i = f.first, f.last do
    local b = q[i]
    if b.gone then break end
    local d = before and gap(before, b) or 1e9
    cells, time, before, last = cells + d, time + d * (b.n or 8), b, i
  end
  local n = new.n or 8
  if cells > FAR + BUFFER / n then                              -- too far behind, or it is another place
    for i = f.first, last do q[i] = nil end
    f.first = last + 1
    put(f, before)
    if not m then Meet.came(f.name) end
    return true
  end
  q[f.first], f.first = nil, f.first + 1
  if new.map ~= m.map then                                      -- he walked to the next map: the same place, seen from there
    local ax, ay = lies(m.map)
    local bx, by = lies(new.map)
    local x, y = ax - bx, ay - by
    f.cx, f.cy, f.x, f.y, f.px, f.py = f.cx + x, f.cy + y, f.x + x * 16, f.y + y * 16, f.px + x * 16, f.py + y * 16
  end
  -- a bit faster when more waits than the buffer, a bit slower when the buffer is empty
  f.pace = age < BUFFER / 2 and .94 or math.max(1, math.min(4, time / (gap(m, new) * n + BUFFER)))
  dress(f, new)
  if f.cx == new.x and f.cy == new.y then f.row.facing = new.face end
  return true
end

local function begin(f)                                         -- one cell on the way to where he is
  local m = f.m
  local dx, dy = m.x - f.cx, m.y - f.cy
  local far = math.abs(dx) + math.abs(dy)
  if not (m.hop and far <= 2 and dx * dy == 0) then
    if dx ~= 0 and (dy == 0 or not DX[m.face]) then dy = 0 elseif dy ~= 0 then dx = 0 end      -- a corner that we missed: the way he looks comes last
    dx, dy = dx > 0 and 1 or dx < 0 and -1 or 0, dy > 0 and 1 or dy < 0 and -1 or 0
  end
  local r, p = f.row, f.pet
  if f.px ~= f.x or f.py ~= f.y then p.facing = f.x > f.px and "right" or f.x < f.px and "left" or f.y < f.py and "up" or "down" end
  r.facing = far > 1 and not m.hop and (dx > 0 and "right" or dx < 0 and "left" or dy < 0 and "up" or "down") or m.face
  f.sx, f.sy, f.fx, f.fy, f.gx, f.gy, f.t = f.x, f.y, f.px, f.py, f.x + dx * 16, f.y + dy * 16, 0
  f.cx, f.cy, f.hop, f.flip = f.cx + dx, f.cy + dy, m.hop, not f.flip
  f.len = (m.n or 8) * (math.abs(dx) + math.abs(dy)) / f.pace
end

local function walk(f, t)
  repeat
    if not f.len then
      if f.m and (f.cx ~= f.m.x or f.cy ~= f.m.y) then begin(f) elseif not take(f) then break end
    end
    if f.len then
      local use = math.min(t, f.len - f.t)
      f.t, t = f.t + use, t - use
      local part = f.t / f.len
      f.x, f.y, f.px, f.py = f.sx + (f.gx - f.sx) * part, f.sy + (f.gy - f.sy) * part, f.fx + (f.sx - f.fx) * part, f.fy + (f.sy - f.fy) * part
      f.row.raiseY, f.row.animClock, f.rest = f.hop and -48 * part * (1 - part) or 0, part * f.row.stepFrames, 0
      if part > .9999 then f.x, f.y, f.px, f.py, f.len, f.row.raiseY = f.gx, f.gy, f.sx, f.sy, nil, 0 end
    end
  until t < .0001
  if not f.m then return end
  f.rest = f.rest + t
  local r, p = f.row, f.pet
  r.moving = f.len ~= nil or f.rest < 3 and not f.still         -- between two steps the legs go on
  r.running = f.go == "run" and r.moving and (r.animClock < 5 and 0 or 1) or nil      -- which of the two pictures of a run
  r.stepFlip = f.flip
  p.moving, p.animClock, p.stepFlip = r.moving, f.len and f.t / f.len * 16 or 0, f.flip
end

-- ------------------------------------------------------------------ what is drawn

local function distance(f)
  local x, y = lies(f.m and f.m.map)
  local P = engine("player")
  return x and math.abs(f.cx + x - P.cellX) + math.abs(f.cy + y - P.cellY) or 1e9
end
local function closer(a, b) return a.far < b.far end
local function choose()                                         -- the nearest eight
  for i = #near, 1, -1 do near[i] = nil end
  for i, f in ipairs(list) do f.far, near[i] = distance(f), f end
  table.sort(near, closer)
  for i = #near, SHOWN + 1, -1 do near[i] = nil end
end
local function shown() if #list > SHOWN and not near[1] then choose() end return #list > SHOWN and near or list end

-- Ruby and Sapphire are a bit different from Emerald: only a map of the same size counts, and nobody is drawn where our map has a wall.
local function fits(f)
  if f.m.game == game() then return true end
  local w, h = require("src.core.game3.connections").sizeOf(engine("runtime")._game.data.maps[f.m.map])
  if w ~= f.m.w or h ~= f.m.h then return false end
  local C = engine("collision")
  return f.m.map ~= engine("map").current or C.isWalkable(f.cx, f.cy) or C.isWater(f.cx, f.cy) or C.warpAt(f.cx, f.cy) ~= nil
end

local function set(r, x, y)
  r.px, r.py = math.floor(x + .5), math.floor(y + .5)
  r.cellX, r.cellY = math.floor(r.px / 16 + .5), math.floor(r.py / 16 + .5)
  return r
end

-- What walks behind him, or carries him: only the mod has these sprites.
local function pet(f, r, p)
  if not f.mon or not Friends.sprite then return end
  if f.go == "surf" then return Friends.mount(f, r, p) end
  if f.go == "dive" or f.px == f.x and f.py == f.y then return end
  if not f.asked or Friends.now - f.asked > 60 then f.asked, f.gid = Friends.now, Friends.sprite(f.mon, f.shiny, f.form) end      -- the 3D model may be ready later than the icon
  p.graphicsId = f.gid
  return f.gid
end

-- Adds everybody in sight to the list of Objects.forDraw, for the 2D and the 3D view.
function Friends.rows(out, n)
  for _, f in ipairs(shown()) do
    local x, y = lies(f.m and f.m.map)
    f.seen = x ~= nil and fits(f)
    if f.seen then
      local r, p, surf = set(f.row, f.x + x * 16, f.y + y * 16), f.pet, f.go == "surf"
      p.raiseY, p.scale, p.pull, p.carries, r.setBack = 0, nil, nil, nil, nil
      if surf then                                              -- it floats where he is, or where he jumps to
        local jump = f.len and f.hop
        p.raiseY, p.facing = math.floor(math.abs(Friends.now / 16 % 4 - 2)), r.facing      -- up and down with the waves
        r.raiseY = jump and -48 * (f.t / f.len) * (1 - f.t / f.len) or p.raiseY
        set(p, (jump and f.gx or f.x) + x * 16, (jump and f.gy or f.y) + y * 16)
      else set(p, f.px + x * 16, f.py + y * 16) end
      f.ridden = surf
      if pet(f, r, p) then
        n = n + 1; out[n] = p
        f.ridden = false
      end
      n = n + 1; out[n] = r
    end
  end
  return n
end

-- 2D: what carries him over the water, under everybody
function Friends.under(camX, camY)
  for _, f in ipairs(shown()) do
    if f.seen and f.ridden then engine("field_effects").drawSurfBlob(f.pet.px - 8 - camX, f.pet.py - 8 + f.pet.raiseY - camY, f.row.facing, 0) end
  end
end

-- The names, for link_tags.lua: nil = nobody
function Friends.tags(src)
  local any
  for _, f in ipairs(shown()) do if f.seen then src.byVobj[f.row.virtualId], any = f.tag, src end end
  return any
end

function Friends.at(x, y)                                       -- who stands (or arrives) on this cell of our map
  for _, f in ipairs(shown()) do
    if f.seen and math.abs(f.row.px - x * 16) + math.abs(f.row.py - y * 16) < 12 then return f end
  end
end

-- ------------------------------------------------------------------ what we tell

local function mine(P)                                          -- the POKéMON in front of the party, looked up once a second
  if Friends.now - lead.at < 60 then return end
  lead.at = Friends.now
  local mon, Runtime = nil, engine("runtime")
  if Friends.lead then mon = Friends.lead(Runtime._game) else
    for _, m in ipairs(Runtime.getSession().party or {}) do if not mon and not (m.isEgg or m.egg) then mon = m end end
  end
  lead.mon, lead.shiny, lead.form = nil, nil, nil
  if not mon then return end
  lead.mon, lead.shiny = tonumber(mon.species), require("src.core.game3.summary_data").isShiny(mon) or nil
  if lead.mon == 201 then lead.form = (require("src.core.game3.pokemon").unownLetter(mon.personality) or 0) + 1 end
end

-- The same map is not the same place for two players here, or the engine shows the others itself.
local function apart(map)
  return map:find("UNION_ROOM", 1, true) or map:find("SECRET_BASE", 1, true) or map:find("PYRAMID", 1, true) or require("src.core.game3.link.link_players").isLinkRoom(map)
end

local function leave()                                          -- not in the world: a link room, the title screen
  if sent.map then Nearby.say({ type = "e3d_here" }) end
  sent.map = nil
  for i = #list, 1, -1 do list[i] = nil end
end

local function tell(speed)
  local P, Map, Runtime = engine("player"), engine("map"), engine("runtime")
  local map, moving = Map.current, P.moving == true
  if (P.visible == false or map ~= sent.id and not moving) and engine("warp") and engine("warp").isBusy() then      -- he is inside the door
    if sent.map then Nearby.say({ type = "e3d_here" }) sent.map, sent.moved = nil, Friends.now end
    return
  end
  if type(map) ~= "string" or apart(map) then return leave() end
  still = moving and 0 or still + 1
  if P.visible == false or not moving and still < STAND and map == sent.id and P.cellX == sent.x and P.cellY == sent.y and P.facing == sent.face then return end
  mine(P)
  local x, y = moving and P.targetX or P.cellX, moving and P.targetY or P.cellY
  local cells = math.max(1, math.abs(x - P.cellX) + math.abs(y - P.cellY))
  local n = moving and math.max(1, math.min(64, math.floor((P.stepFrames or 16) / cells / speed + .5))) or nil
  local go = GO[require("src.core.game3.ow_sprites").avatarState(P)] or P.surfHopping and "surf" or P.running and "run" or "walk"
  local busy = engine("battle") and engine("battle").isActive() and "battle" or nil
  local new = map ~= sent.id or not sent.map
  if map ~= sent.id then sent.moved = Friends.now end
  local late = Friends.now - (sent.at or 0) > HERE
  if not (new or late) then
    if #list == 0 then return end                               -- nobody here: not a word
    if x == sent.x and y == sent.y and P.facing == sent.face and go == sent.go and n == sent.n and busy == sent.busy and lead.mon == sent.mon and lead.shiny == sent.shiny and lead.form == sent.form then return end
  end
  if not Limits.take(bucket, 1, 11, 4, Friends.now / 60) then return end      -- under the limit of the relay: the next frame tells more
  local around
  if new then around = {} for _, e in ipairs(Map.neighborList or {}) do around[#around + 1] = keyOf(e.map) end end
  local w, h = require("src.core.game3.connections").sizeOf(Map.currentDef())
  local gender = Runtime.getSession().gender
  if Nearby.say({ type = "e3d_here", map = keyOf(map), w = w, h = h, x = x, y = y, z = P.elevation, face = P.facing, go = go, n = n, hop = P.jumping or P.surfHopping or P.dismounting or nil, busy = busy,
    game = game(), girl = gender == 1 or gender == "female" or nil, mon = lead.mon, form = lead.form, shiny = lead.shiny, around = around }) then
    sent.map, sent.id, sent.at, sent.x, sent.y, sent.face, sent.go, sent.n, sent.busy, sent.mon, sent.shiny, sent.form = true, map, Friends.now, x, y, P.facing, go, n, busy, lead.mon, lead.shiny, lead.form
  end
end

-- ------------------------------------------------------------------ the clock

function Friends.tick()                                         -- 60 times a second of the game, see app/assemble.sh
  local speed = engine("runtime")._game and engine("runtime")._game._frameSpeed or 1
  local online = Nearby.say()
  Friends.now, beat = Friends.now + 1 / speed, 0
  if not online and #list == 0 then return end
  if online then tell(speed) end
  for i = #list, 1, -1 do
    local f = list[i]
    if not online then f.lost = f.lost or Friends.now + LOST end      -- the line is cut: he waits a little where he is
    if f.lost and Friends.now > f.lost then remove(f) else walk(f, 1 / speed) end
  end
  if #list > SHOWN and (#near ~= SHOWN or Friends.now % 30 < 1 / speed) then choose() end
  Meet.tick(Friends)
end

function Nearby.frame()                                         -- every frame, also outside of the world: the player went back to the title screen
  beat = beat + 1
  if beat == 60 and (sent.map or #list > 0) then leave() end
end

function Friends.press() Meet.press(Friends) end
Friends.draw = Meet.draw
Meet.listen(Friends)

-- A mistake in here may never stop the game: then the friends stay away.
local function guard(list, name)
  local fn = list[name]
  list[name] = function(a, b)
    if Friends.broken then return nil end
    local ok, result = pcall(fn, a, b)
    if ok then return result end
    Friends.broken = true
    print("[friends] " .. tostring(result))
    pcall(leave)
  end
end
for _, name in ipairs({ "tick", "rows", "under", "tags", "press" }) do guard(Friends, name) end
for _, name in ipairs({ "lobby_welcome", "e3d_here", "e3d_ask", "e3d_answer", "e3d_off" }) do guard(Nearby.on, name) end

return Friends
