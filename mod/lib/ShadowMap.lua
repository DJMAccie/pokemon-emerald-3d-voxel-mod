-- Voxel world mode

local V = ...

local Mat4 = V.require("Mat4")
local Voxel = V.require("VoxelState")
local Shadows = V.require("Shadows")
local Tries = V.require("Tries")

local ShadowMap = {}

-- Sun shear: shadows fall northwest (KX and KZ both negative).
ShadowMap.KX = -0.85 -- west drift per pixel of height
ShadowMap.KZ = -0.55 -- north drift per pixel of height

ShadowMap.SIZES = { 1024, 1536, 2048 }
ShadowMap.TARGET = 0.45
ShadowMap.res = 1024 -- the rung in use; read by the main pass's filter

ShadowMap.HEIGHT = 160

ShadowMap.BIAS = 0.5

ShadowMap.SLOPE = 3.1

ShadowMap.slack = ShadowMap.BIAS

local SHADER = [[
  varying float vDepth;
  varying vec2 roomPosition;
#ifdef VERTEX
]] .. V.require("CanopyBillboard").shader .. [[
  uniform vec3 canopyEye;
  uniform mat4 lightVP;
  uniform mat4 model;
  vec4 position(mat4 transform_projection, vec4 vertex_position) {
    vertex_position=placedVertex(vertex_position);
    vec4 world = faceCanopy(model,vertex_position,canopyEye);
    roomPosition=world.xz;
    vec4 c = lightVP * world;
    // the projection is orthographic (w is 1) and fit() maps clip z onto
    // [0,1] directly (see Z01 there), so clip z IS the stored depth,
    // linear in world units along the sun line -- under every clip-range
    // convention a backend can bring
    vDepth = c.z;
    return c;
  }
#endif
#ifdef PIXEL
  uniform float roomCut;
  uniform vec4 roomBounds;
  uniform float sprite;   // 1 while the CAST is being drawn; see ShadowMap.sprites
  vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    if (roomCut>0.5 && (roomPosition.x<roomBounds.x+0.03 || roomPosition.y<roomBounds.y+0.03
      || roomPosition.x>roomBounds.z-0.03 || roomPosition.y>roomBounds.w-0.03)) discard;
    // the same alpha discard the main pass uses: a sprite card casts its
    // silhouette, not its 16x16 bounding box
    if (Texel(tex, tc).a < 0.5) discard;
    // pack into two channels: the high byte in red, the low in green.
    // Blue says WHAT cast this, which costs a channel that was zero anyway
    // and lets a surface decline one kind of caster -- water does, for the
    // people (see Water's sunLit).
    float d = clamp(vDepth, 0.0, 1.0) * 255.0;
    return vec4(floor(d) / 255.0, fract(d), sprite, 1.0);
  }
#endif
]]

ShadowMap._source = function() return SHADER end -- named for the suite

-- Puts the kept picture (see ShadowMap.still) into the live map: its colours, and the depth they stand for, so
-- that every figure drawn on top, also by the shaders of the 3D models, is tested against the trees.
-- The sheet lies at clip z 0.5; the depth it gets there tells which clip range this backend has.
-- (Two spaces before position: tests/new_shader_test.lua counts the shaders of this file that use our matrix.)
local COPY = [[
#pragma language glsl3
#ifdef VERTEX
  vec4  position(mat4 unused, vec4 corner) { return vec4(corner.xy, 0.5, 1.0); }
#endif
#ifdef PIXEL
  uniform Image kept;
  uniform float keptTexel;
  vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 c = Texel(kept, gl_FragCoord.xy * keptTexel);
    float d = min(1.0, (floor(c.r * 255.0 + 0.5) + c.g) / 255.0);
    gl_FragDepth = 1.0 - (1.0 - d) * 2.0 * (1.0 - gl_FragCoord.z);
    return c;
  }
#endif
]]

local shader = nil -- nil = untried, false = unavailable
local canvas = nil
local canvasRes = 0 -- the edge `canvas` was made at
local blank = nil -- 1x1 stand-in so the sampler is never unbound
local drawing = false
local ready = false
local prevBlend, prevAlphaMode = nil, nil

local IDENTITY = Mat4.identity()

