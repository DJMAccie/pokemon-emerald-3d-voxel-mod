-- Emerald 3D: the code for a friend far away: "XXXX-XXXX-XXXX" = 60 bits = address 32, port 4, key 16, check 8. GPL-3.0.
-- The check is a CRC with a polynomial that has no factors, so one wrong character or two swapped neighbours are always seen.
local bit = require("bit")
local Nets = require("src.nearby.Nets")
local Code = { PORT = 7894 }                                    -- the port in a code is PORT + 0..15
local LETTERS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"               -- without I L O U: they look like others
local VALUE = { O = 0, I = 1, L = 1 }
for i = 1, 32 do VALUE[LETTERS:sub(i, i)] = i - 1 end

local function check(high, low)                                 -- high = the first 30 bits, low = the other 22
  local crc = 0xE3
  for _, part in ipairs { { high, 29 }, { low, 21 } } do
    for i = part[2], 0, -1 do
      crc = bit.bxor(crc * 2, bit.band(bit.rshift(part[1], i), 1) * 256)
      if crc >= 256 then crc = bit.bxor(crc, 0x11D) end
    end
  end
  return crc
end

function Code.encode(t)
  local ip, port = assert(Nets.number(t.ip), "no address"), t.port - Code.PORT
  assert(port >= 0 and port < 16 and t.key >= 0 and t.key < 65536, "port or key out of range")
  local high, low = math.floor(ip / 4), (ip % 4) * 1048576 + port * 65536 + t.key
  low = low * 256 + check(high, low)
  local out = {}
  for i = 5, 0, -1 do
    local at = 32 ^ i
    out[6 - i], out[12 - i] = math.floor(high / at) % 32, math.floor(low / at) % 32
  end
  for i = 1, 12 do out[i] = LETTERS:sub(out[i] + 1, out[i] + 1) end
  return (table.concat(out):gsub("(....)(....)", "%1-%2-"))
end

function Code.decode(text)
  text = tostring(text or ""):sub(1, 64):upper():gsub("[%s%-]", "")
  if #text ~= 12 then return nil, "A code has 12 letters and digits." end
  local half = { 0, 0 }
  for i = 1, 12 do
    local v = VALUE[text:sub(i, i)]
    if not v then return nil, "There is no \"" .. text:sub(i, i) .. "\" in a code." end
    local h = i <= 6 and 1 or 2
    half[h] = half[h] * 32 + v
  end
  local high, low = half[1], math.floor(half[2] / 256)
  if check(high, low) ~= half[2] % 256 then return nil, "This code is not right. Look at it again." end
  return { ip = Nets.text(high * 4 + math.floor(low / 1048576)), port = Code.PORT + math.floor(low / 65536) % 16, key = low % 65536 }
end

return Code
