-- POKEPORT_DRIVER script: play the Emerald story in order, from a real New Game to
-- the credits, with the 3D view on (camera level 7, hour 13).  Tour is OFF: Tour switches the
-- frame, coord, load and warp scripts and saving off (mod/lib/TourMode.lua), so no story runs in it.
-- The steps ("beats") are the engine's own story drivers (tests/drivers/em_story_*.lua):
-- they walk, talk, answer and fight through the real UI.  Their "start" beats, which
-- force flags and vars, are NOT used: every beat runs on from the state of the beat
-- before it.  Only the party, moves, items and money get help; each such call is
-- recorded in the line of the step ("forced: ...").
-- Run: scratch/story61/run.sh, or by hand
--   EM_DRIVER=.../em_story_driver.lua EM_STORY_CKPT=<dir> QA_ENGINE=gen1recomp-0.4.13 \
--   QA_LIMIT=400 QA_ZOOM=-2 tools/qa_tryp.sh "" <abs outdir> - 7
-- Env: EM_STORY_PHASE  play (default) | inventory
--      EM_STORY_FROM   beat id to start at (loads the checkpoint of the beat before it)
--      EM_STORY_TO     last beat id;  EM_STORY_PLAIN=1 leaves the 3D camera off
--      EM_STORY_MSGSHOTS  most pictures of messages per step (default 6)
-- Lines: [STORY] <nr> <name> ok|FAIL|forced <reason>;  [STORY-MAP] map, frames 3D on / off.
local SHOT_DIR = assert(os.getenv('SHOT_DIR'), 'SHOT_DIR is required')
local T = 'tests/drivers/'
local PLAIN = os.getenv('EM_STORY_PLAIN') == '1'

local function readFile(path)
 local f = assert(io.open(path, 'rb'), 'cannot read ' .. path)
 local s = f:read('*a')
 f:close()
 return s
end

-- what the driver gave the party, never a story flag or var
local giveParty = {
 -- after the lab the starter is level 5-6; the engine's segment 1 expects level 10
 route103 = function(S)
  local m = S.session().party[1]
  S.setLevel(m, 10)
  S.setMoves(m, { 'MOVE_SCRATCH', 'MOVE_GROWL', 'MOVE_FOCUS_ENERGY', 'MOVE_EMBER' })
 end,
 rock_smash = function(S)
  local s = S.session()
  s.party = {}
  local a = S.giveMon('SPECIES_TORCHIC', 10)
  S.setLevel(a, 50, 'SPECIES_BLAZIKEN')
  S.setMoves(a, { 'MOVE_SLASH', 'MOVE_DOUBLE_KICK', 'MOVE_EMBER' })
  local b = S.giveMon('SPECIES_MARILL', 10)
  S.setLevel(b, 45, 'SPECIES_AZUMARILL')
  S.setMoves(b, { 'MOVE_BUBBLE_BEAM', 'MOVE_ROLLOUT', 'MOVE_DEFENSE_CURL' })
  s.money = math.max(s.money or 0, 20000)
 end,
 to_lilycove = function(S)
  local s = S.session()
  s.party = {}
  local a = S.giveMon('SPECIES_TORCHIC', 10)
  S.setLevel(a, 70, 'SPECIES_BLAZIKEN')
  S.setMoves(a, { 'MOVE_SKY_UPPERCUT', 'MOVE_FLAMETHROWER', 'MOVE_STRENGTH', 'MOVE_ROCK_SMASH' })
  local b = S.giveMon('SPECIES_MARILL', 10)
  S.setLevel(b, 68, 'SPECIES_AZUMARILL')
  S.setMoves(b, { 'MOVE_SURF', 'MOVE_ICE_BEAM', 'MOVE_BODY_SLAM' })
  local c = S.giveMon('SPECIES_TAILLOW', 10)
  S.setLevel(c, 64, 'SPECIES_SWELLOW')
  S.setMoves(c, { 'MOVE_FLY', 'MOVE_AERIAL_ACE', 'MOVE_QUICK_ATTACK' })
  local e = S.giveMon('SPECIES_ELECTRIKE', 10)
  S.setLevel(e, 66, 'SPECIES_MANECTRIC')
  S.setMoves(e, { 'MOVE_THUNDERBOLT', 'MOVE_CRUNCH', 'MOVE_QUICK_ATTACK' })
  S.giveItem('ITEM_ULTRA_BALL', 5)
  s.money = math.max(s.money or 0, 50000)
 end,
 to_ever_grande = function(S)
  local s = S.session()
  s.party = {}
  local e = S.giveMon('SPECIES_ELECTRIKE', 10)
  S.setLevel(e, 80, 'SPECIES_MANECTRIC')
  S.setMoves(e, { 'MOVE_THUNDERBOLT', 'MOVE_CRUNCH', 'MOVE_QUICK_ATTACK', 'MOVE_FLASH' })
  local a = S.giveMon('SPECIES_TORCHIC', 10)
  S.setLevel(a, 80, 'SPECIES_BLAZIKEN')
  S.setMoves(a, { 'MOVE_SKY_UPPERCUT', 'MOVE_FLAMETHROWER', 'MOVE_STRENGTH', 'MOVE_ROCK_SMASH' })
  local b = S.giveMon('SPECIES_MARILL', 10)
  S.setLevel(b, 78, 'SPECIES_AZUMARILL')
  S.setMoves(b, { 'MOVE_SURF', 'MOVE_ICE_BEAM', 'MOVE_DIVE', 'MOVE_WATERFALL' })
  local c = S.giveMon('SPECIES_TAILLOW', 10)
  S.setLevel(c, 74, 'SPECIES_SWELLOW')
  S.setMoves(c, { 'MOVE_FLY', 'MOVE_AERIAL_ACE', 'MOVE_QUICK_ATTACK' })
  S.giveItem('ITEM_ULTRA_BALL', 5)
  S.giveItem('ITEM_FULL_RESTORE', 12)
  S.giveItem('ITEM_MAX_REVIVE', 4)
  S.giveItem('ITEM_MAX_ELIXIR', 6)
  s.money = math.max(s.money or 0, 80000)
 end,
}
-- the segments start in these towns: walk there first when the beat before ended indoors
local walkTo = { rock_smash = 'EM_MAUVILLE_CITY', to_lilycove = 'EM_FORTREE_CITY', to_ever_grande = 'EM_SOOTOPOLIS_CITY' }

