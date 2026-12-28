-- Emerald 3D: what the relay allows. Everything that comes from the network is hostile until it is checked here. GPL-3.0.
local Limits = {
  LINE = 262144,            -- bytes of one line; the engine's client has the same limit
  LINES = 200, LINES_BURST = 1000,               -- lines per second; after a resume a client sends up to 512 at once
  BYTES = 262144, BYTES_BURST = 4194304,         -- bytes per second
  INNER = 65536, INNER_BIG = 204800,             -- bytes of one game message; the big ones are in Stream.lua
  QUEUE = 4096, QUEUE_BYTES = 2097152,           -- messages that wait for a player who is away
  REPLAY = 256, REPLAY_BYTES = 200000,           -- one room_replay line
  HELLO = 30,               -- seconds to say hello
  PING = 15, SILENT = 45,   -- seconds without a word: ask, then hang up
  SEAT = 120,               -- seconds that the place of a lost player is kept
  IDLE = 900,               -- seconds that a waiting room may do nothing
  ROUND = 30,               -- seconds that one trade confirm waits for the other one
  REPORT = 20,              -- seconds that one battle report waits for the other one
  GHOST = 60, XG_GHOST = 15,                     -- seconds that the row of a leaver stays while the other one still fights
  LEADER = 3,               -- seconds before a minigame gets a new leader
  INVITE = 20, INVITES = 10,                     -- seconds an invite lives; invites per 10 seconds
  STEPS = 12, ASKS = 4,                          -- steps in the world per second and player; questions to a friend there, per 10 seconds
  PIN_TRIES = 5, PIN_LOCK = 600,
  COMMITS = 1, COMMITS_BURST = 20,               -- trades per second for the whole relay: each one is written to disk
  LEDGER_ROWS = 1000, LEDGER_MS = 48 * 3600 * 1000,          -- the games ask up to 24 hours later
  LOBBY = 0.25, COUNTS = 1, COUNTS_ALWAYS = 10,
}

-- A bucket that fills with `rate` per second up to `burst`. False = empty: too much, too fast.
function Limits.take(bucket, cost, rate, burst, now)
  local left = math.min(burst, (bucket.left or burst) + (now - (bucket.at or now)) * rate)
  bucket.at = now
  bucket.left = left - cost
  if left < cost then bucket.left = left return false end
  return true
end

-- 1e999 is read as infinity, and that cannot be written again.
function Limits.finite(value)
  if type(value) == "number" then return value - value == 0 end
  if type(value) == "table" then
    for _, v in pairs(value) do if not Limits.finite(v) then return false end end
  end
  return true
end

-- A name that every screen can draw: no control characters, no broken UTF-8.
function Limits.name(text)
  if type(text) ~= "string" then return end
  local out = {}
  for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    local b, second = c:byte(1, 2)
    local size = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    local odd = b == 224 and second and second < 160 or b == 237 and second and second > 159 or b == 240 and second and second < 144 or b == 244 and second and second > 143
    if #c == size and b > 31 and b ~= 127 and not odd then out[#out + 1] = c end
  end
  local name = table.concat(out):match("^%s*(.-)%s*$")
  return name ~= "" and name or nil
end

return Limits
