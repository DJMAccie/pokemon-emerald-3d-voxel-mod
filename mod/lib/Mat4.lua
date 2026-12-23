-- Minimal 4x4 matrix math for voxel world mode

local Mat4 = {}

function Mat4.identity()
  return { 1, 0, 0, 0,
           0, 1, 0, 0,
           0, 0, 1, 0,
           0, 0, 0, 1 }
end

-- Written out: phones run this without a JIT, and one table of the right size is made at once.
function Mat4.mul(a, b)
  local b1, b2, b3, b4, b5, b6, b7, b8 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]
  local b9, b10, b11, b12, b13, b14, b15, b16 = b[9], b[10], b[11], b[12], b[13], b[14], b[15], b[16]
  local p, q, r, s = a[1], a[2], a[3], a[4]
  local e, f, g, h = a[5], a[6], a[7], a[8]
  local i, j, k, l = a[9], a[10], a[11], a[12]
  local w, x, y, z = a[13], a[14], a[15], a[16]
  return {
    p * b1 + q * b5 + r * b9 + s * b13, p * b2 + q * b6 + r * b10 + s * b14,
    p * b3 + q * b7 + r * b11 + s * b15, p * b4 + q * b8 + r * b12 + s * b16,
    e * b1 + f * b5 + g * b9 + h * b13, e * b2 + f * b6 + g * b10 + h * b14,
    e * b3 + f * b7 + g * b11 + h * b15, e * b4 + f * b8 + g * b12 + h * b16,
    i * b1 + j * b5 + k * b9 + l * b13, i * b2 + j * b6 + k * b10 + l * b14,
    i * b3 + j * b7 + k * b11 + l * b15, i * b4 + j * b8 + k * b12 + l * b16,
    w * b1 + x * b5 + y * b9 + z * b13, w * b2 + x * b6 + y * b10 + z * b14,
    w * b3 + x * b7 + y * b11 + z * b15, w * b4 + x * b8 + y * b12 + z * b16,
  }
end

-- translate(x,y,z) * rotateY(yaw) * rotateX(tilt) * scale(size,size,size) in one table.
function Mat4.place(x, y, z, yaw, tilt, size)
  local c, s = math.cos(yaw), math.sin(yaw)
  local ct, st = math.cos(tilt), math.sin(tilt)
  size = size or 1
  return { c * size, s * st * size, s * ct * size, x,
           0, ct * size, -st * size, y,
          -s * size, c * st * size, c * ct * size, z,
           0, 0, 0, 1 }
end

-- translate(x,y,z) * rotateY(yaw) * rotateZ(lean) * rotateX(tilt) * scale(size,size,size) * translate(-ox,-oy,-oz)
-- in one table: a body of a model, with the point o of its own at x,y,z.
function Mat4.body(x, y, z, yaw, lean, tilt, size, ox, oy, oz)
  local c, s = math.cos(yaw) * size, math.sin(yaw) * size
  local cl, sl = math.cos(lean), math.sin(lean)
  local ct, st = math.cos(tilt), math.sin(tilt)
  local a, b, d = c * cl, s * st - c * sl * ct, s * ct + c * sl * st
  local e, f, g = sl * size, cl * ct * size, -cl * st * size
  local h, i, j = -s * cl, c * st + s * sl * ct, c * ct - s * sl * st
  return { a, b, d, x - a * ox - b * oy - d * oz,
           e, f, g, y - e * ox - f * oy - g * oz,
           h, i, j, z - h * ox - i * oy - j * oz,
           0, 0, 0, 1 }
end

function Mat4.translate(x, y, z)
  return { 1, 0, 0, x,
           0, 1, 0, y,
           0, 0, 1, z,
           0, 0, 0, 1 }
end

function Mat4.scale(x, y, z)
  return { x, 0, 0, 0,
           0, y, 0, 0,
           0, 0, z, 0,
           0, 0, 0, 1 }
end

function Mat4.rotateY(a)
  local c, s = math.cos(a), math.sin(a)
  return { c, 0, s, 0,
           0, 1, 0, 0,
          -s, 0, c, 0,
           0, 0, 0, 1 }
end

function Mat4.rotateX(a)
  local c, s = math.cos(a), math.sin(a)
  return { 1, 0, 0, 0,
           0, c, -s, 0,
           0, s, c, 0,
           0, 0, 0, 1 }
end

function Mat4.rotateZ(a)
  local c, s = math.cos(a), math.sin(a)
  return { c, -s, 0, 0,
           s,  c, 0, 0,
           0,  0, 1, 0,
           0,  0, 0, 1 }
end

function Mat4.perspective(fovY, aspect, near, far)
  local f = 1 / math.tan(fovY / 2)
  local d = near - far
  return { f / aspect, 0, 0, 0,
           0, f, 0, 0,
           0, 0, (far + near) / d, (2 * far * near) / d,
           0, 0, -1, 0 }
end

function Mat4.ortho(l, r, b, t, n, f)
  return { 2 / (r - l), 0, 0, -(r + l) / (r - l),
           0, 2 / (t - b), 0, -(t + b) / (t - b),
           0, 0, -2 / (f - n), -(f + n) / (f - n),
           0, 0, 0, 1 }
end

function Mat4.lookAt(eye, target, up)
  local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
  local function norm(v)
    local l = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
    if l == 0 then return { 0, 0, 0 } end
    return { v[1] / l, v[2] / l, v[3] / l }
  end
  local function cross(a, b)
    return { a[2] * b[3] - a[3] * b[2],
             a[3] * b[1] - a[1] * b[3],
             a[1] * b[2] - a[2] * b[1] }
  end
  local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

  local f = norm(sub(target, eye)) -- forward
  local s = norm(cross(f, up)) -- right
  local u = cross(s, f) -- true up
  return { s[1], s[2], s[3], -dot(s, eye),
           u[1], u[2], u[3], -dot(u, eye),
          -f[1], -f[2], -f[3], dot(f, eye),
           0, 0, 0, 1 }
end

function Mat4.billboard(px, py, y, yaw, pitch, mirror)
  local cy, sy = math.cos(yaw or 0), math.sin(yaw or 0)
  local cx, sx = math.cos(pitch or 0), math.sin(pitch or 0)
  local mx = mirror and -1 or 1

  return {
     cy * mx, sy * sx, sy * cx, px + 8 - 8 * cy * mx,
     0,       cx,      -sx,     y,
    -sy * mx, cy * sx, cy * cx, py + 8 + 8 * sy * mx,
     0,       0,       0,       1,
  }
end

function Mat4.figure(wx, y, wz, yaw, pitch, half)
  local cy, sy = math.cos(yaw or 0), math.sin(yaw or 0)
  local cx, sx = math.cos(pitch or 0), math.sin(pitch or 0)
  half = half or 0

  return {
     cy, sy * sx, sy * cx, wx + half * (1 - cy),
     0,  cx,      -sx,     y,
    -sy, cy * sx, cy * cx, wz + half * sy,
     0,  0,       0,       1,
  }
end

function Mat4.caster(px, py, y, mirror)
  local mx = mirror and -1 or 1
  return {
    mx, 0, 0, px + 8 - 8 * mx,
    0,  1, 0, y,
    0,  0, 0, py + 8,
    0,  0, 0, 1,
  }
end

return Mat4
