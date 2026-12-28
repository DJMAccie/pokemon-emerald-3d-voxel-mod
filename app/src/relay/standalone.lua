-- Emerald 3D: the relay as a program of its own, for tests and for people who want a fixed host. Run it from a folder with our src/:
--   luajit src/relay/standalone.lua [port] [engine version] [ledger file]          e.g. 7878 0.4.20 trades.json
-- The ledger file also keeps the id of this host. Without it, trades that were cut off cannot be asked for after a restart. GPL-3.0.
package.path = "./?.lua;" .. package.path
local socket = require("socket")
local Json = require("src.link.Json")
local port, version, path = tonumber(arg[1]) or 7878, arg[2], arg[3]

local noise = io.open("/dev/urandom", "rb")
if not noise then math.randomseed(math.floor(socket.gettime() * 1000) % 2147483647) end
local function random(n)
  if not noise then return math.random(0, n - 1) end
  local a, b, c, d = noise:read(4):byte(1, 4)
  return (((a * 256 + b) * 256 + c) * 256 + d) % n
end

local saved = {}
if path then
  local file = io.open(path, "rb")
  if file then
    saved = Json.decode(file:read("*a")) or {}
    file:close()
  end
end
if type(saved.instance) ~= "string" or not saved.instance:match("^" .. ("%x"):rep(16) .. "$") then
  local id = {}
  for i = 1, 16 do id[i] = ("%x"):format(random(16)) end
  saved = { instance = table.concat(id) }
end

-- First a new file, then the old name: a crash never leaves half a ledger.
local function save(ledger)
  if not path then return true end
  local file, err = io.open(path .. ".new", "wb")
  if not file then return nil, err end
  local ok, why = file:write(Json.encode({ instance = saved.instance, ledger = ledger }))
  if ok then ok, why = file:flush() end
  file:close()
  if not ok then return nil, why end
  if package.config:sub(1, 1) == "\\" then os.remove(path) end
  return os.rename(path .. ".new", path)
end

local relay = require("src.relay.Relay").new({
  now = socket.gettime, wallMs = function() return math.floor(socket.gettime() * 1000) end, random = random,
  instance = saved.instance, engineVersion = version, ledger = { load = function() return saved.ledger end, save = save },
  log = function(text) print(os.date("%H:%M:%S ") .. text) end,
})
local server = assert(require("src.relay.Server").open({ relay = relay, port = port }))
print("Emerald 3D relay on port " .. server.port .. (version and " for engine " .. version or ""))
io.stdout:flush()
while true do server:step(0.1) end
