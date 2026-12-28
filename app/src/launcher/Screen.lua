-- Emerald 3D: how the launcher looks and which part of it you point at. What is on a page is in src/launcher/Pages.lua. GPL-3.0.
local Gem = require("src.launcher.Gem")
local Phone = require("src.launcher.Phone")
local SafeArea = require("src.core.SafeArea")
local Screen = {}
Screen.__index = Screen

local CREDIT = { "Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC",
  "(https://github.com/bryanthaboi/gen1recomp)" }       -- LICENSE.MD term 1: the text is fixed and always visible

local function rgb(hex)
  local n = tonumber(hex, 16)
  return { math.floor(n / 65536) / 255, math.floor(n / 256) % 256 / 255, n % 256 / 255 }
end
local THEME = { ink = rgb("101010"), soft = rgb("636373"), line = rgb("cfd3da"), wrong = rgb("bd0000"), white = rgb("ffffff"),
  wall = rgb("7ba573"), wall2 = rgb("4a7342"), slate = rgb("293a42"), scan = rgb("30444d"), shadow = rgb("3a5b35"),
  red = rgb("d8262c"), red1 = rgb("ff6a58"), red3 = rgb("a5141c"), red4 = rgb("5f0a12"),
  green = rgb("21945a"), green1 = rgb("5ac68c"), green3 = rgb("145c38"), key = rgb("c4c7cf"), magenta = rgb("ff00bd"),
  gem = { dark = rgb("0b4a34"), mid = rgb("1f9a64"), light = rgb("a6ecb9"), ghost = rgb("7d94a0") } }

-- "EMERALD 3D" as on the site: x, y, w, h of each block; 129 x 6 blocks
local WORD = { 0,0,10,1,12,0,4,1,21,0,4,1,27,0,10,1,39,0,11,1,57,0,5,1,68,0,4,5,80,0,11,1,102,0,11,1,116,0,11,1,0,1,4,1,12,1,5,1,20,1,5,1,27,1,4,1,39,1,4,2,47,1,4,2,56,1,7,1,80,1,4,4,88,1,4,1,110,1,4,1,116,1,4,4,124,1,4,1,0,2,9,1,12,2,13,1,27,2,9,1,55,2,4,1,60,2,4,1,89,2,4,2,104,2,9,1,125,2,4,2,0,3,4,2,12,3,4,3,17,3,3,1,21,3,4,3,27,3,4,2,39,3,11,1,54,3,4,1,61,3,4,1,110,3,4,2,18,4,1,1,39,4,4,2,46,4,4,1,54,4,11,1,88,4,4,1,124,4,4,1,0,5,10,1,27,5,10,1,47,5,4,1,53,5,4,1,62,5,4,1,68,5,10,1,80,5,11,1,102,5,11,1,116,5,11,1 }

function Screen.new()
  local font = love.graphics.newFont("assets/fonts/plainpixel/PlainPixel-Regular.ttf", 15, "mono", 1)   -- 15 = whole pixels
  font:setFilter("nearest", "nearest")
  return setmetatable({ theme = THEME, font = font, yaw = .5, boxes = {}, focus = nil }, Screen)
end

function Screen:update(dt) self.yaw = self.yaw + dt * .45 end

local function color(c) love.graphics.setColor(c[1], c[2], c[3]) end
local function rect(c, x, y, w, h) color(c); love.graphics.rectangle("fill", x, y, w, h) end

-- A box with corners of two steps, like the boxes of the game.
local function box(c, x, y, w, h)
  color(c)
  love.graphics.rectangle("fill", x + 2, y, w - 4, h)
  love.graphics.rectangle("fill", x + 1, y + 1, w - 2, h - 2)
  love.graphics.rectangle("fill", x, y + 2, w, h - 4)
end

