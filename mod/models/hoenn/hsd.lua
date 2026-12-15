-- SPDX-License-Identifier: GPL-3.0-or-later
-- Reads a Pokemon Colosseum model (.pkx, a HAL "sysdolphin" scene) into plain tables:
-- bones, meshes, textures and key frames.
--
-- This file is a Lua port of the parts of a Blender add-on that a Pokemon
-- model needs, and it is free software under the GNU General Public License, version 3 or
-- later, like that add-on (see LICENSE and NOTICE.md in this folder). The arithmetic keeps the
-- order of the add-on on purpose: the packs came out the same, byte for byte.
local bit = require("bit")
local ffi = require("ffi")
local band, bor, rshift, lshift = bit.band, bit.bor, bit.rshift, bit.lshift
local abs, floor, sqrt, sin, cos = math.abs, math.floor, math.sqrt, math.sin, math.cos

local Hsd = {}

local METERS = 0.1 -- the add-on works in metres: game units x 0.1
local SKELETON, SKELETON_ROOT, HIDDEN = 1, 2, 0x10
local PARTICLE, INSTANCE, SPLINE = 0x20, 0x1000, 0x4000
local JOINT_TYPE, EFFECTOR = lshift(3, 21), lshift(3, 21)

local function unported(what)
  error("this model uses something the converter does not know: " .. what, 0)
end

-- ---------------------------------------------------------------- sums and matrices
-- Python's sum() keeps the rounding error of every step (Neumaier); so do these.
local function add2(hi, lo, x)
  local t = hi + x
  if abs(hi) >= abs(x) then lo = lo + ((hi - t) + x) else lo = lo + ((x - t) + hi) end
  return t, lo
end

local function sum3(a, b, c)
  local hi, lo = add2(a, 0, b)
  hi, lo = add2(hi, lo, c)
  if lo ~= 0 and lo - lo == 0 then return hi + lo end
  return hi
end

local function sum4(a, b, c, d)
  local hi, lo = add2(a, 0, b)
  hi, lo = add2(hi, lo, c)
  hi, lo = add2(hi, lo, d)
  if lo ~= 0 and lo - lo == 0 then return hi + lo end
  return hi
end
Hsd.sum3, Hsd.sum4 = sum3, sum4

local function mul(a, b)
  local out = {}
  for i = 1, 4 do
    local r, row = a[i], {}
    for j = 1, 4 do
      row[j] = sum4(r[1] * b[1][j], r[2] * b[2][j], r[3] * b[3][j], r[4] * b[4][j])
    end
    out[i] = row
  end
  return out
end

local function apply(m, x, y, z)
  local a, b, c = m[1], m[2], m[3]
  return sum4(a[1] * x, a[2] * y, a[3] * z, a[4] * 1.0),
    sum4(b[1] * x, b[2] * y, b[3] * z, b[4] * 1.0),
    sum4(c[1] * x, c[2] * y, c[3] * z, c[4] * 1.0)
end

local function identity()
  return { { 1, 0, 0, 0 }, { 0, 1, 0, 0 }, { 0, 0, 1, 0 }, { 0, 0, 0, 1 } }
end

local function inverse(m, n)
  local aug = {}
  for i = 1, n do
    aug[i] = {}
    for j = 1, n do aug[i][j] = m[i][j]; aug[i][n + j] = i == j and 1 or 0 end
  end
  for col = 1, n do
    local best = col
    for r = col + 1, n do
      if abs(aug[r][col]) > abs(aug[best][col]) then best = r end
    end
    aug[col], aug[best] = aug[best], aug[col]
    local row = aug[col]
    local pivot = row[col]
    if abs(pivot) < 1e-12 then error("this model has a flattened bone", 0) end
    for j = 1, 2 * n do row[j] = row[j] / pivot end
    for r = 1, n do
      if r ~= col then
        local other = aug[r]
        local factor = other[col]
        for j = 1, 2 * n do other[j] = other[j] - factor * row[j] end
      end
    end
  end
  local out = {}
  for i = 1, n do
    out[i] = {}
    for j = 1, n do out[i][j] = aug[i][n + j] end
  end
  return out
end

-- inverse transpose of the 3x3 part, as a 4x4 matrix
local function normalMatrix(m)
  local inv = inverse(m, 3)
  return {
    { inv[1][1], inv[2][1], inv[3][1], 0 },
    { inv[1][2], inv[2][2], inv[3][2], 0 },
    { inv[1][3], inv[2][3], inv[3][3], 0 },
    { 0, 0, 0, 1 },
  }
end

local function scaling(axis, f)
  local m = identity()
  m[axis][axis] = 1.0 + (f - 1.0)
  return m
end

