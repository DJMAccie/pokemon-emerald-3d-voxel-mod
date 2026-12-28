-- Emerald 3D: names that strangers may see in the world. The same file for the app (says it before you go) and for the relay in the cloud (says no).
-- Plain Lua. The list (words.txt) comes from "List of Dirty, Naughty, Obscene, and Otherwise Bad Words" (CC BY 4.0) and our own words. GPL-3.0.
local Words = {}
local whole, inside = {}, {}

local LOOKS = { ["0"] = "o", ["1"] = "i", ["3"] = "e", ["4"] = "a", ["5"] = "s", ["7"] = "t", ["8"] = "b", ["9"] = "g", ["@"] = "a", ["$"] = "s", ["!"] = "i", ["|"] = "i", ["+"] = "t" }
local ACCENT = {}                                              -- the letters of the old games with a sign on them: two bytes of UTF-8 -> one letter
for letter, list in pairs({ a = "àáâäãå", c = "ç", e = "èéêë", i = "ìíîï", n = "ñ", o = "òóôöõø", u = "ùúûü", A = "ÀÁÂÄÃÅ", C = "Ç", E = "ÈÉÊË", I = "ÌÍÎÏ", N = "Ñ", O = "ÒÓÔÖÕØ", U = "ÙÚÛÜ" }) do
  for c in list:gmatch("[\195][\128-\191]") do ACCENT[c] = letter:lower() end
end

local function squeeze(text) local last return (text:gsub("%a", function(c) if c == last then return "" end last = c end)) end      -- fuuuck -> fuck

function Words.load(text)
  whole, inside = {}, {}
  for line in text:gmatch("[^\r\n]+") do
    if line:sub(1, 1) == "=" then whole[line:sub(2)] = true else inside[#inside + 1] = line inside[line] = true end
  end
end

local function hit(joined)
  if whole[joined] or inside[joined] then return true end
  for _, w in ipairs(inside) do if joined:find(w, 1, true) then return true end end
end

-- true = strangers may not see this. digits: also more than five numbers is wrong (a telephone number).
function Words.bad(text, digits)
  if type(text) ~= "string" then return false end
  if digits and select(2, text:gsub("%d", "")) > 5 then return true end
  text = text:gsub("[\195][\128-\191]", ACCENT):lower()
  local plain = text:gsub("[^%a]+", " ")                       -- as it is: "RED#123" is just red
  local looks = text:gsub("#%d+$", ""):gsub("[%d@$!|+]", LOOKS):gsub("[^%a]+", " ")
  for _, version in ipairs({ plain, looks }) do
    for word in version:gmatch("%a+") do if whole[word] or whole[squeeze(word)] then return true end end
    local joined = version:gsub(" ", "")                       -- f.u.c.k
    if hit(joined) or hit(squeeze(joined)) then return true end
  end
  return false
end

-- Every text that a player can choose himself, in a message of a game or of the client. Returns the first bad one.
local CHOSEN = { name = true, nickname = true, otName = true, ot = true, playerName = true, trainerName = true, note = true, text = true, title = true, author = true }
local TECHNICAL = { type = true, kind = true, id = true, version = true, fingerprint = true, hash = true, value = true, parts = true, match = true, room = true, session = true, token = true, rulesetId = true, engineVersion = true, apiVersion = true, rng = true, cart = true }
function Words.scan(msg, all, key, depth)                      -- all = also under names that we do not know (the trainer card)
  if type(msg) == "string" then return (CHOSEN[key] or all and not TECHNICAL[key]) and Words.bad(msg, CHOSEN[key]) and msg or nil end
  if type(msg) ~= "table" or (depth or 0) > 12 then return end
  for k, v in pairs(msg) do
    if not TECHNICAL[k] then
      local found = Words.scan(v, all or k == "mail" or k == "card", type(k) == "string" and k or key, (depth or 0) + 1)
      if found then return found end
    end
  end
end

return Words