-- The kept picture of everything that stands still. MARGIN: the light's box is this part larger, and moves in
-- steps of it; the map gets as many texels more, so a texel stays as large as it was.
-- EYE_STEP: trees turn to the lens. It may move this far (world pixels) before they are drawn again: at 0 the
-- picture is drawn in every frame of a walk, and keeping it gains nothing.
local MARGIN = 1 / 16
local DEPTH_STEP = 64
ShadowMap.EYE_STEP = 6
ShadowMap.stillDraws = 0 -- how often the kept picture was drawn; for measuring
local copyShader, copySheet = nil, nil -- nil = untried, false = unavailable
local kept, keptRes = nil, 0
local collecting = false
local meshes, textures, outlines, models, count, drawnCount = {}, {}, {}, {}, 0, 0
local room = nil
local drawn = {} -- what the kept picture was drawn with; drawn.vp = nil: nothing usable in it

local function toUnit(vSign)
  return { 0.5, 0, 0, 0.5,
           0, 0.5 * vSign, 0, 0.5,
           0, 0, 1, 0,
           0, 0, 0, 1 }
end

-- Mat4.ortho emits GL z in [-1,1]; LOVE 12's sun pass keeps only [0,1], so remap.
local Z01 = { 1, 0, 0, 0,
              0, 1, 0, 0,
              0, 0, 0.5, 0.5,
              0, 0, 0, 1 }

local vSign = nil

ShadowMap.clipVP = IDENTITY
ShadowMap.uvVP = IDENTITY
ShadowMap.bias = 0

local function getShader()
  if shader == nil then
    local ok, sh = pcall(V.require("NewShader").make, SHADER)
    shader = (ok and sh) or false
  end
  return shader or nil
end

local function getCanvas(res)
  if canvas and canvasRes == res then return canvas end
  if not Tries.may("shadows") then return nil end
  local ok, c = V.require("PixelCanvas").new(res, res)
  if not (ok and c) then
    Tries.failed("shadows", c or "no canvas")
    return nil
  end
  c:setFilter("nearest", "nearest")
  pcall(c.setWrap, c, "clamp", "clamp")
  if canvas and canvas.release then pcall(canvas.release, canvas) end
  canvas, canvasRes = c, res
  ready = false
  return canvas
end

local function dropKept()
  if kept and kept.release then pcall(kept.release, kept) end
  kept, keptRes, collecting, room = nil, 0, false, nil
  meshes, textures, outlines, models, count, drawnCount = {}, {}, {}, {}, 0, 0
  drawn = {}
end

-- Nobody reads the depth of a finished map. A phone draws in tiles and would write it to memory for nothing: as much as
-- the map itself. (The copy in settle costs no more than any second pass over the map: a copy of only the places of the
-- figures was measured and gains nothing.)
local function depthIsDone()
  if love.graphics.discard then pcall(love.graphics.discard, false, true) end
end

