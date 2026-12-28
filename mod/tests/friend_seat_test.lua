-- A friend who surfs sits on the back of his 3D Pokemon like the player on his own: the real Gen3FieldModels, Gen3SurfMount and Gen3Friends, asked
-- in the order of Gen3Scene.draw. The thread that makes a model is played here.
local now = 0
local function anything() return setmetatable({}, { __index = function() return function() return setmetatable({}, { __index = function() return function() end end }) end end }) end
local any = anything()
local made = { { name = 'LAPRAS', pose = any.x(), paint = any.x(), vertices = 4, mesh = any.x(), index = any.x(), bytes = 100, rows = 2, time = 1, mean = 0, top = 40, low = 0, rest = 0, bright = .5,
  box = { minX = -20, maxX = 20, minY = 0, maxY = 40, minZ = -20, maxZ = 20 }, seat = { x = 0, z = 0, low = 0, tops = { 30, 30 } } } }
local jobs = 0
love = {
  timer = { getTime = function() return now end }, graphics = setmetatable({}, { __index = function() return function() return any.x() end end }), math = { random = function() return 0 end },
  thread = { newThread = function() return { start = function() end, isRunning = function() return true end } end,
    getChannel = function(n) return { clear = function() end, push = function() jobs = jobs + 1 end, getCount = function() return 0 end, performAtomic = function(s, f) f(s) end,
      pop = function() if n:find('made') and jobs > 0 then return table.remove(made, 1) end end } end },
}
local Friends = {}
package.loaded['src.core.SessionLifecycle'] = { registerProcessShutdown = function() end }
package.loaded['src.core.game3.map'] = { currentDef = function() end }
package.loaded['src.core.game3.objects'], package.loaded['src.core.game3.player'], package.loaded['src.link3d.Friends'] = {}, {}, Friends
local def = { name = 'LAPRAS', nat = 131, scale = 1, sunk = .3 }
local V = { mod = { exports = { models = {}, fieldModel = function(gid) return gid == 900 and def end, surfMount = function() return 900, { back = 20, deep = 0, neck = 40 }, 40 end } } }
local parts = { Voxel3D = { depthReadable = function() end }, ShadowMap = {}, Gen3FieldPixels = { SNAP = '' }, BodyPalette = { of = function() end, gain = function() return 1 end },
  NewShader = { make = function() return {} end }, Gen3Figures = {}, Gen3Integration = { active = true, level = 3, worldDirection = function(f) return f end } }
function V.require(n) if not parts[n] then parts[n] = assert(loadfile('lib/' .. n .. '.lua'))(V) end return parts[n] end
local Bodies, Surf = V.require('Gen3FieldModels'), V.require('Gen3SurfMount')
V.require('Gen3Friends').install()
local friend, row, mount, me = { mon = 131, shiny = false }, { facing = 'down' }, {}, { carries = true }
local function ask() mount.raiseY, row.raiseY, row.setBack, mount.facing = 0, 0, nil, 'down'; Friends.mount(friend, row, mount) end      -- as Friends.rows does each time
for _ = 1, 5 do
  now = now + 1 / 60
  ask(); Bodies.begin(true); ask()
  local lift, back = -row.raiseY, row.setBack
  for _, who in ipairs { mount, me } do local d = Bodies.has(900, who, Bodies.collect); if d then Bodies.add(d, 900, who, 8, 0, 8, 0, 'down', mount.scale) end end
  local seat, _, mine = Surf.seat(Surf.sprite { species = 131 }, me, 'down', 0)
  friend.last = { lift, back, seat, mine }
end
local lift, back, seat, mine = unpack(friend.last)
assert(mine and seat ~= 0, 'the player himself sits on the model')
assert(lift == seat and back == mine, ('the friend sits at %s, %s and the player at %s, %s'):format(lift, tostring(back), seat, tostring(mine)))
print('friend seat ok')
