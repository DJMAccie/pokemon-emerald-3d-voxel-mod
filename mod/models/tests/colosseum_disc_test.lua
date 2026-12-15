-- hoenn/disc.lua: the file table of an .iso and a .ciso, and what it says about other files.
-- The images are made here; there is no game data in them.
package.path = "./?.lua;./?/init.lua;" .. package.path
local Disc = require("mods.emerald_3d_voxel_mod.models.hoenn.disc")

local checks = 0
local function ok(value, message)
  checks = checks + 1
  if not value then error("FAIL " .. message, 0) end
end
local function be32(n)
  return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end
local function pad(s, n) return s .. ("\0"):rep(n - #s) end
local function open(image)
  return Disc.new(function(offset, length) return image:sub(offset + 1, offset + length) end)
end
local function refused(image, text)
  local fine, why = pcall(open, image)
  ok(not fine and tostring(why):find(text, 1, true), text .. " (got " .. tostring(why) .. ")")
end

-- one directory with one file; the file lies across two blocks of the .ciso
local BLOCK = 0x8000
local content = ("Treecko!"):rep(100)
local at = 4 * BLOCK - 300
local names = "pkx\0pkx_test.fsys\0"
local fst = be32(0x01000000) .. be32(0) .. be32(3) .. be32(0x01000000) .. be32(0) .. be32(3)
  .. be32(4) .. be32(at) .. be32(#content) .. names
local iso = pad(pad(pad("GC6E01", 0x424) .. be32(0x2000) .. be32(#fst), 0x2000) .. fst, at) .. content
iso = pad(iso, 6 * BLOCK)

local packed, blocks = {}, {}
for i = 0, 5 do
  local block = iso:sub(i * BLOCK + 1, (i + 1) * BLOCK)
  local used = block:find("[^%z]") ~= nil
  packed[i + 1] = used and "\1" or "\0"
  if used then blocks[#blocks + 1] = block end
end
ok(#blocks == 3, "the .ciso leaves the empty blocks out")
local ciso = pad("CISO" .. "\0\128\0\0" .. table.concat(packed), 0x8000) .. table.concat(blocks)

-- the second value is the length at which the file on the disc is cut in half
for name, case in pairs({ iso = { iso, at + 400 }, ciso = { ciso, #ciso - BLOCK + 100 } }) do
  local image = case[1]
  local disc = open(image)
  local entry = disc:files()["pkx_test.fsys"]
  ok(entry and entry[1] == at and entry[2] == #content, name .. ": the file is in the table")
  ok(disc:read(entry[1], entry[2]) == content, name .. ": the file reads back")
  ok(disc:read(BLOCK, 16) == ("\0"):rep(16), name .. ": an empty block is zeros")
  local fine, why = pcall(Disc.read, open(image:sub(1, case[2])), at, #content)
  ok(not fine and why == "This file is not complete.", name .. ": a cut file is refused")
end

refused("GXXE01" .. iso:sub(7), "This is not Pokemon Colosseum.")
refused("RVZ\1" .. iso:sub(5), "This disc is packed.")
refused("GC", "not")

-- LZSS: a flag byte of ones means eight plain bytes; a zero bit copies from what came before
local lz = "LZSS" .. be32(11) .. be32(0) .. be32(0) .. "\127" .. "abcdefg" .. "\238\241"
local body = be32(0) .. be32(0x80) .. be32(#lz) .. be32(0x80000000) .. be32(11) .. be32(#lz)
local fsys = pad(pad(pad(pad("FSYS", 0x40) .. be32(0x50), 0x50) .. be32(0x60), 0x60) .. body, 0x80) .. lz
ok(Disc.firstInArchive(fsys) == "abcdefgabcd", "LZSS unpacks: " .. tostring(Disc.firstInArchive(fsys)))
print(("%d/%d checks passed"):format(checks, checks))