-- The striped wall with the big ball that turns, as on the site.
local function wall(t, w, h, turn)
  love.graphics.clear(t.wall)
  color(t.wall2)
  for y = 4, h, 8 do love.graphics.rectangle("fill", 0, y, w, 4) end
  local R = math.min(h * .59, w * .8)
  color(t.slate)
  love.graphics.push()
  love.graphics.translate(0, h / 2); love.graphics.rotate(turn)
  love.graphics.circle("fill", 0, 0, R * .31, 48)
  local gap, STEPS = R * .12, 24
  local outer, inner = math.asin(.12 / .96), math.asin(.12 / .47)
  for side = -1, 1, 2 do
    local ox, oy, ix, iy
    for i = 0, STEPS do
      local a, b = outer + (math.pi - 2 * outer) * i / STEPS, inner + (math.pi - 2 * inner) * i / STEPS
      local px, py = math.cos(a) * R * .96, math.sin(a) * R * .96 * side
      local qx, qy = math.cos(b) * R * .47, math.sin(b) * R * .47 * side
      if ox then love.graphics.polygon("fill", ox, oy, px, py, qx, qy, ix, iy) end
      ox, oy, ix, iy = px, py, qx, qy
    end
  end
  love.graphics.pop()
end

-- y = the top of the capitals, which are 11 pixels high.
function Screen:text(text, x, y, c, scale)
  scale = scale or 1
  color(c)
  love.graphics.print(text, math.floor(x), math.floor(y) - 8 * scale, 0, scale)
end

-- LAYOUT: first every part of a page gets its place, then draw() paints them. So a key press can scroll and look again without a picture.
local PAD, HEAD, FOOT, GEM = 11, 34, 44, 166          -- edge of the red device, the name above it, the keys below the card, the dark screen beside it
local KEYS = { name = { "1234567890", "QWERTYUIOP", "ASDFGHJKL#", "ZXCVBNM-._" }, code = { "1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM" } }

