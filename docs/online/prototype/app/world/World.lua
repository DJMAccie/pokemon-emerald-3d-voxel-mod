-- Emerald 3D: the way to the world: the address of our meeting place, the codes for friends, and what we say about ourselves. GPL-3.0.
-- With an empty list of doors there is no world yet: every button says so and nearby play does not change.
local Link = require("src.world.Link")
local Safe = require("src.world.Safe")
local World = {}

World.DOORS = {}             -- { { host = "...", port = 443, tls = true }, { host = "...", port = 80 } }: written by the build, see Line.lua
World.NOT_YET = "The world is not open yet. You can play with people near you."

function World.setup(opts)
  World.DOORS = opts.doors or World.DOORS
  Link.setup({ ends = World.DOORS, transport = opts.transport, extra = opts.extra })
  Link.before = Safe.hello
  Link.filter = Safe.filter
end
function World.there() return #World.DOORS > 0 end

-- A code for a friend: six letters without vowels, so it never is a word. 64 million of them; the cloud lets one address try 20 per hour.
local LETTERS = "BCDFGHJKLMNPQRSTVWXZ"
function World.newCode(random)
  local out = {}
  for i = 1, 6 do local n = random(#LETTERS) + 1 out[i] = LETTERS:sub(n, n) end
  return table.concat(out)
end
-- What people type: small letters, spaces, a line in the middle. Letters that are not in a code are a mistake, and we say which one.
function World.readCode(text)
  text = tostring(text or ""):upper():gsub("[%s%-%.]", "")
  local wrong = text:match("[^" .. LETTERS .. "]")
  if wrong then return nil, ("There is no %s in a code. Look again."):format(wrong) end
  if #text ~= 6 then return nil, "A code has 6 letters." end
  return text
end

function World.target(code)
  return { world = true, far = true, id = code or "world", code = code, name = code and "your friend" or "the world", place = code and "/play?room=" .. code or "/play" }
end
function World.dial(target)
  Link.place = target.place
  return Link.connect()
end
-- for the random swap: a side of our line as the link that Swap.lua wants, and the TRAINER name that the other player sees
function World.link(side)
  return { open = function() return side:open() end, send = function(m) return side:send(m) end, poll = function() return side:poll() end }
end
function World.name(adapter)
  local s = adapter:save()
  return tostring(s.playerName or type(s.player) == "table" and s.player.name or s.name or "TRAINER"):sub(1, 12)
end
return World
