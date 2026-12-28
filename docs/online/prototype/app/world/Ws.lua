-- Emerald 3D: the WebSocket language (RFC 6455), only what a client needs. Bytes in, bytes out: no socket here. GPL-3.0.
local bit = require("bit")
local okFfi, ffi = pcall(require, "ffi")

local Ws = {}
Ws.MAX = 1024 * 1024        -- bytes of one message from the cloud

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function Ws.base64(text)
  local out = {}
  for i = 1, #text, 3 do
    local a, b, c = text:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    for k = 3, 0, -1 do
      local at = math.floor(n / 64 ^ k) % 64 + 1
      out[#out + 1] = (k == 1 and not b or k == 0 and not c) and "=" or B64:sub(at, at)
    end
  end
  return table.concat(out)
end

-- The question that turns a web connection into a WebSocket.
function Ws.hello(host, port, path, key, extra)
  local name = (port == 80 or port == 443) and host or host .. ":" .. port
  return ("GET %s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\nUser-Agent: Emerald3D\r\n%s\r\n")
    :format(path, name, key, extra or "")
end

-- The answer. nil = not complete yet. Otherwise { status=, head = {name -> value}, ok =, rest = bytes after it }
function Ws.answer(buf)
  local _, stop = buf:find("\r\n\r\n", 1, true)
  if not stop then return #buf > 16384 and { status = 0, head = {}, rest = "" } or nil end
  local status = tonumber(buf:match("^HTTP/1%.%d (%d%d%d)")) or 0
  local head = {}
  for name, value in buf:sub(1, stop):gmatch("\r\n([^:\r\n]+):[ \t]*([^\r\n]*)") do head[name:lower()] = value end
  return { status = status, head = head, rest = buf:sub(stop + 1),
    ok = status == 101 and (head.upgrade or ""):lower() == "websocket" }
end

local function mask(data, a, b, c, d)
  local key = { [0] = a, b, c, d }
  if okFfi then
    local n = #data
    local out = ffi.new("uint8_t[?]", n)
    ffi.copy(out, data, n)
    for i = 0, n - 1 do out[i] = bit.bxor(out[i], key[bit.band(i, 3)]) end
    return ffi.string(out, n)
  end
  local out = {}
  for i = 1, #data do out[i] = string.char(bit.bxor(data:byte(i), key[(i - 1) % 4])) end
  return table.concat(out)
end

-- One frame from us. BINARY (2) for game lines: names of the old games are not always good UTF-8, and a text frame must be. 8 close, 9 ping, 10 pong.
function Ws.frame(op, data, random)
  local n = #data
  local size
  if n < 126 then size = string.char(128 + n)
  elseif n < 65536 then size = string.char(128 + 126, math.floor(n / 256), n % 256)
  else size = string.char(128 + 127, 0, 0, 0, 0, math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
  local a, b, c, d = random(256), random(256), random(256), random(256)
  return string.char(128 + op) .. size .. string.char(a, b, c, d) .. mask(data, a, b, c, d)
end

-- Reads frames from a growing buffer. feed(bytes) -> list of { op =, data = }, or nil, why
function Ws.reader()
  local r = { buf = "", parts = nil }
  function r:feed(bytes)
    self.buf = #self.buf > 0 and self.buf .. bytes or bytes
    local out, at = {}, 1
    while true do
      local a, b = self.buf:byte(at, at + 1)
      if not b then break end
      local fin, op, n, head = a >= 128, a % 16, b % 128, 2
      if b >= 128 or a % 128 >= 16 then return nil, "bad frame" end      -- a server never masks, and we asked for no extensions
      if n == 126 then
        local x, y = self.buf:byte(at + 2, at + 3)
        if not y then break end
        n, head = x * 256 + y, 4
      elseif n == 127 then
        local x = { self.buf:byte(at + 2, at + 9) }
        if #x < 8 then break end
        n = 0
        for i = 1, 8 do n = n * 256 + x[i] end
        head = 10
      end
      if n > Ws.MAX then return nil, "too big" end
      if #self.buf < at + head + n - 1 then break end
      local data = self.buf:sub(at + head, at + head + n - 1)
      at = at + head + n
      if op >= 8 then
        out[#out + 1] = { op = op, data = data }
      else
        if op ~= 0 then self.parts, self.op, self.size = {}, op, 0 end
        if not self.parts then return nil, "bad frame" end
        self.size = self.size + n
        if self.size > Ws.MAX then return nil, "too big" end
        self.parts[#self.parts + 1] = data
        if fin then
          out[#out + 1] = { op = self.op, data = table.concat(self.parts) }
          self.parts = nil
        end
      end
    end
    if at > 1 then self.buf = self.buf:sub(at) end
    return out
  end
  return r
end

return Ws