-- Can this machine keep a picture? Else every frame draws everything, as before.
local function canKeep()
  if copyShader == nil then
    copyShader = false
    local fits, limits = pcall(love.graphics.getSystemLimits)
    local largest = ShadowMap.SIZES[#ShadowMap.SIZES] * (1 + MARGIN)
    if fits and limits and (limits.texturesize or 0) >= largest then
      local ok, sh = pcall(V.require("NewShader").make, COPY)
      local made, sheet = pcall(love.graphics.newMesh,
        { { -1, -1, 0, 0 }, { 1, -1, 1, 0 }, { 1, 1, 1, 1 }, { -1, 1, 0, 1 } }, "fan", "static")
      if ok and sh and made and sheet then copyShader, copySheet = sh, sheet end
    end
  end
  return copyShader and Tries.may("kept shadows")
end

local function getKept(res)
  if kept and keptRes == res then return kept end
  local ok, c = V.require("PixelCanvas").new(res, res)
  if not (ok and c) then return nil end
  c:setFilter("nearest", "nearest")
  pcall(c.setWrap, c, "clamp", "clamp")
  if kept and kept.release then pcall(kept.release, kept) end
  kept, keptRes, drawn.vp = c, res, nil
  return kept
end

local function getBlank()
  if blank == nil then
    local ok, img = pcall(function()
      local data = love.image.newImageData(1, 1)
      data:setPixel(0, 0, 1, 1, 1, 1)
      return love.graphics.newImage(data)
    end)
    blank = (ok and img) or false
  end
  return blank or nil
end

local function probeVSign()
  local done, sign = pcall(function()
    local sh = getShader()
    local tex = getBlank()
    if not (sh and tex) then return 1 end
    local c = love.graphics.newCanvas(4, 4, { dpiscale = 1 })
    local mesh = love.graphics.newMesh(
      { { -1, 0, 0, 0 }, { 1, 0, 1, 0 }, { 1, 1, 1, 1 }, { -1, 1, 0, 1 } },
      "fan", "static")
    mesh:setTexture(tex)
    love.graphics.setCanvas(c)
    love.graphics.clear(1, 1, 0, 1)
    love.graphics.setShader(sh)
    love.graphics.setColor(1, 1, 1, 1)
    pcall(sh.send, sh, "lightVP", "row",
          Mat4.mul(Z01, Mat4.scale(1, -1, 1)))
    pcall(sh.send, sh, "model", "row", IDENTITY)
    pcall(sh.send, sh, "sprite", 0)
    pcall(sh.send, sh, "roomCut", 0)
    love.graphics.draw(mesh)
    love.graphics.setShader()
    love.graphics.setCanvas()
    local data = c:newImageData()
    local w, h = data:getDimensions()
    local topR = data:getPixel(1, 0)
    local botR = data:getPixel(1, h - 1)
    if topR < 0.9 and botR > 0.9 then return 1 end
    if botR < 0.9 and topR > 0.9 then return -1 end
    return 1
  end)
  return (done and sign) or 1
end

-- Never nil: an unbound sampler crashes some drivers.
function ShadowMap.texture()
  if ready and canvas then return canvas end
  return getBlank()
end

function ShadowMap.active()
  if Shadows.off() then return false end
  return ready and canvas ~= nil
end

function ShadowMap.discard()
  ready = false
  if kept then dropKept() end
end

local function sunDir()
  local x, y, z = ShadowMap.KX, -1, ShadowMap.KZ
  local l = math.sqrt(x * x + y * y + z * z)
  return { x / l, y / l, z / l }
end

ShadowMap.sunDir = sunDir

ShadowMap.FAR_CAP = 2.5 -- multiples of the view height

local function groundReach(vh)
  local a = Voxel.angle or 0
  local cap = ShadowMap.FAR_CAP * vh
  local half = math.atan(1 / (2 * Voxel.FOCAL))
  local below = (math.pi / 2 - a) - half -- top ray, below horizontal
  if below <= 0.02 then return cap end
  local dist = Voxel.FOCAL * vh
  local horizon = dist * math.cos(a) / math.tan(below)
  return math.max(vh / 2, math.min(cap, horizon - dist * math.sin(a)))
end

local function fit(cx, cy, vw, vh, steps)
  local f = sunDir()
  local view = Mat4.lookAt({ 0, 0, 0 }, f, { 0, 0, -1 })

  local reach = ShadowMap.HEIGHT
                * math.max(math.abs(ShadowMap.KX), math.abs(ShadowMap.KZ)) + 24
  local north = groundReach(vh)
  local spread = north * 0.5
  local xs = { cx - vw / 2 - spread, cx + vw / 2 + spread + reach }
  local ys = { -32, ShadowMap.HEIGHT } -- -32 covers recessed water
  local zs = { cy - north, cy + vh / 2 + reach }

  local l, r, b, t, zn, zf
  for _, x in ipairs(xs) do
    for _, y in ipairs(ys) do
      for _, z in ipairs(zs) do
        local px = view[1] * x + view[2] * y + view[3] * z + view[4]
        local py = view[5] * x + view[6] * y + view[7] * z + view[8]
        local pz = view[9] * x + view[10] * y + view[11] * z + view[12]
        l = l and math.min(l, px) or px
        r = r and math.max(r, px) or px
        b = b and math.min(b, py) or py
        t = t and math.max(t, py) or py
        zn = zn and math.min(zn, pz) or pz
        zf = zf and math.max(zf, pz) or pz
      end
    end
  end

  local w, h = r - l, t - b

  local res = ShadowMap.SIZES[#ShadowMap.SIZES]
  for _, size in ipairs(ShadowMap.SIZES) do
    if math.max(w, h) / size <= ShadowMap.TARGET then
      res = size
      break
    end
  end

  local near, far = -zf - 64, -zn + 64
  local tx, ty = w / res, h / res
  if steps then
    local more = res * MARGIN
    res, w, h = res + more, w + more * tx, h + more * ty
    tx, ty = more * tx, more * ty
    far = far - near + DEPTH_STEP
    near = math.floor(near / DEPTH_STEP) * DEPTH_STEP
    far = near + far
  end
  ShadowMap.res = res
  l = math.floor(l / tx) * tx
  b = math.floor(b / ty) * ty
  r, t = l + w, b + h

  local proj = Mat4.ortho(l, r, b, t, near, far)
  proj = Mat4.mul(Mat4.scale(1, -1, 1), proj)
  proj = Mat4.mul(Z01, proj)

  ShadowMap.clipVP = Mat4.mul(proj, view)
  ShadowMap.uvVP = Mat4.mul(toUnit(vSign or 1), ShadowMap.clipVP)
  ShadowMap.extent = { r - l, t - b, far - near }
  ShadowMap.slack = ShadowMap.BIAS
                    + ShadowMap.SLOPE * math.max(w, h) / res
  ShadowMap.bias = ShadowMap.slack / math.max(1, far - near)
end

ShadowMap.SNUG = 0.9

function ShadowMap.snug(model)
  local f = sunDir()
  local s = -ShadowMap.slack * ShadowMap.SNUG
  return Mat4.mul(Mat4.translate(f[1] * s, f[2] * s, f[3] * s),
                  model or IDENTITY)
end

-- The state for casters in the canvas that is bound now.
local function casterState(sh)
  love.graphics.setDepthMode("lequal", true)
  love.graphics.setMeshCullMode("none")
  love.graphics.setBlendMode("replace", "premultiplied")
  love.graphics.setShader(sh)
  love.graphics.setColor(1, 1, 1, 1)
end

-- Returns false when it could not start: then do not draw into it or call finish.
-- keep = true: the caller gives what stands still to ShadowMap.still, then calls ShadowMap.settle, and then draws
-- the figures. Without it, or where a picture cannot be kept, everything is drawn every frame.
function ShadowMap.begin(cx, cy, vw, vh, keep)
  if Shadows.off() then
    ShadowMap.discard()
    return false
  end
  local sh = getShader()
  if not sh then return false end
  if vSign == nil then
    vSign = probeVSign()
    ShadowMap.vSign = vSign
  end
  collecting = keep and canKeep() or false
  fit(cx, cy, vw, vh, collecting)
  local c = getCanvas(ShadowMap.res)
  if not c then collecting = false; return false end
  if collecting then
    prevBlend, prevAlphaMode = love.graphics.getBlendMode()
    count, room = 0, nil
    drawing, ready = true, false
    return true
  end
  local ok = pcall(love.graphics.setCanvas, { c, depth = true })
  if not ok then
    pcall(love.graphics.setCanvas)
    return false
  end
  prevBlend, prevAlphaMode = love.graphics.getBlendMode()
  love.graphics.clear(1, 1, 0, 1, true, true)
  casterState(sh)
  pcall(sh.send, sh, "lightVP", "row", ShadowMap.clipVP)
  pcall(sh.send, sh, "sprite", 0)
  pcall(sh.send, sh, "roomCut", 0)
  local scene=V.require('Voxel3D')
  pcall(sh.send,sh,'canopyEye',scene.eye or {0,0,1})
  pcall(sh.send,sh,'canopyFacing',scene.canopyFacing and 1 or 0)
  drawing = true
  ready = false
  return true
end

function ShadowMap.roomClip(bounds)
  if not drawing then return end
  if collecting then room=bounds;return end
  local sh=getShader()
  if sh then
    pcall(sh.send,sh,"roomCut",bounds and 1 or 0)
    if bounds then pcall(sh.send,sh,"roomBounds",bounds)end
  end
end

function ShadowMap.sprites(on)
  if not drawing then return end
  local sh = getShader()
  if sh then pcall(sh.send, sh, "sprite", on and 1 or 0) end
end

function ShadowMap.draw(mesh, texture, model)
  if not (drawing and mesh) then return end
  local Instances=V.require('ModelInstances')
  local batch=mesh;mesh=Instances.mesh(mesh)
  local sh = getShader()
  if texture then mesh:setTexture(texture) end
  pcall(sh.send, sh, "model", "row", model or IDENTITY)
  Instances.draw(batch,sh)
end

-- A caster that stands still. The kept picture is drawn again when this list is not the one it was drawn with.
-- outline: what the outline in the texture belongs to, for a picture that is swapped for another one with the same
-- outline (the engine has two pictures of a tileset and swaps them at every step of the water). Else the texture.
function ShadowMap.still(mesh, texture, model, outline)
  if not collecting then return ShadowMap.draw(mesh, texture, model) end
  if not mesh then return end
  count = count + 1
  outline = outline or texture
  if meshes[count] ~= mesh or outlines[count] ~= outline or models[count] ~= model then
    drawn.vp = nil -- at once: after an error between here and settle the list is new and the picture is not
    meshes[count], outlines[count], models[count] = mesh, outline, model
  end
  textures[count] = texture
end

local function keptIsGood(eye, facing, cut)
  local vp, now = drawn.vp, ShadowMap.clipVP
  if count ~= drawnCount or not vp then return false end
  if drawn.cut ~= cut or drawn.facing ~= facing then return false end
  -- the box is worked out from the walker's place: its last digits differ from step to step
  for i = 1, 16 do if math.abs(vp[i] - now[i]) > 1e-9 then return false end end
  local was = drawn.room
  if (was and true or false) ~= (room and true or false) then return false end
  if room then for i = 1, 4 do if was[i] ~= room[i] then return false end end end
  if facing then
    local dx, dz = eye[1] - drawn.x, eye[3] - drawn.z
    if dx * dx + dz * dz > ShadowMap.EYE_STEP ^ 2 then return false end
  end
  return true
end

local function settle(cut)
  local g, sh = love.graphics, getShader()
  local scene = V.require("Voxel3D")
  local eye, facing = scene.eye or { 0, 0, 1 }, scene.canopyFacing and true or false
  local picture = getKept(ShadowMap.res)
  if not picture then error("no canvas for the kept shadows", 0) end
  local good = keptIsGood(eye, facing, cut)
  sh:send("lightVP", "row", ShadowMap.clipVP)
  pcall(sh.send, sh, "sprite", 0)
  pcall(sh.send, sh, "canopyEye", eye)
  pcall(sh.send, sh, "canopyFacing", facing and 1 or 0)
  ShadowMap.roomClip(room)
  if not good then
    drawn.vp = nil
    g.setCanvas({ picture, depth = true })
    g.clear(1, 1, 0, 1, true, true)
    casterState(sh)
    for i = 1, count do ShadowMap.draw(meshes[i], textures[i], models[i]) end
    depthIsDone()
    for i = count + 1, drawnCount do meshes[i], textures[i], outlines[i], models[i] = nil, nil, nil, nil end
    drawnCount = count
    drawn.cut, drawn.facing, drawn.x, drawn.z = cut, facing, eye[1], eye[3]
    drawn.room = room and { room[1], room[2], room[3], room[4] } or nil
    drawn.vp = ShadowMap.clipVP
    ShadowMap.stillDraws = ShadowMap.stillDraws + 1
  end
  g.setCanvas({ canvas, depth = true })
  g.clear(1, 1, 0, 1, true, true)
  casterState(copyShader)
  g.setDepthMode("always", true)
  copyShader:send("kept", picture)
  copyShader:send("keptTexel", 1 / ShadowMap.res)
  g.draw(copySheet)
  casterState(sh)
end

-- After the last ShadowMap.still, before the first figure. cut: any value; when it is new the kept picture is
-- drawn again (for a mesh whose contents changed in place).
-- Returns false when it failed: no canvas is bound then, so draw no figures.
function ShadowMap.settle(cut)
  if not collecting then return drawing end
  collecting = false
  local ok, err = pcall(settle, cut)
  if ok then return true end
  -- This frame has no shadows; from the next one on everything is drawn every frame.
  Tries.failed("kept shadows", err)
  dropKept()
  ShadowMap.finish()
  ready = false
  return false
end

function ShadowMap.finish()
  if not drawing then return end
  drawing = false
  depthIsDone()
  love.graphics.setShader()
  love.graphics.setDepthMode()
  love.graphics.setCanvas()
  love.graphics.setBlendMode(prevBlend or "alpha", prevAlphaMode)
  love.graphics.setColor(1, 1, 1, 1)
  ready = true
end

function ShadowMap.invalidate()
  if canvas then pcall(canvas.release, canvas) end
  if blank then pcall(blank.release, blank) end
  canvas, canvasRes, blank = nil, 0, nil
  drawing, ready = false, false
  dropKept()
end

return ShadowMap
