-- From the project root, luajit app/tests/keep_test.lua [game folder of app/assemble.sh]. Never lose your adventure (src/launcher/Keep.lua) in all 11 games:
-- the save code of the engine is real, the disk is a table that can break or be full at every step. There is no ROM here, so the worlds are empty.
local GAME = arg[1] or os.tmpname()
if not arg[1] then os.remove(GAME); local ok = os.execute('bash app/assemble.sh ' .. GAME .. ' > /dev/null'); assert(ok == 0 or ok == true, 'app/assemble.sh') end
package.path = GAME .. '/?.lua;' .. GAME .. '/?/init.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;' .. package.path
love = require('tests.love_stub')
local Logger = require('src.core.Logger'); for _, k in ipairs {'warn', 'info', 'error'} do Logger[k] = function() end end
local Version, SaveData, Save2 = require('src.core.GameVersion'), require('src.core.SaveData'), require('src.core.gen2.Save')
local Schema, Runtime, Txn = require('src.core.game3.save_schema_firered'), require('src.core.game3.runtime'), require('src.online.union.TradeTxn')
local Keep = require('src.launcher.Keep')
local CLASS = {require('src.core.Game'), require('src.core.Game2'), require('src.core.Game3')}
require('src.core.game3.save_sections').newGame = function() end

-- a clock that we set, and a check sum that is good enough here
local clock, seconds = 1767000000, 0
local date = os.date
os.time = function(t) return t and clock or clock end
os.date = function(f, t) return date(f, t or clock) end
love.timer = love.timer or {}; love.timer.getTime = function() return seconds end
love.data = love.data or {}
love.data.hash = function(_, text) local a, b = 1, 0; for i = 1, #text do a = (a + text:byte(i)) % 65521; b = (b + a) % 65521 end; return ('%04x%04x%x'):format(a, b, #text) end
love.data.encode = function(_, _, text) return text end
local function later(s) clock, seconds = clock + s, seconds + s end

