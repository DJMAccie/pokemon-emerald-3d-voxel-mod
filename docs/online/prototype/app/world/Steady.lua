-- Emerald 3D: a line that survives a short break. Both sides number what they send and keep it until the other side has it. After a break
-- the new connection says how far it got and the rest is sent again, so the game does not notice anything. Pure rules, no socket. GPL-3.0.
-- First message of both: {"e3d":1,"line":"id","got":n}. After that: "<number> <got>\n<lines>"; number 0 = only "I have it" or "I am still here".
-- The cloud does the same in tool/steady.js.
local Steady = {}
Steady.__index = Steady
Steady.ACK, Steady.LATE = 16, 5                          -- say "I have it" after 16 messages or 5 seconds
Steady.ALIVE, Steady.CALM = 15, 50                       -- "I am still here" after 15 seconds, or 50 when nothing happened for a minute
Steady.KEEP = 2 * 1024 * 1024                            -- bytes that we keep for the other side

function Steady.new(now) return setmetatable({ now = now, id = "", sent = 0, got = 0, told = 0, keep = {}, size = 0, at = now(), busy = now() }, Steady) end

function Steady:hello(extra) return ('{"e3d":1,"line":"%s","got":%d%s}'):format(self.id, self.got, extra or "") end

function Steady:pack(text)                               -- a message of ours -> what goes over the line
  self.sent, self.busy = self.sent + 1, self.now()
  self.keep[#self.keep + 1] = { self.sent, text }
  self.size = self.size + #text
  return self:head(self.sent) .. text, self.size <= Steady.KEEP
end

function Steady:head(n)
  self.told, self.owe, self.at = self.got, nil, self.now()
  return n .. " " .. self.got .. "\n"
end

function Steady:drop(got)
  local n = 0
  while self.keep[n + 1] and self.keep[n + 1][1] <= got do n = n + 1 self.size = self.size - #self.keep[n][2] end
  if n > 0 then
    local rest = {}
    for i = n + 1, #self.keep do rest[#rest + 1] = self.keep[i] end
    self.keep = rest
  end
end

-- The answer to our hello. true + what has to be sent again, or false: the other side does not know us any more
function Steady:back(text)
  local id, got = text:match('"line":"(%x+)"'), tonumber(text:match('"got":(%d+)'))
  if not id or not got then return nil end
  local fresh = id ~= self.id
  if fresh then
    self.id, self.sent, self.got, self.told, self.keep, self.size, self.owe = id, 0, 0, 0, {}, 0, nil
    return false, {}
  end
  self:drop(got)
  local again = {}
  for i, m in ipairs(self.keep) do again[i] = self:head(m[1]) .. m[2] end
  return true, again
end

function Steady:unpack(data)                             -- what came in -> the text, or nil when it is nothing new
  local n, got, at = data:match("^(%d+) (%d+)\n()")
  if not n then return nil, "bad" end
  n = tonumber(n)
  self:drop(tonumber(got))
  if n == 0 or n <= self.got then return end
  if n ~= self.got + 1 then return nil, "gap" end        -- cannot happen on TCP; if it does, a new connection sends it again
  self.got, self.busy = n, self.now()
  self.owe = self.owe or self.now()
  return data:sub(at)
end

function Steady:due()                                    -- something to say although the game says nothing?
  local now = self.now()
  if self.owe and (self.got - self.told >= Steady.ACK or now - self.owe > Steady.LATE) or now - self.at > (now - self.busy < 60 and Steady.ALIVE or Steady.CALM) then return self:head(0) end
end

return Steady
