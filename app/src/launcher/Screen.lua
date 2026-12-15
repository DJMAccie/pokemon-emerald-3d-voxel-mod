-- Emerald 3D: how the launcher looks and which part of it you point at. One screen, three files, one button. GPL-3.0.
local Gem = require("src.launcher.Gem")
local Screen = {}
Screen.__index = Screen

local CREDIT = { "Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC",
  "(https://github.com/bryanthaboi/gen1recomp)" }       -- LICENSE.MD term 1: the text is fixed and always visible

local function rgb(hex)
  local n = tonumber(hex, 16)
  return { math.floor(n / 65536) / 255, math.floor(n / 256) % 256 / 255, n % 256 / 255 }
end
local THEMES = {
  light = { back = rgb("ece7d8"), ink = rgb("1d2b23"), soft = rgb("6b7468"), line = rgb("c9c5b3"), wrong = rgb("a8321f"),
    button = rgb("1d2b23"), label = rgb("ece7d8"), off = rgb("d6d1c0"),
    gem = { dark = rgb("0b4a34"), mid = rgb("1f9a64"), light = rgb("a6ecb9"), ghost = rgb("d8d3c2") } },
  dark = { back = rgb("131a17"), ink = rgb("ece7d8"), soft = rgb("8c968c"), line = rgb("2d3832"), wrong = rgb("ee8a6b"),
    button = rgb("ece7d8"), label = rgb("131a17"), off = rgb("232c27"),
    gem = { dark = rgb("0b4a34"), mid = rgb("1f9a64"), light = rgb("a6ecb9"), ghost = rgb("25302a") } },
}

function Screen.new(theme)
  theme = theme or os.getenv("E3D_THEME")
  local font = love.graphics.newFont("assets/fonts/plainpixel/PlainPixel-Regular.ttf", 15, "mono")   -- 15 = whole pixels
  font:setFilter("nearest", "nearest")
  return setmetatable({ theme = THEMES[theme] or THEMES.light, font = font, yaw = .5, boxes = {}, focus = nil }, Screen)
end

function Screen:update(dt) self.yaw = self.yaw + dt * .45 end

local function color(c) love.graphics.setColor(c[1], c[2], c[3]) end

-- y = the top of the capitals, which are 11 pixels high.
function Screen:text(text, x, y, c, scale)
  scale = scale or 1
  color(c)
  love.graphics.print(text, math.floor(x), math.floor(y) - 8 * scale, 0, scale)
end

-- A button: dark when it is the next thing to do, else only a line. It is remembered so a click can find it.
function Screen:button(id, label, right, y, strong, w)
  local t, text, h = self.theme, self.font:getWidth(label), w and 29 or 21
  w = w or text + 16
  local x = right - w
  self.boxes[#self.boxes + 1] = { id = id, x = x, y = y, w = w, h = h }
  if strong then color(t.button); love.graphics.rectangle("fill", x, y, w, h)
  else color(self.focus == id and t.ink or t.line); love.graphics.rectangle("line", x + .5, y + .5, w - 1, h - 1) end
  self:text(label, x + (w - text) / 2, y + (h - 11) / 2, strong and t.label or t.ink)
  if strong and self.focus == id then color(t.button); love.graphics.rectangle("line", x - 2.5, y - 2.5, w + 5, h + 5) end
end

-- rows: { id, name, hint, state = "missing"|"busy"|"ready"|"later", status, wrong }; play: may the game start?; complete: no more ROMs to ask for.
function Screen:draw(rows, fill, play, complete)
  local W, H = love.graphics.getDimensions()
  local s = math.max(1, math.floor(math.min(W / 480, H / 340)))
  local w, h, t = W / s, H / s, self.theme
  self.scale, self.boxes = s, {}
  love.graphics.clear(t.back)
  love.graphics.push("all")
  love.graphics.setFont(self.font)
  love.graphics.setLineStyle("rough")
  love.graphics.setLineWidth(1)
  love.graphics.scale(s)
  local column = math.min(300, w - 40)
  local wide = w >= column + 200
  local left = wide and math.floor(w - column - math.max(28, (w - column - 170) / 3)) or math.floor((w - column) / 2)
  local right, top = left + column, math.max(14, math.floor((h - 262) / 2))
  if wide then Gem.draw(left / 2 + 6, h / 2 - 12, 8, self.yaw, fill, t.gem) end
  local drop = complete and "" or "Drop your ROMs here"
  if wide then self:text(drop, left / 2 + 6 - self.font:getWidth(drop) / 2, h / 2 + 76, play and t.soft or t.ink) end
  self:text("Emerald 3D", left, top, t.ink, 2)
  local y = top + 38
  for _, row in ipairs(rows) do
    color(t.line); love.graphics.rectangle("fill", left, y, column, 1)
    self:text(row.name, left, y + 11, row.state == "later" and t.soft or t.ink)
    if row.state == "missing" then self:button(row.id, "Choose", right, y + 15, row.needed)
    else self:text(row.status, right - self.font:getWidth(row.status), y + 11, row.state == "ready" and t.ink or t.soft) end
    self:text(row.wrong or row.hint, left, y + 29, row.wrong and t.wrong or t.soft)
    y = y + 52
  end
  color(t.line); love.graphics.rectangle("fill", left, y, column, 1)
  if play then self:button("play", "Play", right, y + 14, true, column)
  elseif not wide then self:text(drop, left, y + 16, t.ink) end
  local small = math.max(1, s - 1)
  love.graphics.scale(small / s)
  for i, line in ipairs(CREDIT) do self:text(line, 16, H / small - 24 - (#CREDIT - i) * 17, t.soft) end
  love.graphics.pop()
end

function Screen:at(x, y)
  x, y = x / (self.scale or 1), y / (self.scale or 1)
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
