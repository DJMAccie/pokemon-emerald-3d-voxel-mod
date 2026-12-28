-- cwd = engine. The rules of the world in our relay, without sockets.
local P = arg[0]:match("^(.*)/test/")
package.path = "./?.lua;" .. package.path
for _, m in ipairs({ "Limits", "Relay", "Rooms", "Stream", "Results", "Trades", "Plaza", "Invites", "Groups", "Direct", "Xgen", "World" }) do package.preload["src.relay." .. m] = loadfile(P .. "/../app/src/relay/" .. m .. ".lua") end
package.preload["src.world.Words"] = loadfile(P .. "/lib/world/Words.lua")
local f = io.open(P .. "/lib/world/words.txt") require("src.world.Words").load(f:read("*a")) f:close()
local Json, P2 = require("src.link.Json"), require("src.online.Protocol2")
local bad = 0
local function check(name, ok, note) if not ok then bad = bad + 1 end print((ok and "ok   " or "FAIL ") .. name .. (note and "  (" .. tostring(note) .. ")" or "")) end
local now = 100
local function new(world)
  local R = { conns = {} }
  R.r = require("src.relay.Relay").new({ now = function() return now end, wallMs = function() return now * 1000 end, random = function(n) return math.random(0, n - 1) end, instance = "0123456789abcdef", world = world,
    tag = function(secret) return secret:sub(1, 8) end, ledger = { load = function() end, save = function() return true end }, log = function(t) print("LOG " .. t) bad = bad + 1 end,
    send = function(conn, text) table.insert(conn.got, Json.decode(text)) end, drop = function(conn) conn.dropped = true end })
  function R.join(name, secret, block, avatarName)
    local c = R.r:open({ ip = "x" }) c.got = {} c.me = secret and { who = secret:sub(1, 8), blocked = {} } or nil
    if secret then R.r:line(c, Json.encode({ type = "e3d_me", who = secret, block = block or {} })) end
    c.profile = { engine = 3, version = "emerald", kind = "vanilla", engineVersion = "0.4.20", rulesetId = "g3_link", fingerprint = "f" }
    c.avatar = { name = avatarName or "MAY", trainerId = 1, gender = 1, version = "emerald", style = "player" }
    R.r:line(c, Json.encode(P2.lobbyHello({ name = name, engineVersion = "0.4.20", profiles = { c.profile } })))
    c.id = c.s and c.s.id
    return c
  end
  function R.say(c, m) R.r:line(c, Json.encode(m)) end
  function R.queue(c) R.say(c, P2.directQueue({ activity = "trade", auto = true, profile = c.profile, avatar = c.avatar })) end
  return R
end
local function last(c, kind) for i = #c.got, 1, -1 do if c.got[i].type == kind then return c.got[i] end end end

local W = new(true)
local rude = W.join("FUCK YOU", "aaaaaaaa11111111") check("a bad name does not come in", rude.dropped and last(rude, "upgrade_required"), rude.got[1].text)
local a, b = W.join("LEO#123", "aaaaaaaa11111111"), W.join("MIA#456", "bbbbbbbb22222222")
check("the same app has the same id every day", a.id == "aaaaaaaa" and b.id == "bbbbbbbb")
W.queue(a) W.queue(b)
check("AUTO in the direct corner: a random partner", last(a, "match_start") and last(b, "match_start"))
local seq = 0
local function inner(c, m) c.n = (c.n or 0) + 1 W.say(c, P2.roomMsg(c.n, m)) end
inner(a, { type = "game3_chat_line", name = "MAY", text = "hello" }) inner(a, { type = "game3_link_player", name = "MAY", trainerId = 5 })
check("a chat line is dropped, the next message arrives", last(b, "room_msg").msg.type == "game3_link_player", #b.got)
local n = #b.got
inner(a, { type = "game3_trade_mon", mon = { species = 25, level = 5, nickname = "KANKER", personality = 1, otId = 1 } })
check("a bad nickname: the trade stops, the partner never sees it", last(a, "e3d_note") and last(a, "room_closed") and not Json.encode(b.got):find("KANKER"), last(a, "e3d_note") and last(a, "e3d_note").text)
W.say(a, P2.invite(b.id, "chat", {}, a.profile)) check("asking for a chat: a clear no", last(a, "invite_closed").why == "declined" and last(a, "e3d_note").text:find("no chat") and not last(b, "invite_in"))
W.say(a, P2.groupOpen("record_corner", a.profile, a.avatar)) check("no mixing of records", last(a, "join_error").reason == "bad_activity")
W.say(a, { type = "direct_leave" }) W.say(b, { type = "direct_leave" }) if b.s.room then W.say(b, { type = "room_leave" }) end
W.say(a, { type = "e3d_block", id = b.id })
a.got, b.got = {}, {} W.queue(a) W.queue(b)
check("blocked: these two never meet again", not last(a, "match_start") and not last(b, "match_start"))
W.say(b, P2.invite(a.id, "trade", {}, b.profile)) check("blocked: his invite does not arrive", last(b, "invite_closed").why == "busy" and not last(a, "invite_in"))
local c = W.join("SAM#777", "cccccccc33333333") W.queue(c)
check("... but a third trainer gets one of them", last(c, "match_start") ~= nil)
W.r:closed(b) W.r:closed(a) now = now + 200 W.r:tick() W.r:tick()
local a2, b2 = W.join("LEO#123", "aaaaaaaa11111111", { "bbbbbbbb" }), W.join("OTHER#1", "bbbbbbbb22222222")
W.say(c, { type = "direct_leave" }) if c.s.room then W.say(c, { type = "room_leave" }) end
W.queue(a2) W.queue(b2) check("the next day, with another name: still blocked", b2.id == "bbbbbbbb" and not last(a2, "match_start") and not last(b2, "match_start"))
local bt = W.join("TOM#111", "dddddddd44444444", nil, "HITLER") W.queue(bt) check("a bad trainer name in the save cannot queue", last(bt, "e3d_note") and not bt.s.queue, last(bt, "e3d_note") and last(bt, "e3d_note").text)
local F = new(false)
local x, y = F.join("FUCK YOU"), F.join("MIA#1")
F.say(x, P2.invite(y.id, "chat", {}, x.profile)) check("near you and with a friend: chat works as before", last(y, "invite_in") ~= nil)
print(bad == 0 and "ALL OK" or bad .. " WRONG")
