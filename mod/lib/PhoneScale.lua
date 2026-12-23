-- PhoneScale: a phone draws the 3D world smaller when it cannot hold 60 frames a second, and blows it up sharply.
-- A computer always draws at full size. The buttons, menus and text come later, from the engine, at full size.
local V = ...
local M = {}
M.STEPS = { 1, .85, .72, .6 } -- of the width and of the height
M.LIMIT = .0175   -- seconds per frame: above this a second is bad
M.GOOD = .0170    -- a screen that holds a phone at 60 reads .0167
M.SETTLE = 1.5    -- after a new size, a new map or a pause nothing counts for this long
M.WAIT = 20       -- good seconds before a larger step is tried
M.WAIT_MAX = 600  -- each time that step fails within TRIAL seconds the wait grows threefold, up to this
M.TRIAL = 30
M.HOLD = 60       -- smaller did not help (the time is not in the pixels): stay at the larger size this long, and three
                  -- times as long after each next try on this map that did not help, up to WAIT_MAX
M.PIXELS = 1.6e6  -- the first size has at most this many pixels, but is never below step FIRST
M.FIRST = 3
M.force = tonumber(os.getenv and os.getenv("EMERALD_PHONE_SCALE") or nil) -- a fixed scale, also on a computer: to look at it

-- The step logic: no LÖVE, fed with frame times --------------------------------------------------------------------
local function empty(s) s.time, s.n, s.a, s.b, s.c = 0, 0, 0, 0, 0 end
function M.new(step)
  local s = { step = step or 1, settle = M.SETTLE, good = 0, bad = 0, hold = 0, holdFor = M.HOLD, age = 1e9, long = 0, wait = {} }
  for i = 1, #M.STEPS do s.wait[i] = M.WAIT end
  empty(s)
  return s
end
function M.pause(s) s.settle = M.SETTLE; s.long = 0; empty(s) end
function M.newMap(s) s.hold, s.holdFor = math.min(s.hold, M.HOLD), M.HOLD end
function M.first(w, h)
  for i = 1, M.FIRST - 1 do
    if w * h * M.STEPS[i] ^ 2 <= M.PIXELS then return i end
  end
  return M.FIRST
end

local function go(s, step)
  s.step, s.good, s.bad = step, 0, 0
  M.pause(s)
  return true
end
local function lower(s, mean)
  if s.age < M.TRIAL then s.wait[s.step] = math.min(M.WAIT_MAX, s.wait[s.step] * 3) end -- it was tried and it failed
  s.age = 1e9
  if not s.top then s.top, s.from = s.step, mean end
  if s.step < #M.STEPS then return go(s, s.step + 1) end
  local top, from = s.top, s.from
  s.top, s.from, s.bad = nil, nil, 0
  if top < s.step and mean > from * .95 then
    s.hold, s.holdFor = s.holdFor, math.min(M.WAIT_MAX, s.holdFor * 3)
    return go(s, top)
  end
end
-- One frame of dt seconds. True: s.step is new. limit: another frame time to hold (the player chose a lower rate).
function M.frame(s, dt, limit)
  if dt > .1 then -- a loading hitch or a closed menu; only many in a row are a slow phone
    s.long = s.long + 1
    if s.long < 5 then return false end
  else s.long = 0 end
  if s.settle > 0 then s.settle = s.settle - dt; return false end
  s.time, s.n = s.time + dt, s.n + 1
  if dt > s.a then s.a, s.b, s.c = dt, s.a, s.b
  elseif dt > s.b then s.b, s.c = dt, s.b
  elseif dt > s.c then s.c = dt end
  if s.time < 1 or s.n < 6 then return false end
  -- the average of this second without its three longest frames: those are hitches
  local span, mean = s.time, (s.time - s.a - s.b - s.c) / (s.n - 3)
  empty(s)
  limit = limit or M.LIMIT
  s.mean, s.age, s.hold = mean, s.age + span, s.hold - span
  if mean > limit then
    s.good = 0
    if s.hold > 0 then return false end
    s.bad = s.bad + (mean > limit * 1.15 and 2 or 1)
    return s.bad >= 2 and lower(s, mean) or false
  end
  if s.top then s.holdFor = M.HOLD end -- smaller did help
  s.bad, s.top, s.from = 0, nil, nil
  if mean > limit * M.GOOD / M.LIMIT then return false end
  s.good = s.good + span
  if s.age >= M.TRIAL and s.age < 1e8 then s.wait[s.step], s.age = M.WAIT, 1e9 end -- it holds: forget its failures
  if s.step > 1 and s.good >= s.wait[s.step - 1] then
    go(s, s.step - 1); s.age = 0
    return true
  end
  return false
