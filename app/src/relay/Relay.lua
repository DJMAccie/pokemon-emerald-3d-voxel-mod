-- Emerald 3D: the relay. Everybody who plays together is connected to it. It knows who is there, makes rooms and passes messages on.
-- It speaks the protocol of the engine's src/online/Client.lua. Only rules here: no sockets, no files, no love (see Server.lua).
-- A session is one player; he keeps his place for two minutes when the connection is lost. GPL-3.0.
local Json = require("src.link.Json")
local Wire = require("src.link.Wire")
local Protocol2 = require("src.online.Protocol2")
local Limits = require("src.relay.Limits")

local Relay = {}
Relay.__index = Relay
Relay.RULES = 1                                                -- higher when our own rules change: two apps with another number cannot play together

local on = {}                                                  -- message type -> function(relay, session, message)
for _, part in ipairs({ "Rooms", "Stream", "Results", "Trades", "Plaza", "Invites", "Groups", "Direct", "Xgen", "Here" }) do
  require("src.relay." .. part)(Relay, on)
end

function Relay.new(opts)
  local self = setmetatable({
    now = opts.now, wallMs = opts.wallMs, random = opts.random, out = opts.send, cut = opts.drop, log = opts.log or function() end,
    instance = opts.instance:sub(1, 8):lower(), engineVersion = opts.engineVersion, maxPlayers = opts.maxPlayers or 32,
    limit = setmetatable(opts.limits or {}, { __index = Limits }),
    conns = {}, people = {}, byId = {}, rooms = {}, invites = {}, groups = {}, plazas = {}, plazaRev = 0,
    stale = {}, restale = {}, gone = {}, staleGroups = {}, staleDirect = {}, commits = {}, lobbyAt = 0, countsAt = 0,
  }, Relay)
  self:openLedger(opts.ledger)
  return self
end

function Relay:hex(n)
  local out = {}
  for i = 1, n do out[i] = ("%x"):format(self.random(16)) end
  return table.concat(out)
end

function Relay:say(conn, msg) if not conn.gone then self.out(conn, Json.encode(msg)) end end
function Relay:tell(s, msg) if s.conn then self:say(s.conn, msg) end end

-- ------- connections

function Relay:open(info)
  local now = self.now()
  local conn = { ip = info and info.ip or "?", at = now, heard = now, lines = {}, bytes = {} }
  self.conns[conn] = true
  return conn
end

function Relay:closed(conn)
  if conn.gone then return end
  conn.gone = true
  self.conns[conn] = nil
  local s = conn.s
  if s and s.conn == conn then self:away(s) end
  self:flushPlaza()
end

function Relay:hangUp(conn, why)
  if conn.gone then return end
  self:closed(conn)
  self.cut(conn, why)
end

