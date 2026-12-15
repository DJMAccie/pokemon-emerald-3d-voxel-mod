-- Reads a Pokemon Colosseum disc image (.iso, .gcm or Dolphin .ciso) in pieces: the file
-- table, the FSYS archives and their LZSS packing. Plain Lua, so it also runs in a thread.
local bit = require("bit")
local ffi = require("ffi")
local band, bor, rshift, lshift = bit.band, bit.bor, bit.rshift, bit.lshift

local Disc = {}
Disc.__index = Disc
Disc.IDS = { GC6E = true, GC6P = true, GC6J = true } -- USA, Europe, Japan

local function be32(s, at) -- at counts from 0
  local a, b, c, d = s:byte(at + 1, at + 4)
  if not d then error("This file is not complete.", 0) end
  return a * 16777216 + b * 65536 + c * 256 + d
end

local function le32(s, at)
  local a, b, c, d = s:byte(at + 1, at + 4)
  if not d then error("This file is not complete.", 0) end
  return d * 16777216 + c * 65536 + b * 256 + a
end

-- `readAt(offset, length)` gives raw bytes of the image file.
function Disc.new(readAt)
  local self = setmetatable({ readAt = readAt }, Disc)
  local head = readAt(0, 0x8000) or ""
  local magic = head:sub(1, 4)
  if magic == "RVZ\1" or magic == "WIA\1" or magic == "\1\192\11\177" or head:sub(0x201, 0x204) == "NKIT" then
    error("This disc is packed. Dolphin: Convert File, ISO.", 0)
  end
  if magic == "CISO" then
    local size = le32(head, 4)
    if size < 0x8000 or size > 0x10000000 then error("This file is damaged.", 0) end
    local index, n = {}, 0
    for i = 0, #head - 9 do
      if head:byte(i + 9) ~= 0 then index[i] = n; n = n + 1 end
    end
    self.blockSize, self.index = size, index
  end
  if not Disc.IDS[self:read(0, 4)] then error("This is not Pokemon Colosseum.", 0) end
  return self
end

function Disc:read(offset, length)
  local out = {}
  if not self.index then
    out[1] = self.readAt(offset, length) or ""
  else
    local size, left = self.blockSize, length
    while left > 0 do
      local block = math.floor(offset / size)
      local inner = offset - block * size
      local take = math.min(left, size - inner)
      local slot = self.index[block]
      out[#out + 1] = slot and (self.readAt(0x8000 + slot * size + inner, take) or "") or ("\0"):rep(take)
      offset, left = offset + take, left - take
    end
  end
  local bytes = table.concat(out)
  if #bytes ~= length then error("This file is not complete.", 0) end
  return bytes
end

-- file name -> { offset, size } for every file on the disc
function Disc:files()
  local at = self:read(0x424, 8)
  local offset, size = be32(at, 0), be32(at, 4)
  if size < 12 or size > 0x2000000 then error("This file is damaged.", 0) end
  local fst = self:read(offset, size)
  local count = be32(fst, 8)
  if count * 12 > size then error("This file is damaged.", 0) end
  local names, out = count * 12, {}
  for i = 1, count - 1 do
    local entry = i * 12
    if fst:byte(entry + 1) ~= 1 then -- 1 = directory
      local from = names + be32(fst, entry) % 16777216 + 1
      local stop = fst:find("\0", from, true)
      if stop then out[fst:sub(from, stop - 1)] = { be32(fst, entry + 4), be32(fst, entry + 8) } end
    end
  end
  return out
end

local function lzss(data)
  local size, n = #data, be32(data, 4)
  if n > 0x4000000 then error("a packed file on this disc is damaged", 0) end
  local src = ffi.cast("const uint8_t *", data)
  local out, ring = ffi.new("uint8_t[?]", n + 18), ffi.new("uint8_t[4096]")
  local r, i, flags, len = 4096 - 18, 16, 0, 0
  while len < n and i < size do
    flags = rshift(flags, 1)
    if band(flags, 0x100) == 0 then flags = bor(src[i], 0xFF00); i = i + 1 end
    if band(flags, 1) ~= 0 then
      if i >= size then break end
      local c = src[i]; i = i + 1
      out[len] = c; len = len + 1
      ring[r] = c; r = band(r + 1, 4095)
    else
      if i + 1 >= size then break end
      local c1, c2 = src[i], src[i + 1]; i = i + 2
      local pos = bor(c1, lshift(band(c2, 0xF0), 4))
      for k = 0, band(c2, 0x0F) + 2 do
        local c = ring[band(pos + k, 4095)]
        out[len] = c; len = len + 1
        ring[r] = c; r = band(r + 1, 4095)
      end
    end
  end
  if len ~= n then error("a packed file on this disc is damaged", 0) end
  return ffi.string(out, n)
end

-- The first file in an FSYS archive, unpacked (a pkx_*.fsys holds one model).
function Disc.firstInArchive(data)
  if data:sub(1, 4) ~= "FSYS" then error("not an FSYS archive", 0) end
  local entry = be32(data, be32(data, 0x40))
  local offset, size, flags = be32(data, entry + 4), be32(data, entry + 8), be32(data, entry + 12)
  if flags >= 0x80000000 then size = be32(data, entry + 0x14) end
  local blob = data:sub(offset + 1, offset + size)
  if #blob ~= size then error("the archive stops too early", 0) end
  return blob:sub(1, 4) == "LZSS" and lzss(blob) or blob
end

return Disc