local function rotation(axis, angle)
  local c, s = cos(angle), sin(angle)
  local one = (1 - c) + c
  if axis == 1 then return { { one, 0, 0, 0 }, { 0, c, -s, 0 }, { 0, s, c, 0 }, { 0, 0, 0, 1 } } end
  if axis == 2 then return { { c, 0, s, 0 }, { 0, one, 0, 0 }, { -s, 0, c, 0 }, { 0, 0, 0, 1 } } end
  return { { c, -s, 0, 0 }, { s, c, 0, 0 }, { 0, 0, one, 0 }, { 0, 0, 0, 1 } }
end

-- translation * rotation * scale; the scale of the parent leans on the own axes
local function placement(scale, rot, pos, parentScale)
  local m = { { 1, 0, 0, pos[1] }, { 0, 1, 0, pos[2] }, { 0, 0, 1, pos[3] }, { 0, 0, 0, 1 } }
  for axis = 3, 1, -1 do m = mul(m, rotation(axis, rot[axis])) end
  for axis = 3, 1, -1 do m = mul(m, scaling(axis, scale[axis])) end
  if parentScale then
    for i = 1, 3 do
      for j = 1, 3 do m[i][j] = m[i][j] * (parentScale[j] / parentScale[i]) end
    end
  end
  return m
end

-- ---------------------------------------------------------------- reading
local word = ffi.new("union { uint32_t u; float f; }")
local small = ffi.new("union { uint16_t u; int16_t i; }")

-- A view on part of a string; offsets count from 0 and are checked.
local function view(bytes, from, size)
  local base = ffi.cast("const uint8_t *", bytes) + from
  local V = { bytes = bytes, size = size } -- `bytes` keeps the memory alive
  local function u8(at)
    if at < 0 or at >= size then error("this model file is damaged", 0) end
    return base[at]
  end
  local function u16(at)
    if at < 0 or at + 2 > size then error("this model file is damaged", 0) end
    return base[at] * 256 + base[at + 1]
  end
  local function u32(at)
    if at < 0 or at + 4 > size then error("this model file is damaged", 0) end
    return base[at] * 16777216 + base[at + 1] * 65536 + base[at + 2] * 256 + base[at + 3]
  end
  function V.f32(at)
    word.u = u32(at)
    return tonumber(word.f)
  end
  function V.i32(at)
    local v = u32(at)
    return v >= 2147483648 and v - 4294967296 or v
  end
  function V.has(at, n) return at >= 0 and at + n <= size end
  function V.at(at) return base + at end
  V.u8, V.u16, V.u32 = u8, u16, u32
  return V
end

-- ---------------------------------------------------------------- PKX wrapper
local SLOTS = {
  "Idle", "Special A", "Physical A", "Physical B", "Physical C", "Physical D", "Special B",
  "Physical E", "Damage", "Damage B", "Faint", "Extra 1", "Special C", "Extra 2", "Extra 3",
  "Extra 4", "Take Flight",
}
local PARTS = { "Sub SleepOnPose", "Sub SleepOffPose", "Sub Blink" }

local function align32(n) return floor((n + 31) / 32) * 32 end

