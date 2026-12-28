-- Test of the relay: hundreds of thousands of wrong lines from many connections at once. The relay may not make a mistake, may not send
-- anything that a client cannot read, and may not remember anything afterwards.
-- From the project root: luajit app/tests/relay_fuzz_test.lua [number of lines] [seed]
package.path = "app/?.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;" .. package.path
local LINES, SEED = tonumber((arg or {})[1]) or 30000, tonumber((arg or {})[2]) or 1
math.randomseed(SEED)
love = { timer = { getTime = function() return 0 end } }
local Json = require("src.link.Json")
local Protocol2 = require("src.online.Protocol2")
local Relay = require("src.relay.Relay")
local Step = require("src.relay.Step")
local r = math.random
local now, problems, sent, got, kinds = 1000, {}, 0, 0, {}
local ids = { room = { "r0000000000000000" }, player = { "00000000" }, invite = { "i0000000000000000" }, session = { ("0"):rep(32) } }

local function learn(list, id) if id then if #list > 60 then table.remove(list, 1) end list[#list + 1] = id end end      -- ids of before, most of them old
local me                                                       -- the connection that talks now

local relay = Relay.new({ now = function() return now end, wallMs = function() return 1798000000000 + math.floor(now * 1000) end, random = function(n) return r(0, n - 1) end,
  instance = "a1b2c3d4e5f60718", engineVersion = "0.4.20", maxPlayers = 48, log = function(text) problems[#problems + 1] = text end, limits = { COMMITS_BURST = 1e9, INVITES = 1e9 },
  send = function(conn, line)
    sent = sent + 1
    if sent % 4 > 0 and (line:find('"lobby_delta"') or line:find('"plaza_delta"')) then return end                    -- most of it: we read a part
    local msg = Json.decode(line)
    assert(msg and not line:find("[%z\1-\31]"), line)
    local fine, why = Protocol2.validate(msg)
    local ours = msg.type == "e3d_outcome" or type(msg.id) == "string" and (msg.type == "e3d_here" and (msg.map == nil or Step.read(msg) and #msg.name > 2) or msg.type == "e3d_off" or msg.type == "e3d_ask" or msg.type == "e3d_answer" and (msg.why or #msg.pin == 4))
      or msg.type == "e3d_answer" and msg.why == "gone"
    if not fine and not ours then error("no client can read this: " .. tostring(why) .. " " .. line:sub(1, 600)) end
    kinds[msg.type] = (kinds[msg.type] or 0) + 1
    if msg.type == "lobby_welcome" then learn(ids.player, msg.you.id) learn(ids.session, msg.session) end
    if msg.type == "invite_in" then learn(ids.invite, msg.id) end
    if msg.room then learn(ids.room, msg.room) end
    if msg.msg then kinds[msg.msg.type] = (kinds[msg.msg.type] or 0) + 1 end
  end,
  drop = function() end, ledger = { load = function() end, save = function() return true end } })

local function pick(list) return list[r(#list)] end
local VERSIONS = { "red", "blue", "yellow", "gold", "silver", "crystal", "ruby", "sapphire", "firered", "leafgreen", "emerald" }
local ACTIVITIES = { "battle_single", "battle_double", "battle_multi", "trade", "chat", "card", "record_corner", "minigame_jump", "minigame_crush", "minigame_pick", "contest", "battle_tower", "xg_battle", "xg_trade", "watch", "nonsense" }
local INNER = { "hello", "party", "action", "hash", "bye", "trade_confirm", "game3_trade_confirm", "game3_battle_setup", "game3_battle_action", "game3_mg_state", "game3_chat_line", "game3_union_hello", "game3_trade_cmd",
  "trade_commit", "trade_abort", "forfeit", "xg_go", "g3u_table", "g3u_action", "g3u_bye", "xg_caps", "xg_counter", "xg_roster", "xg_size_req", "xg_offer", "xg_ready", "xg_cancel" }
local function digest() return ("%016x"):format(r(0, r(3) - 1)) end
local function live(kind)                                      -- mostly somebody who is there, or a room or invite that is really open
  local list = {}
  if r(8) == 1 then return pick(ids[kind]) end
  if kind == "player" and me.s then for _, s in ipairs(relay.people) do if s ~= me.s and s.conn and not s.room and (not me.s.plaza or me.s.plaza == s.plaza) then list[#list + 1] = s.id end end end
  if kind == "room" then for id in pairs(relay.rooms) do list[#list + 1] = id end end
  if kind == "invite" then for id, inv in pairs(relay.invites) do if inv.to == me.s then list[#list + 1] = id end end end
  table.sort(list)
  return pick(#list > 0 and list or ids[kind])
end
local GEN = { red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2 }
local function profile()                                       -- a player has one game, most of the time
  if me and me.game and r(12) > 1 then return me.game end
  local v = pick(VERSIONS)
  local engine = GEN[v] or 3
  local p = { engine = engine, version = v, engineVersion = "0.4.20", apiVersion = 3, fingerprint = r(15) == 1 and "other" or "f" .. engine, rulesetId = engine < 3 and pick({ "union", "gen1_faithful" }) or pick({ "g3_link", "g3_link", "g3_single", "g3_multi" }), kind = "vanilla" }
  if me then me.game = me.game or p end
  return p
end
local function avatar() return { name = "A", trainerId = r(0, 65535), gender = r(0, 1), version = profile().version, canLinkNationally = r(3) > 1 } end
local function caps() local v = profile().version return { proto = 1, policy = 1, gens = { [tostring(GEN[v] or 3)] = { { version = v, fp = "1111111111111111" } } } } end
local function pin() return r(3) == 1 and ("%04d"):format(r(0, 2)) or nil end
local function union() local p = Json.decode(Json.encode(profile())) if p.engine < 3 then p.rulesetId = "union" end return p end

local MAKE = {
  function() return { type = "lobby_hello", protocol = r(20) > 1 and 3 or 2, engineVersion = r(20) > 1 and "0.4.20" or "1", name = "N" .. r(99), profiles = { profile() }, presence = { where = "launcher" } } end,
  function() return { type = "resume", session = pick(ids.session), ack = r(0, 40) } end,
  function() return { type = "presence", status = pick({ "idle", "busy", "trading" }), where = "game", board = r(2) == 1 and { species = r(400), level = r(100), personality = r(0, 2147483647) } or false } end,
  function() return { type = "set_profiles", profiles = { profile(), profile() } } end,
  function() return { type = "room_create", intent = pick({ "battle", "trade", "chat" }), profile = profile(), private = r(3) == 1, pin = pin(), auto = r(2) == 1 } end,
  function() return { type = "room_join", room = live("room"), as = r(9) > 1 and "player" or "spectator", profile = profile(), pin = pin() } end,
  function() return { type = "room_ready", party = r(4) > 1 and { { species = "A", level = 5, moves = {} } } or {}, partyDigest = "00" } end,
  function() return { type = "room_report", result = pick({ "win", "lose", "draw" }), match = r(2) == 1 and live("room") .. "-m1" or nil } end,
  function() return { type = pick({ "forfeit", "room_leave", "room_close", "group_leave", "group_start", "direct_leave", "lobby_query", "unadvertise", "tour_leave", "tour_start" }) } end,
  function() return { type = "room_ack", seq = r(0, 60) } end,
  function() return { type = "invite", to = live("player"), activity = me.s and me.s.plaza and r(2) == 1 and pick({ "xg_battle", "xg_trade" }) or pick(ACTIVITIES), profile = profile(), detail = { join = r(2) == 1, ruleset = "g3_link", board = { species = 1, level = 1 } } } end,
  function() return { type = "invite_reply", id = live("invite"), accept = r(3) > 1 } end,
  function() return { type = "plaza_join", kind = r(5) > 1 and "union" or "wireless", profile = union(), avatar = avatar(), cap = r(30) > 1 and 40 or 12, xgen = 1, caps = caps() } end,
  function() return { type = "plaza_leave", kind = "union" } end,
  function() return { type = "set_caps", caps = caps() } end,
  function() return { type = "group_open", activity = pick(ACTIVITIES), profile = profile(), avatar = avatar() } end,
  function() return { type = "group_list", activity = pick(ACTIVITIES), profile = profile() } end,
  function() return { type = "group_join", leader = live("player"), profile = profile(), avatar = avatar() } end,
  function() return { type = "group_accept", from = live("player"), ok = r(4) > 1 } end,
  function() return { type = "direct_queue", activity = pick(ACTIVITIES), auto = r(3) > 1, profile = profile(), avatar = avatar(), preview = { 1, 2 }, pin = pin(), seats = r(5) } end,
  function() return { type = "direct_list", activity = pick(ACTIVITIES), profile = profile(), avatar = avatar() } end,
  function() return { type = "e3d_outcome", room = live("room"), digest = digest() } end,
  function() return { type = "e3d_here", map = r(9) > 1 and pick({ "H_ROUTE101", "H_ROUTE102", "K_FR_ROUTE_1" }) or nil, w = 40, h = 20, x = r(40), y = r(20), face = "down", go = pick({ "walk", "run", "surf" }), n = r(2) == 1 and 16 or nil, game = "emerald", mon = r(400), around = r(3) == 1 and { "H_ROUTE101" } or nil } end,
  function() return { type = "e3d_ask", to = live("player"), what = pick({ "trade", "battle" }) } end,
  function() return { type = "e3d_answer", to = me.s and me.s.asked and me.s.asked.id or live("player"), yes = r(3) > 1, why = "busy" } end,
  function() return { type = r(5) == 1 and "e3d_off" or "e3d_here", map = "H_ROUTE101", w = 40, h = 20, x = 1, y = 1, face = "up", go = "walk", game = "ruby" } end,
  function() return { type = pick({ "ping", "pong", "advertise", "tour_create", "ticket", "constructor", "__index", "invite_token" }), t = r(99) } end,
}
local function inner(room)
  local kind = pick(INNER)
  if room and room.xg and r(8) > 1 then
    kind = room.stage == "trading" and "trade_confirm" or room.stage == "battling" and pick({ "g3u_action", "g3u_table", "g3u_bye" })
      or pick(room.xg.mode == "trade" and { "xg_offer", "xg_ready", "xg_ready", "xg_ready" } or { "xg_roster", "xg_roster", "xg_size_req", "xg_counter", "xg_ready", "xg_ready", "xg_ready", "xg_ready" })
  end
  if room and not room.xg and r(3) > 1 then kind = pick({ "game3_battle_setup", "game3_battle_action", "action", "hash", "trade_confirm", "game3_trade_confirm" }) end
  return { type = kind, digest = digest(), digests = { digest(), digest() }, digest16 = digest(), rev = room and room.xg and r(5) > 1 and room.xg.rev or r(0, 9), offerRev = r(5), size = r(0, 7), gen = r(0, 4), why = "cancel", caps = caps(), payload = { v = 1, list = { 1, 2 } },
    turn = r(9), kind = "move", slot = r(4), value = "x", mons = {}, party = {}, seat = r(-1, 4), relay = r(2) == 1, text = "HI", reason = "over" }
end

local WEIRD = { -1, 0, 1e308, -1e308, 0.5, 4294967296, "", "x", ("y"):rep(3000), "\0\31\127", "\255\254", true, false, {}, { {} }, { type = "x" }, { 1, 2, 3 } }
local function spoil(value, depth)                             -- changes something somewhere in the message
  if type(value) ~= "table" or depth > 3 or r(4) == 1 then return pick(WEIRD) end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  if #keys == 0 then return { pick(WEIRD) } end
  local k = pick(keys)
  if r(5) == 1 then value[k] = nil elseif r(12) == 1 then value[pick({ "type", "seq", "msg", "name" })] = pick(WEIRD) else value[k] = spoil(value[k], depth + 1) end
  return value
end

local BAD = { "", " ", "null", "[]", "{}", "1e999", '{"type":null}', '{"type":"lobby_hello","protocol":1e999}', '{"type":"ping","t":1e999}', "\0", ("["):rep(5000), ('{"a":'):rep(5000), '{"type":"room_msg","seq":1e300,"msg":{}}',
  '{"type":"room_msg","seq":-5,"msg":{"type":"hash"}}', '{"type":"room_msg","seq":1,"msg":[]}', '{"type":"e3d_outcome","room":{},"digest":[]}', '{"type":"presence","where":["a"]}', '{"type":"ping"' }
local function line(conn)
  local n = r(100)
  me = conn
  if n <= 3 then return pick(BAD) end
  local msg
  local room, member = conn.s and conn.s.room, conn.s and conn.s.member
  if room and n <= 80 or n <= 10 then
    msg = { type = "room_msg", seq = (member and member.clientSeq or 0) + (r(20) == 1 and r(-3, 3) or 1), msg = inner(room) }
  elseif room and n <= 88 then
    msg = pick({ MAKE[7], MAKE[8], MAKE[10] })()
  elseif next(relay.invites) and n <= 70 then
    msg = MAKE[12]()
  else
    msg = pick(MAKE)()
  end
  if r(8) == 1 then msg = spoil(Json.decode(Json.encode(msg)), 0) end
  local text = Json.encode(msg)
  if r(25) == 1 then
    local at = r(#text)
    text = r(3) == 1 and text:sub(1, at) or text:sub(1, at - 1) .. string.char(r(0, 255)) .. text:sub(at + 1)
  end
  return text
end

local conns, most = {}, { rooms = 0, people = 0, memory = 0 }
local function dial(i)
  conns[i] = relay:open({ ip = "10.0.0." .. r(20) })
  me = conns[i]
  if r(8) > 1 then relay:line(conns[i], Json.encode(r(4) == 1 and MAKE[2]() or { type = "lobby_hello", protocol = 3, engineVersion = "0.4.20", name = "N" .. i, profiles = { profile() } })) end
end
collectgarbage() collectgarbage()
local start = collectgarbage("count")
for i = 1, 28 do dial(i) end
while got < LINES do
  local i = r(#conns)
  if conns[i].gone then dial(i) elseif r(400) == 1 then relay:closed(conns[i]) dial(i) end                  -- cut; a quarter of them comes back as the same player
  if r(2) == 1 and conns[i].s and conns[i].s.room then             -- who plays together often talks after each other
    local m = pick(conns[i].s.room.members)
    for k, conn in ipairs(conns) do if m.s and conn == m.s.conn then i = k end end
  end
  for _ = 1, r(12) do got = got + 1 relay:line(conns[i], line(conns[i])) end
  now = now + r() * 0.05 + (r(3000) == 1 and 130 or 0)
  if r(3) == 1 then relay:tick() end
  if #problems > 0 then error("seed " .. SEED .. ", line " .. got .. ": " .. problems[1]) end
  if got % 5000 < 12 then
    local rooms = 0
    for _, room in pairs(relay.rooms) do
      rooms = rooms + 1
      local here = 0
      for _, m in ipairs(room.members) do if m.s then here = here + 1 assert(m.s.room == room and m.s.member == m) end end
      assert(here > 0 and #room.members <= 5, "no empty rooms")
    end
    most.rooms, most.people = math.max(most.rooms, rooms), math.max(most.people, #relay.people)
    collectgarbage()
    most.memory = math.max(most.memory, collectgarbage("count") - start)
  end
end
assert(most.people <= 48 and most.rooms <= 48)
assert(most.memory < 60000, "memory: " .. most.memory .. " KB")
for _, kind in ipairs({ "room_state", "match_start", "room_msg", "room_replay", "room_result", "room_closed", "plaza_state", "plaza_delta", "invite_in", "invite_closed", "group_state", "group_list", "direct_state", "direct_list", "join_error", "e3d_outcome",
  "xg_rules", "xg_rev", "xg_size", "xg_nack", "xg_go", "xg_closed", "trade_commit", "trade_abort", "forfeit", "e3d_here", "e3d_ask", "e3d_answer", "e3d_off" }) do
  assert((kinds[kind] or 0) > 0 or LINES < 20000, "the test never saw " .. kind)
end

-- everybody goes: nothing is left
for _, conn in ipairs(conns) do relay:closed(conn) end
for _ = 1, 400 do now = now + 1 relay:tick() end
assert(#problems == 0, problems[1])
for _, name in ipairs({ "conns", "people", "byId", "rooms", "invites", "groups", "plazas", "stale", "restale", "staleGroups", "staleDirect", "gone" }) do assert(next(relay[name]) == nil, "still there: " .. name) end
assert(#relay.rows <= 1000)
conns, ids, kinds = nil, nil, nil
collectgarbage() collectgarbage()
local left = collectgarbage("count") - start
assert(left < 1000, "left in memory: " .. left .. " KB")
print(("relay fuzz (%d lines, %d answers, at most %.1f MB) tests passed"):format(got, sent, most.memory / 1024))
