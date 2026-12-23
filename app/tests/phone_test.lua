-- From the project root, luajit app/tests/phone_test.lua. A fake save folder: what the native file picker leaves there.
local COPY, DISC = 'mods/emerald_3d_voxel_mod/baseroms/e3d_pick.bin', 'mods/emerald_3d_voxel_mod/colosseum/disc.iso'
local files, opened, now, clock = {}, nil, os.time(), 0
love = {timer = {getTime = function() return clock end}, system = {getOS = function() return 'iOS' end, pickFile = function(kind, dest) opened = kind .. ' ' .. dest; return true end},
 filesystem = {getSaveDirectory = function() return '/save' end, createDirectory = function() return true end,
 getInfo = function(n) return files[n] and {size = #files[n], modtime = files[n] == 'old' and 0 or now} or nil end,
 read = function(n) return files[n] end, remove = function(n) files[n] = nil end}}
os.rename = function(a, b) a, b = a:sub(7), b:sub(7); files[a], files[b] = nil, files[a]; return true end
package.loaded['src.core.TouchControls'] = {}
local Phone = dofile('app/src/launcher/Phone.lua')
assert(Phone.on)
files = {[COPY .. '.part'] = 'ab'}; Phone.start(); assert(Phone.copying() == 2)                -- of an earlier run, a moment ago
clock = 14; files[COPY .. '.part'] = 'abc'; assert(Phone.copying() == 3); clock = 28; assert(Phone.copying() == 3)   -- it grows
clock = 30; assert(not Phone.copying() and not next(files))                                    -- dead: the player can choose again
files = {['pick_complete.flag'] = 'v1', ['pick_error.flag'] = 'x'}
assert(Phone.pick() and opened == 'required_import ' .. COPY and not next(files))           -- an old answer is not the new one
assert(Phone.poll() == nil and not Phone.copying())
files[COPY .. '.part'] = 'abc'; assert(Phone.copying() == 3)
clock = 900; assert(Phone.copying() == 3); files = {}                                         -- our own copy: wait for its answer
files = {[COPY] = 'rom', ['pick_complete.flag'] = 'v1'}
assert(Phone.poll() == '/save/' .. COPY and Phone.poll() == nil and files[COPY]); Phone.clear(); assert(not next(files))
files = {['pick_error.flag'] = COPY}; local path, why = Phone.poll(); assert(not path and why and not next(files))
files = {['pick_error.flag'] = 'cancelled:' .. COPY}; path, why = Phone.poll(); assert(not path and not why and not next(files))
files = {[COPY] = 'disc'}; assert(Phone.keepDisc() == '/save/' .. DISC and files[DISC] == 'disc' and not files[COPY])
files = {[COPY] = 'rest', [COPY .. '.part'] = 'old', [DISC] = 'disc'}; Phone.start(); assert(not next(files))
files = {[COPY] = 'rom', ['pick_complete.flag'] = 'v1', [COPY .. '.part'] = 'new', [DISC] = 'disc', ['mods/emerald_3d_voxel_mod/colosseum/unfinished'] = DISC}
Phone.start(); assert(files[COPY] and files[COPY .. '.part'] and files[DISC])                 -- still busy: leave it
print('phone tests passed')
