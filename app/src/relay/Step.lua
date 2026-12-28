-- Emerald 3D: one step of a trainer, as it goes over the line. The relay and the app both read it with this: what does not fit is thrown away. GPL-3.0.
local Step = { AROUND = 6 }                                     -- maps beside his own that a player may name
local FACE = { up = true, down = true, left = true, right = true }
local GO = { walk = true, run = true, mach = true, acro = true, surf = true, dive = true }
local GAME = { emerald = true, ruby = true, sapphire = true, firered = true, leafgreen = true }
local BUSY = { battle = true, trade = true, busy = true }

local function whole(v, low, high) return type(v) == "number" and v % 1 == 0 and v >= low and v <= high and v or nil end
local function map(v) return type(v) == "string" and #v > 2 and #v <= 48 and not v:find("[^%w_]") and v or nil end

-- { map, w, h = its size in cells, x, y = the cell he goes to, z = height, face, go = how he moves, n = frames per cell (nil = he stands), hop = over a ledge,
--   game, girl, busy, mon, form, shiny = his first POKéMON }, or nil. The ids say which map in which land: H_ROUTE101, K_FR_ROUTE_1.
function Step.read(raw)
  local s = { map = map(raw.map), w = whole(raw.w, 1, 1024), h = whole(raw.h, 1, 1024), x = whole(raw.x, -16, 1040), y = whole(raw.y, -16, 1040),
    z = whole(raw.z, 0, 15) or 3, face = FACE[raw.face] and raw.face, go = GO[raw.go] and raw.go, game = GAME[raw.game] and raw.game,
    n = whole(raw.n, 1, 64), hop = raw.hop == true or nil, girl = raw.girl == true or nil, busy = BUSY[raw.busy] and raw.busy or nil,
    mon = whole(raw.mon, 1, 9999), form = whole(raw.form, 1, 99), shiny = raw.shiny == true or nil }
  return s.map and s.w and s.h and s.x and s.y and s.face and s.go and s.game and s or nil
end

function Step.around(list)                                      -- as a set
  local set = {}
  for i = 1, type(list) == "table" and Step.AROUND or 0 do local id = map(list[i]); if id then set[id] = true end end
  return set
end

return Step