return function(game)
 io.stdout:setvbuf('line')
 local id = love.filesystem.getIdentity()
 assert(id == 'pokemon-love2d-rseqa' or id:match('^pokemon%-love2d%-rseqa%-p%d$'), 'refusing a non-QA identity')
 local tStart = love.timer.getTime()
 local budget = (tonumber(os.getenv('QA_LIMIT')) or 400) - 25
 local function used() return love.timer.getTime() - tStart end

 -- everything printed goes through here: check results, fallbacks, errors
 local cur
 local origPrint = print
 local function watchPrint(...)
  origPrint(...)
  if not cur then return end
  local parts = {}
  for i = 1, select('#', ...) do parts[i] = tostring((select(i, ...))) end
  local s = table.concat(parts, ' ')
  if s:sub(1, 5) == 'PASS ' then cur.pass = cur.pass + 1
  elseif s:sub(1, 5) == 'FAIL ' then cur.fails[#cur.fails + 1] = s:sub(6)
  elseif s:find('scene fallback', 1, true) then cur.fallback = cur.fallback + 1; cur.fallbackText = s
  elseif s:find('[error]', 1, true) or s:find('LUA ERROR', 1, true) then cur.errors[#cur.errors + 1] = s
  elseif s:sub(1, 9) == '[forced] ' then cur.forced[#cur.forced + 1] = s:sub(10)
  elseif s:find('healed in place', 1, true) then cur.forced[#cur.forced + 1] = 'heal' end
 end
 print = watchPrint

 local U = require('tests.drivers.util')
 local S = require('tests.drivers.em_story_util')
 local function opt(m) local ok, r = pcall(require, m) return ok and type(r) == 'table' and r or nil end

 for _ = 1, 900 do
  if game.phase == 'boot' and game.boot then break end
  U.wait(1)
 end
 love.window.setMode(1280, 720, { resizable = true })

 local export = (game.mods and game.mods.exports or {}).emerald_3d_voxel_mod
 local ns = export and export.gen3
 local C = not PLAIN and ns and ns.camera or nil
 local Scene = C and export.lib.require('Gen3Scene')
 print('[EM QA] battle exports:', export and 'yes' or 'NO')
 if C then
  export.lib.require('DayNight').hours = function() return 13 end
  export.lib.require('Gen3SceneOptions').tour:setIndex(1, game)
 elseif export and ns then
  ns.camera.setLevel(0, game)
 end

 if os.getenv('EM_STORY_PHASE') == 'inventory' then
  game:_handleBootAction({ action = 'new_game', name = 'MAY', gender = 1,
   start = { map = 'EM_LITTLEROOT_TOWN', x = 10, y = 10, facing = 'down' } })
  U.wait(60)
  local Space = require('src.core.game3.scripting.space')
  local Flags = require('src.core.game3.scripting.flags')
  local EM = Flags.forVersion('emerald')
  local vars, flags, labels = {}, {}, {}
  for k, v in pairs(EM.VAR_IDS) do if k:find('^VAR_') and (not vars[v] or k < vars[v] or not vars[v]:find('^VAR_')) or not vars[v] then vars[v] = k end end
  for k, v in pairs(EM.IDS) do if k:find('^FLAG_') and (not flags[v] or k < flags[v] or not flags[v]:find('^FLAG_')) or not flags[v] then flags[v] = k end end
  for k, v in pairs(Space.bundle.labels or {}) do if not labels[v] or #k > #labels[v] then labels[v] = k end end
  local out = assert(io.open(SHOT_DIR .. '/inventory.tsv', 'wb'))
  local function row(...) out:write(table.concat({ ... }, '\t'), '\n') end
  local function scr(k) return labels[k] or tostring(k) end
  local ids = {}
  for m in pairs(Space.bundle.events) do ids[#ids + 1] = m end
  table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
  local n = 0
  for _, m in ipairs(ids) do
   local ev, ms = Space.bundle.events[m], Space.bundle.events[m].mapScripts or {}
   n = n + 1
   for kind, v in pairs(ms) do
    if type(v) == 'table' then
     for _, r in ipairs(v) do row(m, kind, '-', '-', scr(r.script), tostring(vars[r.var] or r.var), tostring(r.value)) end
    else row(m, kind, '-', '-', scr(v), '-', '-') end
   end
   for _, c in ipairs(ev.coordEvents or {}) do
    row(m, 'coord', tostring(c.x), tostring(c.y), scr(c.script or c.scriptKey), tostring(vars[c.var] or c.var), tostring(c.value or c.varValue))
   end
   for _, o in ipairs(ev.objects or {}) do
    row(m, 'object', tostring(o.x), tostring(o.y), scr(o.script or o.scriptKey), tostring(flags[o.flag or o.flagId] or o.flag or '-'), tostring(o.localId or '-'))
   end
  end
  out:close()
  print('[STORY] inventory maps ' .. n)
  love.event.quit(0)
  U.wait(10)
  return
 end

 -- pictures: the engine drivers' own, one at the start and the end, one per new message script
 local rawStill, rawWait = U.still, U.wait
 local inShot, MAXMSG = false, tonumber(os.getenv('EM_STORY_MSGSHOTS')) or 6
 local function still(g, path)
  if inShot then return true end
  inShot = true
  local file = path:match('([^/]+)$')
  local ok = rawStill(g, string.format('%s/%s_%s', SHOT_DIR, cur and cur.tag or 'x', file))
  inShot = false
  if cur then
   cur.shots[#cur.shots + 1] = file
   if cur.onShot then cur.onShot(file) end
  end
  return ok
 end
 U.still = still

 local Msg, Battle = require('src.ui.game3.message'), require('src.core.game3.battle')
 local maps, ticks, lastMsgShot = {}, 0, -1e9
 local function tick()
  if inShot or not cur or game.phase ~= 'field' then return end
  ticks = ticks + 1
  local map = S.mapNow()
  if C and C.level ~= 7 then C.setLevel(7, game) end
  if C and map and not Battle.isActive() then
   local r = maps[map] or { on = 0, off = 0 }
   maps[map] = r
   if C.active then r.on = r.on + 1 else r.off = r.off + 1 end
  end
  if Msg.isOpen() and not Battle.isActive() and cur.msg < MAXMSG and ticks - lastMsgShot > 200 then
   local key = S.vmWhere():match('^[^/]*')
   if key ~= cur.lastKey then
    cur.lastKey, lastMsgShot, cur.msg = key, ticks, cur.msg + 1
    if Msg.isTyping() then Msg.skipReveal() end
    still(game, string.format('msg%d_%s.png', cur.msg, tostring(map)))
   end
  end
 end
 U.wait = function(n)
  for _ = 1, n do rawWait(1) tick() end
 end

 -- one shared result object for all segments; note every push the driver gives
 local d = S.new('em_story', SHOT_DIR)
 d.finish = function() end
 S.new = function() return d end
 -- the PokéNav tutorial opens the real start menu (engine 0.4.13); the engine's own driver waits for a choice box
 local rawSettle = S.settle
 S.settle = function(g, opts)
  opts = opts or {}
  local own = opts.onIdleUi
  opts.onIdleUi = function()
   local SM = package.loaded['src.ui.game3.start_menu']
   if SM and SM._tutorial and SM.isOpen() then
    local e = SM.ENTRIES[SM.cursor]
    if e and tostring(e.id or e.label):lower():find('nav') then U.tap(g, 'a') else U.tap(g, 'down') end
    U.wait(8)
    return true
   end
   return own and own() or false
  end
  return rawSettle(g, opts)
 end
 for name, what in pairs({ setLevel = 'level', setMoves = 'moves', giveMon = 'mon', giveItem = 'item', healParty = 'heal',
   setFlag = 'FLAG', setVar = 'VAR' }) do
  local orig = S[name]
  S[name] = function(a, b, ...)
   if cur then
    local arg = type(a) == 'string' and a or type(b) == 'number' and tostring(b) or ''
    cur.forced[#cur.forced + 1] = arg ~= '' and (what .. ' ' .. arg) or what
   end
   return orig(a, b, ...)
  end
 end

 local BEATS = {}
 BEATS[1] = { id = 'opening', run = function()
  local src = readFile(T .. 'em_story_opening.lua')
  local n
  src, n = src:gsub('love%.event%.quit%b()', '_G.EM_OPENING_FAILURES = failures')
  assert(n == 1, 'em_story_opening.lua changed: quit call not found')
  -- a QA profile can hold a save: then NEW GAME is the row below CONTINUE
  src, n = src:gsub('  check%(menu%.items and menu%.items%[1%] == "NEW_GAME"[^\n]*\n',
   '  if menu.items[1] ~= "NEW_GAME" then U.tap(game, "down") U.wait(10) end\n')
  assert(n == 1, 'em_story_opening.lua changed: main menu check not found')
  assert(loadstring(src, '@em_story_opening.lua'))()(game)
  return S.session() ~= nil and _G.EM_OPENING_FAILURES == 0 and S.var('VAR_BIRCH_LAB_STATE') == 3
 end }
 for seg = 1, 4 do
  local file = T .. 'em_story_seg' .. seg .. '.lua'
  local src = readFile(file)
  local at, from = nil, 1
  while true do
   local p = src:find('\nreturn function(game)', from, true)
   if not p then break end
   at, from = p, p + 1
  end
  assert(at, file .. ' changed: runner not found')
  for _, b in ipairs(assert(loadstring(src:sub(1, at) .. 'return BEATS\n', '@' .. file))()) do
   if b.id ~= 'start' then b.seg = seg; BEATS[#BEATS + 1] = b end
  end
 end
 -- more beats (legends, S.S. Tidal): a file next to the run folders
 local EXTRA = os.getenv('EM_STORY_EXTRA') or (SHOT_DIR .. '/../../extra_beats.lua')
 local extra = io.open(EXTRA, 'rb')
 if extra then
  extra:close()
  for _, b in ipairs(dofile(EXTRA)(game, U, S, d)) do BEATS[#BEATS + 1] = b end
 end


 local function short(s) return (tostring(s):gsub('[\t\r\n]+', ' ')):sub(1, 300) end
 -- sweep: start every coord, frame and warp-in script of every map once, on its own map and cell, from one
 -- finished save.  Each script gets a fresh copy of that save.  Resumes from EM_STORY_SWEEP (a tsv).
 if os.getenv('EM_STORY_PHASE') == 'sweep' then
  local Space = require('src.core.game3.scripting.space')
  local SaveData, Schema = require('src.core.SaveData'), require('src.core.game3.save_schema_firered')
  local file = assert(os.getenv('EM_STORY_SWEEP'), 'EM_STORY_SWEEP is required')
  local raw = assert(readFile(S.checkpointPath(assert(os.getenv('EM_STORY_FROM'), 'EM_STORY_FROM = the save to use'))))
  local done, labels = {}, {}
  local f = io.open(file, 'rb')
  if f then for l in f:lines() do local a, b = l:match('^([^\t]*)\t[^\t]*\t[^\t]*\t([^\t]*)') if a then done[a .. b] = true end end f:close() end
  for k, v in pairs(Space.bundle.labels or {}) do if not labels[v] or #k > #labels[v] then labels[v] = k end end
  local list, ids = {}, {}
  for m in pairs(Space.bundle.events) do ids[#ids + 1] = m end
  table.sort(ids)
  local only = os.getenv('EM_STORY_ONLY')
  for _, m in ipairs(ids) do
   local ev, seen = Space.bundle.events[m], {}
   local function add(kind, key, x, y)
    if key and not seen[key] and (not only or m:find(only)) then
     seen[key] = true
     local nm = labels[key] or tostring(key)
     if not done[m .. nm] then list[#list + 1] = { map = m, kind = kind, key = key, name = nm, x = x, y = y } end
    end
   end
   for _, c in ipairs(ev.coordEvents or {}) do add('coord', c.scriptKey, c.x, c.y) end
   for _, kind in ipairs({ 'onFrame', 'onWarpIntoMap' }) do
    local v = (ev.mapScripts or {})[kind]
    if type(v) == 'table' then for _, r in ipairs(v) do add(kind, r.script) end end
   end
  end
  print('[SWEEP] to do ' .. #list)
  local function where(m)
   local def = require('src.core.game3.map').def and require('src.core.game3.map').def(m) or nil
   local w = (Space.bundle.events[m].warps or (def and def.warps) or {})[1]
   if w then return w.x, w.y end
   return 5, 5
  end
  local nDone = 0
  for _, it in ipairs(list) do
   if used() > budget * 0.8 then break end
   cur = { tag = 'sweep', shots = {}, fails = {}, errors = {}, forced = {}, pass = 0, fallback = 0, msg = 99 }
   local me, t0, state = cur, used(), 'ok'
   local ok, err = xpcall(function()
    local save = SaveData.decode(raw)
    save.map, save.x, save.y = it.map, it.x or (where(it.map)), it.y or select(2, where(it.map))
    local session = Schema.fromSaveTable(save)
    require('src.core.game3.options').bind(session, game.options)
    game:adoptSave(session, true)
    game:_enterField(session, 'continue')
    U.wait(20)
    S.settle(game, { limit = 1500 })
    if S.busy() then state = 'busy on arrival ' .. S.vmWhere() end
    if S.mapNow() ~= it.map then state = 'left the map on arrival to ' .. tostring(S.mapNow()) return end
    for _ = 1, 300 do if not C or (C.active and Scene.readyFor(it.map)) then break end U.wait(1) end
    Space.startScript(it.key, nil, 'up')
    U.wait(2)
    if not S.settle(game, { limit = 4000 }) then
     local at = S.vmWhere()
     for _ = 1, 12 do U.tap(game, 'b') U.wait(8) end
     if S.settle(game, { limit = 1500 }) then state = 'ok after B (menu) ' .. at else state = 'HANGS ' .. S.vmWhere() end
    end
    if state:find('^HANGS') then still(game, (it.name:gsub('%W', '_')) .. '.png') end
   end, debug.traceback)
   if not ok then state = 'RAISED ' .. short(err) end
   if me.fallback > 0 then state = state .. ' | fallback ' .. short(me.fallbackText) end
   for _, e in ipairs(me.errors) do state = state .. ' | ' .. short(e) end
   local o = assert(io.open(file, 'ab'))
   o:write(table.concat({ it.map, it.kind, (it.x and it.x .. ',' .. it.y) or '-', it.name, state, string.format('%.1f', used() - t0) }, '\t'), '\n')
   o:close()
   nDone = nDone + 1
  end
  print('[STORY-NEXT] sweep ' .. nDone .. ' of ' .. #list .. ' in this run')
  love.event.quit(0)
  rawWait(10)
  return
 end

 local startAt, stopAt = 1, #BEATS
 for i, b in ipairs(BEATS) do
  if b.id == os.getenv('EM_STORY_FROM') then startAt = i end
  if b.id == os.getenv('EM_STORY_TO') then stopAt = i end
 end

 local function canMove()
  local P, Col = require('src.core.game3.player'), require('src.core.game3.collision')
  if S.busy() then S.settle(game, { limit = 1200 }) end
  if S.busy() then return false, 'still busy: ' .. S.vmWhere() end
  local back = { up = 'down', down = 'up', left = 'right', right = 'left' }
  for dir, dl in pairs({ left = { -1, 0 }, right = { 1, 0 }, down = { 0, 1 }, up = { 0, -1 } }) do
   local x, y, m = P.cellX, P.cellY, S.mapNow()
   if Col.canEnter(game, x + dl[1], y + dl[2], { fromX = x, fromY = y, dir = dir, elevation = P.currentElevation, surfing = P.surfing }) then
    S.step(game, dir)
    if S.busy() then S.settle(game, { limit = 6000 }) end
    if P.cellX ~= x or P.cellY ~= y or S.mapNow() ~= m then
     if S.mapNow() == m then S.step(game, back[dir]) end
     return true
    end
   end
  end
  return false, 'no step possible at ' .. tostring(P.cellX) .. ',' .. tostring(P.cellY)
 end

 if startAt > 1 then
  cur = { tag = '00', shots = {}, fails = {}, errors = {}, forced = {}, pass = 0, fallback = 0, msg = 99 }
  if not S.loadCheckpoint(game, BEATS[startAt - 1].id) then
   print('[STORY] resume FAIL no checkpoint ' .. BEATS[startAt - 1].id)
   love.event.quit(1)
   rawWait(10)
   return
  end
 end

 local stopped
 for i = startAt, stopAt do
  local b = BEATS[i]
  if used() > budget * 0.6 and i > startAt then stopped = b.id break end
  cur = { tag = string.format('%02d_%s', i, b.id), shots = {}, fails = {}, errors = {}, forced = {}, pass = 0, fallback = 0, msg = 0 }
  local me, t0, map0 = cur, used(), S.session() and S.mapNow() or 'boot'
  print('[STORY-BEGIN] ' .. i .. ' ' .. b.id .. ' on ' .. map0)
  S.canSurf = S.session() ~= nil and S.flag('FLAG_BADGE05_GET') and S.hasItem('ITEM_HM03') or false
  if i > 1 and C then
   for _ = 1, 600 do if C.active and Scene.readyFor(S.mapNow()) then break end U.wait(1) end
  end
  local ok, res = xpcall(function()
   if walkTo[b.id] and S.mapNow() ~= walkTo[b.id] then S.travel(game, { walkTo[b.id] }) end
   if giveParty[b.id] then giveParty[b.id](S) end
   if i > 1 then still(game, '00_start.png') end
   return b.run(game)
  end, debug.traceback)
  if not ok then me.fails[#me.fails + 1] = 'raised: ' .. short(res) end
  if ok and res == false then me.fails[#me.fails + 1] = 'stopped on ' .. tostring(S.session() and S.mapNow()) .. ' vm ' .. S.vmWhere() end
  if game.phase == 'field' and S.session() then
   for _ = 1, 600 do
    if not C or (C.active and Scene.readyFor(S.mapNow())) then break end
    U.wait(1)
   end
   if C and not C.active then me.fails[#me.fails + 1] = 'camera not active on ' .. tostring(S.mapNow()) end
   if C and not Scene.readyFor(S.mapNow()) then me.fails[#me.fails + 1] = 'scene not ready on ' .. tostring(S.mapNow()) end
   still(game, '99_end.png')
   if b.id ~= 'champion' then
    local okMove, moved, why = pcall(canMove)
    if not okMove or not moved then me.fails[#me.fails + 1] = 'player cannot move: ' .. short(okMove and why or moved) end
   end
   S.saveCheckpoint(game, (ok and res ~= false) and b.id or (b.id .. '_fail'))
  end
  if me.fallback > 0 then me.fails[#me.fails + 1] = 'fallback ' .. me.fallback .. ': ' .. short(me.fallbackText) end
  for _, e in ipairs(me.errors) do me.fails[#me.fails + 1] = short(e) end
  for _, l in ipairs(d.vmLogs) do me.fails[#me.fails + 1] = 'vm log: ' .. short(l) end
  d.vmLogs = {}
  local forced = #me.forced > 0 and (' forced: ' .. table.concat(me.forced, ', ')) or ''
  local status = #me.fails > 0 and 'FAIL' or #me.forced > 0 and 'forced' or 'ok'
  print(string.format('[STORY] %d %s %s %d checks, %ds, %s -> %s%s%s', i, b.id, status, me.pass, used() - t0, map0,
   tostring(S.session() and S.mapNow() or game.phase), #me.fails > 0 and (' | ' .. table.concat(me.fails, ' ; ')) or '', forced))
  local seen = {}
  for m, r in pairs(maps) do seen[#seen + 1] = string.format('%s %d/%d', m, r.on, r.off) end
  table.sort(seen)
  print('[STORY-MAP] ' .. b.id .. ' ' .. table.concat(seen, ', '))
  maps = {}
  if not ok or res == false then stopped = 'FAIL ' .. b.id break end
 end
 cur = nil
 print('[STORY-NEXT] ' .. (stopped or 'done') .. ' used ' .. math.floor(used()) .. 's')
 love.event.quit(0)
 rawWait(10)
end
