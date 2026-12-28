-- Emerald 3D, meeting place: starts src/relay/Meet.lua. Everything above "return" is done when the cloud folder is built, so it may not use the clock
-- or random numbers. The text is JSON: { instance, poolInstance, last, players, limits }. JavaScript calls onEvent. GPL-3.0.
SOURCES.join("join")
local Json = require("src.link.Json")
local Meet = require("src.relay.Meet")
local Words = require("src.world.Words")
Words.load(require("words"))

return function(text)
  local set = Json.decode(text)
  local function write(list)                                   -- all or nothing: "P <name> <length>\n<text>" puts, "D <name>\n" deletes
    local out = {}
    for i, op in ipairs(list) do out[i] = op[2] and ("P %s %d\n%s"):format(op[1], #op[2], op[2]) or ("D %s\n"):format(op[1]) end
    return host.save(table.concat(out))
  end
  local M = Meet.new({ now = host.now, wallMs = host.wall, random = host.random, log = host.log, send = host.send, drop = function(s, why) host.drop(s, why or "") end,
    find = host.find, save = function(name, body) return write({ { name, body } }) end, apply = write,
    list = function(prefix)
      local out, all, at = {}, host.find(prefix .. "*") or "", 1
      while at <= #all do
        local name, n, from = all:match("^(%S+) (%d+)\n()", at)
        out[name], at = all:sub(from, from + n - 1), from + n
      end
      return out
    end,
    instance = set.instance, poolInstance = set.poolInstance, last = set.last, players = set.players, limits = set.limits, bad = Words.bad })
  local EVENT = {
    function(s, body) M:open(s, Json.decode(body)) end,
    function(s, body) M:data(s, body) end,
    function(s, how) M:closed(s, how == "bye") end,
    function() M:tick() if M:empty() then host.log("\1empty") end end,
  }
  function onEvent(what, s, body) return EVENT[what](s, body) end
end
