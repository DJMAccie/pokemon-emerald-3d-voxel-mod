-- SPDX-License-Identifier: GPL-3.0-or-later
-- Turns a model that hsd.lua read into a DSM5 pack, the format of the Stadium 2 models, so that
-- the mod's own renderer and animation player draw Hoenn Pokemon in battle.
--
--  * bones and vertices: GameCube units x100 as int16; rotations are binary angles (65536 = 360
--    degrees), composed as Rz*Ry*Rx; scale is 16.16 fixed and leans on the parent's scale;
--  * vertices are local to the bone with the most weight; uv x512 from the top left;
--  * clips are baked at 30 frames per second.
local bit = require("bit")
local ffi = require("ffi")
local Hsd = ... -- the module table of hsd.lua
local sum3, sum4 = Hsd.sum3, Hsd.sum4
local abs, floor, sqrt, sin, cos, pi = math.abs, math.floor, math.sqrt, math.sin, math.cos, math.pi

local UNITS = 100.0        -- int16 units per GameCube unit
local PER_METER = 10.0     -- hsd.lua gives metres
local MOVES, CONTEXTS, NONE = 251, 20, 0xFFFF
local SIZE = 52.25 / 8.891283502383645 -- Colosseum -> Stadium 2: median height of the species onto 52.25
local WRAP = { [0] = 2, [1] = 0, [2] = 1 } -- GameCube clamp, repeat, mirror -> Nintendo 64

-- half to even
local function round(v)
  local f = floor(v)
  local d = v - f
  if d > 0.5 or d == 0.5 and f % 2 == 1 then return f + 1 end
  return f
end

-- ---------------------------------------------------------------- pose
local ROOT = { { 1, 0, 0, 0 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 } }

local function pivotOf(above, r, t, a)
  local sx, cx, sy, cy, sz, cz = sin(r[1]), cos(r[1]), sin(r[2]), cos(r[2]), sin(r[3]), cos(r[3])
  local b = {
    { cy * cz, sx * sy * cz - cx * sz, cx * sy * cz + sx * sz, t[1] * a[1] },
    { cy * sz, sx * sy * sz + cx * cz, cx * sy * sz - sx * cz, t[2] * a[2] },
    { -sy, sx * cy, cx * cy, t[3] * a[3] },
  }
  local out = {}
  for i = 1, 3 do
    local m = above[i]
    out[i] = {}
    for j = 1, 4 do out[i][j] = sum3(m[1] * b[1][j], m[2] * b[2][j], m[3] * b[3][j]) end
    out[i][4] = out[i][4] + m[4]
  end
  return out
end

local function compose(bones)
  local pivot, grown, draw = {}, {}, {}
  for i, b in ipairs(bones) do
    local a = b.parent and grown[b.parent] or { 1.0, 1.0, 1.0 }
    local m = pivotOf(b.parent and pivot[b.parent] or ROOT, b.r, b.t, a)
    local s = { a[1] * b.s[1], a[2] * b.s[2], a[3] * b.s[3] }
    pivot[i], grown[i], draw[i] = m, s, {}
    for k = 1, 3 do draw[i][k] = { m[k][1] * s[1], m[k][2] * s[2], m[k][3] * s[3], m[k][4] } end
  end
  return pivot, grown, draw
end

-- ---------------------------------------------------------------- key frames
local function evaluate(keys, frame)
  local n = #keys
  if frame <= keys[1].frame then return keys[1].value end
  if frame >= keys[n].frame then return keys[n].value end
  local lo, hi = 1, n
  while hi - lo > 1 do
    local mid = floor((lo + hi) / 2)
    if keys[mid].frame <= frame then lo = mid else hi = mid end
  end
  local a, b = keys[lo], keys[hi]
  local span = b.frame - a.frame
  if span <= 0 then return b.value end
  local t = (frame - a.frame) / span
  if a.kind == "hold" then return a.value end
  if a.kind == "curve" then
    local m0, m1 = a.out * span, b.into * span
    local t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * a.value + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * b.value + (t3 - t2) * m1
  end
  return a.value + (b.value - a.value) * t
end

