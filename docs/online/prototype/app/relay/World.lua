-- Emerald 3D, relay: the rules of the world, where strangers meet: no chat, no bad names, no notes, and "never again with this trainer".
-- Only when the relay was made with world = true; near you and with a friend everything stays as it is. Loaded as the last part. GPL-3.0.
local Json = require("src.link.Json")
local Words = setmetatable({}, { __index = function(_, k) return require("src.world.Words")[k] end })     -- only the world needs the list, never the app

local NEVER = { game3_chat_line = true, rse_record_mix = true }                -- free text, and whole pages of texts of a save
local CLOSED = { chat = true, record_corner = true, mystery_event = true }     -- activities that are nothing but those
local NAME = "This name is not allowed in the world. Change it on the Online page."
local TRAINER = "The name of your trainer is not allowed in the world. You can still play near you and with a friend."
local MON = "A name in your game is not allowed in the world. You can still trade it near you or with a friend."
local CHAT = "There is no chat in the world. You can trade and battle."

return function(Relay, on)
  -- the app says it in one line before the hello: who = a secret number of this app (only the relay sees it), block = ids of trainers
  local handle = Relay.handle
  function Relay:handle(conn, text)
    if self.world and text:find('"e3d_', 1, true) then
      local msg = Json.decode(text)
      if type(msg) == "table" and msg.type == "e3d_me" and not conn.s then
        conn.me = { who = conn.me and conn.me.who, blocked = {} }
        for i, id in ipairs(type(msg.block) == "table" and msg.block or {}) do if type(id) == "string" and #id == 8 and i <= 200 then conn.me.blocked[id] = true end end
        return
      elseif type(msg) == "table" and msg.type == "e3d_block" and conn.s and type(msg.id) == "string" and #msg.id == 8 then
        return self:block(conn.s, msg.id)
      end
    end
    return handle(self, conn, text)
  end

  -- The same app has the same id every day, so that a block keeps working. tag = function(secret) -> 8 signs; it cannot be turned round.
  local newId = Relay.newId
  function Relay:newId(conn)
    local id = self.world and self.tag and conn.me and conn.me.who and self.tag(conn.me.who)
    return id and not self.byId[id] and id or newId(self)
  end

  local hello = Relay.hello
  function Relay:hello(conn, msg, ...)
    if self.world and Words.bad(msg.name, true) then return self:refuse(conn, NAME) end
    hello(self, conn, msg, ...)
    if conn.s and conn.me then conn.s.blocked = conn.me.blocked end
  end

  function Relay:apart(a, b) return self.world and ((a.blocked or {})[b.id] or (b.blocked or {})[a.id]) or false end

  function Relay:block(s, id)
    s.blocked = s.blocked or {}
    s.blocked[id] = true
    local other = self.byId[id]
    if other and s.room and s.room == other.room then self:leave(s) self:tell(s, { type = "room_closed", room = "", reason = "closed" }) end
  end

  local function note(self, s, text) self:tell(s, { type = "e3d_note", text = text }) end

  for kind, act in pairs(on) do
    on[kind] = function(self, s, msg, ...)
      if not self.world then return act(self, s, msg, ...) end
      if CLOSED[msg.activity or ""] then
        note(self, s, CHAT)
        if kind == "invite" then return self:tell(s, { type = "invite_closed", why = "declined", to = msg.to, activity = msg.activity }) end
        if kind == "group_open" or kind == "group_join" or kind == "direct_queue" then return self:fail(s, "bad_activity") end
      end
      if kind == "room_msg" and type(msg.msg) == "table" then
        if NEVER[msg.msg.type or ""] then msg.msg = { type = "-" }                       -- the number still counts, else it comes again
        elseif Words.scan(msg.msg, msg.msg.type == "game3_link_card") then
          note(self, s, MON)
          msg.msg = { type = "-" }
          act(self, s, msg, ...)
          local id = s.room and s.room.id
          if id then self:leave(s) self:tell(s, { type = "room_closed", room = id, reason = "closed" }) end
          return
        end
      elseif kind ~= "room_msg" then
        msg.note = nil
        if type(msg.board) == "table" then msg.board.note = nil end
        if type(msg.avatar) == "table" and Words.bad(msg.avatar.name, true) then
          note(self, s, TRAINER)
          return self:fail(s, "bad_avatar")
        end
        if kind == "invite" then
          local to = self.byId[msg.to or ""]
          if to and self:apart(s, to) then return self:tell(s, { type = "invite_closed", why = "busy", to = msg.to, activity = msg.activity }) end
        end
      end
      return act(self, s, msg, ...)
    end
  end
end