end

-- In the game ------------------------------------------------------------------------------------------------------
local phone, state, last, lastW, lastH, lastPlace
function M.isPhone()
  if phone == nil then
    local os = love.system and love.system.getOS()
    phone = os == "Android" or os == "iOS"
  end
  return phone
end
local function limit()
  local cap = tonumber(require("src.core.FrameCap").current)
  return cap and cap > 0 and cap < 60 and 1.05 / cap or nil
end
-- The size to draw the scene of w x h at. place: the map; own: this picture chooses its own size (a battle);
-- skip: draw it smaller too, but do not judge the phone by it (a flight, a replay).
M.scaled = false
function M.size(w, h, place, own, skip)
  M.scaled = false
  if own or not (M.force or M.isPhone()) then last = nil; return w, h end
  local scale = M.force
  if not scale then
    local now = love.timer.getTime()
    if not state then state = M.new(M.first(w, h)) end
    if place ~= lastPlace then M.newMap(state) end
    if skip or not last or w ~= lastW or h ~= lastH or place ~= lastPlace then M.pause(state)
    else
      local before = state.step
      if M.frame(state, now - last, limit()) then
        print(string.format("[phone scale] %.2f -> %.2f at %.1f ms", M.STEPS[before], M.STEPS[state.step], state.mean * 1000))
      end
    end
    last, lastW, lastH, lastPlace = now, w, h, place
    scale = M.STEPS[state.step]
  end
  if scale >= 1 then return w, h end
  M.scaled = true
  return math.max(1, math.floor(w * scale + .5)), math.max(1, math.floor(h * scale + .5))
end

-- Sharp bilinear: every texel stays one flat block and only the screen pixel on a seam mixes its two neighbours.
-- Nearest makes blocks of 1 and 2 pixels that crawl while walking; plain linear blurs every edge.
local SHADER = [[
uniform vec2 size;
uniform vec2 zoom;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec2 p = tc * size;
  vec2 seam = floor(p + 0.5);
  p = seam + clamp((p - seam) * zoom, -0.5, 0.5);
  return Texel(tex, p / size);
}
]]
local shader, big
function M.blowUp(small, w, h)
  local sw, sh = small:getDimensions()
  if sw == w and sh == h then return small end
  if not (big and big:getWidth() == w and big:getHeight() == h) then
    local ok, c = V.require("PixelCanvas").new(w, h)
    if not ok then return small end -- the engine stretches it itself
    big = c -- the old one may still be the last picture of the field: never release it here
  end
  if shader == nil then
    local ok, made = pcall(V.require("NewShader").make, SHADER)
    shader = ok and made or false
  end
  local g = love.graphics
  local min, mag = small:getFilter()
  small:setFilter("linear", "linear")
  g.push("all")
  g.setCanvas(big); g.origin(); g.setScissor(); g.setColor(1, 1, 1, 1); g.setBlendMode("replace", "premultiplied")
  if shader then
    shader:send("size", { sw, sh }); shader:send("zoom", { w / sw, h / sh })
    g.setShader(shader)
  else g.setShader() end
  g.draw(small, 0, 0, 0, w / sw, h / sh)
  g.pop()
  small:setFilter(min, mag)
  return big
end
function M.release() big, last = nil, nil end
return M