local function readHeader(v)
  local start = 0x40 + align32(v.u32(0))
  local extra = v.u32(4)
  if extra > 0 then start = start + align32(extra) end
  local slots = {}
  for i = 0, math.min(v.u32(8), 64) - 1 do
    local at = start + i * 0xD0
    if v.has(at, 0xD0) then
      local subs = {}
      for k = 0, math.min(v.u32(at + 4), 8) - 1 do
        subs[k + 1] = { motion = v.u32(at + 0x8C + k * 8), anim = v.u32(at + 0x90 + k * 8) }
      end
      slots[#slots + 1] = subs
    end
  end
  return { slots = slots, parts = { v.i32(0x18), v.i32(0x1C), v.i32(0x20) } }
end

local function has(list, value)
  for _, v in ipairs(list) do if v == value then return true end end
  return false
end

-- One short name for a clip that several battle slots share.
local function clipName(names)
  if has(names, "Idle") then return "Idle" end
  for _, n in ipairs(names) do if n:sub(1, 4) == "Sub " then return n end end
  if #names == 1 then return names[1] end
  local physical, special, damage, faint, other = 0, 0, {}, false, {}
  for _, n in ipairs(names) do
    if n:find("Physical", 1, true) then physical = physical + 1
    elseif n:find("Special", 1, true) then special = special + 1
    elseif n:find("Damage", 1, true) then damage[#damage + 1] = n
    elseif n == "Faint" then faint = true
    elseif n ~= "Take Flight" then other[#other + 1] = n end
  end
  table.sort(damage)
  local parts = {}
  if physical > 0 or special > 0 then
    parts[1] = physical > 0 and special > 0 and "Attack" or physical > 0 and "Physical" or "Special"
  end
  if faint then parts[#parts + 1] = "Faint"
  elseif #damage > 0 then parts[#parts + 1] = #damage >= 2 and "Damage" or damage[1] end
  for _, n in ipairs(other) do parts[#parts + 1] = n end
  return #parts > 0 and table.concat(parts, " + ") or names[1]
end

local function clipNames(header)
  local byClip = {}
  for i, subs in ipairs(header.slots) do
    local slot = SLOTS[i] or ("Slot " .. (i - 1))
    for _, sub in ipairs(subs) do
      if sub.anim < 1000 and sub.motion == 0 then
        local list = byClip[sub.anim] or {}
        byClip[sub.anim] = list
        if not has(list, slot) then list[#list + 1] = slot end
      end
    end
  end
  for i, clip in ipairs(header.parts) do
    if clip > 0 then
      byClip[clip] = byClip[clip] or {}
      table.insert(byClip[clip], PARTS[i])
    end
  end
  for clip, names in pairs(byClip) do byClip[clip] = clipName(names) end
  return byClip
end

-- ---------------------------------------------------------------- scene file
local function openScene(v, raw)
  local size = v.u32(0x40)
  if not v.has(0x40, size) or size < 32 then error("this model file is damaged", 0) end
  local head = view(raw, 0x40, size)
  local dataSize, relocCount = head.u32(4), head.u32(8)
  local sections = head.u32(12) + head.u32(16)
  local d = view(raw, 0x60, size - 32)
  local moved = {} -- the fields that hold a pointer, also when its value is 0
  for i = 0, relocCount - 1 do moved[d.u32(dataSize + i * 4)] = true end
  function d.ptr(at)
    local p = d.u32(at)
    if p == 0 and not moved[at] then return nil end
    return p
  end
  function d.list(at) -- pointers until a zero
    local out = {}
    while at and d.u32(at) ~= 0 do out[#out + 1] = d.u32(at); at = at + 4 end
    return out
  end
  local from = dataSize + relocCount * 4
  local text = from + sections * 8
  for i = 0, sections - 1 do
    local name, at = {}, text + d.u32(from + i * 8 + 4)
    while d.u8(at) ~= 0 do name[#name + 1] = string.char(d.u8(at)); at = at + 1 end
    if table.concat(name) == "scene_data" then return d, d.u32(from + i * 8) end
  end
  error("this model file holds no scene", 0)
end

-- ---------------------------------------------------------------- bones
local function vec(d, at) return { d.f32(at), d.f32(at + 4), d.f32(at + 8) } end

-- The length of the IK bone that the parent of an effector points at.
local function ikLength(d, joint)
  local ref = d.ptr(joint + 60)
  while ref do
    local flags, property = d.u32(ref + 4), d.ptr(ref + 8)
    if property and flags >= 0x80000000 and band(rshift(flags, 28), 7) == 4 then return d.f32(property) end
    ref = d.ptr(ref)
  end
end

local function compose(bone, scale, parent)
  local accumulated, above = {}, parent and parent.accumulated
  for c = 1, 3 do accumulated[c] = above and scale[c] * above[c] or scale[c] end
  local world = placement(scale, bone.rotation, bone.position, above)
  bone.world = parent and mul(parent.world, world) or world
  bone.accumulated = accumulated
end

local function readBones(d, root)
  local bones, indexOf = {}, {}
  local function walk(joint, parent, parentJoint)
    while joint do
      if #bones >= 1024 then error("this model file is damaged", 0) end
      local flags = d.u32(joint + 4)
      if band(flags, 8) ~= 0 and parent then unported("classical scaling") end
      local p = vec(d, joint + 44)
      local bone = {
        parent = parent, flags = flags, joint = joint,
        rotation = vec(d, joint + 20), scale = vec(d, joint + 32),
        rest = { p[1] * METERS, p[2] * METERS, p[3] * METERS },
      }
      bone.position = bone.rest
      if band(flags, JOINT_TYPE) == EFFECTOR and parentJoint then
        local length = ikLength(d, parentJoint)
        if length then bone.position = { length * METERS, 0, 0 } end
      end
      local bind = d.ptr(joint + 56)
      if bind then
        local m = {}
        for r = 0, 2 do
          local at = bind + r * 16
          m[r + 1] = { d.f32(at), d.f32(at + 4), d.f32(at + 8), d.f32(at + 12) * METERS }
        end
        m[4] = { 0, 0, 0, 1 }
        bone.inverseBind = m
      end
      compose(bone, bone.scale, parent and bones[parent])
      bones[#bones + 1] = bone
      local index = #bones
      indexOf[joint] = index
      local child = d.ptr(joint + 8)
      if child and band(flags, INSTANCE) == 0 then walk(child, index, joint) end
      joint = d.ptr(joint + 12)
    end
  end
  walk(root)
  return bones, indexOf
end

-- Bones that rest at scale 0 (a part that only shows in a clip) get the largest scale of their
-- clips, so that their vertices keep a shape.
local function rescueFlatBones(bones, clips)
  local flat, any = {}, false
  for i, b in ipairs(bones) do
    for c = 1, 3 do if abs(b.scale[c]) < 0.001 then flat[i] = { 0, 0, 0 }; any = true end end
  end
  if not any then return end
  for _, clip in ipairs(clips) do
    for _, track in ipairs(clip.tracks) do
      local seen = flat[track.bone]
      if seen then
        for c = 1, 3 do
          for _, key in ipairs(track.scale[c]) do
            local size = abs(key.value)
            if size >= 0.001 and size > seen[c] then seen[c] = size end
          end
        end
      end
    end
  end
  local changed = {}
  for i, b in ipairs(bones) do
    local seen = flat[i]
    if seen or changed[b.parent] then
      changed[i] = true
      local scale = b.scale
      if seen then
        scale = {}
        for c = 1, 3 do
          local sign = b.scale[c] < 0 and -1 or 1
          scale[c] = seen[c] >= 0.001 and sign * seen[c] or sign
        end
        b.shapeScale = scale -- the points below are placed with this one, the pose keeps `scale`
      end
      compose(b, scale, b.parent and bones[b.parent])
    end
  end
end

-- ---------------------------------------------------------------- animation clips
local native = ffi.new("union { uint8_t b[4]; float f; int16_t s; uint16_t u; }")

-- Key frames are stored in the byte order of the PC tools, not of the GameCube.
local function typedValue(p, at, size, kind)
  local what, fraction = rshift(kind, 5), band(kind, 31)
  if what == 0 then
    if at + 4 > size then error("this model file is damaged", 0) end
    for i = 0, 3 do native.b[i] = p[at + i] end
    return tonumber(native.f), at + 4
  elseif what == 1 or what == 2 then
    if at + 2 > size then error("this model file is damaged", 0) end
    native.b[0], native.b[1] = p[at], p[at + 1]
    return (what == 1 and native.s or native.u) / 2 ^ fraction, at + 2
  elseif what == 3 or what == 4 then
    if at >= size then error("this model file is damaged", 0) end
    local v = p[at]
    if what == 3 and v >= 128 then v = v - 256 end
    return v / 2 ^ fraction, at + 1
  end
  unported("key frame values of kind " .. what)
end

local KEYKIND = { [0] = "hold", "hold", "line", "curve", "curve", nil, "line" }

local function readKeys(d, frame, unit)
  local data, size = d.ptr(frame + 16), d.u32(frame + 4)
  local keys = {}
  if not data or size == 0 then return keys end
  if not d.has(data, size) then error("this model file is damaged", 0) end
  local p, at = d.at(data), 0
  local now = 0 - floor(d.f32(frame + 8))
  local valueKind, slopeKind = d.u8(frame + 13), d.u8(frame + 14)
  local slope = 0
  while at < size do
    local op = band(p[at], 15)
    local count, shift = rshift(band(p[at], 0x70), 4), 3
    while band(p[at], 0x80) ~= 0 do
      at = at + 1
      if at >= size then error("this model file is damaged", 0) end
      count = count + band(p[at], 0x7F) * 2 ^ shift
      shift = shift + 7
    end
    at = at + 1
    for _ = 1, count + 1 do
      if at >= size then break end
      if op == 5 then
        slope, at = typedValue(p, at, size, slopeKind)
      else
        if op > 6 then unported("key frame code " .. op) end
        local value, out = 0, 0
        if op ~= 0 then value, at = typedValue(p, at, size, valueKind) end
        if op == 4 then out, at = typedValue(p, at, size, slopeKind) end
        keys[#keys + 1] = { frame = now, value = value * unit, kind = KEYKIND[op], into = slope * unit, out = out * unit }
        slope = out
        if op ~= 0 then
          local wait, scale = 0, 1
          while at < size do
            wait = wait + band(p[at], 0x7F) * scale
            scale = scale * 128
            if band(p[at], 0x80) == 0 then break end
            at = at + 1
          end
          at = at + 1
          now = now + wait
        end
      end
    end
  end
  return keys
end

local function readTrack(d, animation, bone, index)
  local track = {
    bone = index, last = d.f32(animation + 4),
    rotation = { {}, {}, {} }, position = { {}, {}, {} }, scale = { {}, {}, {} },
    rest = bone.rest, restRotation = bone.rotation, restScale = bone.scale,
  }
  local frame = d.ptr(animation + 8)
  while frame do
    local kind = d.u8(frame + 12)
    if kind >= 1 and kind <= 3 then track.rotation[kind] = readKeys(d, frame, 1)
    elseif kind >= 5 and kind <= 7 then track.position[kind - 4] = readKeys(d, frame, METERS)
    elseif kind >= 8 and kind <= 10 then track.scale[kind - 7] = readKeys(d, frame, 1) end
    frame = d.ptr(frame)
  end
  return track
end

local function readClips(d, list, root, bones, indexOf, header, name)
  local names, used, clips = clipNames(header), {}, {}
  local digits = #tostring(math.max(#list - 1, 0))
  for i, first in ipairs(list) do
    local tracks = {}
    local function walk(anim, joint)
      while anim and joint do
        local index = indexOf[joint] or 1
        local animation = d.ptr(anim + 8)
        if animation and band(d.u32(animation), 0x40000000) == 0 then
          tracks[#tracks + 1] = readTrack(d, animation, bones[index], index)
        end
        local a, j = d.ptr(anim), d.ptr(joint + 8)
        if a and j then walk(a, j) end
        anim, joint = d.ptr(anim + 4), d.ptr(joint + 12)
      end
    end
    walk(first, root)
    local clean = (names[i - 1] or "Extra"):gsub(" %+ ", "+"):gsub(" ", "_")
    if used[clean] then
      used[clean] = used[clean] + 1
      clean = clean .. "_" .. used[clean]
    else
      used[clean] = 1
    end
    clips[i] = { name = ("%s_%0" .. digits .. "d_%s"):format(name, i - 1, clean), tracks = tracks }
  end
  return clips
end

-- ---------------------------------------------------------------- textures
local function rgb565(v, out, at)
  out[at], out[at + 1], out[at + 2], out[at + 3] =
    rshift(v, 11) * 8, band(rshift(v, 5), 63) * 4, band(v, 31) * 8, 255
end

local function rgb5a3(v, out, at)
  if v >= 0x8000 then
    out[at], out[at + 1], out[at + 2], out[at + 3] =
      band(rshift(v, 10), 31) * 8, band(rshift(v, 5), 31) * 8, band(v, 31) * 8, 255
  else
    out[at], out[at + 1], out[at + 2], out[at + 3] =
      band(rshift(v, 8), 15) * 16, band(rshift(v, 4), 15) * 16, band(v, 15) * 16, band(rshift(v, 12), 7) * 32
  end
end

local function grey(v, alpha, out, at)
  out[at], out[at + 1], out[at + 2], out[at + 3] = v, v, v, alpha
end

-- format -> { tile width, tile height, bytes per tile, pixel(tile, i, out, at, palette) }
local FORMATS = {
  [0] = { 8, 8, 32, function(s, i, out, at)
    local b = s[rshift(i, 1)]
    local v = band(i, 1) == 0 and band(b, 0xF0) or band(b, 15) * 16
    grey(v, v, out, at)
  end },
  [1] = { 8, 4, 32, function(s, i, out, at) grey(s[i], s[i], out, at) end },
  [2] = { 8, 4, 32, function(s, i, out, at) grey(band(s[i], 15) * 16, band(s[i], 0xF0), out, at) end },
  [3] = { 4, 4, 32, function(s, i, out, at) grey(s[i * 2 + 1], s[i * 2], out, at) end },
  [4] = { 4, 4, 32, function(s, i, out, at) rgb565(s[i * 2] * 256 + s[i * 2 + 1], out, at) end },
  [5] = { 4, 4, 32, function(s, i, out, at) rgb5a3(s[i * 2] * 256 + s[i * 2 + 1], out, at) end },
  [6] = { 4, 4, 64, function(s, i, out, at)
    out[at], out[at + 1], out[at + 2], out[at + 3] = s[i * 2 + 1], s[i * 2 + 32], s[i * 2 + 33], s[i * 2]
  end },
  [8] = { 8, 8, 32, function(s, i, out, at, palette)
    local b = s[rshift(i, 1)]
    palette(band(i, 1) == 0 and rshift(b, 4) or band(b, 15), out, at)
  end },
  [9] = { 8, 4, 32, function(s, i, out, at, palette) palette(s[i], out, at) end },
  [10] = { 4, 4, 32, function(s, i, out, at, palette)
    palette(band(s[i * 2] * 256 + s[i * 2 + 1], 0x3FFF), out, at)
  end },
  [14] = { 8, 8, 32 },
}

local function readPalette(d, at)
  if not at then unported("a texture without its palette") end
  local data, kind, count = d.ptr(at), d.u32(at + 4), d.u16(at + 12)
  if not data or not d.has(data, count * 2) then error("this model file is damaged", 0) end
  local s = d.at(data)
  return function(i, out, to)
    if i >= count then out[to], out[to + 1], out[to + 2], out[to + 3] = 0, 0, 0, 0; return end
    local a, b = s[i * 2], s[i * 2 + 1]
    if kind == 0 then grey(b, a, out, to)
    elseif kind == 1 then rgb565(a * 256 + b, out, to)
    elseif kind == 2 then rgb5a3(a * 256 + b, out, to)
    else unported("palette kind " .. kind) end
  end
end

local colors = ffi.new("int32_t[16]")

-- CMPR: each 8x8 tile holds four 4x4 blocks of two colours and 2-bit indices
local function cmprTile(s, out, left, top, width, height)
  for block = 0, 3 do
    local b = s + block * 8
    local c0, c1 = b[0] * 256 + b[1], b[2] * 256 + b[3]
    rgb565(c0, colors, 0); rgb565(c1, colors, 4)
    for ch = 0, 2 do
      local e0, e1 = colors[ch], colors[4 + ch]
      if c0 > c1 then
        colors[8 + ch], colors[12 + ch] = floor((2 * e0 + e1) / 3), floor((e0 + 2 * e1) / 3)
      else
        colors[8 + ch], colors[12 + ch] = rshift(e0 + e1, 1), rshift(e0 + e1, 1)
      end
    end
    colors[11], colors[15] = 255, c0 > c1 and 255 or 0
    local x0, y0 = left + band(block, 1) * 4, top + rshift(block, 1) * 4
    for y = 0, 3 do
      local row = b[4 + y]
      if y0 + y < height then
        for x = 0, 3 do
          if x0 + x < width then
            local c, at = band(rshift(row, 6 - x * 2), 3) * 4, ((y0 + y) * width + x0 + x) * 4
            out[at], out[at + 1], out[at + 2], out[at + 3] = colors[c], colors[c + 1], colors[c + 2], colors[c + 3]
          end
        end
      end
    end
  end
end

-- RGBA bytes from top to bottom, or nil when there is no picture here.
local function readImage(d, image, paletteAt)
  local data, width, height, kind = d.ptr(image), d.u16(image + 4), d.u16(image + 6), d.u32(image + 8)
  local format = FORMATS[kind]
  if not (data and format) or width == 0 or height == 0 or width > 1024 or height > 1024 then return nil end
  local tw, th, bytes, pixel = format[1], format[2], format[3], format[4]
  local across, down = math.ceil(width / tw), math.ceil(height / th)
  if not d.has(data, across * down * bytes) then return nil end
  local out = ffi.new("uint8_t[?]", width * height * 4)
  local palette = kind >= 8 and kind <= 10 and readPalette(d, paletteAt) or nil
  for ty = 0, down - 1 do
    for tx = 0, across - 1 do
      local s = d.at(data + (ty * across + tx) * bytes)
      if kind == 14 then
        cmprTile(s, out, tx * 8, ty * 8, width, height)
      else
        for y = 0, math.min(th, height - ty * th) - 1 do
          for x = 0, math.min(tw, width - tx * tw) - 1 do
            pixel(s, y * tw + x, out, ((ty * th + y) * width + tx * tw + x) * 4, palette)
          end
        end
      end
    end
  end
  return { w = width, h = height, rgba = ffi.string(out, width * height * 4) }
end

local function readMaterial(d, at, images)
  if not at then return {} end
  local mode, colour = d.u32(at + 4), d.ptr(at + 12)
  local texture, number = d.ptr(at + 8), 0
  while texture and number < 8 do
    if band(mode, lshift(1, number + 4)) ~= 0 then
      local image, palette = d.ptr(texture + 76), d.ptr(texture + 80)
      if image then
        local key = d.u32(image) .. ":" .. (palette or 0)
        if images[key] == nil then images[key] = readImage(d, image, palette) end
        if images[key] then
          return { image = images[key], wrapS = d.u32(texture + 52), wrapT = d.u32(texture + 56) }
        end
      end
    end
    texture, number = d.ptr(texture + 4), number + 1
  end
  return { colour = colour and { d.u8(colour + 4) / 255, d.u8(colour + 5) / 255, d.u8(colour + 6) / 255, d.u8(colour + 7) / 255 } }
end

-- ---------------------------------------------------------------- polygons
local A_MATRIX, A_POSITION, A_NORMAL, A_COLOUR, A_UV, A_NBT = 0, 9, 10, 11, 13, 25
local TYPES = { [0] = "u8", "s8", "u16", "s16", "f32" }
local SIZES = { u8 = 1, s8 = 1, u16 = 2, s16 = 2, f32 = 4 }

local function readAttributes(d, at)
  local list, stride = {}, 0
  while d.u32(at) ~= 0xFF do
    local a = {
      id = d.u32(at), via = d.u32(at + 4), count = d.u32(at + 8), kind = d.u32(at + 12),
      fraction = d.u8(at + 16), stride = d.u16(at + 18), base = d.u32(at + 20), offset = stride,
    }
    if a.via == 1 then
      if a.id > 8 then unported("vertex values inside the draw list") end
      stride = stride + 1
    elseif a.via == 2 or a.via == 3 then
      if a.id == A_NBT and a.count == 2 then unported("three normals per vertex") end
      stride = stride + (a.via == 2 and 1 or 2)
    else
      unported("an unused vertex value")
    end
    list[#list + 1] = a
    if #list > 32 then error("this model file is damaged", 0) end
    at = at + 24
  end
  return list, stride
end

-- value `index` of an attribute: always three numbers
local function element(d, a, index)
  local kind = TYPES[a.kind] or "u8"
  local size, at, n = SIZES[kind], a.base + a.stride * index, 3
  if a.id == A_POSITION and a.count == 0 or a.id >= A_UV and a.id ~= A_NBT then n = 2 end
  if a.id >= A_UV and a.id ~= A_NBT and a.count == 0 then unported("a texture with one coordinate") end
  local out, scale = { 0, 0, 0 }, 2 ^ a.fraction
  for c = 1, n do
    local v
    local p = at + (c - 1) * size
    if kind == "f32" then v = d.f32(p)
    elseif size == 2 then v = d.u16(p); if kind == "s16" and v >= 32768 then v = v - 65536 end
    else v = d.u8(p); if kind == "s8" and v >= 128 then v = v - 256 end end
    out[c] = v / scale
  end
  return out[1], out[2], out[3]
end

-- The corners of every face, as vertex numbers in the draw list.
local function readFaces(d, list, size, stride)
  local faces, starts, at = {}, {}, 0
  local total = 0
  while at < size do
    local op = band(d.u8(list + at), 0xF8)
    at = at + 1
    if op == 0 or at >= size then break end
    local count = d.u16(list + at)
    at = at + 2
    for i = 0, count - 1 do starts[total + i] = list + at + i * stride end
    at = at + count * stride
    if op == 0x80 then
      for i = 0, floor(count / 4) - 1 do
        local v = total + i * 4
        faces[#faces + 1] = { v + 3, v + 2, v + 1, v }
      end
    elseif op == 0x90 then
      for i = 0, floor(count / 3) - 1 do
        local v = total + i * 3
        faces[#faces + 1] = { v, v + 2, v + 1 }
      end
    elseif op == 0x98 then
      for i = 0, count - 3 do
        local v = total + i
        faces[#faces + 1] = i % 2 == 0 and { v + 1, v, v + 2 } or { v, v + 1, v + 2 }
      end
    else
      unported(("draw code 0x%X"):format(op))
    end
    total = total + count
  end
  return faces, starts
end

local function inverseBindOf(bones, index)
  while index do
    if bones[index].inverseBind then return bones[index].inverseBind end
    index = bones[index].parent
  end
  return identity()
end

local function envelopeFrame(bones, index)
  local bone = bones[index]
  if band(bone.flags, SKELETON_ROOT) ~= 0 then return nil end
  local skeleton = index
  while skeleton and band(bones[skeleton].flags, bor(SKELETON, SKELETON_ROOT)) == 0 do
    skeleton = bones[skeleton].parent
  end
  if not skeleton then return nil end
  local bind = inverseBindOf(bones, index)
  if skeleton == index then return inverse(bind, 4) end
  local world = bones[skeleton].world
  if band(bones[skeleton].flags, SKELETON_ROOT) == 0 then world = mul(world, bind) end
  return mul(inverse(world, 4), bone.world)
end

-- Skin groups: the matrix that places their vertices, and the bone with the most weight.
local function readEnvelopes(d, property, index, bones, indexOf)
  local frame, out = envelopeFrame(bones, index), {}
  for i, at in ipairs(d.list(property)) do
    local entries, joint = {}, d.ptr(at)
    while joint do
      entries[#entries + 1] = { bone = indexOf[joint] or 1, weight = d.f32(at + 4) }
      at = at + 8
      joint = d.ptr(at)
    end
    if #entries == 0 then error("this model file is damaged", 0) end
    local m
    if entries[1].weight == 1 then
      m = bones[entries[1].bone].world
      if frame then m = mul(m, inverseBindOf(bones, entries[1].bone)) end
    else
      m = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }
      for _, e in ipairs(entries) do
        local part = mul(bones[e.bone].world, inverseBindOf(bones, e.bone))
        for r = 1, 4 do
          for c = 1, 4 do m[r][c] = m[r][c] + e.weight * part[r][c] end
        end
      end
    end
    if frame then m = mul(m, frame) end
    local best = entries[1]
    for _, e in ipairs(entries) do if e.weight > best.weight then best = e end end
    out[i - 1] = { matrix = m, normals = normalMatrix(m), bone = best.bone }
  end
  return out
end

local function readMesh(d, pobj, index, bones, indexOf, material)
  local attributes, stride = readAttributes(d, d.ptr(pobj + 8) or unported("a mesh without vertices"))
  local byId, uv, normal = {}, nil, nil
  for _, a in ipairs(attributes) do
    byId[a.id] = byId[a.id] or a
    if a.id >= A_UV and a.id <= 20 and not uv then uv = a end
    if a.id == A_NORMAL or a.id == A_NBT then normal = a end
  end
  local position = byId[A_POSITION]
  if not position then return nil end
  local flags, property = d.u16(pobj + 12), d.u32(pobj + 20)
  local faces, starts = readFaces(d, d.u32(pobj + 16), d.u16(pobj + 14) * 32, stride)
  local function number(a, corner)
    local at = starts[corner] + a.offset
    return a.via == 3 and d.u16(at) or d.u8(at)
  end

  local envelopes, matrix
  if property ~= 0 then
    if band(flags, 0x3000) ~= 0x2000 then unported("a mesh that changes shape") end
    matrix = byId[A_MATRIX] or unported("a skinned mesh without groups")
    envelopes = readEnvelopes(d, property, index, bones, indexOf)
  end

  -- faces that use one position twice are left out
  local kept = {}
  for _, face in ipairs(faces) do
    local seen, whole = {}, true
    for _, corner in ipairs(face) do
      local v = number(position, corner)
      if seen[v] then whole = false end
      seen[v] = true
    end
    if whole then kept[#kept + 1] = face end
  end

  local group = {} -- position -> its skin group; the last face that uses it decides
  if envelopes then
    for _, face in ipairs(kept) do
      for _, corner in ipairs(face) do
        group[number(position, corner)] = envelopes[floor(number(matrix, corner) / 3)]
          or unported("a vertex without a skin group")
      end
    end
  end

  local points, loops, world = {}, {}, bones[index].world
  for _, face in ipairs(kept) do
    for _, corner in ipairs(face) do
      local v = number(position, corner)
      local skin = group[v]
      if not points[v] then
        local x, y, z = element(d, position, v)
        x, y, z = apply(skin and skin.matrix or world, x * METERS, y * METERS, z * METERS)
        points[v] = { x, y, z, bone = skin and skin.bone or index }
      end
      local loop = { point = v, u = 0, v = 0, nx = 0, ny = 1, nz = 0 }
      if uv then
        local s, t = element(d, uv, number(uv, corner))
        loop.u, loop.v = s, 1 - t
      end
      if normal then
        local x, y, z = element(d, normal, number(normal, corner))
        local length = sqrt(sum3(x * x, y * y, z * z))
        if length > 0 then x, y, z = x / length, y / length, z / length end
        if skin then
          x, y, z = apply(skin.normals, x, y, z)
          length = sqrt(sum3(x * x, y * y, z * z))
          if length > 0 then x, y, z = x / length, y / length, z / length end
        end
        loop.nx, loop.ny, loop.nz = x, y, z
      end
      loops[#loops + 1] = loop
    end
  end
  return { faces = kept, loops = loops, points = points, material = material }
end

local function readMeshes(d, bones, indexOf)
  local meshes, materials, images = {}, {}, {}
  for index, bone in ipairs(bones) do -- the bones are in the order of the walk
    local mesh = d.ptr(bone.joint + 16)
    if band(bone.flags, bor(PARTICLE, SPLINE)) ~= 0 then mesh = nil end
    while mesh do
      local at = d.ptr(mesh + 8)
      local material = materials[at or 0] or readMaterial(d, at, images)
      materials[at or 0] = material
      local pobj = d.ptr(mesh + 12)
      while pobj do
        local one = band(bone.flags, HIDDEN) == 0 and readMesh(d, pobj, index, bones, indexOf, material)
        if one then meshes[#meshes + 1] = one end
        pobj = d.ptr(pobj + 4)
      end
      mesh = d.ptr(mesh + 4)
    end
  end
  return meshes
end

-- `raw` is a .pkx file, `name` goes into the names of the clips.
-- Bones, clips and meshes count from 1; a bone's parent is nil for the root.
function Hsd.read(raw, name)
  local v = view(raw, 0, #raw)
  if #raw < 0x44 or v.u32(0) ~= v.u32(0x40) then error("not a Pokemon Colosseum model", 0) end
  local header = readHeader(v)
  local d, scene = openScene(v, raw)
  local models = d.list(d.ptr(scene))
  local set = models[1] or error("this model file holds no model", 0)
  local root = d.ptr(set) or error("this model file holds no bones", 0)
  local bones, indexOf = readBones(d, root)
  local clips = readClips(d, d.list(d.ptr(set + 4)), root, bones, indexOf, header, name)
  rescueFlatBones(bones, clips)
  return { bones = bones, clips = clips, meshes = readMeshes(d, bones, indexOf), slots = header.slots }
end

return Hsd