-- Three channels, each one number or a list with one number per frame.
local function bake(channels, rest, frames)
  local out = {}
  for c = 1, 3 do
    local keys = channels[c]
    if #keys == 0 then
      out[c] = rest[c]
    else
      local values, moves = {}, false
      for f = 1, frames do
        values[f] = evaluate(keys, f - 1)
        if values[f] ~= values[1] then moves = true end
      end
      out[c] = moves and values or values[1]
    end
  end
  return out
end

local function first(channel) return type(channel) == "table" and channel[1] or channel end

local function bakeClip(clip)
  local last = 1.0
  for _, track in ipairs(clip.tracks) do if track.last > last then last = track.last end end
  local frames, tracks = floor(last) + 1, {}
  for _, track in ipairs(clip.tracks) do
    local t = bake(track.position, track.rest, frames)
    for c = 1, 3 do
      if type(t[c]) == "table" then
        for f = 1, frames do t[c][f] = t[c][f] * PER_METER * UNITS end
      else
        t[c] = t[c] * PER_METER * UNITS
      end
    end
    tracks[track.bone] = {
      t = t, r = bake(track.rotation, track.restRotation, frames), s = bake(track.scale, track.restScale, frames),
    }
  end
  return { name = clip.name:sub(1, 255), frames = frames, tracks = tracks }
end

-- ---------------------------------------------------------------- meshes
local function buildMesh(mesh, texture, bones, pivot, grown)
  local verts, seen, indices, loop = {}, {}, {}, 0
  for _, face in ipairs(mesh.faces) do
    local corners = {}
    for c = 1, #face do
      loop = loop + 1
      local l = mesh.loops[loop]
      local key = ("%d %.5f %.5f %.3f %.3f %.3f "):format(l.point, l.u, l.v, l.nx, l.ny, l.nz)
        :gsub("%-(0%.0+ )", "%1")
      local at = seen[key]
      if not at then
        local p = mesh.points[l.point]
        local m, a = pivot[p.bone], grown[p.bone]
        local dx, dy, dz = p[1] * PER_METER - m[1][4], p[2] * PER_METER - m[2][4], p[3] * PER_METER - m[3][4]
        local v = { skin = p.bone, u = l.u, v = 1.0 - l.v }
        for k = 1, 3 do
          local size = abs(a[k]) > 1e-9 and a[k] or 1e-9
          v[k] = (m[1][k] * dx + m[2][k] * dy + m[3][k] * dz) / size * UNITS
        end
        local nx = m[1][1] * l.nx + m[2][1] * l.ny + m[3][1] * l.nz
        local ny = m[1][2] * l.nx + m[2][2] * l.ny + m[3][2] * l.nz
        local nz = m[1][3] * l.nx + m[2][3] * l.ny + m[3][3] * l.nz
        local length = sqrt(sum3(nx * nx, ny * ny, nz * nz))
        if length == 0 then length = 1.0 end
        v.nx, v.ny, v.nz = nx / length, ny / length, nz / length
        at = #verts
        seen[key] = at
        verts[at + 1] = v
      end
      corners[c] = at
    end
    for k = 2, #corners - 1 do
      local n = #indices
      indices[n + 1], indices[n + 2], indices[n + 3] = corners[1], corners[k], corners[k + 1]
    end
  end
  if #verts > 65535 or #indices == 0 then return nil end
  local material = mesh.material
  return {
    texture = texture, verts = verts, indices = indices,
    wrapS = material.image and WRAP[material.wrapS] or 0, wrapT = material.image and WRAP[material.wrapT] or 0,
  }
end