-- how = 'cut': the power is off from step `at` on, half a file may be there; 'full': no write works from there
local disk
local function step(name, body)
  if disk.dead then return false end
  disk.ops = disk.ops + 1
  if disk.at and disk.ops >= disk.at and (body or disk.how == 'cut') then
    if disk.how == 'cut' then disk.dead = true end
    if body and disk.half then disk.files[name] = body:sub(1, math.floor(#body * disk.half)) end
    return false
  end
  return true
end
local fs = {createDirectory = function() return true end}
function fs.getInfo(n) return disk.files[n] and {type = 'file', size = #disk.files[n]} or nil end
function fs.read(n) return disk.files[n] end
function fs.write(n, b) if not step(n, b) then return false, 'No space left' end; disk.files[n] = b; return true end
function fs.remove(n) if step(n) then disk.files[n] = nil end; return true end
function fs.getDirectoryItems(dir) local t = {}; for n in pairs(disk.files) do local k = n:match('^' .. dir .. '/([^/]+)$'); if k then t[#t + 1] = k end end; return t end
SaveData.portableFs = function() return fs end
local function copyOf(d) local t = {files = {}, ops = 0}; for k, v in pairs(d and d.files or {}) do t.files[k] = v end; return t end

local session; Runtime.getSession = function() return session end
local ORDER, GEN = {'red', 'blue', 'yellow', 'gold', 'silver', 'crystal', 'ruby', 'sapphire', 'emerald', 'firered', 'leafgreen'}, nil
local function game(v, name)
  Version.set(v); GEN = Version.generation(v)
  local g
  if GEN == 3 then
    require('src.import.gba.versions').select(v); require('src.core.game3.profile').reset()
    session = Schema.newGame({version = v, name = name, rngSeed = #name * 77 + name:byte(), runScript = function() end})
    g = {session = session, phase = 'field', data = {}}
  else
    g = {save = GEN == 1 and SaveData.newGame({version = v, playerName = name}) or Save2.newGame({playerName = name}), data = {}}
    g.save.version, g.save.player.name = v, name
    local world = {player = {}, map = {}, acceptsMenuInput = function() return true end}
    if GEN == 1 then g.overworld, g.stack = world, {states = {world}} else g.world = world; g.snapshotSave = function(self) return self.save end end
  end
  g.quickSaveAllowed = GEN == 3 and function() return g.phase == 'field' end or nil
  return setmetatable(g, {__index = CLASS[GEN]})
end
local function save(g) return (g.saveGame or g.writeSave)(g) ~= false end
local function money(g, n) if g.session then g.session.money = n else g.save.player.money = n end end
local function own(v) local t = SaveData.load(v); return t and (t.player and t.player.money or t.money), t and (t.player and t.player.name or t.name) end

for _, v in ipairs(ORDER) do
  disk = copyOf()
  local mia = game(v, 'MIA')
  local main = SaveData.saveFilename(v)
  -- 1. he never saved: also then he can go on
  money(mia, 5); later(60); assert(Keep.leave(mia), v .. ': the first time'); assert(not own(v) and Keep.left(v).name == 'MIA')
  local first = copyOf(disk); assert(Keep.goOn(v) and own(v) == 5 and not Keep.left(v)); disk = first
  -- 2. saved, played on, gone: the save is untouched and the launcher offers the rest
  money(mia, 1000); later(60); assert(save(mia)); assert(not Keep.left(v), v .. ': a SAVE is newer')
  main = SaveData.saveFilename(v); local saved = disk.files[main]
  later(10); assert(not Keep.leave(mia), 'he saved 10 seconds ago')
  later(60); money(mia, 777); assert(Keep.leave(mia)); assert(disk.files[main] == saved and own(v) == 1000 and Keep.left(v).at == clock)
  later(2); assert(not Keep.leave(mia), 'twice in a moment')
  -- 3. never at the title screen, in a menu, with a trade open or in a room with others
  later(60); local full = copyOf(disk)
  if GEN == 1 then local world = mia.overworld; mia.overworld = nil; assert(not Keep.leave(mia)); mia.overworld = world; mia.stack.states[2] = {}; assert(not Keep.leave(mia)); mia.stack.states[2] = nil
  elseif GEN == 2 then local map = mia.world.map; mia.world.map = nil; assert(not Keep.leave(mia)); mia.world.map = map
  else mia.phase = 'title'; assert(not Keep.leave(mia)); mia.phase = 'field' end
  local client = package.loaded['src.online.Client']; package.loaded['src.online.Client'] = {roomSession = function() return {} end}; assert(not Keep.leave(mia)); package.loaded['src.online.Client'] = client
  disk.files[Txn.journalPath(v)] = 'return {}'; assert(not Keep.leave(mia) and not Keep.left(v) and not Keep.goOn(v)); disk.files[Txn.journalPath(v)] = nil
  assert(Keep.left(v), v .. ': the older one stays')
  -- 4. the save changed behind it, by a trade or a repair: it is worth nothing any more
  disk.files[main] = saved:gsub('1000', '1001'); assert(not Keep.left(v) and not Keep.goOn(v)); disk = copyOf(full)
  local left = 'saves/' .. v .. '/back/slot1-left.lua'; disk.files[left] = disk.files[left]:sub(1, -9); assert(not Keep.left(v), 'a damaged one'); disk = copyOf(full)
  -- 5. go on, and the game reads it
  assert(Keep.goOn(v) and own(v) == 777 and not Keep.left(v) and disk.files[main .. '.bak'] == saved); disk = copyOf(full)
  -- 6. the power goes off at every step of leaving, of going on and of going back: there always is a whole save, the old one or the new one
  later(60); money(mia, 888)
  for _, how in ipairs {'cut', 'full'} do for _, half in ipairs {0, .5} do for at = 1, 14 do
    for name, act in pairs {leave = function() later(60); Keep.leave(mia) end, on = function() return Keep.goOn(v) end} do
      disk = copyOf(full); disk.at, disk.how, disk.half = at, how, half; local ok = act(); disk = copyOf(disk)
      if name == 'leave' then assert(disk.files[main] == saved, v .. ': leaving never writes the save') end
      local l = Keep.left(v); assert(not l or SaveData.decode(disk.files[left]), 'never offers half a file')
      local m = own(v); assert(m == 1000 or name == 'on' and m == 777, ('%s %s %s at %d: %s'):format(v, name, how, at, tostring(m)))
      assert(not (how == 'full' and ok) or m == 777, v .. ': says yes and did nothing')
    end
  end end end
  -- 7. a sister starts a new game and saves twice: the old adventure is kept, and can come back
  disk = copyOf(full); later(60); local lea = game(v, 'LEA'); money(lea, 3); assert(save(lea)); later(60); money(lea, 4); assert(save(lea))
  local list = Keep.list(v); assert(#list == 2 and list[1].now and list[1].name == 'LEA' and list[2].name == 'MIA' and list[2].other, v .. ': the sister')
  assert(Keep.goBack(v, list[2].file)); local m, who = own(v); assert(m == 1000 and who == 'MIA'); list = Keep.list(v); assert(#list == 2 and list[2].name == 'LEA')
  -- 8. eight days of playing: the last save of a day is kept, 5 in all, and the other adventure is never the one that goes
  for day = 1, 8 do for n = 1, 3 do later(n == 1 and 86400 - 240 or 120); mia = day == 1 and n == 1 and game(v, 'MIA') or mia; money(mia, day * 10 + n); assert(save(mia)) end end
  list = Keep.list(v); assert(#list == 6 and list[1].now, v .. ': ' .. #list)
  local others, days = 0, {}
  for i = 2, 6 do if list[i].name == 'LEA' then others = others + 1 end; days[i] = SaveData.decode(disk.files[list[i].file]) end
  assert(others == 1 or list[6].name == 'MIA' and list[6].other or list[5].other, v .. ': the other adventure')
  local d = days[2]; assert((d.player and d.player.money or d.money) == 73, v .. ': the last one of yesterday')
  -- 9. a damaged save never takes the place of a good .bak; a full disk never stops a SAVE that fits
  local good = disk.files[main]; assert(save(mia)); disk.files[main] = good:sub(1, 100); assert(save(mia)); assert(disk.files[main .. '.bak'] == good or SaveData.decode(disk.files[main .. '.bak']))
end
assert(Keep.when(clock):match('^today %d%d:%d%d$') and Keep.when(clock - 86400):match('^yesterday') and Keep.when(clock - 9 * 86400):match('^%d+ %a+ %d+ %d%d:%d%d$'))
print('PASS keep: 11 games')
if not arg[1] then os.execute('rm -rf ' .. GAME) end
