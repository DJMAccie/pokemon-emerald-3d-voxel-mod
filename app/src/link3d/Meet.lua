-- Emerald 3D: meeting a friend in the world. Press A next to him to trade or battle, he gets the question and says yes or no, and both walk into the link
-- room of the engine with the secret number of the relay (src/relay/Here.lua). And the short text when a friend comes or goes. GPL-3.0.
local Field3 = require("src.link3d.Field3")
local Nearby = require("src.nearby.Nearby")
local Strings = require("src.core.Strings")
local Meet = {}
local ROWS = { { "TRADE", Field3.TRADE, "trade" }, { "BATTLE", Field3.SINGLE, "battle" }, { "BYE" } }
local ASKS = { trade = "%s:\nWould you like to trade?", battle = "%s:\nWould you like to battle?" }
local WHY = { no = "%s says: not now.", busy = "%s is busy now.", cant = "%s can't come to a link room now.", late = "%s didn't answer.", gone = "%s isn't here any more." }
local LATER, QUIET, SHOW, SLIDE = 1800, 3600, 120, 12           -- 1/60 s: no question again after a no, the same short text again, how long it stays, how fast it comes

local now = 0                                                   -- Friends.now
local question, wanted                                          -- what a friend asks us and what we ask him: { id, name, what, at, pin, why, off }
local refused, told, texts = {}, {}, {}                         -- when: a no to this name, this short text; the texts that wait
local text, since, width                                        -- the short text on the screen

local function game() return package.loaded["src.core.game3.runtime"]._game end
local function session() return package.loaded["src.core.game3.runtime"].getSession() end

-- The player walks around and nothing else goes on.
local function free()
  local Hud = require("src.ui.game3.hud")
  return not Field3.busy and not Hud.busy() and Hud.startButtonAllowed()
end

local function remember(list, key)                              -- names come from others: a short list
  local n = 0
  for _ in pairs(list) do n = n + 1 end
  if n > 40 then for k in pairs(list) do list[k] = nil end end
  list[key] = now
end

-- ------------------------------------------------------------------ the short texts

