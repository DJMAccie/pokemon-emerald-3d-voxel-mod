-- Emerald 3D: which file is this? The start of a file tells what it wants to be, the SHA-1 tells if it is a game that we can unpack. GPL-3.0.
local GameVersion = require("src.core.GameVersion")
local Roms = {}
local MB = 1024 * 1024
local GBA = { BPR = "firered", BPG = "leafgreen", AXV = "ruby", AXP = "sapphire", BPE = "emerald" }
local GB = { ["POKEMON RED"] = "red", ["POKEMON BLUE"] = "blue", ["POKEMON YELLOW"] = "yellow",
  POKEMON_GLD = "gold", POKEMON_SLV = "silver", PM_CRYSTAL = "crystal" }

-- The names and sizes of a ROM that may be in a zip or 7z file.
function Roms.isName(name) name = name:lower(); return name:match("%.gba?$") or name:match("%.gbc$") or name:match("%.[znv]64$") end
function Roms.isSize(n) return n == MB or n == 2 * MB or n == 16 * MB or n == 64 * MB end

-- "FireRed": short enough for a button.
function Roms.short(version) return (GameVersion.info(version).displayName:gsub("^Pokemon ", "")) end

-- head: the first 512 bytes. Returns "colosseum", "stadium" or "game", and for a game which one it says it is and for which country.
function Roms.header(head, size)
  local disc = head:sub(1, 4)               -- a disc, or one that Dolphin packed (ciso, rvz, gcz)
  if head:sub(29, 32) == "\194\51\159\61" or disc == "CISO" or disc == "RVZ\1" or disc == "\1\192\11\177" then return "colosseum" end
  local first = head:byte(1)
  if (first == 0x80 or first == 0x37 or first == 0x40) and size >= 4 * MB then return "stadium" end
  if #head < 0x150 then return end
  if head:byte(0xB3) == 0x96 and size <= 32 * MB then return "game", GBA[head:sub(0xAD, 0xAF)], head:sub(0xB0, 0xB0) end
  if head:sub(0x105, 0x108) == "\206\237\102\102" and size <= 8 * MB then      -- the logo that every Game Boy game starts with
    for title, version in pairs(GB) do if head:sub(0x135, 0x134 + #title) == title then return "game", version end end
    return "game"
  end
end

-- data: the whole ROM. Returns the version; or nil, the game it says it is and a text for the player.
function Roms.identify(data, sha1)
  local version = GameVersion.forSha1(sha1)
  if version then return version end
  local _, says, country = Roms.header(data:sub(1, 512), #data)
  if not says then return nil, nil, "This is another game." end
  if country and country ~= "E" then return nil, says, "This is not the USA/Europe version." end
  return nil, says, country and ("This %s ROM was changed."):format(Roms.short(says)) or "This is not the original USA version."
end

return Roms