function Screen:say(text, x, y, c, scale) self.words[#self.words + 1] = { text = text, x = x, y = y, c = c, scale = scale or 1 } end
function Screen:wrap(text, width) return select(2, self.font:getWrap(text, width)) end

-- A key. `hit` = where a finger may touch it: that is less precise than a mouse, so on a phone the space around the key counts too.
function Screen:key(k, x, y, w, h, hit)
  hit = Phone.on and hit or { x, y, w, h }
  local b = { id = k.id, label = k.label, strong = k.strong, dim = k.dim, x = x, y = y, w = w, h = h, row = k.row, hx = hit[1], hy = hit[2], hw = hit[3], hh = hit[4] }
  self.boxes[#self.boxes + 1] = b
end

-- What a row needs next to its texts and how many lines the texts take; a line is 15 high.
local function measure(self, row, column)
  local keys = 0
  for _, k in ipairs(row.keys or {}) do k.w = self.font:getWidth(k.label) + 18; keys = keys + k.w + 6 end
  if keys == 0 and row.status then keys = self.font:getWidth(row.status) + 8 end
  row.big = row.big and self.font:getWidth(row.name) * 2 <= column - keys
  row.names = row.big and { row.name } or self:wrap(row.name, column - keys)
  row.hints = self:wrap(row.wrong or row.hint or "", row.keys and column - keys or column)
  row.more = (#row.names + math.max(1, #row.hints) - 2) * 15 + (row.big and 12 or 0)
end

function Screen:rows(rows, left, top, column, room)
  local high, all, more = 49, 0, 0
  for _, row in ipairs(rows) do measure(self, row, column); all = all + 49 + row.more; more = more + row.more end
  if all > room then high = math.max(44, math.min(49, math.floor(room / math.floor(room / 44)))) end      -- a little lower, so that one more fits
  local function size(i) return high + rows[i].more end

  -- the first and the last row in view
  local last, free = #rows, room
  while last > 0 and free >= size(last) do free = free - size(last); last = last - 1 end
  local most = math.min(#rows, last + 1)        -- the list never goes further up than this
  local function ends(first)
    local i, y = first, size(first)
    while rows[i + 1] and y + size(i + 1) <= room do i = i + 1; y = y + size(i) end
    return i
  end
  self.first = math.max(1, math.min(self.first or 1, most))
  for i, row in ipairs(rows) do
    if self.wanted and row.id == self.wanted then
      if i < self.first then self.first = i end
      while ends(self.first) < i do self.first = self.first + 1 end
    end
  end
  self.wanted = nil
  self.last, self.most, self.high = ends(self.first), most, high

  local y = top
  for i = self.first, self.last do
    local row, h = rows[i], size(i)
    if i > self.first then self.lines[#self.lines + 1] = { left, y, column } end
    local right, scale = left + column, row.big and 2 or 1
    for n, k in ipairs(row.keys or {}) do
      k.row = i
      local edge = n == 1 and right + 10 or right + 3
      right = right - k.w
      local start = #row.keys == 1 and left - 10 or right - 3
      self:key(k, right, y + math.floor((h - 21) / 2), k.w, 22, { start, y, edge - start, h })
      right = right - 6
    end
    if not row.keys and row.status then self:say(row.status, left + column - self.font:getWidth(row.status), y + 11, row.good and "green" or "soft") end
    local ty = y + 11 + math.floor((high - 49) / 2)
    for _, text in ipairs(row.names) do self:say(text, left, ty, "ink", scale); ty = ty + 15 + (row.big and 12 or 0) end
    for n, text in ipairs(row.hints) do self:say(text, left, ty + 2 + (n - 1) * 15, row.wrong and "wrong" or "soft") end
    y = y + h
  end
  return (more == 0 or all <= room) and y - top or room           -- a long list keeps its height while it goes up and down
end

-- A line to type in with its own keys: they work with a finger, a mouse and a controller, and the keyboard of a phone would cover half the page.
function Screen:field(field, left, top, column, room)
  local texts = self:wrap(field.wrong or field.label, column)
  for i, text in ipairs(texts) do self:say(text, left, top + 9 + (i - 1) * 15, field.wrong and "wrong" or "soft") end
  local y = top + 24 + (#texts - 1) * 15
  self.input = { left, y, column - 52, 22 }
  self:say(field.show, left + 7, y + 6, "ink")
  self:key({ id = "del", label = "Del" }, left + column - 46, y, 46, 22, { left + column - 52, y - 4, 62, 28 })
  y = y + 27
  local kw, kh = math.floor(column / 10), math.max(17, math.min(38, math.floor((room - (y - top)) / 4)))
  for r, keys in ipairs(KEYS[field.kind]) do
    local x = left + math.floor((column - #keys * kw) / 2)
    for c = 1, #keys do
      local kx, ky = x + (c - 1) * kw, y + (r - 1) * kh
      self:key({ id = "key:" .. keys:sub(c, c), label = keys:sub(c, c) }, kx + 1, ky + 1, kw - 2, kh - 2, { kx, ky, kw, kh })
    end
  end
  return y + 4 * kh + 2 - top
end

-- page = { rows = { { id, name, hint, wrong, status, good, big, keys = { { id, label, strong } } } } or field = { kind, label, wrong, show },
--   foot = { { id, label, strong } }, home = true: the big gem, fill = 0..1: how much of it is there, drop = text below it, newer = a version to get }
function Screen:layout(page)
  local X, Y, W, H = SafeArea.windowRect()   -- without the notch and the rounded corners of a phone
  local dots = love.graphics.getDPIScale()   -- pixels of the screen in one unit: 1 on a computer, 2 to 4 on a phone
  local s = (Phone.on and math.min(W / 350, H / 300) or math.min(W / 480, H / 340)) * dots
  if s > 1 then s = math.floor(s) end      -- whole pixels; a very small window shrinks everything
  local small = math.max(math.min(1, s), s - 1) / dots
  s = s / dots
  self.page, self.scale, self.small, self.boxes, self.words, self.lines, self.input = page, s, small, {}, {}, {}, nil
  self.x, self.y = math.floor(X * dots + .5) / dots, math.floor(Y * dots + .5) / dots
  local w, h = W / s, H / s
  self.w, self.h = w, h

  -- the credit: small and without a box, but always there and easy to read (the licence of the engine asks for that)
  self.credit = {}
  local bottom = H / small
  if love.system.getOS() == "Android" then bottom = bottom - 26 / small end   -- its home bar covers our picture after the file picker
  for _, text in ipairs(CREDIT) do
    for _, part in ipairs(self:wrap(text, W / small - 24)) do self.credit[#self.credit + 1] = { text = part, x = math.floor((W / small - self.font:getWidth(part)) / 2) } end
  end
  for i, line in ipairs(self.credit) do line.y = math.floor(bottom - 17 - (#self.credit - i) * 17) end
  local free = (self.credit[1].y - 6) * small / s                               -- all the rest has to stay above it

  -- the red device: a dark screen with the gem (beside or above the card, only when there is room) and a white card
  local wide = w >= 548
  local column = math.min(300, w - 60)
  local cardW = column + 20
  local devW = cardW + PAD * 2 + (wide and GEM + 9 or 0)
  local x0 = math.floor((w - devW) / 2)
  local cx = x0 + PAD + (wide and GEM + 9 or 0)
  local left, head, room = cx + 10, HEAD, math.floor(free - 8 - HEAD - PAD * 2 - 3 - FOOT)
  if room < 132 then head, room = 0, room + HEAD end                            -- so small that three rows would not fit: no name above it
  local inside = page.field and self:field(page.field, left, 0, column, room) or self:rows(page.rows, left, 0, column, room)
  local cardH = inside + FOOT
  local newer = page.newer and not wide and room - inside >= 29 and 29 or 0
  local above = not wide and page.home and room - inside - newer - 9 or 0
  above = above >= 120 and math.min(190, above) or 0
  local devH = cardH + PAD * 2 + 3 + (above > 0 and above + 9 or 0)
  local top = math.max(4, math.floor((free - head - devH - newer) / 2))
  local y0 = top + head
  local cy = y0 + PAD + (above > 0 and above + 9 or 0)
  for _, b in ipairs(self.boxes) do b.y, b.hy = b.y + cy, b.hy + cy end          -- until here they counted from the top of the card
  for _, word in ipairs(self.words) do word.y = word.y + cy end
  for _, line in ipairs(self.lines) do line[2] = line[2] + cy end
  if self.input then self.input[2] = self.input[2] + cy end
  self.name = head > 0 and { x0, top } or nil
  self.device = { x0, y0, devW, devH }
  self.card = { cx, cy, cardW, cardH }
  self.gem = wide and { x0 + PAD, y0 + PAD, GEM, cardH } or above > 0 and { x0 + PAD, y0 + PAD, cardW, above } or nil
  self.stone = nil
  if self.gem then                                                               -- as big as fits: 9.2 sizes above its middle, 6.7 below
    local gx, gy, gw, gh = unpack(self.gem)
    local middle = gh / 2 - (page.drop and 14 or 4)
    self.stone = { gx + gw / 2, gy + middle, math.min(wide and 7 or 6, math.floor((middle - 6) / 9.2)) }
  end

  -- the keys below: the strong one gets the space that is left. A list that is too long gets two more, to go up and down
  local y = cy + inside
  self.lines[#self.lines + 1] = { left, y, column }
  local foot, total, wideKey = {}, 0, 1
  for i, k in ipairs(page.foot) do
    foot[#foot + 1] = { id = k.id, label = k.label, strong = k.strong, w = math.max(64, self.font:getWidth(k.label) + 18) }
    if i == 1 and not page.field and not page.home and self.most > 1 then
      foot[2] = { id = "up", label = "\226\150\178", w = 40, dim = self.first == 1 }
      foot[3] = { id = "down", label = "\226\150\188", w = 40, dim = self.last == #page.rows }
    end
    if k.strong then wideKey = #foot end
  end
  for _, k in ipairs(foot) do total = total + k.w + 8 end
  if wideKey > 1 or #foot ~= #page.foot then foot[wideKey].w = foot[wideKey].w + column + 8 - total
  else for i, k in ipairs(foot) do k.w = math.floor((column + 8) / #foot) - 8 end end
  local x = left
  for i, k in ipairs(foot) do
    self:key(k, x, y + 8, k.w, 29, { x - (i == 1 and 10 or 4), y, k.w + (i == 1 and 14 or i == #foot and 14 or 8), FOOT })
    x = x + k.w + 8
  end
  if page.newer and (wide or newer > 0) then
    local k = { id = "newer", label = "Get version " .. page.newer }
    local kw, ky = self.font:getWidth(k.label) + 18, wide and top + 2 or y0 + devH + 7
    self:key(k, x0 + devW - kw, ky, kw, 22, { x0 + devW - kw - 8, ky - 6, kw + 16, 32 })
  end
end

-- A key: green when it is the next thing to do, else white.
function Screen:paint(b)
  local t, x, y, w, h = self.theme, b.x, b.y, b.w, b.h
  if self.focus == b.id then box(t.magenta, x - 2, y - 2, w + 4, h + 4) end
  box(t.slate, x, y, w, h)
  box(b.strong and t.green3 or t.key, x + 1, y + 1, w - 2, h - 2)
  box(b.strong and t.green or t.white, x + 1, y + 1, w - 2, h - 4)
  if b.strong then rect(t.green1, x + 3, y + 1, w - 6, 1) end
  self:text(b.label, x + (w - self.font:getWidth(b.label)) / 2, y + (h - 12) / 2, b.strong and t.white or b.dim and t.key or t.ink)
end

function Screen:draw(page)
  self:layout(page)
  local t, s, h = self.theme, self.scale, self.h
  love.graphics.push("all")
  love.graphics.setFont(self.font)
  love.graphics.setLineStyle("rough")
  love.graphics.setLineWidth(1)
  love.graphics.scale(s)
  wall(t, love.graphics.getWidth() / s, love.graphics.getHeight() / s, self.yaw * .25)
  love.graphics.origin()
  love.graphics.translate(self.x, self.y)
  love.graphics.scale(s)

  if self.name then
    local x, y = unpack(self.name)
    box(t.slate, x + 2, y + 2, 282, 26)
    box(t.white, x, y, 282, 26)
    color(t.ink)
    for i = 1, #WORD, 4 do love.graphics.rectangle("fill", x + 12 + WORD[i] * 2, y + 7 + WORD[i + 1] * 2, WORD[i + 2] * 2, WORD[i + 3] * 2) end
  end

  local x, y, devW, devH = unpack(self.device)
  box(t.shadow, x + 4, y + 4, devW, devH)
  box(t.red4, x, y, devW, devH)
  box(t.red3, x + 1, y + 1, devW - 2, devH - 2)
  box(t.red, x + 1, y + 1, devW - 4, devH - 5)
  rect(t.red1, x + 3, y + 1, devW - 8, 1); rect(t.red1, x + 1, y + 3, 1, devH - 9)

  if self.gem then
    local gx, gy, gw, gh = unpack(self.gem)
    local drop = page.drop or ""
    box(t.red4, gx - 2, gy - 2, gw + 4, gh + 4)
    box(t.slate, gx, gy, gw, gh)
    color(t.scan)
    for line = 4, gh - 5, 4 do love.graphics.rectangle("fill", gx + 2, gy + line, gw - 4, 1) end
    Gem.draw(self.stone[1], self.stone[2], self.stone[3], self.yaw, page.fill or 0, t.gem)
    self:text(drop, gx + (gw - self.font:getWidth(drop)) / 2, gy + gh - 25, t.white)
  end

  local cx, cy, cw, ch = unpack(self.card)
  box(t.red4, cx - 2, cy - 2, cw + 4, ch + 4)
  box(t.white, cx, cy, cw, ch)
  for _, line in ipairs(self.lines) do rect(t.line, line[1], line[2], line[3], 1) end
  if page.rows and self.most > 1 then                       -- where are we in the list
    local bar = ch - FOOT - 8
    rect(t.line, cx + cw - 6, cy + 4, 2, bar)
    rect(t.soft, cx + cw - 6, cy + 4 + math.floor(bar * (self.first - 1) / #page.rows), 2, math.ceil(bar * (self.last - self.first + 1) / #page.rows))
  end
  if self.input then
    local ix, iy, iw, ih = unpack(self.input)
    box(t.slate, ix, iy, iw, ih); box(t.white, ix + 1, iy + 1, iw - 2, ih - 2)
  end
  for _, word in ipairs(self.words) do self:text(word.text, word.x, word.y, t[word.c], word.scale) end
  for _, b in ipairs(self.boxes) do self:paint(b) end

  love.graphics.scale(self.small / s)
  for _, line in ipairs(self.credit) do
    self:text(line.text, line.x + 1, line.y + 1, t.shadow)
    self:text(line.text, line.x, line.y, t.white)
  end
  love.graphics.pop()
end

function Screen:at(x, y)
  x, y = (x - (self.x or 0)) / (self.scale or 1), (y - (self.y or 0)) / (self.scale or 1)
  for _, b in ipairs(self.boxes) do
    if x >= b.hx and x < b.hx + b.hw and y >= b.hy and y < b.hy + b.hh then return b.id end
  end
end

-- The list goes up or down by so many rows.
function Screen:scroll(rows)
  if not self.page or not self.page.rows then return end
  self.first = math.max(1, math.min(self.most, self.first + rows))
end

-- The box that is nearest in a direction. Something straight ahead wins from something that is a little closer but to the side.
local function nearest(boxes, from, dx, dy, fits)
  local best, least
  for _, b in ipairs(boxes) do
    local x, y = b.x + b.w / 2 - from.x - from.w / 2, b.y + b.h / 2 - from.y - from.h / 2
    local ahead, aside = dx * x + dy * y, math.abs(dx * y) + math.abs(dy * x)
    if b ~= from and ahead > 3 and fits(b, aside) and (not least or ahead * 2 + aside < least) then best, least = b, ahead * 2 + aside end
  end
  return best
end

-- Another page: from the top, with nothing in focus.
function Screen:reset() self.first, self.focus, self.at_row = 1, nil, nil end

-- The focus walks over the keys, from the foot back to the top, and the list goes along with it.
function Screen:move(dx, dy)
  local from, main
  for _, b in ipairs(self.boxes) do
    if b.id == self.focus then from = b end
    if not b.row and (not main or b.strong and not main.strong) then main = b end       -- the key below the list where the focus goes first
  end
  local rows = self.page.rows
  local at = from and from.row or not from and rows and self.at_row                      -- at_row: between two keys that are far apart
  self.at_row = nil
  if not from and (not at or dx ~= 0) then
    local b = dy < 0 and main or self.boxes[1]
    self.focus = b and b.id
    return
  end
  if dx ~= 0 or not rows then
    local b = nearest(self.boxes, from, dx, dy, function(_, aside) return dx == 0 or aside < 12 end)
    if b then self.focus = b.id end
    return
  end
  local i = (at or dy > 0 and 0 or #rows + 1) + dy
  while rows[i] and not rows[i].keys do i = i + dy end
  local beside = from and (not at or not rows[i] and dy < 0) and nearest(self.boxes, from, dx, dy, function(b) return not b.row end)      -- "Get version"
  local edge = dy > 0 and self.most or 1
  if at and not rows[i] and self.first ~= edge then self.first = edge       -- first show the text that is there
  elseif beside then self.focus = beside.id
  elseif rows[i] then
    if not at then self.first = dy > 0 and 1 or self.most; self:layout(self.page) end
    local first, last, keys = self.first, self.last, rows[i].keys
    local second = at and from and rows[at].keys[2] and rows[at].keys[2].id == from.id
    self.focus, self.wanted = keys[second and #keys or 1].id, rows[i].id
    self:layout(self.page)
    if self.first > last + 1 or self.last < first - 1 then                             -- too far: go one page and look at what is between
      self.focus, self.first = nil, dy > 0 and last + 1 or 1
      self.wanted = dy < 0 and rows[first - 1].id or nil
      self:layout(self.page)
      self.at_row = dy > 0 and self.last or self.first
      return
    end
  elseif main then self.focus = main.id end
  self:layout(self.page)
  for _, b in ipairs(self.boxes) do if b.id == self.focus then return end end
  self.focus = main and main.id                                    -- the key itself went out of view
end

return Screen