local function tell(line)
  if told[line] and now - told[line] < QUIET or #texts > 3 then return end
  remember(told, line)
  texts[#texts + 1] = { line = line, till = now + 480 }
end
function Meet.came(name) tell(Strings("%s is here!", name)) end
function Meet.left(name) tell(Strings("%s left.", name)) end

local function tickText(ok)
  if text and (not ok or now - since > SHOW + 2 * SLIDE) then text = nil end
  if text or not texts[1] then return end
  if now > texts[1].till then table.remove(texts, 1) return end
  if ok and not require("src.ui.game3.map_name_popup").isActive() then
    text, since, width = table.remove(texts, 1).line, now, nil
  end
end

function Meet.draw()                                            -- in the pass of the menus, see app/assemble.sh
  if not text then return end
  local Font, Window = require("src.ui.game3.frlg_font"), require("src.ui.game3.window")
  width = width or math.min(26, math.ceil((Font.measure(text) + 4) / 8))
  local age = now - since
  local up = math.floor(32 * math.min(1, math.max(0, 1 - age / SLIDE, (age - SHOW - SLIDE) / SLIDE)))
  Window.stdFrame(Window.template(29 - width, 1 - up / 8, width, 2))
  Window.printPx(text, (29 - width) * 8 + 2, 9 - up)
end

-- ------------------------------------------------------------------ the question

-- Both said yes. True = we are in the room.
local function go(s, q)
  local function stop() return q.off end
  if Field3.save(s) and not q.off and Field3.connect() and Field3.desk(q.what == "trade" and Field3.TRADE or Field3.SINGLE, q.pin, stop) then return true end
  Nearby.say({ type = "e3d_off" })
  if q.off then Field3.say(Strings(WHY.gone, q.name)) end
end

-- why this player can't go to a link room now, or nil
local function bad(s, what) return Field3.refuse(s) or Field3.checkParty(s, what == "trade" and Field3.TRADE or Field3.SINGLE) end

local function answer(s)
  local q = question
  local function stop() return q.off end
  q.open = true
  local pick = Field3.ask(Strings(ASKS[q.what], q.name), { Strings("YES"), Strings("NO") }, stop)
  local no = pick == 1 and bad(s, q.what)
  if q.off then
    question = nil
    return Field3.say(Strings(WHY.gone, q.name))
  end
  if pick ~= 1 or no then
    question = nil
    if not no then remember(refused, q.name); refused[1] = now end
    Nearby.say({ type = "e3d_answer", to = q.id, why = no and "cant" or "no" })
    return no and Field3.say(no)
  end
  Nearby.say({ type = "e3d_answer", to = q.id, yes = true })
  Field3.wait(function() return q.pin or q.off or q.why end, 600)      -- the relay gives the number
  if q.pin then go(s, q) else Field3.say(Strings(WHY.gone, q.name)) end
  question = nil
end

local function meet(s, f)
  local rows = {}
  for i, row in ipairs(ROWS) do rows[i] = Strings(row[1]) end
  local function asks() return question and question.id == f.id end      -- he was faster: then his question comes first
  local row = ROWS[Field3.ask(Strings("%s:\nWhat would you like to do?", f.name), rows, asks) or 3]
  if asks() then return answer(s) end
  if not row[3] then return end
  local no = bad(s, row[3])
  if no then return Field3.say(no) end
  local q, M, start = { id = f.id, name = f.name, what = row[3] }, require("src.ui.game3.message"), now
  wanted = q
  if not Nearby.say({ type = "e3d_ask", to = q.id, what = q.what }) then q.why = "gone" end
  M.show(Strings("Waiting for %s.\nB BUTTON: CANCEL", q.name), { stay = true })
  coroutine.yield()
  Field3.wait(function() return q.pin or q.why or q.off or now - start > 1500 or require("src.core.game3.link").inputPressed("b") end)
  M.close()
  if q.pin then go(s, q)
  elseif q.why == "asks" and asks() then
    wanted = nil
    return answer(s)
  elseif q.why or q.off then Field3.say(Strings(WHY[q.why] or WHY.gone, q.name))
  else
    Nearby.say({ type = "e3d_off" })
    if now - start > 1500 then Field3.say(Strings(WHY.late, q.name)) end
  end
  wanted = nil
end

-- A was pressed and the game itself had nothing to do with it.
function Meet.press(friends)
  local P = package.loaded["src.core.game3.player"]
  if P.moving or not free() then return end
  local dx, dy = P.facing == "left" and -1 or P.facing == "right" and 1 or 0, P.facing == "up" and -1 or P.facing == "down" and 1 or 0
  local f = friends.at(P.cellX + dx, P.cellY + dy) or friends.at(P.cellX, P.cellY)
  if not f or not f.id then return end
  Field3.open(game(), session(), function(s)
    local ok, err = pcall(meet, s, f)
    wanted, question = nil, nil
    if not ok then error(err, 0) end
  end)
end

function Meet.tick(friends)
  now = friends.now
  if not Field3.busy then                                       -- another save was loaded in the middle of it
    wanted = nil
    if question and question.open then question = nil end
  end
  local q = question
  if not q and not text and not texts[1] then return end
  local ok = free()
  if q and not q.open and not (wanted and wanted.id == q.id) then
    local P = package.loaded["src.core.game3.player"]
    if q.off then question = nil
    elseif refused[q.name] and now - refused[q.name] < LATER or refused[1] and now - refused[1] < LATER then      -- also with another name
      question = nil
      Nearby.say({ type = "e3d_answer", to = q.id, why = "no" })
    elseif ok and not P.moving then
      text, q.open = nil, true
      Field3.open(game(), session(), function(s)
        local fine, err = pcall(answer, s)
        question = nil
        if not fine then error(err, 0) end
      end)
    elseif now - q.at > (ok and 600 or 120) then                -- he walks on, or he is in a battle or a menu
      question = nil
      Nearby.say({ type = "e3d_answer", to = q.id, why = "busy" })
    elseif ok and not q.told then
      q.told = true
      tell(Strings("%s has a question.", q.name))
    end
  end
  tickText(ok)
end

-- ------------------------------------------------------------------ what the relay says

-- Another host, or back at this one: it knows nothing of an open question. Who has a number already goes on at the new host.
function Meet.lost()
  if wanted and not wanted.pin then wanted.why = wanted.why or "late" end
  if question and not question.pin then question.off = true end
end

function Meet.listen(friends)
  local on = Nearby.on
  local function of(msg) return wanted and wanted.id == msg.id and wanted or question and question.id == msg.id and question or nil end

  function on.e3d_ask(msg)
    local name
    for _, f in ipairs(friends.list) do if f.id == msg.id then name = f.name end end
    if not name or not ASKS[msg.what] or type(msg.id) ~= "string" or question and question.open then return end
    question = { id = msg.id, name = name, what = msg.what, at = now }
  end
  function on.e3d_answer(msg)
    local q = of(msg)
    if not q or q.pin then return end
    if type(msg.pin) == "string" and msg.pin:match("^%d%d%d%d$") and msg.what == q.what then q.pin = msg.pin
    elseif msg.pin == nil then q.why = type(msg.why) == "string" and msg.why or "no" end
  end
  function on.e3d_off(msg)
    local q = of(msg)
    if q then q.off = true end
  end
end

return Meet
