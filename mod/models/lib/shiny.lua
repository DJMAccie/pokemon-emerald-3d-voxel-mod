-- Shiny colours for the Colosseum models that have no shiny model on the disc (only the starters
-- and the legends have one). The ROM has a normal and a shiny picture of every Pokemon, pixel for
-- pixel the same drawing: each pixel tells which colour becomes which. The pictures on the model
-- get the same change of colour.
local Shiny = {}

local exp, floor, min, max = math.exp, math.floor, math.min, math.max
local SPREAD = 2 * 14 * 14 -- how far (0-255) a colour looks for others to take its change from
local LIGHT = 0.2          -- light and dark count less than the colour itself

-- light, blue-yellow, red-green; and back
local function split(r, g, b)
  local y = 0.299 * r + 0.587 * g + 0.114 * b
  return y, (b - y) * 0.564, (r - y) * 0.713
end
local function join(y, u, v)
  local r, b = y + v / 0.713, y + u / 0.564
  local g = (y - 0.299 * r - 0.114 * b) / 0.587
  local function byte(c) return max(0, min(255, floor(c + 0.5))) end
  return byte(r), byte(g), byte(b)
end

-- Lombre's leaf has on the model the green that its body has on the picture. [species][texture] = the
-- blue-yellow and red-green to look for instead.
local LEAF = { -59, -9 }
local AS = { [271] = { [1] = LEAF, [11] = LEAF, [12] = LEAF } }

-- The models are often brighter in colour than the pictures: to find the same colour, the hue counts
-- more than how strong it is.
local function hue(u, v)
  local k = math.sqrt(50 / (math.sqrt(u * u + v * v) + 8))
  return u * k, v * k
end

-- Two RGBA pictures of the same drawing -> rows { y, u, v, dy, su, sv, weight, hu, hv, moved }; nil when nothing changes.
function Shiny.pairs(normal, shiny)
  if type(normal) ~= "string" or type(shiny) ~= "string" or #normal ~= #shiny then return nil end
  local seen, rows, changed = {}, {}, false
  for p = 1, #normal - 3, 4 do
    local r, g, b, a = normal:byte(p, p + 3)
    if a > 0 then
      local key = r * 65536 + g * 256 + b
      local row = seen[key]
      if not row then
        local y, u, v = split(r, g, b)
        local sy, su, sv = split(shiny:byte(p, p + 2))
        local far = math.sqrt((su - u) ^ 2 + (sv - v) ^ 2)
        local hu, hv = hue(u, v)
        row = { y, u, v, sy - y, su, sv, 0, hu, hv, max(0, min(1, (far - 6) / 18)) }
        changed = changed or math.abs(row[4]) + far > 1
        seen[key], rows[#rows + 1] = row, row
      end
      row[7] = row[7] + 1
    end
  end
  if not changed then return nil end
  for _, row in ipairs(rows) do row[7] = math.sqrt(row[7]) end
  return rows
end

function Shiny.colour(rows, r, g, b, as)
  local y, u, v = split(r, g, b)
  local hu, hv = hue(as and as[1] or u, as and as[2] or v)
  local strong = math.sqrt(u * u + v * v)
  local nearest, far = math.huge, {}
  for i = 1, #rows do
    local row = rows[i]
    local dy, du, dv = y - row[1], hu - row[8], hv - row[9]
    far[i] = du * du + dv * dv + LIGHT * dy * dy
    nearest = min(nearest, far[i])
  end
  local sum, dy, nu, nv = 0, 0, 0, 0
  for i = 1, #rows do
    local row = rows[i]
    local w = row[7] * exp((nearest - far[i]) / SPREAD)
    -- a darker spot of the same skin changes less
    local k = max(0.4, min(1.4, (y + 16) / (row[1] + 16)))
    -- A small change moves the colour of the model; a large one (blue to silver) gives the shiny
    -- colour itself, as strong as the model has it.
    local much = row[10]
    local s = k * max(0.7, min(1.3, (strong + 10) / (math.sqrt(row[2] ^ 2 + row[3] ^ 2) + 10)))
    sum, dy = sum + w, dy + w * k * row[4]
    nu = nu + w * ((1 - much) * (u + k * (row[5] - row[2])) + much * s * row[5])
    nv = nv + w * ((1 - much) * (v + k * (row[6] - row[3])) + much * s * row[6])
  end
  return join(y + dy / sum, nu / sum, nv / sum)
end

-- Every picture of the model, once. Colours that differ less than 4 of 255 share one answer.
function Shiny.recolour(model, rows)
  if not rows then return false end
  local char, answers = string.char, {}
  for index, texture in ipairs(model.textures or {}) do
    local as = AS[model.species] and AS[model.species][index]
    local rgba, out = texture.rgba, {}
    local known = answers[as or 1] or {}
    answers[as or 1] = known
    for p = 1, #rgba - 3, 4 do
      local r, g, b, a = rgba:byte(p, p + 3)
      local key = floor(r / 4) * 4096 + floor(g / 4) * 64 + floor(b / 4)
      local to = known[key]
      if not to then
        local mr, mg, mb = floor(r / 4) * 4 + 2, floor(g / 4) * 4 + 2, floor(b / 4) * 4 + 2
        local nr, ng, nb = Shiny.colour(rows, mr, mg, mb, as)
        to = { nr - mr, ng - mg, nb - mb }
        known[key] = to
      end
      out[#out + 1] = char(max(0, min(255, r + to[1])), max(0, min(255, g + to[2])), max(0, min(255, b + to[3])), a)
    end
    texture.rgba = table.concat(out)
  end
  return true
end

-- One picture (RGBA) of National Dex number `nat` from the player's own ROM; kind: front, front_shiny. Nil = not there.
function Shiny.picture(nat, kind)
  local ok, rgba = pcall(function()
    local Pokemon = require("src.core.game3.pokemon")
    local root = (require("src.core.game3.cache_paths").CACHE_ROOT or "data/generated/gba") .. "/pokemon/"
    local cache = Pokemon._cache
    if not (cache and cache.read) then cache = require("src.core.game3.dataset").cache() end
    return cache:read(root .. kind .. "/" .. Pokemon.speciesFromNational(nat) .. ".rgba")
  end)
  return ok and type(rgba) == "string" and rgba or nil
end
function Shiny.fromRom(nat)
  return Shiny.pairs(Shiny.picture(nat, "front"), Shiny.picture(nat, "front_shiny"))
end

return Shiny