local function textureList()
  local list, known = {}, {}
  return list, function(material)
    local key = material.image
    local colour = not key and (material.colour or { 1, 1, 1, 1 })
    if colour then key = ("%.3f %.3f %.3f %.3f"):format(unpack(colour)) end
    if not known[key] then
      local texture = material.image
      if not texture then
        local rgb = {}
        for c = 1, 3 do rgb[c] = floor(math.max(0, math.min(1, tonumber(("%.3f"):format(colour[c])))) * 255) end
        texture = { w = 4, h = 4, rgba = string.char(rgb[1], rgb[2], rgb[3], 255):rep(16) }
      end
      list[#list + 1] = texture
      known[key] = #list - 1
    end
    return known[key]
  end
end

-- ---------------------------------------------------------------- which clip for which move
local function choose(model, clips, categories)
  local function slot(i) -- the first clip of battle slot i (from 0), or nil
    local sub = model.slots[i + 1] and model.slots[i + 1][1]
    if sub and sub.motion == 0 and sub.anim < #clips then return sub.anim end
  end
  local function some(v) return v ~= 0 and v or nil end -- clip 0 counts as "none" here
  local idle, hit, faint = slot(0), slot(8), slot(10)
  local physical = some(slot(2)) or some(slot(7)) or idle
  local special = slot(1)
  if special == nil or special == idle then special = physical end
  local status = slot(6)
  if status == nil then status = some(slot(1)) or idle end
  idle = idle or 0
  local contexts = {}
  for i = 1, CONTEXTS do contexts[i] = NONE end
  contexts[1], contexts[2] = idle, idle
  contexts[3], contexts[4] = faint or NONE, hit or NONE
  contexts[5], contexts[6] = physical or idle, special or idle
  local byKind, moves = { physical = physical, special = special, status = status }, {}
  for m = 1, MOVES do moves[m] = byKind[categories[m] or "physical"] or NONE end
  return idle, contexts, moves
end

-- The renderer anchors a model to its rest pose, and many Colosseum models rest well away from
-- their own origin while every clip is centred. So the rest pose becomes the first idle frame;
-- a clip that leaves such a bone alone gets the old rest as a track.
local function restAtIdle(bones, clips, idle)
  local clip = clips[idle + 1]
  if not clip then return end
  local changed = {}
  for i, track in pairs(clip.tracks) do
    local b, new = bones[i], { t = {}, r = {}, s = {} }
    local differs = false
    for c = 1, 3 do
      new.t[c], new.r[c], new.s[c] = first(track.t[c]) / UNITS, first(track.r[c]), first(track.s[c])
      for part, list in pairs(new) do
        if abs(list[c] - b[part][c]) > 1e-6 then differs = true end
      end
    end
    if differs then
      changed[i] = { t = { b.t[1] * UNITS, b.t[2] * UNITS, b.t[3] * UNITS }, r = b.r, s = b.s }
      b.t, b.r, b.s = new.t, new.r, new.s
    end
  end
  for _, other in ipairs(clips) do
    for i, old in pairs(changed) do other.tracks[i] = other.tracks[i] or old end
  end
end

-- ---------------------------------------------------------------- writing
local single = ffi.new("float[1]")
local function asFloat(v) single[0] = v; return tonumber(single[0]) end

local function writer()
  local size, n = 65536, 0
  local buffer = ffi.new("uint8_t[?]", size)
  local cell = ffi.new("union { uint8_t b[4]; uint16_t u16; int16_t i16; uint32_t u32; int32_t i32; float f; }")
  local W = {}
  local function need(k)
    if n + k <= size then return end
    while n + k > size do size = size * 2 end
    local bigger = ffi.new("uint8_t[?]", size)
    ffi.copy(bigger, buffer, n)
    buffer = bigger
  end
  local function put(k)
    need(k)
    for i = 0, k - 1 do buffer[n + i] = cell.b[i] end
    n = n + k
  end
  function W.u8(v) need(1); buffer[n] = v; n = n + 1 end
  function W.u16(v) cell.u16 = v; put(2) end
  function W.i16(v) cell.i16 = math.max(-32768, math.min(32767, round(v))); put(2) end
  function W.u32(v) cell.u32 = v; put(4) end
  function W.f32(v) cell.f = v; put(4) end
  function W.fixed(v) cell.i32 = math.max(-2147483648, math.min(2147483647, round(v * 65536))); put(4) end
  function W.angle(rad)
    local v = round(rad / (2 * pi) * 65536) % 65536
    cell.i16 = v >= 32768 and v - 65536 or v
    put(2)
  end
  function W.raw(s) need(#s); ffi.copy(buffer + n, s, #s); n = n + #s end
  function W.done() return ffi.string(buffer, n) end
  return W
end

local function measure(prims, draw)
  local lo, hi = { 1e30, 1e30, 1e30 }, { -1e30, -1e30, -1e30 }
  for _, p in ipairs(prims) do
    for _, v in ipairs(p.verts) do
      local m, x, y, z = draw[v.skin], v[1] / UNITS, v[2] / UNITS, v[3] / UNITS
      for k = 1, 3 do
        local w = (m[k][1] * x + m[k][2] * y + m[k][3] * z + m[k][4]) * UNITS
        if w < lo[k] then lo[k] = w end
        if w > hi[k] then hi[k] = w end
      end
    end
  end
  if #prims == 0 then return 0, 0, 0 end
  return hi[2] - lo[2], lo[2], math.max(hi[1] - lo[1], hi[3] - lo[3]) / 2
end

-- `categories`: move id (1-251) -> "physical" | "special" | "status"
local function convert(model, species, categories)
  local bones = {}
  for i, b in ipairs(model.bones) do
    bones[i] = {
      parent = b.parent, r = b.rotation, s = b.shapeScale or b.scale,
      t = { b.position[1] * PER_METER, b.position[2] * PER_METER, b.position[3] * PER_METER },
    }
  end
  local pivot, grown = compose(bones)
  local textures, textureOf = textureList()
  local prims, clips = {}, {}
  for _, mesh in ipairs(model.meshes) do
    if #mesh.faces > 0 then
      prims[#prims + 1] = buildMesh(mesh, textureOf(mesh.material), bones, pivot, grown)
    end
  end
  for i, b in ipairs(model.bones) do bones[i].s = b.scale end
  for i, clip in ipairs(model.clips) do clips[i] = bakeClip(clip) end
  local idle, contexts, moves = choose(model, clips, categories)
  restAtIdle(bones, clips, idle)
  local _, _, draw = compose(bones)
  local height, floorAt, radius = measure(prims, draw)

  local w = writer()
  w.raw("DSM5")
  for _, v in ipairs({ species, #bones, #prims, #textures, #clips, 0 }) do w.u16(v) end
  -- The measures go through a float at scale 1/100 first, as in the first converter.
  local scale = 1.0 / UNITS
  local factor = (SIZE / UNITS) / asFloat(scale)
  w.f32(SIZE / UNITS); w.u8(0)
  for _, v in ipairs({ height, floorAt, radius }) do w.f32(asFloat(v * scale) * factor) end
  for m = 1, MOVES do w.u16(moves[m]) end
  for _ = 1, MOVES do w.i16(-1) end
  for i = 1, CONTEXTS do w.u16(contexts[i]) end
  for _, b in ipairs(bones) do
    w.i16(b.parent and b.parent - 1 or -1)
    for k = 1, 3 do w.i16(b.t[k] * UNITS) end
    for k = 1, 3 do w.angle(b.r[k]) end
    for k = 1, 3 do w.fixed(b.s[k]) end
  end
  for _, p in ipairs(prims) do
    w.u16(p.texture)
    w.u8(4); w.u32(0) -- lit, both sides
    w.u8(p.wrapS); w.u8(p.wrapT); w.u32(0)
    w.f32(1.0); w.f32(1.0); w.i16(-1); w.u8(0); w.u16(0)
    w.u16(#p.verts); w.u16(#p.indices)
    for _, v in ipairs(p.verts) do
      for k = 1, 3 do w.i16(v[k]) end
      w.i16(v.u * 512); w.i16(v.v * 512)
      w.u8(round(v.nx * 127) % 256); w.u8(round(v.ny * 127) % 256); w.u8(round(v.nz * 127) % 256)
      w.u8(255); w.u8(bit.band(v.skin - 1, 255))
    end
    for _, i in ipairs(p.indices) do w.u16(i) end
  end
  for _, t in ipairs(textures) do w.u16(t.w); w.u16(t.h); w.u32(#t.rgba); w.raw(t.rgba) end
  for _, clip in ipairs(clips) do
    w.u8(#clip.name); w.raw(clip.name); w.u16(clip.frames); w.u16(0); w.i16(-1)
    for i = 1, #bones do
      local track = clip.tracks[i]
      w.u8(track and 1 or 0)
      if track then
        for _, part in ipairs({ { track.t, w.i16 }, { track.r, w.angle }, { track.s, w.fixed } }) do
          local write = part[2]
          for c = 1, 3 do
            local channel = part[1][c]
            if type(channel) == "table" then
              w.u8(1)
              for f = 1, clip.frames do write(channel[f]) end
            else
              w.u8(0); write(channel)
            end
          end
        end
      end
    end
  end
  return w.done()
end

return { convert = convert }
