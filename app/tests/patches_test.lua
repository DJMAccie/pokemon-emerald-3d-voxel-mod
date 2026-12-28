-- From the project root, luajit app/tests/patches_test.lua. Makes the game folder of the app and looks at every change to the engine, and at every address in the code.
local function run(cmd) local p = assert(io.popen(cmd .. ' 2>&1; echo "=$?"')); local s = p:read('*a'); p:close(); local text, code = s:match('^(.*)=(%d+)\n$'); return tonumber(code), text end
local function sh(cmd) local code, text = run(cmd); assert(code == 0, cmd .. '\n' .. text); return text end
local W = sh('mktemp -d'):match('%S+')
local G = W .. '/game'
local fine, trace = xpcall(function()
local tag = sh('bash app/assemble.sh --tag'):match('%S+')
local said = sh('bash app/assemble.sh ' .. G)
local function read(path) local f = assert(io.open(path, 'rb')); local s = f:read('*a'); f:close(); return s end
local function has(path, text, n) local s, c, at = read(G .. '/' .. path), 0, 1; while true do local a, b = s:find(text, at, true); if not a then break end; c, at = c + 1, b + 1 end; assert(n and c == n or not n and c > 0, path .. ': ' .. c .. ' times: ' .. text) end

-- every Lua file that we changed or made compiles, also on the Lua of LÖVE
local old = W .. '/old'; sh('mkdir ' .. old .. '; git -C gen1recomp archive ' .. tag .. ' main.lua conf.lua src | tar -x -C ' .. old)
local n = 0
for file in sh('for f in src main.lua conf.lua; do diff -rqN ' .. old .. '/$f ' .. G .. '/$f; done; true'):gmatch(' and (%S+%.lua) differ') do
  if io.open(file) then sh('luajit -bl ' .. file .. ' > /dev/null'); n = n + 1 end
end
assert(n >= 30, 'only ' .. n .. ' changed files?')

-- the changes
local version = tag:sub(2)
has('src/core/Version.lua', 'engine = "' .. version .. '",', 1)
has('conf.lua', 'or "emerald-3d"')
has('main.lua', 'pcall(nearby.update, dt)', 1); has('main.lua', 'pcall(nearby.focus, f)', 1); has('main.lua', 'Importer:wheelmoved(x, y)', 1); has('main.lua', 'not (onPhone and visible', 1)
has('src/ui/game3/start_menu.lua', '{ id = "online", label = "ONLINE" }', 1); has('src/ui/game3/start_menu.lua', 'require("src.link3d.Field3").open(StartMenu._game, session)', 1)
has('src/core/game3/save_schema_firered.lua', 'require("src.link3d.Field3").loaded(session)', 1)
has('src/ui/StartMenu.lua', 'require("src.link3d.Wonder").open(game, 1)', 1); has('src/ui/gen2/StartMenu.lua', 'require("src.link3d.Wonder").open(game, 2)', 1)
has('src/core/game3/link/union_room.lua', 'L.connectState() ~= "reconnecting"', 4); has('src/core/game3/link/cable_entry.lua', 'Link.connectState() ~= "reconnecting"', 1)
for _, p in ipairs {{'core/game3/runtime', 'require("src.link3d.Friends").tick()'}, {'core/game3/objects', 'n = friends.rows(list, n) or n'}, {'core/game3/quest_log_recorder', 'in ipairs(O.forDraw(true)) do'}, {'core/game3/field_view', 'a.running = eo.running'},
  {'core/game3/field_effects', 'friends.under(camX, camY)'}, {'ui/game3/link_tags', 'friends.tags(src) or nil'}, {'core/game3/field', 'not Field.interact(game) then require("src.link3d.Friends").press() end'}, {'ui/game3/ui_pass', 'tryDraw(friends)'}} do has('src/' .. p[1] .. '.lua', p[2], 1) end
for _, gone in ipairs {'update/Check', 'update/SwitchOta', 'mods/ModIndex', 'core/IssueReport', 'import/LauncherView', 'import/OnlinePanel'} do assert(not io.open(G .. '/src/' .. gone .. '.lua'), gone .. ' is gone') end
-- nothing that runs needs a module that is gone: these are parts of the old launcher, save sync that has no server, and a pcall
local DEAD = {'^src/import/online/', '^src/import/Box', '^src/sync/SyncMods', '^src/core/Prelaunch'}
for line in sh("cd " .. G .. " && grep -rnE 'require.*src\\.(update\\.(Check|SwitchOta|PatchNotes)|mods\\.(ModIndex|ModUpdate)|core\\.IssueReport|import\\.(LauncherView|LauncherSettings|OnlinePanel|CartLabelArt|CartShape))\\b' main.lua conf.lua src || true"):gmatch('[^\n]+') do
  local okay = line:find('pcall', 1, true); for _, d in ipairs(DEAD) do okay = okay or line:find(d) end
  assert(okay, 'needs a module that is gone: ' .. line)
end

-- the modules, as the app loads them
package.path = G .. '/?.lua;' .. G .. '/?/init.lua;gen1recomp/?.lua;gen1recomp/?/init.lua;' .. package.path
local Version = require('src.core.Version')
assert(Version.engine == version and Version.title():find('^Emerald 3D'), Version.engine)
assert(require('src.link.Net').defaultRelayAddress() == '127.0.0.1:7878', 'the relay is on this device')
local Sync = require('src.sync.SyncClient'); local sync = Sync.new({transport = {request = function() error('asked the internet') end}})
assert(sync.baseUrl == '' and select(2, sync:send('GET', '/x')) == 'no server')
local ArenaData = require('src.online.ArenaData')
local mods = {mods = {emerald_3d_voxel_mod = {manifest = {permissions = {'engine.monkeypatch'}}}, other = {manifest = {permissions = {'engine.monkeypatch'}}}}}
assert(ArenaData.modTouchesGameplay(mods, 'emerald_3d_voxel_mod') == false and ArenaData.modTouchesGameplay(mods, 'other') == true, 'our mod may go online, others are looked at')
-- friends are drawn with the objects of the game, and never go into the save (the quest log)
local Objects = require('src.core.game3.objects'); package.loaded['src.link3d.Friends'] = {rows = function(list, at) list[at + 1] = 'MAY'; return at + 1 end}
assert(Objects.forDraw()[1] == 'MAY' and #Objects.forDraw(true) == 0 and #Objects.forDraw() == 1); package.loaded['src.link3d.Friends'] = {rows = function() end}; assert(#Objects.forDraw() == 0); package.loaded['src.link3d.Friends'] = nil
local Family = require('src.core.game3.link.family')
for _, v in ipairs {1, 2, 3} do assert(Family.tradeAcrossVersionTooSoon('rse', {trading = true, partnerVersion = v}) == Family.UR_TRADE.READY, 'RUBY, SAPPHIRE and EMERALD trade at once') end
assert(Family.tradeAcrossVersionTooSoon('rse', {trading = true, partnerVersion = 4}) ~= Family.UR_TRADE.READY and Family.tradeAcrossVersionTooSoon('frlg', {trading = true, partnerVersion = 3}) ~= Family.UR_TRADE.READY, 'the rest keeps its rules')
local manifest = read(G .. '/mods/emerald_3d_voxel_mod/manifest.json')
local Semver = require('src.update.Semver'); local range = manifest:match('"game_version"%s*:%s*"([^"]+)"')
local low, high = range:match('>=([%d.]+)'), range:match('<([%d.]+)'); assert(Semver.compare(version, low) >= 0 and (not high or Semver.compare(version, high) < 0), 'our mod still loads: ' .. range)

-- every address in the code that a player of the app can reach. A new one in a new engine stops here: look at it first
local KNOWN = {
  ['github.com/DJMAccie/'] = 'ours', ['api.github.com/repos/DJMAccie/'] = 'ours', ['buildbot.libretro.com'] = 'shaders, only when the player asks for them',
  ['schemas.xmlsoap.org'] = 'a name in the language of routers, never asked',
}
local CREDIT = '(https://github.com/bryanthaboi/gen1recomp)'                       -- the credit text of the licence, only shown
local MAKERS = {'gen1re%.com', 'sslip%.io', '147%.182%.215%.255', 'bois%.icu', 'theboisclub', 'bryanthaboi/', 'gen1recomp%-mod%-index', 'docs%.google%.com', 'forms%.gle', 'discord%.gg', 'discord%.com'}
for line in sh("cd " .. G .. " && grep -rnE '[a-z]+://|gen1re\\.com|sslip\\.io|bois\\.icu|theboisclub|bryanthaboi|forms\\.gle|discord\\.(gg|com)|([0-9]{1,3}\\.){3}[0-9]{1,3}' --include=*.lua main.lua conf.lua src mods || true"):gmatch('[^\n]+') do
  local file, code = line:match('^([^:]+):%d+:(.*)$')
  code = code:gsub('^%s*%-%-.*$', ''):gsub('%s%-%-%s.*$', '')
  local at = file:find('^src/launcher/') and code:find(CREDIT, 1, true); if at then code = code:sub(1, at - 1) .. code:sub(at + #CREDIT) end
  for _, word in ipairs(MAKERS) do assert(not code:lower():find(word), 'an address of the makers of the engine: ' .. line) end
  local url = code:match('https?://(%w[^"\'%s]*)')
  if url then local okay; for k in pairs(KNOWN) do okay = okay or url:sub(1, #k):lower() == k:lower() end; assert(okay, 'an address we do not know: ' .. line) end
end

-- a change of the engine stops the build: every text has to be there, also one of more lines of which only one is left
local f = W .. '/t/x'; sh('mkdir ' .. W .. '/t'); local patch = read('app/assemble.sh'):match('\n(patch%(%).-)\n'); assert(patch, 'patch()')
local function try(from, to) local h = assert(io.open(f, 'w')); h:write('one\n  two $x\nthree\none\n'); h:close()
  local s = assert(io.open(W .. '/p.sh', 'w')); s:write('OUT=' .. W .. '/t\n' .. patch .. '\npatch x "$1" "$2"\n'); s:close()
  return run("bash " .. W .. "/p.sh '" .. from .. "' '" .. to .. "'"), read(f) end
local code, text = try('one', '1'); assert(code == 0 and text == '1\n  two $x\nthree\n1\n')
code, text = try('one\n  two $x\nthree', 'a$b&\\1'); assert(code == 0 and text == 'a$b&\\1\none\n', text)
assert(try('one\n  two\nthree', 'x') == 1 and try('one\nthree', 'x') == 1 and try('four', 'x') == 1)

-- the same for the phones: their patches find their text in the engine
for _, p in ipairs {{'android', 'A', 'cat > "$A/gradle.properties"'}, {'ios', 'I', 'python3 -I "$I/$PY"'}} do
  local script = read('app/build_' .. p[1] .. '.sh'); local a, b = script:find('\npatch() ', 1, true), script:find('\n' .. p[3], 1, true); assert(a and b and a < b, 'the patches of app/build_' .. p[1] .. '.sh')
  local files = {}; local part = script:sub(a, b); for file in part:gmatch('[%w_/%.]+%.%l+') do local at = 'mobile/' .. p[1] .. '/' .. file; if run('git -C gen1recomp cat-file -e ' .. tag .. ':' .. at) == 0 then files[#files + 1] = at end end
  for _, g in ipairs {'app', 'love'} do if p[1] == 'android' then files[#files + 1] = 'mobile/android/' .. g .. '/build.gradle' end end
  assert(#files >= 3, p[1]); sh('git -C gen1recomp archive ' .. tag .. ' ' .. table.concat(files, ' ') .. ' | tar -x -C ' .. W)
  local s = assert(io.open(W .. '/p.sh', 'w')); s:write('set -eu\nID=x.y.z\n' .. p[2] .. '=' .. W .. '/mobile/' .. p[1] .. '\n' .. part); s:close(); sh('bash ' .. W .. '/p.sh')
  local left = sh("cd " .. W .. "/mobile/" .. p[1] .. " && grep -rl 'pokemon-love2d' . || true"); assert(left == '', 'the save folder of the engine is still in ' .. left)
end
assert(read('app/ios/Info.plist'):find('<key>NSLocalNetworkUsageDescription</key>', 1, true) and read('app/build_mac.sh'):find('set_ NSLocalNetworkUsageDescription "', 1, true), 'iPhone and Mac ask the player before the app may look around')
assert(read('app/android/AndroidManifest.xml'):find('android.permission.INTERNET', 1, true))
end, debug.traceback)
os.execute('rm -rf ' .. W)
if not fine then error(trace, 0) end
print('patches tests passed')
