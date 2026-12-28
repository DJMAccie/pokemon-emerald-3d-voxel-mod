-- Emerald 3D: which file is this? The start of a file tells what it wants to be, the SHA-1 tells if it is the Emerald that we can unpack. GPL-3.0.
local GameVersion = require("src.core.GameVersion")
local Roms = {}
local MB = 1024 * 1024

-- The names and sizes of a ROM that may be in a zip or 7z file.
function Roms.isName(name) name = name:lower(); return name:match("%.gba$") or name:match("%.[znv]64$") end
function Roms.isSize(n) return n == 16 * MB or n == 64 * MB end

-- head: the first 512 bytes. Returns "colosseum", "stadium" or "game", and for a game if it says it is Emerald and for which country.
function Roms.header(head, size)
  local disc = head:sub(1, 4)               -- a disc, or one that Dolphin packed (ciso, rvz, gcz)
  if head:sub(29, 32) == "\194\51\159\61" or disc == "CISO" or disc == "RVZ\1" or disc == "\1\192\11\177" then return "colosseum" end
  local first = head:byte(1)
  if (first == 0x80 or first == 0x37 or first == 0x40) and size >= 4 * MB then return "stadium" end
  if #head >= 0x150 and head:byte(0xB3) == 0x96 and size <= 32 * MB then return "game", head:sub(0xAD, 0xAF) == "BPE", head:sub(0xB0, 0xB0) end
end

-- data: the whole ROM. Returns "emerald"; or nil and a text for the player.
function Roms.identify(data, sha1)
  if GameVersion.forSha1(sha1) == "emerald" then return "emerald" end
  local _, emerald, country = Roms.header(data:sub(1, 512), #data)
  return nil, not emerald and "This is another game." or country ~= "E" and "This is not the USA/Europe version." or "This Emerald ROM was changed."
end

return Roms
