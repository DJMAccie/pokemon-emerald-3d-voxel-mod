-- Emerald 3D: how the launcher looks and which part of it you point at. One screen, three files, one button. GPL-3.0.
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

-- A key: green when it is the next thing to do, else white. It is remembered so a click can find it.
-- A finger is less precise than a mouse: on a phone everything `around` the key counts too.
function Screen:button(id, label, right, y, strong, w, around)
  local t, text, h = self.theme, self.font:getWidth(label), w and 29 or 22
  w = w or text + 18
  local x = right - w
  self.boxes[#self.boxes + 1] = Phone.on and around or { id = id, x = x, y = y, w = w, h = h }
  self.boxes[#self.boxes].id = id
  if self.focus == id then box(t.magenta, x - 2, y - 2, w + 4, h + 4) end
  box(t.slate, x, y, w, h)
  box(strong and t.green3 or t.key, x + 1, y + 1, w - 2, h - 2)
  box(strong and t.green or t.white, x + 1, y + 1, w - 2, h - 4)
  if strong then rect(t.green1, x + 3, y + 1, w - 6, 1) end
  self:text(label, x + (w - text) / 2, y + (h - 12) / 2, strong and t.white or t.ink)
end

-- rows: { id, name, hint, state = "missing"|"busy"|"ready", status, wrong }; play: may the game start?; complete: no more ROMs to ask for; newer: a version to get.
function Screen:draw(rows, fill, play, complete, newer)
  local X, Y, W, H = SafeArea.windowRect()   -- without the notch and the rounded corners of a phone
  local dots = love.graphics.getDPIScale()   -- pixels of the screen in one unit: 1 on a computer, 2 to 4 on a phone
  local s = (Phone.on and math.min(W / 350, H / 300) or math.min(W / 480, H / 340)) * dots
  if s > 1 then s = math.floor(s) end      -- whole pixels; a very small window shrinks everything
  local small = math.max(math.min(1, s), s - 1) / dots
  s = s / dots
  X, Y = math.floor(X * dots + .5) / dots, math.floor(Y * dots + .5) / dots
  local w, h, t = W / s, H / s, self.theme
  self.scale, self.boxes, self.x, self.y = s, {}, X, Y
  love.graphics.push("all")
  love.graphics.setFont(self.font)
  love.graphics.setLineStyle("rough")
  love.graphics.setLineWidth(1)
  love.graphics.scale(s)
  wall(t, love.graphics.getWidth() / s, love.graphics.getHeight() / s, self.yaw * .25)
  love.graphics.origin()
  love.graphics.translate(X, Y)
  love.graphics.scale(s)

  -- the red device: a dark screen with the gem (beside or above the card, only when there is room) and a white card with the files
  local ROW, PAD, SCREEN = 49, 11, 166
  local wide = w >= 548
  local column = math.min(300, w - 60)
  local cardW, cardH = column + 20, #rows * ROW + 44
  local above = not wide and h >= 520 and math.min(190, math.floor(h - 372)) or 0
  local devW, devH = cardW + PAD * 2 + (wide and SCREEN + 9 or 0), cardH + PAD * 2 + 3 + (above > 0 and above + 9 or 0)
  local x0 = math.floor((w - devW) / 2)
  local top = math.max(8, math.floor((h - 26 - 34 - devH) / 2))
  local y0 = top + 34
  local drop = complete and "" or Phone.on and "Tap to choose a ROM" or "Drop your ROMs here"

  box(t.slate, x0 + 2, top + 2, 282, 26)
  box(t.white, x0, top, 282, 26)
  color(t.ink)
  for i = 1, #WORD, 4 do love.graphics.rectangle("fill", x0 + 12 + WORD[i] * 2, top + 7 + WORD[i + 1] * 2, WORD[i + 2] * 2, WORD[i + 3] * 2) end

  box(t.shadow, x0 + 4, y0 + 4, devW, devH)
  box(t.red4, x0, y0, devW, devH)
  box(t.red3, x0 + 1, y0 + 1, devW - 2, devH - 2)
  box(t.red, x0 + 1, y0 + 1, devW - 4, devH - 5)
  rect(t.red1, x0 + 3, y0 + 1, devW - 8, 1); rect(t.red1, x0 + 1, y0 + 3, 1, devH - 9)

  local cx, cy = x0 + PAD, y0 + PAD
  local gemW, gemH = wide and SCREEN or cardW, wide and cardH or above
  if gemH > 0 then
    box(t.red4, cx - 2, cy - 2, gemW + 4, gemH + 4)
    box(t.slate, cx, cy, gemW, gemH)
    color(t.scan)
    for y = 4, gemH - 5, 4 do love.graphics.rectangle("fill", cx + 2, cy + y, gemW - 4, 1) end
    Gem.draw(cx + gemW / 2, cy + gemH / 2 - (drop ~= "" and 14 or 4), wide and 7 or gemH >= 180 and 6 or 5, self.yaw, fill, t.gem)
    self:text(drop, cx + (gemW - self.font:getWidth(drop)) / 2, cy + gemH - 25, t.white)
    if wide then cx = cx + gemW + 9 else cy = cy + gemH + 9 end
  end
  box(t.red4, cx - 2, cy - 2, cardW + 4, cardH + 4)
  box(t.white, cx, cy, cardW, cardH)
  local left, right, y = cx + 10, cx + 10 + column, cy
  for i, row in ipairs(rows) do
    if i > 1 then rect(t.line, left, y, column, 1) end
    self:text(row.name, left, y + 11, t.ink)
    if row.state == "missing" then self:button(row.id, "Choose", right, y + 14, row.needed, nil, { x = cx, y = y, w = cardW, h = ROW })
    else self:text(row.status, right - self.font:getWidth(row.status), y + 11, row.state == "ready" and t.green or t.soft) end
    self:text(row.wrong or row.hint, left, y + 28, row.wrong and t.wrong or t.soft)
    y = y + ROW
  end
  rect(t.line, left, y, column, 1)
  if play then self:button("play", "Play", right, y + 7, true, column, { x = cx, y = y, w = cardW, h = 44 })
  elseif gemH == 0 then self:text(drop, left + (column - self.font:getWidth(drop)) / 2, y + 16, t.ink)
  else self:text("You need your own games.", left + (column - self.font:getWidth("You need your own games.")) / 2, y + 16, t.soft) end
  if newer then
    local at = wide and top + 2 or y0 + devH + 7
    self:button("newer", "Get version " .. newer, x0 + devW, at, false, nil, { x = x0 + devW - 150, y = at - 8, w = 158, h = 38 })
  end

  if above > 0 then small = s end            -- a standing phone has room for large letters on more lines
  love.graphics.scale(small / s)
  local bottom, long, lines = H / small, 0, {}
  for _, text in ipairs(CREDIT) do
    local _, parts = self.font:getWrap(text, W / small - 24)
    for _, part in ipairs(parts) do lines[#lines + 1] = part; long = math.max(long, self.font:getWidth(part)) end
  end
  if love.system.getOS() == "Android" then bottom = bottom - 26 / small end   -- its home bar covers our picture after the file picker
  rect(t.slate, -X / small, bottom - 17 * #lines - 7, long + 24 + X / small, 17 * #lines + 7 + love.graphics.getHeight() / small)
  for i, line in ipairs(lines) do self:text(line, 12, bottom - 17 - (#lines - i) * 17, t.white) end
  love.graphics.pop()
end

function Screen:at(x, y)
  x, y = (x - (self.x or 0)) / (self.scale or 1), (y - (self.y or 0)) / (self.scale or 1)
  for _, b in ipairs(self.boxes) do
    if x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then return b.id end
  end
end

function Screen:move(step)
  if #self.boxes == 0 then self.focus = nil return end
  local at = step > 0 and 0 or #self.boxes + 1
  for i, b in ipairs(self.boxes) do if b.id == self.focus then at = i end end
  self.focus = self.boxes[(at + step - 1) % #self.boxes + 1].id
end

return Screen
