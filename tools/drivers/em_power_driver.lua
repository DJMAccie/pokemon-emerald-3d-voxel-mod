-- POKEPORT_DRIVER script: continuous, invisible, fast, hot-reload QA driver.
-- Keeps ONE Emerald QA game open and executes commands from <SHOT_DIR>/cmd/NNNN.lua
-- (each returns one table), writing <SHOT_DIR>/done/NNNN.txt.
-- Run via tools/qa_power.sh (needs tests/drivers/util.lua).
--
-- Commands:
--   {map='EM_X', x=6, y=9, level=7, yaw=0, hour=13, shot='name.png', wait=N}
--     (omitted fields keep their last value; same map skips Map.load)
--   {range='x0,y0,x1,y1'}   -- print and return [OBJ] / [RMP] rows
--   {reload={files={...}, src='...', profile='...'}}
--     -- hot-reloads safe lib/data modules in place and rebuilds the scene;
--     -- returns reload_action=restart for unsafe modules
--   {play='<abs lua>', out='<abs folder>', args='...'}: the file returns function(game, env); see em_server.py
--   {swap={files={...}, profile='...'}}
--     -- all mod/lib code fresh from disk in the running game (tools/em_server.py)
--   {batch={cmd1, cmd2, ...}} -- runs multiple commands in one IPC round trip
--   {status=true}            -- returns pid, age, map, mem, loaded files, counters
--   {quit=true}              -- exit cleanly
--
-- By default in power mode there is NO idle exit and NO age limit.
-- Set EM_IDLE>0 or QA_LIMIT>0 to opt back into bounded exits.
return function(game)
 io.stdout:setvbuf('line')
 local U = dofile('tests/drivers/util.lua')
 local dir = assert(os.getenv('SHOT_DIR'), 'SHOT_DIR is required')
 local identity = love.filesystem.getIdentity()
 assert((identity == 'pokemon-love2d-rseqa'
  or identity:match('^pokemon%-love2d%-rseqa%-p%d+$')),
  'refusing a non-QA identity: ' .. tostring(identity))

 local SHOT_W, SHOT_H = tonumber(os.getenv('EM_SHOT_W')) or 1280, tonumber(os.getenv('EM_SHOT_H')) or 720 -- 1920x1080 for the site
 local captureMode = os.getenv('EM_POWER_CAPTURE') or 'canvas'
 local hideMode = os.getenv('EM_POWER_HIDE') or 'hide' -- 'hide' | 'offscreen' | 'none'

 -- Helper: shell quote and atomic file write
 local function shQuote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
 local function writeFileAtomic(path, text)
  local tmp = path .. '.tmp'
  local f = assert(io.open(tmp, 'wb'))
  f:write(text)
  f:close()
  os.remove(path)
  assert(os.rename(tmp, path))
 end

 -- ===== 1. INVISIBILITY (macOS Cocoa + SDL) =====
 -- Note: conf.lua sets SDL_MAC_BACKGROUND_APP=1, borderless=true, x=-30000, y=-30000,
 -- and qa_power_tryp.sh launches a LSUIElement=true APFS clone (bg=true, no Dock icon, no menu bar).
 -- em_live_driver.lua previously called love.window.setMode(1280, 720, {resizable=true}),
 -- which dropped borderless=true and re-centered the window at (320, 152) onscreen!
 local hideInfo = 'none'
 local function hideCocoaWindows()
  if love._os ~= 'OS X' then return 'non-osx' end
  local ok, info = pcall(function()
   local ffi = require('ffi')
   ffi.cdef[[
    typedef void* id;
    typedef void* SEL;
    typedef void* Class;
    typedef unsigned long NSUInteger;
    typedef long NSInteger;
    typedef double CGFloat;
    typedef struct { CGFloat x; CGFloat y; } NSPoint;
    Class objc_getClass(const char *name);
    SEL sel_registerName(const char *str);
    void objc_msgSend(void);
    int SDL_SetHint(const char *name, const char *value);
   ]]
   local lib = ffi.C
   local send_id   = ffi.cast('id(*)(id, SEL)', lib.objc_msgSend)
   local send_id1  = ffi.cast('void(*)(id, SEL, id)', lib.objc_msgSend)
   local send_int  = ffi.cast('int(*)(id, SEL, NSInteger)', lib.objc_msgSend)
   local send_bool = ffi.cast('void(*)(id, SEL, char)', lib.objc_msgSend)
   local send_dbl  = ffi.cast('void(*)(id, SEL, CGFloat)', lib.objc_msgSend)
   local send_pt   = ffi.cast('void(*)(id, SEL, NSPoint)', lib.objc_msgSend)
   local send_cnt  = ffi.cast('NSUInteger(*)(id, SEL)', lib.objc_msgSend)
   local send_idx  = ffi.cast('id(*)(id, SEL, NSUInteger)', lib.objc_msgSend)

   lib.SDL_SetHint('SDL_MAC_BACKGROUND_APP', '1')
   local NSAppCls = lib.objc_getClass('NSApplication')
   if NSAppCls == nil then return 'no-nsapp-cls' end
   local nsApp = send_id(NSAppCls, lib.sel_registerName('sharedApplication'))
   if nsApp == nil then return 'no-nsapp' end
   send_int(nsApp, lib.sel_registerName('setActivationPolicy:'), 2)
   local wins = send_id(nsApp, lib.sel_registerName('windows'))
   local hidden = 0
   if wins ~= nil then
    local n = tonumber(send_cnt(wins, lib.sel_registerName('count'))) or 0
    local selOrderOut = lib.sel_registerName('orderOut:')
    local selAlpha = lib.sel_registerName('setAlphaValue:')
    local selIgnore = lib.sel_registerName('setIgnoresMouseEvents:')
    local selOrigin = lib.sel_registerName('setFrameOrigin:')
    local offPt = ffi.new('NSPoint', -30000, -30000)
    for i = 0, n - 1 do
     local w = send_idx(wins, lib.sel_registerName('objectAtIndex:'), i)
     if w ~= nil then
      send_pt(w, selOrigin, offPt)
      send_dbl(w, selAlpha, 0.0)
      send_bool(w, selIgnore, 1)
      if hideMode == 'hide' then
       send_id1(w, selOrderOut, nil)
      end
      hidden = hidden + 1
     end
    end
   end
   return string.format('cocoa-hidden wins=%d', hidden)
  end)
  if ok then return info end
  -- Expected under gen1recomp: mod sandbox blocks require('ffi').
  -- LSUIElement=true + conf.lua x=-30000,y=-30000 + borderless keeps it invisible offscreen.
  return 'offscreen+lsuielement'
 end

 -- Disable vsync and keep window offscreen/borderless without recreating it onscreen.
 if hideMode ~= 'none' then
  -- Do NOT call setMode(1280,720,{resizable=true})! Keep borderless offscreen + vsync=0.
  -- Canvas capture forces virtual 1280x720 regardless of window size.
  if captureMode == 'screen' then
   pcall(love.window.setMode, SHOT_W, SHOT_H, {
    resizable = false,
    borderless = true,
    x = -30000,
    y = -30000,
    vsync = 0,
   })
  else
   pcall(love.window.setVSync, 0)
  end
  hideInfo = hideCocoaWindows()
 else
  love.window.setMode(SHOT_W, SHOT_H, { resizable = true })
 end

 -- Never stall on swapchain present during headless/hidden power runs.
 local origPresent = love.graphics.present
 if hideMode == 'hide' and captureMode == 'canvas' then
  love.graphics.present = function() end
 end

 -- Ensure main.lua knows how to skip or keep running when hidden.
 local origIsVisible = love.window.isVisible
 if hideMode == 'hide' and captureMode == 'canvas' then
  -- Returning false prevents main.lua's love.run from rendering redundant hidden frames
  -- while we wait for commands; our driver calls renderToCanvas() explicitly on demand!
  love.window.isVisible = function() return false end
 end

 print('[EM POWER] hide:', hideInfo, 'capture:', captureMode)

 -- ===== 2. TIMERS & LIMITS =====
 local tStart = love.timer.getTime()
 local qaLimit = tonumber(os.getenv('QA_LIMIT')) or 0
 local maxRun = qaLimit > 0 and math.max(5, qaLimit - math.min(20, qaLimit * 0.25)) or math.huge
 local idleEnv = tonumber(os.getenv('EM_IDLE'))
 local idleLimit = (idleEnv and idleEnv > 0) and idleEnv or math.huge

 -- Capture PID (from game.pid written by qa_power_tryp.sh; fallback to ffi getpid)
 local function readGamePid()
  local f = io.open(dir .. '/game.pid', 'rb')
  if f then
   local s = f:read('*a'); f:close()
   local p = tonumber((s or ''):match('%d+'))
   if p and p > 0 then return p end
  end
  local okP, p = pcall(function()
   local ffi = require('ffi')
   ffi.cdef('int getpid(void);')
   return tonumber(ffi.C.getpid())
  end)
  if okP and p then return p end
  return 0
 end
 local myPid = readGamePid()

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
 os.execute('mkdir -p ' .. shQuote(cmdDir) .. ' ' .. shQuote(doneDir))

 -- ===== 3. OFFSCREEN CANVAS RENDERER =====
 local shotCanvas = nil
 local origSetCanvas = love.graphics.setCanvas
 local origGetDims = love.graphics.getDimensions
 local origGetWidth = love.graphics.getWidth
 local origGetHeight = love.graphics.getHeight
 local origGetPixelDims = love.graphics.getPixelDimensions
 local origGetPixelWidth = love.graphics.getPixelWidth
 local origGetPixelHeight = love.graphics.getPixelHeight
 local origWinGetMode = love.window.getMode

 local function ensureShotCanvas()
  if not shotCanvas then
   shotCanvas = love.graphics.newCanvas(SHOT_W, SHOT_H)
   shotCanvas:setFilter('nearest', 'nearest')
  end
  return shotCanvas
 end

 local function withOffscreenCanvas(fn)
  local c = ensureShotCanvas()
  local prevCanvas = love.graphics.getCanvas()
  love.graphics.setCanvas = function(target, ...)
   if target == nil then
    return origSetCanvas(c)
   elseif type(target) == 'table' and target[1] == nil and not target.depthstencil then
    return origSetCanvas(c)
   end
   return origSetCanvas(target, ...)
  end
  love.graphics.getDimensions = function() return SHOT_W, SHOT_H end
  love.graphics.getWidth = function() return SHOT_W end
  love.graphics.getHeight = function() return SHOT_H end
  if origGetPixelDims then love.graphics.getPixelDimensions = function() return SHOT_W, SHOT_H end end
  if origGetPixelWidth then love.graphics.getPixelWidth = function() return SHOT_W end end
  if origGetPixelHeight then love.graphics.getPixelHeight = function() return SHOT_H end end

  origSetCanvas(c)
  love.graphics.origin()
  love.graphics.clear(love.graphics.getBackgroundColor())
  local ok, err = xpcall(fn, debug.traceback)
  origSetCanvas(prevCanvas)

  love.graphics.setCanvas = origSetCanvas
  love.graphics.getDimensions = origGetDims
  love.graphics.getWidth = origGetWidth
  love.graphics.getHeight = origGetHeight
  if origGetPixelDims then love.graphics.getPixelDimensions = origGetPixelDims end
  if origGetPixelWidth then love.graphics.getPixelWidth = origGetPixelWidth end
  if origGetPixelHeight then love.graphics.getPixelHeight = origGetPixelHeight end
  if not ok then error(err, 0) end
  return c
 end

 local function renderFrame()
  if captureMode == 'canvas' then
   return withOffscreenCanvas(function()
    if love.draw then love.draw() else game:draw() end
   end)
  else
   -- Pump via normal love.run draw frame
   U.wait(1)
   return nil
  end
 end

 local function captureToFile(path)
  local pdir = path:match('^(.*)[/\\][^/\\]+$')
  if pdir and pdir ~= '' then os.execute('mkdir -p ' .. shQuote(pdir)) end
  local t0 = love.timer.getTime()
  if captureMode == 'canvas' then
   local c = renderFrame()
   local tDraw = love.timer.getTime()
   local id = c:newImageData()
   local tRead = love.timer.getTime()
   local fd = id:encode('png')
   local tEnc = love.timer.getTime()
   local f = assert(io.open(path, 'wb'))
   f:write(fd:getString())
   f:close()
   id:release()
   fd:release()
   local tWrite = love.timer.getTime()
   return {
    drawMs = (tDraw - t0) * 1000,
    readMs = (tRead - tDraw) * 1000,
    encMs = (tEnc - tRead) * 1000,
    writeMs = (tWrite - tEnc) * 1000,
    totalMs = (tWrite - t0) * 1000,
   }
  else
   assert(U.shot(game, path), 'screenshot failed: ' .. path)
   local tEnd = love.timer.getTime()
   return { totalMs = (tEnd - t0) * 1000 }
  end
 end

 -- ===== 4. BOOT GAME =====
 do -- the unpacked model packs of an earlier run (59 MB, copy-on-write): the 3D Pokemon are there at once
  local packs = tostring(os.getenv('POKEPORT_DRIVER')):gsub('tools/drivers/[^/]*$', 'scratch/server/packs')
  local probe = io.open(packs .. '/emerald_3d_voxel_mod/ready')
  if probe then
   probe:close()
   require('src.core.SaveData').newPlaythroughId = function() return 'emserver' end
   local to = love.filesystem.getSaveDirectory() .. '/mod_storage/emerald/emserver'
   os.execute(('[ -d "%s" ] || { mkdir -p "%s" && cp -Rc "%s/." "%s/"; }'):format(to, to, packs, to))
  end
 end
 game:_handleBootAction({
  action = 'new_game',
  name = 'MAY',
  gender = 1,
  start = { map = 'EM_LITTLEROOT_TOWN', x = 10, y = 10, facing = 'down' },
 })
 -- Give initial boot a few frames to settle (much fewer than 90!)
 local bootFrames = tonumber(os.getenv('EM_POWER_BOOT_FRAMES')) or 12
 U.wait(bootFrames)
 -- Re-ensure window stays hidden after boot (in case game boot touched window state)
 if hideMode ~= 'none' then hideCocoaWindows() end

 local exports = game.mods and game.mods.exports or {}
 local export = exports.emerald_3d_voxel_mod
 print('[EM QA] battle exports:', export and 'yes' or 'NO')
 local ns = export and (export.gen3 or export.firered)
 local C = ns and ns.camera
 print('[EM QA] gen3 camera:', C and 'yes' or 'NO')
 local V = export and export.lib
 local Scene = V and V.require('Gen3Scene')
 local DayNight = V and V.require('DayNight')
 local Budget = V and V.require('BuildBudget')

 -- Discover internal Scene `stream` table via debug.getupvalue so we know exact build completion.
 local sceneStream = nil
 if Scene and Scene.invalidate then
  for i = 1, 20 do
   local name, val = debug.getupvalue(Scene.invalidate, i)
   if not name then break end
   if name == 'stream' and type(val) == 'table' then sceneStream = val; break end
  end
 end

 -- Discover V.require / V.data cache tables via debug.getupvalue (no edits to mod/main.lua needed!).
 local vModules, vDataFiles = nil, nil
 if V and V.require then
  for i = 1, 10 do
   local name, val = debug.getupvalue(V.require, i)
   if not name then break end
   if name == 'modules' and type(val) == 'table' then vModules = val; break end
  end
 end
 if V and V.data then
  for i = 1, 10 do
   local name, val = debug.getupvalue(V.data, i)
   if not name then break end
   if name == 'dataFiles' and type(val) == 'table' then vDataFiles = val; break end
  end
 end

 -- ===== 5. HOT RELOAD CLASSIFICATION =====
 -- Evidence-based static analysis of all 118 mod/lib/*.lua modules:
 -- A module is UNSAFE to hot-reload in place if it:
 --   * installs hooks (mod.hooks, mod.events, mod.options, love.* wraps, M.install)
 --   * writes mod.exports
 --   * holds live GPU resources (Canvas/Shader/Image/Mesh/SpriteBatch/Font)
 --   * has sub-tables / factory return values cached as top-level upvalues in another module
 --   * is a core lifecycle/singleton orchestrator (Gen3Scene, Gen3Integration, etc.)
 local UNSAFE_MODULES = {
  -- Hook / install / options / exports modules:
  DebugWalk = 'registers mod.options',
  Gen3Battle = 'install() hook + mod.options + ModSetting upvalue',
  Gen3BattleHud = 'install() hook + mod.exports',
  Gen3FlyOver = 'install() hook + mod.exports + GPU resources',
  Gen3FlyGround = 'mod.exports + GPU resources + uses V.mod',
  Gen3Integration = 'install() wraps FieldView/Display/Player/love.*/mod.hooks/mod.events',
  Gen3Recap = 'install() hook',
  Gen3SpriteLight = 'install() hook',
  Gen3StadiumModels = 'install() hook + GPU resources',
  ModSetting = 'registers mod.options + factory instances cached in Gen3Integration/Gen3Battle',
  StadiumModels = 'mod.exports + uses V.mod',
  TourMode = 'mod.exports + uses V.mod',
  -- GPU resource holders (live Canvas/Mesh/Shader/Image/SpriteBatch handles):
  ActorContact = 'GPU resources',
  BuildingModels = 'GPU resources (live building meshes/images)',
  BuildingVoxels = 'GPU resources',
  FlatMesh = 'GPU resources',
  ForestAtmos = 'GPU resources',
  Gen3Horizon = 'GPU resources',
  Gen3Lamp = 'GPU resources',
  Gen3Outdoor = 'GPU resources',
  Gen3RoofDetails = 'GPU resources',
  Gen3Scene = 'mod.exports + GPU resources + live stream/cache orchestrator',
  Gen3TrainerBody = 'GPU resources',
  GlassMask = 'GPU resources',
  InteriorDiorama = 'GPU resources + VOID_BY_MAP/CABINS sub-tables cached in Gen3Scene',
  ModelInstances = 'GPU resources',
  NativeTreeArt = 'GPU resources',
  PixelCanvas = 'GPU resources',
  ShadowMap = 'GPU resources',
  Sky = 'GPU resources + uses V.mod',
  TiltShift = 'GPU resources',
  TowerGraveMist = 'GPU resources',
  Voxel3D = 'GPU resources + FACE_SHADE cached in Gen3Horizon',
  Water = 'GPU resources + uses V.mod',
  WorldUnderlay = 'GPU resources',
  -- Sub-table / factory return values cached as top-level upvalues in callers:
  DrawUniforms = 'give, put and list cached in Voxel3D, Water and the model renderer',
  Gen3ShapesByMap = '.shapes sub-table cached in Gen3Scene:394',
  Gen3TreeStamps = '.PINE.lavaridge sub-table cached in Gen3AshPine:4',
  Mat4 = 'Mat4.identity() cached in ShadowMap/TowerGraveMist/Voxel3D',
  RenderRecovery = 'RenderRecovery.new() cached in Gen3Integration:4',
  SceneStream = 'SceneStream.new() cached in Gen3Scene:274',
 }

 -- Explicit data file -> dependent module mapping for safe V.data reloads.
 local DATA_DEPS = {
  gen3_emerald_auto = { 'Gen3EmeraldShapes', 'Gen3EmeraldInteriors' },
  gen3_heightmaps = { 'Gen3PinData' },
  gen3_stairs = { 'Gen3Stairs' },
  gen3_stair_terraces = { 'Gen3Elevation' }, -- InteriorDiorama also uses it (UNSAFE!)
  gen3_glass_overrides = { 'GlassMask' },    -- UNSAFE!
  gen3_water_edge = {},                      -- read dynamically in Gen3Boundary
  gen3_pixel_furniture_b = {},               -- read dynamically in Gen3PixelFurniture
  trainer_bodies = { 'Gen3TrainerBody' },    -- UNSAFE!
  battle_species_dex_386 = { 'BattleSpecies' },
 }
 local DATA_UNSAFE = {
  gen3_stair_terraces = 'also read by InteriorDiorama (cached/GPU module)',
  gen3_glass_overrides = 'also read by GlassMask (GPU module)',
  trainer_bodies = 'also read by Gen3TrainerBody (GPU module)',
 }

 local function isModuleSafe(name)
  if UNSAFE_MODULES[name] then return false, UNSAFE_MODULES[name] end
  if not vModules then return false, 'V.require cache inaccessible' end
  return true, nil
 end

 local function patchTableInPlace(oldT, newT)
  for k in pairs(oldT) do oldT[k] = nil end
  for k, v in pairs(newT) do oldT[k] = v end
  setmetatable(oldT, getmetatable(newT))
 end

 local function relToKindAndName(rel)
  local norm = tostring(rel):gsub('^%./', ''):gsub('\\', '/')
  if norm:match('^data/(.+)%.lua$') then
   return 'data', norm:match('^data/(.+)%.lua$'), norm
  elseif norm:match('^lib/(.+)%.lua$') then
   return 'lib', norm:match('^lib/(.+)%.lua$'), norm
  elseif not norm:find('/', 1, true) then
   local base = norm:gsub('%.lua$', '')
   return 'lib', base, 'lib/' .. base .. '.lua'
  end
  return 'other', norm, norm
 end

 -- ===== 6. GAME STATE & SCENE HELPERS =====
 local tourEnv = os.getenv('EM_TOUR')
 if tourEnv and tourEnv ~= '' and tourEnv ~= '0' and export then
  V.require('Gen3SceneOptions').tour:setIndex(2, game)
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
    pcall(iv.halt, iv)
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

 local function isSceneComplete(mapId)
  if not C or not C.active then return false end
  if Scene and Scene.readyFor and not Scene.readyFor(mapId) then return false end
  if sceneStream and sceneStream.pending ~= nil then return false end
  if Scene and Scene.firstArea and Scene.firstArea() then return false end
  -- a scene of the same map built round another cell shows first: not this picture yet
  local b = Scene and Scene.builtBounds and Scene.builtBounds()
  local P = require('src.core.game3.player')
  if b and P.px then
   local x, y = P.px / 16, P.py / 16
   if math.min(x - b[1], b[3] - x, y - b[2], b[4] - y) < 8 then return false end
  end
  return true
 end

 -- Force full synchronous scene build in minimal frames using BuildBudget + disabling 2-pass NEAR build.
 local function buildSceneSync(mapId, maxIters, settleFrames)
  local t0 = love.timer.getTime()
  local savedNear = Scene and Scene.NEAR
  local origBegin = Budget and Budget.begin
  local fastBuild = (os.getenv('EM_POWER_FAST_BUILD') or '1') ~= '0'

  if fastBuild and Scene then Scene.NEAR = nil end
  if fastBuild and Budget and origBegin then
   Budget.begin = function(co, seconds, pollEvery)
    -- Allow the full scene build to finish in one coroutine slice!
    return origBegin(co, math.max(seconds or 0, 15), pollEvery)
   end
  end

  local ok, err = xpcall(function()
   -- One logic step lets Map/Tileset prefetch/fade advance cleanly.
   if captureMode == 'canvas' then
    for i = 1, maxIters do
     game:update(1 / 60)
     renderFrame()
     if isSceneComplete(mapId) then break end
     if i >= 60 and Scene and Scene.nativeRequired and Scene.nativeRequired(game) then break end
    end
   else
    U.wait(1)
    for i = 1, maxIters do
     if isSceneComplete(mapId) then break end
     if i >= 120 and Scene and Scene.nativeRequired and Scene.nativeRequired(game) then break end
     U.wait(1)
    end
   end
  end, debug.traceback)

  if fastBuild and Budget and origBegin then Budget.begin = origBegin end
  if fastBuild and Scene then Scene.NEAR = savedNear end
  if not ok then error(err, 0) end

  if settleFrames and settleFrames > 0 then
   if captureMode == 'canvas' then
    for _ = 1, settleFrames do game:update(1 / 60) end
   else
    U.wait(settleFrames)
   end
  end
  return (love.timer.getTime() - t0) * 1000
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
      'gr', type(s.ground) == 'number' and string.format('%03X', s.ground) or s.ground and 'tbl' or '-',
      tostring(c.pair or '-'),
      c.boundary and 'bnd' or '-',
      'hm', c.hmap and '1' or '0',
      tostring(c.heightmapBase or '-'),
      'fl', c.floor and tostring(c.floor.height) or '-',
      'fh', tostring(c.floorHigh or '-'),
      'solid', c.solid and '1' or '0',
      'low', tostring(c.low or '-'),
      -- Owner of the cell: a building model (name@x,y+WxD) or a tile-rule column group (id@left,back,right,front in px).
      'bld', c.bldModel and (tostring(c.bldModel.name) .. '@' .. c.bldModel.cx .. ',' .. c.bldModel.cy .. '+' .. c.bldModel.width .. 'x' .. c.bldModel.depth) or '-',
      'cg', c.column and c.column.group and (tostring(c.column.groupId) .. '@' .. c.column.group.left .. ',' .. c.column.group.back .. ',' .. c.column.group.right .. ',' .. c.column.group.front .. ',' .. tostring(c.column.height)) or '-',
     }, ' ')
     print(line)
     rows[#rows + 1] = line
    end
   end
  end
  return rows
 end

 local loadedFiles = {}
 for f in (os.getenv('QA_FILES') or ''):gmatch('%S+') do loadedFiles[#loadedFiles + 1] = f end
 local reloadCount = 0

 local function doHotReload(req)
  local files = req.files or {}
  local srcRoot = req.profile or os.getenv('QA_PROFILE_DIR')
  if not srcRoot or srcRoot == '' then
   return { 'reload_action=restart', 'reason=no profile dir' }
  end
  local modRoot = srcRoot .. '/mods/emerald_3d_voxel_mod'

  -- 1. Validate ALL files before mutating anything!
  local plan = {}
  local seen = {}
  for _, raw in ipairs(files) do
   local kind, name, rel = relToKindAndName(raw)
   if not seen[kind .. ':' .. name] then
    seen[kind .. ':' .. name] = true
    if kind == 'lib' then
     local safe, reason = isModuleSafe(name)
     if not safe then
      return { 'reload_action=restart', 'reason=' .. name .. ': ' .. tostring(reason) }
     end
    elseif kind == 'data' then
     if DATA_UNSAFE[name] then
      return { 'reload_action=restart', 'reason=data/' .. name .. ': ' .. DATA_UNSAFE[name] }
     end
    else
     return { 'reload_action=restart', 'reason=unsupported file path: ' .. raw }
    end
    local fullPath = modRoot .. '/' .. rel
    local chunk, err = loadfile(fullPath)
    if not chunk then
     error('compile error in ' .. rel .. ': ' .. tostring(err))
    end
    plan[#plan + 1] = { kind = kind, name = name, rel = rel, fullPath = fullPath, chunk = chunk }
   end
  end

  if #plan == 0 then
   return { 'reload_action=noop', 'reloaded=0' }
  end

  -- 2. Execute all chunks first (so runtime errors abort before mutating live tables).
  local executed = {}
  for _, item in ipairs(plan) do
   local ok, val = xpcall(function() return item.chunk(V) end, debug.traceback)
   if not ok then
    error('runtime error loading ' .. item.rel .. ': ' .. tostring(val))
   end
   if type(val) ~= 'table' and item.kind == 'lib' then
    return { 'reload_action=restart', 'reason=' .. item.name .. ' returned non-table (' .. type(val) .. ')' }
   end
   executed[#executed + 1] = { item = item, value = val }
  end

  -- 3. Patch cached tables in-place so every existing upvalue sees the new module immediately.
  local names = {}
  local depSet = {}
  for _, ex in ipairs(executed) do
   local item = ex.item
   if item.kind == 'lib' then
    local old = vModules[item.name]
    if type(old) == 'table' and type(ex.value) == 'table' then
     patchTableInPlace(old, ex.value)
    else
     vModules[item.name] = ex.value
    end
    names[#names + 1] = item.name
   elseif item.kind == 'data' then
    local old = vDataFiles and vDataFiles[item.name]
    if type(old) == 'table' and type(ex.value) == 'table' then
     patchTableInPlace(old, ex.value)
    elseif vDataFiles then
     vDataFiles[item.name] = ex.value
    end
    names[#names + 1] = 'data/' .. item.name
    for _, dep in ipairs(DATA_DEPS[item.name] or {}) do depSet[dep] = true end
   end
  end

  -- Also reload safe modules that cache derived state from reloaded data files.
  for dep in pairs(depSet) do
   if not seen['lib:' .. dep] then
    local safe, reason = isModuleSafe(dep)
    if not safe then
     return { 'reload_action=restart', 'reason=data dependent ' .. dep .. ': ' .. tostring(reason) }
    end
    local depPath = modRoot .. '/lib/' .. dep .. '.lua'
    local chunk, err = loadfile(depPath)
    if not chunk then error('compile error in dep lib/' .. dep .. '.lua: ' .. tostring(err)) end
    local ok, val = xpcall(function() return chunk(V) end, debug.traceback)
    if not ok then error('runtime error in dep lib/' .. dep .. '.lua: ' .. tostring(val)) end
    local old = vModules[dep]
    if type(old) == 'table' and type(val) == 'table' then
     patchTableInPlace(old, val)
    else
     vModules[dep] = val
    end
    names[#names + 1] = dep .. '(dep)'
   end
  end

  -- 4. Invalidate scene caches and rebuild the active scene synchronously.
  local tInv = love.timer.getTime()
  if Scene and Scene.invalidate then
   Scene.invalidate()
  end
  local rebuildMs = 0
  if state.map then
   rebuildMs = buildSceneSync(state.map, 120, 0)
  end
  reloadCount = reloadCount + 1

  -- Refresh loadedFiles summary
  local fset = {}
  for _, f in ipairs(loadedFiles) do fset[f] = true end
  for _, raw in ipairs(files) do fset[raw] = true end
  loadedFiles = {}
  for f in pairs(fset) do loadedFiles[#loadedFiles + 1] = f end
  table.sort(loadedFiles)

  return {
   'reload_action=hot',
   'reloaded=' .. table.concat(names, ','),
   string.format('rebuild_ms=%.1f', rebuildMs),
   string.format('invalidate_ms=%.1f', (love.timer.getTime() - tInv) * 1000 - rebuildMs),
  }
 end

 -- ===== 5b. FULL CODE SWAP (tools/em_server.py) =====
 -- {swap={files={...}, profile=...}}: the files are already in the profile. Every mod/lib module except KEEP_MODULES
 -- starts fresh from disk (also the unchanged ones, so no cache of the old code stays) and every table that somebody
 -- still holds becomes a window on the new one. A changed KEEP module (hooks, settings, shaders) asks for a restart.
 local KEEP_MODULES = {}
 for n in ([[BattleShots CameraSettings Gen3Battle Gen3Integration Gen3SceneOptions ModSetting RenderDistance Shadows
  TreePresentation UiBackplates Water DebugWalk Gen3BattleHud Gen3FlyOver Gen3FlyGround Gen3Recap Gen3SpriteLight
  Gen3StadiumModels StadiumModels Gen3SurfMount Gen3FieldModels Gen3FieldBake field_model_worker TourMode DayNight
  Generation RenderRecovery BuildBudget Gen3Legends Gen3BattleStage Voxel3D Sky ShadowMap DrawUniforms
  Mat4 FlatMesh PixelCanvas TiltShift ModelInstances ForestAtmos TowerGraveMist WorldUnderlay CanopyBillboard
  BattleOcclusion]]):gmatch('%S+') do KEEP_MODULES[n] = true end
 local pastTables = {} -- name -> weak list of every table this module ever returned

 local function findSceneStream()
  sceneStream = nil
  if not (Scene and Scene.invalidate) then return end
  for i = 1, 60 do
   local name, val = debug.getupvalue(Scene.invalidate, i)
   if not name then break end
   if name == 'stream' and type(val) == 'table' then sceneStream = val; break end
  end
 end

 local function doSwap(req)
  if not (vModules and vDataFiles) then return { 'reload_action=restart', 'reason=module cache inaccessible' } end
  local modRoot = (req.profile or os.getenv('QA_PROFILE_DIR') or '') .. '/mods/emerald_3d_voxel_mod'
  for _, raw in ipairs(req.files or {}) do
   local kind, name, rel = relToKindAndName(raw)
   if kind == 'other' or (kind == 'lib' and KEEP_MODULES[name]) then
    return { 'reload_action=restart', 'reason=' .. rel .. ' stays loaded' }
   end
   local f = io.open(modRoot .. '/' .. rel, 'rb') -- a file that is gone is no error: nobody asks for it any more
   if f then
    f:close()
    local chunk, err = loadfile(modRoot .. '/' .. rel)
    if not chunk then error('compile error in ' .. rel .. ': ' .. tostring(err), 0) end
   end
  end
  if Scene and Scene.invalidate then Scene.invalidate() end
  local old, oldData, names = {}, {}, {}
  for name, val in pairs(vModules) do
   if not KEEP_MODULES[name] then old[name] = val; names[#names + 1] = name end
  end
  table.sort(names)
  for name in pairs(old) do vModules[name] = nil end
  for name, val in pairs(vDataFiles) do oldData[name] = val end
  for name in pairs(oldData) do vDataFiles[name] = nil end
  local ok, err = xpcall(function() for _, name in ipairs(names) do V.require(name) end end, debug.traceback)
  if not ok then -- the new code does not load: the old code goes on
   for name in pairs(vModules) do if not KEEP_MODULES[name] then vModules[name] = nil end end
   for name, val in pairs(old) do vModules[name] = val end
   for name in pairs(vDataFiles) do vDataFiles[name] = nil end
   for name, val in pairs(oldData) do vDataFiles[name] = val end
   error('runtime error while the new code loads: ' .. tostring(err), 0)
  end
  for name, val in pairs(old) do
   local new = vModules[name]
   if type(val) == 'table' and type(new) == 'table' and val ~= new then
    local list = pastTables[name] or setmetatable({}, { __mode = 'v' })
    pastTables[name] = list
    list[#list + 1] = val
    for _, t in pairs(list) do
     setmetatable(t, nil)
     for k in pairs(t) do t[k] = nil end
     setmetatable(t, { __index = new, __newindex = new })
    end
   end
  end
  old, oldData = nil, nil
  Scene = V.require('Gen3Scene')
  findSceneStream()
  state.map = nil -- the next command loads its map again
  collectgarbage(); collectgarbage()
  reloadCount = reloadCount + 1
  return { 'reload_action=hot', 'reloaded=' .. #names }
 end

 local function getMemoryKB()
  local luaKB = collectgarbage('count')
  local rssKB = 0
  if myPid == 0 then myPid = readGamePid() end
  if myPid > 0 then
   local p = io.popen('ps -o rss= -p ' .. tostring(myPid) .. ' 2>/dev/null')
   if p then
    rssKB = tonumber((p:read('*a') or ''):match('%d+')) or 0
    p:close()
   end
  end
  return luaKB, rssKB
 end

 local doQuit, doRestart = false, false
 local runCmd
 runCmd = function(cmd)
  if type(cmd) ~= 'table' then error('command must return a table') end
  if cmd.quit then
   doQuit = true
   return {}
  end
  if cmd.restart then -- all code fresh, also hooks, mod/wilds and mod/models: a new Lua state in the SAME process and window
   if type(cmd.restart) == 'table' then -- {files={...}, profile=...}: code with a syntax error never stops the game
    for _, rel in ipairs(cmd.restart.files or {}) do
     local path = cmd.restart.profile .. '/mods/emerald_3d_voxel_mod/' .. rel
     local f = io.open(path, 'rb')
     if f then
      f:close()
      local chunk, err = loadfile(path)
      if not chunk then error('compile error in ' .. rel .. ': ' .. tostring(err), 0) end
     end
    end
   end
   doQuit, doRestart = true, true
   return {}
  end
  if cmd.status then
   local luaKB, rssKB = getMemoryKB()
   local loaded = {}
   if vModules then
    for k in pairs(vModules) do loaded[#loaded + 1] = k end
    table.sort(loaded)
   end
   return {
    'pid=' .. tostring(myPid),
    string.format('age=%.1f', love.timer.getTime() - tStart),
    'identity=' .. tostring(identity),
    'map=' .. tostring(state.map or '-'),
    string.format('pos=%s,%s', tostring(state.x or '-'), tostring(state.y or '-')),
    'level=' .. tostring(state.level),
    'yaw=' .. tostring(state.yaw),
    'hour=' .. tostring(state.hour or '-'),
    'hide=' .. tostring(hideInfo),
    'capture=' .. tostring(captureMode),
    string.format('lua_mb=%.1f', luaKB / 1024),
    string.format('rss_mb=%.1f', rssKB / 1024),
    'builds=' .. tostring(Scene and Scene.builds or 0),
    'reloads=' .. tostring(reloadCount),
    'files=' .. table.concat(loadedFiles, ','),
    'modules_count=' .. tostring(#loaded),
   }
  end
  if cmd.reload then
   return doHotReload(cmd.reload)
  end
  if cmd.swap then
   return doSwap(cmd.swap)
  end
  if cmd.play then -- {play='<abs lua file>', out='<abs folder>', args='...'}: a script that plays (Surf, Fly, a walk)
   local run = assert(loadfile(cmd.play))()
   os.execute('mkdir -p ' .. shQuote(cmd.out))
   local lines = {}
   run(game, {
    U = U, -- its wait() steps the game without drawing; step(n) also draws every frame (models load while they are drawn)
    step = function(n) for _ = 1, n do U.wait(1); renderFrame() end end,
    args = cmd.args or '', camera = C, lib = V and V.require, exports = game.mods.exports.emerald_3d_voxel_mod,
    say = function(...) lines[#lines + 1] = '[PLAY] ' .. string.format(...) end,
    shot = function(name) captureToFile(cmd.out .. '/' .. name .. '.png') end,
    build = function(map) return buildSceneSync(map, 300, 0) end,
   })
   state.map = nil
   return lines
  end
  if cmd.batch then
   local out = {}
   for i, sub in ipairs(cmd.batch) do
    local t0 = love.timer.getTime()
    local fb0 = fallbackCount
    local ok, res = xpcall(function() return runCmd(sub) end, debug.traceback)
    local ms = (love.timer.getTime() - t0) * 1000
    local fb = fallbackCount - fb0
    if ok then
     local spath, extra = '-', ''
     for _, l in ipairs(res or {}) do
      local s = l:match('^shot=(.+)$')
      if s then spath = s end
      local tm = l:match('^timing=(.+)$')
      if tm then extra = extra .. ' ' .. tm end
      local rise = l:match('^rise=(.+)$')
      if rise then extra = extra .. ' rise=' .. rise end
      if l:match('^%[OBJ%]') or l:match('^%[RMP%]') then out[#out + 1] = l end
     end
     if sub.shot then
      out[#out + 1] = string.format('BATCH %d ok %.1fms fb=%d %s%s', i, ms, fb, spath, extra)
     elseif sub.range then
      out[#out + 1] = string.format('BATCH %d ok %.1fms fb=%d range=%s', i, ms, fb, tostring(sub.range))
     else
      out[#out + 1] = string.format('BATCH %d ok %.1fms fb=%d', i, ms, fb)
     end
    else
     local msg = tostring(res):gsub('\r?\n', ' | ')
     out[#out + 1] = string.format('BATCH %d error %.1fms fb=%d %s', i, ms, fb, msg)
    end
   end
   return out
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

   local buildMs = 0
   if mapChanged then
    assert(Map.load(nil, game, wantMap, { x = wantX, y = wantY, facing = 'down' }))
    clearScriptState(true)
    print('[EM POWER] load', wantMap, wantX, wantY)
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

   local customWait = cmd.wait and tonumber(cmd.wait) or nil
   if mapChanged then
    buildMs = buildSceneSync(wantMap, 300, customWait or 0)
   elseif not isSceneComplete(state.map) then
    buildMs = buildSceneSync(state.map, 120, customWait or 0)
   elseif posChanged or levelChanged or yawChanged or hourChanged then
    -- Scene already built; only step logic if caller requested wait frames.
    if customWait and customWait > 0 then
     if captureMode == 'canvas' then
      for _ = 1, customWait do game:update(1 / 60) end
     else
      U.wait(customWait)
     end
    end
   end

   if cmd.shot then
    clearScriptState(false)
    local path = tostring(cmd.shot)
    if not path:match('^/') then path = dir .. '/' .. path end
    -- a test shot shows where the camera ends up, not a moment of its rise or fall
    local SceneNow = V and V.require('Gen3Scene')
    if SceneNow and SceneNow.camSettle then SceneNow.camSettle() end
    local tm = captureToFile(path)
    if SceneNow and SceneNow.camNeed then extra[#extra + 1] = string.format('rise=%.1f', SceneNow.camNeed) end
    print('[EM POWER] shot', state.map, 'level', C and C.level, 'yaw', C and C.yaw, 'active', C and tostring(C.active), path)
    extra[#extra + 1] = 'shot=' .. path
    if tm.drawMs then
     extra[#extra + 1] = string.format('timing=build:%.1f,draw:%.1f,read:%.1f,enc:%.1f,write:%.1f',
      buildMs, tm.drawMs, tm.readMs, tm.encMs, tm.writeMs)
    else
     extra[#extra + 1] = string.format('timing=build:%.1f,shot:%.1f', buildMs, tm.totalMs or 0)
    end
   end
  end

  if cmd.range then
   local rows = dumpRange(cmd.range)
   for _, r in ipairs(rows) do extra[#extra + 1] = r end
  end

  return extra
 end

 -- List pending commands without spawning `ls` subprocesses!
 local function listCmdsFast()
  local out = {}
  local p = io.popen('ls -1 ' .. shQuote(cmdDir) .. ' 2>/dev/null')
  if not p then return out end
  for line in p:lines() do
   if line:match('^%d+%.lua$') then out[#out + 1] = line end
  end
  p:close()
  if #out > 1 then
   table.sort(out, function(a, b)
    return (tonumber(a:match('^(%d+)')) or 0) < (tonumber(b:match('^(%d+)')) or 0)
   end)
  end
  return out
 end

 -- Prefer FFI opendir/readdir to eliminate spawning /bin/sh + ls every poll tick!
 local listCmds = listCmdsFast
 do
  local okDir, ffidir = pcall(function()
   local ffi = require('ffi')
   ffi.cdef[[
    typedef struct __DIR DIR;
    struct dirent {
     uint64_t d_ino;
     uint64_t d_seekoff;
     uint16_t d_reclen;
     uint16_t d_namlen;
     uint8_t  d_type;
     char     d_name[1024];
    };
    DIR *opendir(const char *name);
    struct dirent *readdir(DIR *dirp);
    int closedir(DIR *dirp);
   ]]
   return ffi
  end)
  if okDir and love._os == 'OS X' then
   listCmds = function()
    local d = ffidir.C.opendir(cmdDir)
    if d == nil then return {} end
    local out = {}
    while true do
     local e = ffidir.C.readdir(d)
     if e == nil then break end
     local name = ffidir.string(e.d_name, e.d_namlen)
     if name:match('^%d+%.lua$') then out[#out + 1] = name end
    end
    ffidir.C.closedir(d)
    if #out > 1 then
     table.sort(out, function(a, b)
      return (tonumber(a:match('^(%d+)')) or 0) < (tonumber(b:match('^(%d+)')) or 0)
     end)
    end
    return out
   end
  end
 end

 writeFileAtomic(readyPath, string.format('ready %.3f %s pid=%d hide=%s capture=%s\n',
  love.timer.getTime() - tStart, identity, myPid, hideInfo, captureMode))
 print(string.format('[EM POWER] ready %.2fs pid=%d limit=%s idle=%s hide=%s capture=%s',
  love.timer.getTime() - tStart, myPid,
  maxRun == math.huge and 'inf' or string.format('%.0fs', maxRun),
  idleLimit == math.huge and 'inf' or string.format('%.0fs', idleLimit),
  hideInfo, captureMode))

 local lastActivity = love.timer.getTime()
 local exitReason = 'quit'

 while true do
  local now = love.timer.getTime()
  if now - tStart >= maxRun then exitReason = 'limit'; break end
  if now - lastActivity >= idleLimit then exitReason = 'idle'; break end

  local files = listCmds()
  if #files > 0 then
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
     print('[EM POWER] error', id, msg)
    end
    writeFileAtomic(dpath, table.concat(lines, '\n') .. '\n')
    lastActivity = love.timer.getTime()
    if doQuit then exitReason = 'quit'; break end
   end
   if doQuit then break end
  else
   -- Sleep 2 ms while idle: < 2 ms IPC pickup latency with negligible CPU use!
   -- (No U.wait needed in canvas mode; keeps event pump responsive without spinning.)
   if captureMode == 'canvas' then
    if love.event and love.event.pump then love.event.pump() end
    love.timer.sleep(0.002)
   else
    U.wait(1)
   end
  end
 end

 if shotCanvas then shotCanvas:release(); shotCanvas = nil end
 os.remove(readyPath)
 if doRestart then
  print('[EM POWER] restart in the same process')
  love.event.quit('restart')
  return
 end
 writeFileAtomic(exitPath, exitReason .. '\n')
 print('[EM POWER] exit ' .. exitReason)
 print('[EM QA] done')
 love.event.quit()
end
