-- Emerald 3D, relay: the messages between the games in one room (room_msg). Every member has his own numbered stream, so he can
-- say what he has seen (room_ack) and gets the rest again after a lost connection (room_replay). GPL-3.0.
local Json = require("src.link.Json")
local Wire = require("src.link.Wire")
local Protocol2 = require("src.online.Protocol2")

local function set(text) local out = {} for word in text:gmatch("%S+") do out[word] = true end return out end
local OLD = set("hello party action hash replace bye forfeit records pick confirm trade_confirm")      -- generation 1 and 2
local NEW = set("bye forfeit trade_confirm rse_record_mix")                                            -- generation 3, beside game3_*
local BIG = set("rse_record_mix game3_contest_block game3_trade_party")

return function(Relay, on)
  local function line(m, seq) return '{"type":"room_msg","seq":' .. seq .. "," .. m.queue[seq] .. "}" end

  -- body = the message without its number, as text
  local function push(self, m, body)
    if not m.s or m.full then return end
    m.out = m.out + 1
    m.queue[m.out], m.bytes = body, m.bytes + #body
    if m.out - m.low >= self.limit.QUEUE or m.bytes > self.limit.QUEUE_BYTES then m.full = true return end      -- tickRooms takes him out
    if m.s.conn then self.out(m.s.conn, line(m, m.out)) end
  end

  function Relay:relayInner(room, inner)                       -- a message of the relay itself, to all of them
    local body = '"seat":-1,"relay":true,"msg":' .. Json.encode(inner)
    for _, m in ipairs(room.members) do push(self, m, body) end
  end

  function Relay:forward(room, from, inner, text)              -- to everybody but the sender
    local body = '"clientSeq":' .. from.clientSeq .. ',"seat":' .. from.seat .. ',"msg":' .. (text or Json.encode(inner))
    for _, m in ipairs(room.members) do if m ~= from then push(self, m, body) end end
  end

  function Relay:kickSlow(m)
    local s, id = m.s, m.s.room.id
    self:leave(s, "disconnect")
    if s.conn then self:tell(s, { type = "room_closed", room = id, reason = "backlog" }) else s.lost = { id = id, why = "backlog", member = m } end
  end

  local function trim(m, seq)
    while m.low <= seq and m.low <= m.out do
      m.bytes = m.bytes - #(m.queue[m.low] or "")
      m.queue[m.low], m.low = nil, m.low + 1
    end
  end

  function on.room_ack(_, s, msg) if s.member then trim(s.member, msg.seq) end end

  -- What he missed, in lines that his client can read. The first line also says which of his own messages we have.
  function Relay:replay(s, m, ack, seated)
    trim(m, ack)
    local seq, first = m.low, true
    repeat
      local list, bytes = {}, 0
      while m.queue[seq] and #list < self.limit.REPLAY and (bytes == 0 or bytes + #m.queue[seq] < self.limit.REPLAY_BYTES) do
        list[#list + 1] = '{"seq":' .. seq .. "," .. m.queue[seq] .. "}"
        bytes, seq = bytes + #m.queue[seq], seq + 1
      end
      self.out(s.conn, '{"type":"room_replay","from":' .. m.low - 1 .. (first and seated and ',"yourSeq":' .. m.clientSeq or "") .. ',"msgs":[' .. table.concat(list, ",") .. "]}")
      first = false
    until not m.queue[seq]
  end

  local function allowed(room, m, kind)
    if room.engine < 3 then return OLD[kind] end
    if kind == "game3_mg_state" and m.seat ~= room.leader then return false end
    return NEW[kind] or kind:sub(1, 6) == "game3_"
  end

  function on.room_msg(self, s, msg)
    local room, m, seq = s.room, s.member, Wire.num(msg.seq, 0, 0)
    if not room or seq <= m.clientSeq then return end          -- we have this one already
    m.clientSeq = seq                                          -- also when we refuse it: else it comes again after a resume
    local raw = msg.msg
    if type(raw) ~= "table" or Protocol2.RELAY_INNER[raw.type or ""] then return end
    local inner = Wire.sanitize(raw)
    if not inner then return end
    inner.relay = nil
    if room.xg then return self:xgMessage(room, m, inner) end
    if room.stage ~= "battling" or not allowed(room, m, inner.type) then return end
    local text = Json.encode(inner)
    if #text > (BIG[inner.type] and self.limit.INNER_BIG or self.limit.INNER) then return end
    room.touched = self.now()
    if inner.type == "trade_confirm" or inner.type == "game3_trade_confirm" then return self:confirm(room, m, inner) end
    self:forward(room, m, inner, text)
    self:watch(room, m, inner)
  end
end
