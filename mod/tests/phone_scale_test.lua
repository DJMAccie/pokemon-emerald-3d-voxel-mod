-- PhoneScale: steps down when a phone is slow, up rarely, never to and fro, and not for hitches.
local os_name, now = "Android", 0
love = { system = { getOS = function() return os_name end }, timer = { getTime = function() return now end } }
local real = print
local function load() return assert(loadfile("lib/PhoneScale.lua"))({}) end
local P = load()
P.force = nil
-- feeds `seconds` of frames; ms(step) = the time of a frame at that step. Answers how often the step changed.
local function run(s, seconds, ms, limit)
  local t, changes = 0, 0
  while t < seconds do
    local dt = ms(s.step, t) / 1000
    if P.frame(s, dt, limit) then changes = changes + 1 end
    t = t + dt
  end
  return changes
end
local function flat(v) return function() return v end end

assert(P.first(1080, 2400) == 3 and P.first(1170, 2532) == 3 and P.first(1440, 3200) == 3 and P.first(720, 1600) == 1)

local s = P.new(3)
assert(run(s, 15, flat(16.7)) == 0, "up too early")
assert(run(s, 120, flat(16.7)) == 2 and s.step == 1, "a fast phone comes to full size")

s = P.new(2)
assert(run(s, 6, function(k) return k >= 3 and 16.7 or 24 end) == 1 and s.step == 3, "one step down is enough here")
s = P.new(1)
assert(run(s, 60, flat(17.2)) == 0, "between good and bad: stay")
assert(run(s, 5, flat(17.9)) == 1, "a little slow for two seconds: down")

-- step 2 never holds: tried ever more rarely
s = P.new(3)
local slow = function(k) return k >= 3 and 16.7 or 21 end
local n = run(s, 600, slow)
assert(s.step == 3 and n <= 8, "to and fro: " .. n)
assert(run(s, 600, slow) <= 4, "still to and fro")

-- hitches: a long one now and then, and three short ones each second
s = P.new(2)
assert(run(s, 15, function(_, t) return t % 3 < .02 and 1500 or 16.7 end) == 0)
local i = 0
s = P.new(2)
assert(run(s, 15, function() i = i + 1; return i % 24 == 0 and 45 or 16.7 end) == 0, "hitches count as slow")
-- a phone at 8 frames a second is slow, not hitching
s = P.new(1); run(s, 20, function(k) return 125 * P.STEPS[k] end); assert(s.step > 1)

-- the time is not in the pixels: back to the size it had, and stay there a while
s = P.new(2)
assert(run(s, 14, flat(25)) == 3 and s.step == 2, "smaller did not help")
assert(run(s, 50, flat(25)) == 0, "no second try within a minute")
-- and it is tried ever more rarely: 3 changes per try, after 1, 3, 9 and then every 10 minutes
n = run(s, 3600, flat(25)); assert(n >= 12 and n <= 27, "tried too often: " .. n)
P.newMap(s); assert(s.hold <= P.HOLD and run(s, 90, flat(25)) >= 3, "a new map gets its own try")
s = P.new(1); s.holdFor = 540; run(s, 30, function(k) return k >= 3 and 16.7 or 24 end)
assert(s.step == 3 and s.holdFor == P.HOLD, "it helped: forget the failures")
-- it helped but not enough: the smallest size stays
s = P.new(2); run(s, 60, function(k) return 40 * P.STEPS[k] end); assert(s.step == 4)
-- the player chose 30 frames a second
s = P.new(2); assert(run(s, 15, flat(33.3), 1.05 / 30) == 0, "30 on purpose")

-- in the game
print = function() end
local function play(seconds, ms, place, own)
  local w, h
  for _ = 1, seconds * 1000 / ms do now = now + ms / 1000; w, h = P.size(1080, 2400, place, own) end
  return w, h
end
local w, h = play(1, 16.7, "A"); assert(w == 778 and h == 1728 and P.scaled)
w, h = play(10, 30, "A", true); assert(w == 1080 and h == 2400 and not P.scaled, "a battle keeps its own size")
assert(play(1, 16.7, "A") == 778, "the battle did not count")
for k = 1, 10 do assert(play(1.2, 40, "B" .. k) == 778, "just after a map change nothing counts") end
assert(play(2, 40, "B10") == 648, "and then it does")
print = real
os_name = "OS X"; P = load(); P.force = nil
w, h = P.size(1080, 2400, "A"); assert(w == 1080 and h == 2400 and not P.scaled, "never on a computer")
print("PASS the scale of the 3D world on phones")
