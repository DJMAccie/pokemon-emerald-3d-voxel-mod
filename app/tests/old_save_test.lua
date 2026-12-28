-- From the project root, luajit app/tests/old_save_test.lua. No real save files are touched.
local OldSave = dofile('app/src/launcher/OldSave.lua')
local realopen = io.open
local dest, sources, mode = {}, {}, nil
love = {filesystem = {
 getInfo = function(n) return dest[n] and {} or nil end,
 createDirectory = function() return mode ~= 'mkdir', 'cannot make directory' end,
 write = function(n, data) if mode == 'write' and n ~= 'emerald-3d.started' then dest[n]='partial';return nil, 'write failed' end; dest[n] = data; return true end,
 remove = function(n) dest[n] = nil end,
}}
io.open = function(path)
 local name = path:sub(6)
 if mode == 'open' and name == 'saves/emerald/slot1.lua' then return nil, 'denied', 13 end
 if not sources[name] then return nil, 'missing', 2 end
 return {read = function() if mode == 'read' then return nil, 'read failed' end; return sources[name] end, close = function() end}
end
local slot = 'saves/emerald/slot1.lua'
sources[slot] = 'old'
for _, failure in ipairs({'open', 'read', 'mkdir', 'write'}) do
 dest = {}; mode = failure; assert(OldSave.copy('/old') == 0); assert(not dest['emerald-3d.started'] and not dest[slot])
 mode = nil; assert(OldSave.copy('/old') == 1); assert(dest[slot] == 'old' and dest['emerald-3d.started'])
end
dest = {[slot] = 'existing'}; mode = nil; assert(OldSave.copy('/old') == 0); assert(dest[slot] == 'existing' and dest['emerald-3d.started'])
dest = {}; sources = {}; assert(OldSave.copy('/old') == 0); assert(dest['emerald-3d.started'])
dest = {}; sources = {[slot]='first',['saves/emerald/slot2.lua']='second'}
assert(OldSave.copy('/old') == 2)
sources[slot]='changed';assert(OldSave.copy('/old') == 0 and dest[slot]=='first')
-- the other ten games came later: a player who started the app before them gets their saves too, once
local red, ruby = 'saves/red/slot3.lua', 'saves/ruby/slot9.lua'
dest = {['emerald-3d.started'] = '1', [ruby] = 'mine'}; sources = {[slot] = 'old', [red] = 'red', [ruby] = 'ruby', ['saves/firered/slot1.lua'] = 'fr', ['saves/red/slot10.lua'] = 'x', ['roms/red.gb'] = 'rom'}
assert(OldSave.copy('/old') == 2 and dest[red] == 'red' and dest['saves/firered/slot1.lua'] == 'fr' and dest[ruby] == 'mine' and not dest[slot] and not dest['roms/red.gb'])
sources['saves/blue/slot1.lua'] = 'blue'; assert(OldSave.copy('/old') == 0 and dest['emerald-3d.started-all'])
dest = {}; mode = 'open'; assert(OldSave.copy('/old') == 0 and not dest[red]); mode = nil; assert(OldSave.copy('/old') == 5)     -- it failed: all of it again the next time
dest = {['emerald-3d.started'] = '1'}; mode = 'write'; assert(OldSave.copy('/old') == 0 and not dest['emerald-3d.started-all'] and not dest[red]); mode = nil; assert(OldSave.copy('/old') == 4)
io.open = realopen
print('old save tests passed')