-- One line of a connection. A bad line does nothing; a mistake in our own code may not stop the others.
function Relay:line(conn, text)
  if conn.gone then return end
  local now, limit = self.now(), self.limit
  if #text > limit.LINE then return self:hangUp(conn, "line too long") end
  if not (Limits.take(conn.lines, 1, limit.LINES, limit.LINES_BURST, now) and Limits.take(conn.bytes, #text, limit.BYTES, limit.BYTES_BURST, now)) then
    return self:hangUp(conn, "too much, too fast")
  end
  conn.heard, conn.asked = now, nil
  local ok, err = pcall(self.handle, self, conn, text)
  if not ok then self.log("relay: " .. tostring(err)) end
  ok, err = pcall(self.flushPlaza, self)
  if not ok then self.log("relay: " .. tostring(err)) end
end

function Relay:handle(conn, text)
  local msg = Json.decode(text)
  if type(msg) ~= "table" or type(msg.type) ~= "string" or not Limits.finite(msg) then return end
  local kind, s = msg.type, conn.s
  if kind == "ping" then return self:say(conn, { type = "pong", t = tonumber(msg.t) }) end
  if kind == "e3d_outcome" then return self:tellOutcome(conn, msg) end
  if not s and kind ~= "lobby_hello" and kind ~= "resume" then return end
  local raw = msg
  if kind ~= "room_msg" and kind:sub(1, 4) ~= "e3d_" then msg = Wire.sanitize(msg) end   -- known fields only, with the right type and size; Here.lua checks its own
  if not msg then return end
  if s then
    if on[kind] then on[kind](self, s, msg, raw) end
  elseif kind == "resume" then
    self:resume(conn, msg)
  else
    self:hello(conn, msg, raw.r)
  end
end

-- ------- sessions

function Relay:refuse(conn, text)                              -- the only answer after which the client stops and shows the text
  self:say(conn, { type = "upgrade_required", protocol = Protocol2.PROTOCOL, minBuild = self.engineVersion, text = text })
  self:hangUp(conn, text)
end

function Relay:hello(conn, msg, rules)
  if (msg.protocol or 0) < Protocol2.PROTOCOL then return self:refuse(conn, "This app is too old. Please update it.") end
  if rules and rules ~= Relay.RULES then return self:refuse(conn, "Update the app on both devices.") end
  if self.engineVersion and msg.engineVersion ~= self.engineVersion then
    return self:refuse(conn, ("The other player has another version (engine %s, you have %s). Both need the same version of the app."):format(self.engineVersion, tostring(msg.engineVersion):sub(1, 20)))
  end
  if #self.people >= self.maxPlayers then                      -- somebody who lost his connection and has no room makes place
    for _, old in ipairs(self.people) do if not old.conn and not old.room then self:forget(old) break end end
    if #self.people >= self.maxPlayers then return self:refuse(conn, ("This host is full: %d players."):format(self.maxPlayers)) end
  end
  local id
  repeat id = self:hex(8) until not self.byId[id]
  local s = { id = id, token = self:hex(32), name = Limits.name(msg.name) or "TRAINER", engineVersion = msg.engineVersion, conn = conn,
    profiles = msg.profiles, presence = msg.presence or {}, since = self.wallMs(), invites = {}, answers = {} }
  s.presence.board = nil
  conn.s, self.byId[id] = s, s
  self.people[#self.people + 1] = s
  self:welcome(s, false)
end

function Relay:welcome(s, resumed)
  self:tell(s, { type = "lobby_welcome", session = s.token, you = { id = s.id, name = s.name, verified = false }, serverTime = self.wallMs(), heartbeatMs = 10000, resumed = resumed })
  local rows = {}
  for _, other in ipairs(self.people) do if other.conn or other.room then rows[#rows + 1] = self:lobbyRow(other) end end
  self:tell(s, { type = "lobby_list", entries = rows })
  self:touch(s)
end

-- The same player on a new connection: he gets everything that he missed.
function Relay:resume(conn, msg)
  local s
  for _, other in ipairs(self.people) do if other.token == msg.session then s = other end end
  if not s then return self:say(conn, { type = "join_error", reason = "resume_expired" }) end
  local old = s.conn
  if old then
    old.s = nil
    self:hangUp(old, "came back on another connection")
  end
  conn.s, s.conn, s.awayAt = s, conn, nil
  self:welcome(s, true)
  self:resumeHere(s)
  self:resumeInvites(s)
  self:resumeRoom(s, msg.ack)
  if s.plaza then self:tell(s, self:plazaState(s)) end
  if s.queue then self:tell(s, { type = "direct_state", activity = s.queue.activity, queued = true }) end
  self:resumeGroup(s)
  local activity = (s.queue or s.room or {}).activity
  self:pushDirect(activity)
  self:pair(activity)
end

-- The connection is lost, the player is not: SEAT seconds to come back.
function Relay:away(s)
  self:leaveHere(s)
  s.conn, s.awayAt = nil, self.now()
  if s.room then self:castRoom(s.room) end
  if s.group then self:groupAway(s) end
  self:pushDirect((s.queue or s.room or {}).activity)
  self:touch(s)
end

function Relay:forget(s)
  self:leave(s, "disconnect")
  self:leaveGroup(s)
  self:leaveDirect(s)
  self:forgetHere(s)
  self:leavePlaza(s)
  self:closeInvites(s, "sender_left", "target_left")
  for i, other in ipairs(self.people) do if other == s then table.remove(self.people, i) break end end
  self.byId[s.id], self.stale[s], self.restale[s] = nil, nil, nil
  if s.lobbyText then self.gone[#self.gone + 1] = s.id end
end

function Relay:players()
  local out = {}
  for i, s in ipairs(self.people) do
    local p = s.presence
    out[i] = { id = s.id, name = s.name, version = p.version or (s.profiles[1] or {}).version, engine = p.engine or (s.profiles[1] or {}).engine, online = s.conn ~= nil }
  end
  return out
end

-- ------- the list of everybody

function on.set_profiles(self, s, msg) s.profiles = msg.profiles self:touch(s) end

function on.presence(self, s, msg)
  for _, key in ipairs({ "where", "status", "version", "engine" }) do if msg[key] ~= nil then s.presence[key] = msg[key] end end
  if msg.board == false then s.presence.board = nil elseif msg.board and s.plaza then s.presence.board = msg.board end
  self:touch(s)
end

function Relay:where(s)                                        -- the client says "game" everywhere, so we look ourselves
  return s.plaza and "union" or (s.queue or s.directWatch) and "direct" or s.presence.where or "launcher"
end

local STATUS = { trade = "trading", battle = "battling", chat = "chatting", card = "chatting" }

function Relay:status(s)
  if s.room then return STATUS[s.room.xg and s.room.xg.mode or s.room.intent] or "busy" end
  return s.presence.status or "idle"
end

function Relay:lobbyRow(s)
  local p, first = s.presence, s.profiles[1] or {}
  return { id = s.id, name = s.name, verified = false, online = s.conn ~= nil, where = self:where(s), status = self:status(s), engine = p.engine or first.engine, version = p.version or first.version, since = s.since }
end

-- Something about this player changed. The others hear it at the end of the line (Union Room) or within a quarter second (list).
function Relay:touch(s) self.stale[s], self.restale[s] = true, true end

function Relay:flushLobby()
  local changed, gone = {}, self.gone
  for s in pairs(self.stale) do
    local shown, text = s.conn or s.room, nil
    if shown then
      local row = self:lobbyRow(s)
      text = table.concat({ s.name, tostring(row.online), row.where, row.status, tostring(row.engine), tostring(row.version) }, "|")
      if text ~= s.lobbyText then changed[#changed + 1] = row end
    elseif s.lobbyText then
      gone[#gone + 1] = s.id
    end
    s.lobbyText = text
  end
  self.stale, self.gone = {}, {}
  if #changed == 0 and #gone == 0 then return end
  self:tellAll({ type = "lobby_delta", added = {}, changed = changed, removed = gone })
end

function Relay:tellAll(msg)
  local text = Json.encode(msg)
  for _, s in ipairs(self.people) do if s.conn then self.out(s.conn, text) end end
end

-- ------- the clock

local TICKS = { "tickConns", "tickRooms", "tickInvites", "tickCounts", "tickLists", "tickHere", "flushPlaza" }

function Relay:tick()
  for _, name in ipairs(TICKS) do
    local ok, err = pcall(self[name], self, self.now())
    if not ok then self.log("relay: " .. tostring(err)) end
  end
end

function Relay:tickConns(now)
  local limit, late = self.limit, {}
  for conn in pairs(self.conns) do
    if now - conn.heard > limit.SILENT or not conn.s and now - conn.at > limit.HELLO then
      late[#late + 1] = conn
    elseif conn.s and now - conn.heard > limit.PING and not conn.asked then
      conn.asked = true
      self:say(conn, { type = "ping", t = self.wallMs() })
    end
  end
  for _, conn in ipairs(late) do self:hangUp(conn, "no answer") end
  for i = #self.people, 1, -1 do
    local s = self.people[i]
    if s and s.awayAt and now - s.awayAt > limit.SEAT then self:forget(s) end
  end
end

function Relay:tickLists(now)
  if now - self.lobbyAt < self.limit.LOBBY then return end
  self.lobbyAt = now
  self:flushLobby()
  self:flushGroups()
  self:flushDirect()
end

-- The host stops. Every room is closed, a trade that is not agreed is off for both; then everybody looks for another host.
function Relay:stop(why)
  local rooms, conns = {}, {}
  for _, room in pairs(self.rooms) do rooms[#rooms + 1] = room end
  for _, room in ipairs(rooms) do self:closeRoom(room, "closed") end
  for conn in pairs(self.conns) do conns[#conns + 1] = conn end
  for _, conn in ipairs(conns) do self:hangUp(conn, why or "the host stopped") end
end

return Relay
