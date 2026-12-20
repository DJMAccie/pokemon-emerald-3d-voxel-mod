-- The thread of sheets.lua: nine large renders of a Pokemon model -> one sheet of small sprites.
-- The saved PNG holds two columns: left two pixels per world unit (for the 3D world), right one (for flat views).
require("love.filesystem")
require("love.image")
local ffi = require("ffi")
local ROOT, VERSION = ... -- "mods/emerald_3d_voxel_mod/sprites/", "v3"
local jobs, made = love.thread.getChannel("e3d_sheets_jobs"), love.thread.getChannel("e3d_sheets_made")
local SAMPLES = 8 -- render samples per world unit
local PAD = 2 -- empty units under the standing feet, so that a step may go lower
local COLOURS, LARGEST = 18, 100
local FACING = { 1, 2, 3, 1, 1, 2, 2, 3, 3 } -- which standing row each row belongs to
local floor, min, max = math.floor, math.min, math.max

local function pixels(image) return ffi.cast("uint8_t*", image:getFFIPointer()) end

-- The box around the visible pixels of one render.
local function box(p, size)
  local x0, y0, x1, y1 = size, size, 0, 0
  for y = 0, size - 1 do for x = 0, size - 1 do
    if p[(y * size + x) * 4 + 3] > 127 then
      x0, x1, y0, y1 = min(x0, x), max(x1, x + 1), min(y0, y), y + 1
    end
  end end
  return x0, y0, x1, y1
end

local function bin(r, g, b)
  return floor(r * 31 / 255 + .5) * 1024 + floor(g * 31 / 255 + .5) * 32 + floor(b * 31 / 255 + .5)
end

