-- POKEPORT_DRIVER script: keep ONE Emerald QA game open and execute commands
-- written as <SHOT_DIR>/cmd/NNNN.lua (each returns one table), writing
-- <SHOT_DIR>/done/NNNN.txt.  Run via tools/qa_live.sh (needs tests/drivers/util.lua).
-- Commands:
--   {map='EM_X', x=6, y=9, level=7, yaw=0, hour=13, shot='name.png', wait=80}
--     (omitted fields keep their last value; same map skips Map.load)
--   {range='x0,y0,x1,y1'}   -- print and return [OBJ] / [RMP] rows as probe.lua does
--   {reload={...}}          -- not safe in-process; returns error asking for restart
--   {quit=true}             -- exit cleanly
-- Exits cleanly on quit, after EM_IDLE seconds (default 120) without a command,
-- or before QA_LIMIT seconds (default 400) so qa_tryp.sh can clean up locks.
return function(game)
 io.stdout:setvbuf('line')
 local U = dofile('tests/drivers/util.lua')
 local dir = assert(os.getenv('SHOT_DIR'), 'SHOT_DIR is required')
 assert((love.filesystem.getIdentity() == 'pokemon-love2d-rseqa'
  or love.filesystem.getIdentity():match('^pokemon%-love2d%-rseqa%-p%d$')),
  'refusing a non-QA identity')

 local tStart = love.timer.getTime()
 local qaLimit = tonumber(os.getenv('QA_LIMIT')) or 400
 local maxRun = math.max(5, qaLimit - math.min(20, qaLimit * 0.25))
 local idleLimit = tonumber(os.getenv('EM_IDLE')) or 120

 -- Count "[emerald 3d] scene fallback:" prints during each command.
 local origPrint = print
 local fallbackCount = 0
 print = function(...)
  for i = 1, select('#', ...) do
   if tostring(select(i, ...)):find('scene fallback', 1, true) then
    fallbackCount = fallbackCount + 1
    break
   end
  end
  return origPrint(...)
 end

 local cmdDir = dir .. '/cmd'
 local doneDir = dir .. '/done'
 local readyPath = dir .. '/ready'
 local exitPath = dir .. '/exit_reason'
 local function shQuote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
 os.execute('mkdir -p ' .. shQuote(cmdDir) .. ' ' .. shQuote(doneDir))

 local function writeFileAtomic(path, text)
  local tmp = path .. '.tmp'
  local f = assert(io.open(tmp, 'wb'))
  f:write(text)
  f:close()
  os.remove(path)
  assert(os.rename(tmp, path))
 end

 love.window.setMode(1280, 720, { resizable = true })
 game:_handleBootAction({
  action = 'new_game',
  name = 'MAY',
  gender = 1,
  start = { map = 'EM_LITTLEROOT_TOWN', x = 10, y = 10, facing = 'down' },
 })
 U.wait(90)

 local exports = game.mods and game.mods.exports or {}
 local export = exports.emerald_3d_voxel_mod
 print('[EM QA] battle exports:', export and 'yes' or 'NO')
 local ns = export and (export.gen3 or export.firered)
 local C = ns and ns.camera
 print('[EM QA] gen3 camera:', C and 'yes' or 'NO')
 local Scene = export and export.lib and export.lib.require('Gen3Scene')
 local DayNight = export and export.lib and export.lib.require('DayNight')

 local tourEnv = os.getenv('EM_TOUR')
 if tourEnv and tourEnv ~= '' and tourEnv ~= '0' and export then
  export.lib.require('Gen3SceneOptions').tour:setIndex(2, game)
 end
 local state = { map = nil, x = nil, y = nil, level = 7, yaw = 0, hour = nil }
 local hourEnv = os.getenv('EM_HOUR')
 if hourEnv and hourEnv ~= '' and DayNight then
  local h = tonumber(hourEnv)
  if h then
   state.hour = h
   DayNight.hours = function() return state.hour end
  end
 end

 local Map = require('src.core.game3.map')
 local Player = require('src.core.game3.player')
 local function optReq(mod)
  local ok, m = pcall(require, mod)
  return ok and type(m) == 'table' and m or nil
 end
 local Space = optReq('src.core.game3.scripting.space')
 local Field = optReq('src.core.game3.field')
 local Message = optReq('src.ui.game3.message')
 local Choice = optReq('src.ui.game3.choice')
 local Hud = optReq('src.ui.game3.hud')
 local MonPic = optReq('src.ui.game3.mon_pic')

 -- Prevent map on-arrival ON_FRAME scripts from starting during live QA shots.
 -- onTransition / onLoad / onWarpIntoMap still run inside Map.load so NPCs,
 -- metatiles, and weather match normal arrival.
 if Space and Space.runOnFrame then
  Space.runOnFrame = function() end
 end

 local function clearScriptState(force)
  if Space then
   Space._pendingOnFrame = false
   Space._deferOnFrameForFade = false
   local vm = Space.vm
   if vm and vm.halt and (force or (vm.isRunning and vm:isRunning())) then
    pcall(vm.halt, vm, true)
    if Field and Field.unlock then pcall(Field.unlock) end
   end
   local iv = Space._immediateVm
   if iv and iv.halt and iv.isRunning and iv:isRunning() then
    pcall(iv.halt, iv, true)
   end
  end
  if Message and Message.reset and (force or (Message.isOpen and Message.isOpen())) then
   pcall(Message.reset)
  end
  if Choice and Choice.reset and (force or (Choice.isOpen and Choice.isOpen())) then
   pcall(Choice.reset)
  end
  if Hud and Hud.clearWaitButton then pcall(Hud.clearWaitButton) end
  if MonPic and MonPic.hide then pcall(MonPic.hide) end
 end
 clearScriptState(true)

 local function listCmds()
  local out = {}
  local p = io.popen('ls -1 ' .. shQuote(cmdDir) .. ' 2>/dev/null')
  if not p then return out end
  for line in p:lines() do
   if line:match('^%d+%.lua$') then out[#out + 1] = line end
  end
  p:close()
  table.sort(out, function(a, b)
   local na, nb = tonumber(a:match('^(%d+)')), tonumber(b:match('^(%d+)'))
   if na ~= nb then return na < nb end
   return a < b
  end)
  return out
 end

 local function waitForScene(mapId, maxFrames, settleFrames)
  U.wait(2)
  if C then
   for i = 1, maxFrames do
    local ready = C.active and (not Scene or not Scene.readyFor or Scene.readyFor(mapId))
    if ready then break end
    if i >= 120 and Scene and Scene.nativeRequired and Scene.nativeRequired(game) then break end
    U.wait(1)
   end
  end
  if settleFrames > 0 then U.wait(settleFrames) end
 end

 local function dumpRange(rangeStr)
  local rows = {}
  if not Scene or not Scene.debugRaw then
   error('Gen3Scene.debugRaw unavailable')
  end
  local R = {}
  for n in tostring(rangeStr):gmatch('-?%d+') do R[#R + 1] = tonumber(n) end
  if #R < 4 then error('range requires x0,y0,x1,y1') end
  for y = R[2], R[4] do
   for x = R[1], R[3] do
    local c = Scene.debugRaw(x, y)
    if c then
     local a = c.mass
     local s = c.shape or {}
     if c.ramp then
      local r = c.ramp
      local line = table.concat({
       '[RMP]', x, y, tostring(r[1]), tostring(r[2]), tostring(r[3]), tostring(r[4]),
       r.slope and 'slope' or '-',
       r.cone and ('cone' .. r.cone.apex .. ' D' .. r.cone.D .. (r.cone.inv and ' inv' or '')) or '-',
       r.comp and tostring(#r.comp) or '-',
       c.doorArch and 'arch' or '-',
       c.stairs and 'stairs' or '-',
      }, ' ')
      print(line)
      rows[#rows + 1] = line
     end
     local line = table.concat({
      '[OBJ]', x, y, string.format('%03X', c.mid or 0),
      'base', tostring(c.base), tostring(s.kind),
      'col', tostring(c.collision),
      'sea', s.seaRock and 'seaRock' or s.sea and 'sea' or '-',
      'blk', c.blocks and '1' or '0',
      'pin', c.floor and c.floor.object and '1' or '0',
      'loose', c.looseStone and '1' or '0',
      'pinned', c.pinnedStone and '1' or '0',
      'mass', a and tostring(#a.members) or '-',
      a and a.boulder and 'boulder' or '-',
      a and a.seaBoulders and 'seaB' or '-',
      a and a.object and 'obj' or '-',
      'obj', c.object and tostring(c.object.kind or 'y') or '-',
      'prop', c.prop and tostring(c.prop.kind or 'y') or '-',
      c.ramp and 'ramp' or '-',
      'sm', s.stoneMask and '1' or '0',
      'gr', s.ground and string.format('%03X', s.ground) or '-',
      tostring(c.pair or '-'),
      c.boundary and 'bnd' or '-',
      'hm', c.hmap and '1' or '0',
      tostring(c.heightmapBase or '-'),
      'fl', c.floor and tostring(c.floor.height) or '-',
      'fh', tostring(c.floorHigh or '-'),
      'solid', c.solid and '1' or '0',
      'low', tostring(c.low or '-'),
     }, ' ')
     print(line)
     rows[#rows + 1] = line
    end
   end
  end
  return rows
 end

 local doQuit = false
 local function runCmd(cmd)
  if type(cmd) ~= 'table' then error('command must return a table') end
  if cmd.quit then
   doQuit = true
   return {}
  end
  if cmd.reload then
   error('reload requires restart (in-process reload is unsafe: private V.require cache and non-idempotent install hooks); use tools/qa_live.sh reload')
  end

  local extra = {}
  local hourChanged = false
  if cmd.hour ~= nil then
   local h = tonumber(cmd.hour)
   if not h then error('invalid hour: ' .. tostring(cmd.hour)) end
   if DayNight then
    state.hour = h
    DayNight.hours = function() return state.hour end
    hourChanged = true
   end
  end

  local wantsScene = cmd.map ~= nil or cmd.x ~= nil or cmd.y ~= nil
   or cmd.level ~= nil or cmd.yaw ~= nil or cmd.shot ~= nil or hourChanged
  if wantsScene then
   local wantMap = cmd.map or state.map
   local wantX = cmd.x ~= nil and tonumber(cmd.x) or state.x or 10
   local wantY = cmd.y ~= nil and tonumber(cmd.y) or state.y or 10
   local wantLevel = cmd.level ~= nil and tonumber(cmd.level) or state.level
   local wantYaw = cmd.yaw ~= nil and tonumber(cmd.yaw) or state.yaw

   local mapChanged = (wantMap ~= nil and wantMap ~= state.map)
   local posChanged = (wantX ~= state.x or wantY ~= state.y)
   local levelChanged = (wantLevel ~= state.level)
   local yawChanged = (wantYaw ~= state.yaw)

   if mapChanged then
    assert(Map.load(nil, game, wantMap, { x = wantX, y = wantY, facing = 'down' }))
    clearScriptState(true)
    print('[EM LIVE] load', wantMap, wantX, wantY)
    if os.getenv('EM_NODARK') then
     pcall(function()
      local F = require('src.core.game3.field_view')
      F.setFlashLevel(0)
      F.setFlashRadius(5000)
      game.session.flashLevel = 0
     end)
    end
    pcall(Player.reset, wantX, wantY, 'down')
    state.map, state.x, state.y = wantMap, wantX, wantY
   elseif posChanged then
    clearScriptState(false)
    pcall(Player.reset, wantX, wantY, 'down')
    state.x, state.y = wantX, wantY
   end

   if C then
    if mapChanged or levelChanged or cmd.level ~= nil then
     C.setLevel(wantLevel, game)
    end
    C.yaw = wantYaw
    state.level, state.yaw = wantLevel, wantYaw
   end

   if mapChanged then
    local settle = cmd.wait and tonumber(cmd.wait) or 80
    waitForScene(wantMap, 900, settle)
    -- several of these games run next to each other: give the memory of the previous map back at once
    local kb, tex = collectgarbage('count'), love.graphics.getStats().texturememory
    collectgarbage(); collectgarbage()
    print(string.format('[EM LIVE] gc lua %.0f -> %.0f MB, textures %.0f -> %.0f MB', kb / 1024, collectgarbage('count') / 1024,
     tex / 1048576, love.graphics.getStats().texturememory / 1048576))
   elseif posChanged or levelChanged or yawChanged or hourChanged then
    local settle = cmd.wait and tonumber(cmd.wait) or 4
    waitForScene(state.map, 120, settle)
   elseif cmd.shot then
    local settle = cmd.wait and tonumber(cmd.wait) or 2
    U.wait(settle)
   end

   if cmd.shot then
    clearScriptState(false)
    local path = tostring(cmd.shot)
    if not path:match('^/') then path = dir .. '/' .. path end
    assert(U.shot(game, path), 'screenshot failed: ' .. path)
    print('[EM LIVE] shot', state.map, 'level', C and C.level, 'yaw', C and C.yaw, 'active', C and tostring(C.active), path)
    extra[#extra + 1] = 'shot=' .. path
   end
  end

  if cmd.range then
   local rows = dumpRange(cmd.range)
   for _, r in ipairs(rows) do extra[#extra + 1] = r end
  end

  return extra
 end

 writeFileAtomic(readyPath, string.format('ready %.3f %s\n', love.timer.getTime() - tStart, love.filesystem.getIdentity()))
 print(string.format('[EM LIVE] ready %.2fs limit=%.0fs idle=%.0fs', love.timer.getTime() - tStart, maxRun, idleLimit))

 local lastActivity = love.timer.getTime()
 local lastPoll = 0
 local exitReason = 'quit'

 while true do
  local now = love.timer.getTime()
  if now - tStart >= maxRun then
   exitReason = 'limit'
   break
  end
  if now - lastActivity >= idleLimit then
   exitReason = 'idle'
   break
  end

  if now - lastPoll >= 0.05 then
   lastPoll = now
   local files = listCmds()
   for _, fname in ipairs(files) do
    local id = fname:match('^(%d+)%.lua$')
    local cpath = cmdDir .. '/' .. fname
    local dpath = doneDir .. '/' .. id .. '.txt'
    local t0 = love.timer.getTime()
    local fb0 = fallbackCount

    local chunk, loadErr = loadfile(cpath)
    os.remove(cpath)

    local ok, result
    if not chunk then
     ok, result = false, 'load error: ' .. tostring(loadErr)
    else
     local okRun, val = xpcall(chunk, debug.traceback)
     if not okRun then
      ok, result = false, tostring(val)
     else
      ok, result = xpcall(function() return runCmd(val) end, debug.traceback)
     end
    end

    local elapsed = love.timer.getTime() - t0
    local fb = fallbackCount - fb0
    local lines = {}
    if ok then
     lines[#lines + 1] = 'ok'
     lines[#lines + 1] = string.format('seconds=%.3f', elapsed)
     lines[#lines + 1] = string.format('fallback=%d', fb)
     if type(result) == 'table' then
      for _, l in ipairs(result) do lines[#lines + 1] = l end
     end
    else
     local msg = tostring(result):gsub('\r?\n', ' | ')
     lines[#lines + 1] = 'error ' .. msg
     lines[#lines + 1] = string.format('seconds=%.3f', elapsed)
     lines[#lines + 1] = string.format('fallback=%d', fb)
     print('[EM LIVE] error', id, msg)
    end
    writeFileAtomic(dpath, table.concat(lines, '\n') .. '\n')
    lastActivity = love.timer.getTime()
    if doQuit then
     exitReason = 'quit'
     break
    end
    if love.timer.getTime() - tStart >= maxRun then
     exitReason = 'limit'
     break
    end
   end
   if doQuit or exitReason == 'limit' then break end
  end

  U.wait(1)
 end

 os.remove(readyPath)
 writeFileAtomic(exitPath, exitReason .. '\n')
 print('[EM LIVE] exit ' .. exitReason)
 print('[EM QA] done')
 love.event.quit()
end