-- One palette for all rows: boxes of colours, cut in the middle of their widest side (so a dark eye never
-- shares a box with the skin). Returns the colours, their weight in a vote, and the box of each bin.
local function palette(list, size)
  local sum = ffi.new("double[?]", 32768 * 4)
  for _, p in ipairs(list) do for i = 0, size * size - 1 do
    if p[i * 4 + 3] > 127 then
      local k = bin(p[i * 4], p[i * 4 + 1], p[i * 4 + 2]) * 4
      for c = 0, 2 do sum[k + c] = sum[k + c] + p[i * 4 + c] end
      sum[k + 3] = sum[k + 3] + 1
    end
  end end
  local all = {}
  for k = 0, 32767 do
    local n = sum[k * 4 + 3]
    if n > 0 then
      all[#all + 1] = { sum[k * 4] / n / 255, sum[k * 4 + 1] / n / 255, sum[k * 4 + 2] / n / 255, n = n, bin = k }
    end
  end
  local boxes = { all }
  while #boxes < COLOURS do
    local best, at, axis, middle = 0
    for i, box in ipairs(boxes) do
      local weight = 0
      for _, c in ipairs(box) do weight = weight + math.sqrt(c.n) end
      for k = 1, 3 do
        local low, high = 1, 0
        for _, c in ipairs(box) do low, high = min(low, c[k]), max(high, c[k]) end
        local score = (high - low) * weight ^ .3
        if high > low and score > best then best, at, axis, middle = score, i, k, (low + high) / 2 end
      end
    end
    if not at then break end
    local low, high = {}, {}
    for _, c in ipairs(table.remove(boxes, at)) do
      local half = c[axis] <= middle and low or high
      half[#half + 1] = c
    end
    boxes[#boxes + 1], boxes[#boxes + 2] = low, high
  end
  local colours, total, boxOf = {}, 0, ffi.new("uint8_t[32768]")
  for i, box in ipairs(boxes) do
    local r, g, b, n = 0, 0, 0, 0
    for _, c in ipairs(box) do
      r, g, b, n = r + c[1] * c.n, g + c[2] * c.n, b + c[3] * c.n, n + c.n
      boxOf[c.bin] = i
    end
    colours[i] = { r / n, g / n, b / n, n = n }
    total = total + n
  end
  for _, c in ipairs(colours) do
    c.vote = max(1, min(2.6, (total / #colours / c.n) ^ .4)) -- small things that matter keep their colour
    local light = .3 * c[1] + .59 * c[2] + .11 * c[3]
    for k = 1, 3 do c[k] = max(0, min(1, (light + (c[k] - light) * 1.05 - .5) * 1.08 + .5)) end
  end
  return colours, boxOf
end

-- One sprite: every pixel takes the colour that fills most of it, and a dark line goes around the body.
local function sprite(out, outX, outY, p, size, left, top, side, n, colours, boxOf)
  local grid, votes = ffi.new("uint8_t[?]", side * side), ffi.new("double[?]", COLOURS + 1)
  for y = 0, side - 1 do for x = 0, side - 1 do
    ffi.fill(votes, ffi.sizeof(votes))
    local covered = 0
    for j = top + y * n, top + y * n + n - 1 do for i = left + x * n, left + x * n + n - 1 do
      if i >= 0 and j >= 0 and i < size and j < size then
        local q = (j * size + i) * 4
        if p[q + 3] > 127 then
          local k = boxOf[bin(p[q], p[q + 1], p[q + 2])]
          votes[k] = votes[k] + colours[k].vote
          covered = covered + 1
        end
      end
    end end
    if covered >= n * n / 2 then
      local best = 0
      for k = 1, #colours do if votes[k] > votes[best] then best = k end end
      grid[y * side + x] = best
    end
  end end
  local function at(x, y) return x >= 0 and y >= 0 and x < side and y < side and grid[y * side + x] or 0 end
  for y = 0, side - 1 do for x = 0, side - 1 do
    local k, shade = at(x, y), 1
    if k == 0 then
      shade, k = .3, at(x, y - 1)
      if k == 0 then k = at(x - 1, y) end
      if k == 0 then k = at(x + 1, y) end
      if k == 0 then k = at(x, y + 1) end
    end
    if k > 0 then
      local c = colours[k]
      out:setPixel(outX + x, outY + y, c[1] * shade, c[2] * shade, c[3] * shade, 1)
    end
  end end
end

local function build(name, images)
  local size, list, boxes, need = images[1]:getWidth(), {}, {}, 0
  for i, image in ipairs(images) do
    list[i] = pixels(image)
    boxes[i] = { box(list[i], size) }
    local b = boxes[i]
    if b[3] == 0 then error("row " .. i .. " is empty") end
    if b[1] == 0 or b[2] == 0 or b[3] == size or b[4] == size then print("[sheets] " .. name .. ": row " .. i .. " is larger than its render") end
  end
  -- in the air the lowest wing is the bottom of all rows of its direction
  local lowest = {}
  for i, b in ipairs(boxes) do
    local stand = FACING[i]
    lowest[stand] = name:sub(-4) == "-fly" and max(lowest[stand] or 0, b[4]) or boxes[stand][4]
  end
  -- every row keeps the middle and the feet of its standing row, so a step is seen as a step
  for i, b in ipairs(boxes) do
    local stand = boxes[FACING[i]]
    b.middle, b.feet = floor((stand[1] + stand[3]) / 2 / SAMPLES + .5) * SAMPLES, lowest[FACING[i]]
    need = max(need, 2 * (b.middle - b[1]) + 2 * SAMPLES, 2 * (b[3] - b.middle) + 2 * SAMPLES, b.feet - b[2] + (PAD + 1) * SAMPLES)
  end
  local side = min(LARGEST, math.ceil(need / SAMPLES / 8) * 8)
  local colours, boxOf = palette(list, size)
  local out = love.image.newImageData(side * 3, side * 18)
  for i, b in ipairs(boxes) do
    local left, top = b.middle - side * SAMPLES / 2, b.feet + (PAD - side) * SAMPLES
    sprite(out, 0, (i - 1) * side * 2, list[i], size, left, top, side * 2, SAMPLES / 2, colours, boxOf)
    sprite(out, side * 2, (i - 1) * side, list[i], size, left, top, side, SAMPLES, colours, boxOf)
  end
  return out, need / SAMPLES
end

-- The game may read at any moment: a file appears under its own name only when it is complete.
local function save(name, bytes)
  local part, root = name .. ".part", love.filesystem.getSaveDirectory() .. "/"
  local ok = love.filesystem.write(part, bytes)
  if ok and not os.rename(root .. part, root .. name) then -- Windows does not replace a file
    love.filesystem.write(name, bytes)
    love.filesystem.remove(part)
  end
end

-- Sheets of an older version are of no use any more.
for _, old in ipairs(love.filesystem.getDirectoryItems(ROOT)) do
  if old:match("^v%d+$") and old ~= VERSION then
    for _, name in ipairs(love.filesystem.getDirectoryItems(ROOT .. old)) do love.filesystem.remove(ROOT .. old .. "/" .. name) end
    love.filesystem.remove(ROOT .. old)
  end
end
love.filesystem.createDirectory(ROOT .. VERSION)

while true do
  local job = jobs:demand()
  if not job then return end -- the game closes
  local ok, sheet, need = pcall(build, job.name, job.images)
  if ok then
    save(ROOT .. VERSION .. "/" .. job.name .. ".png", sheet:encode("png"):getString())
    made:push({ name = job.name, sheet = sheet, need = need })
  else
    print("[sheets] " .. job.name .. ": " .. tostring(sheet))
    made:push({ name = job.name })
  end
  for _, image in ipairs(job.images) do image:release() end
end
