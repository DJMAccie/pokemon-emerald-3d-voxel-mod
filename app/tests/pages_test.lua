-- From the project root, luajit app/tests/pages_test.lua. Every page of the launcher at many sizes: everything is in the window, nothing overlaps,
-- keys, controller, mouse and finger reach everything, and what a key does. The font is a stand-in as wide as the real one.
local T = dofile("app/tests/launcher_stand_in.lua")
T.files = {}
local SIZES = { { 1024, 768 }, { 480, 340 }, { 640, 480 }, { 1280, 720 }, { 1920, 1080 }, { 390, 844, true, 3 }, { 844, 390, true, 3 }, { 350, 300, true }, { 568, 320, true, 2 }, { 360, 640, true, 2.75 }, { 640, 360, true, 2.75 }, { 1024, 1366, true, 2 } }

local function apart(a, b) return a[1] + a[3] <= b[1] + .01 or b[1] + b[3] <= a[1] + .01 or a[2] + a[4] <= b[2] + .01 or b[2] + b[4] <= a[2] + .01 end
local function inside(a, b) return a[1] >= b[1] - .01 and a[2] >= b[2] - .01 and a[1] + a[3] <= b[1] + b[3] + .01 and a[2] + a[4] <= b[2] + b[4] + .01 end
local function check(S, what)
  local window, all, touch = { 0, 0, S.w, S.h }, {}, {}
  local credit = {}
  for i, line in ipairs(S.credit) do credit[i] = line.text end
  assert(table.concat(credit, " ") == "Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC (https://github.com/bryanthaboi/gen1recomp)", what)
  local k = S.small / S.scale
  local low = { S.credit[1].x * k, S.credit[1].y * k, 1, (S.credit[#S.credit].y + 14 - S.credit[1].y) * k }
  assert(inside(low, window) and inside(S.device, window) and S.device[2] + S.device[4] <= low[2], what .. ": the credit")
  assert(inside(S.card, S.device) and (not S.gem or inside(S.gem, S.device) and apart(S.gem, S.card)) and (not S.name or S.name[2] >= 0), what)
  if S.gem then
    local x, y, size = unpack(S.stone)
    assert(size >= 4 and inside({ x - 9 * size, y - 9.2 * size, 18 * size, 16 * size }, S.gem), what .. ": the gem in its screen")
    assert(not S.page.drop or y + 6.7 * size <= S.gem[2] + S.gem[4] - 25, what .. ": the gem over its text")
  end
  if S.input then all[1] = S.input end
  for _, b in ipairs(S.boxes) do
    all[#all + 1] = { b.x, b.y, b.w, b.h, b.id }; touch[#touch + 1] = { b.hx, b.hy, b.hw, b.hh, b.id }
    assert(b.w >= #b.label:gsub("[\128-\191]", "") * 6 + 6 and b.h >= 15, what .. ": the text of " .. b.id)
    assert(inside({ b.x, b.y, b.w, b.h }, b.id == "newer" and window or S.card), what .. ": " .. b.id)
    assert(inside({ b.x, b.y, b.w, b.h }, { b.hx, b.hy, b.hw, b.hh }) and S:at(S.x + (b.x + b.w / 2) * S.scale, S.y + (b.y + b.h / 2) * S.scale) == b.id, what .. ": a touch on " .. b.id)
  end
  for _, word in ipairs(S.words) do
    local r = { word.x, word.y, #word.text * 6 * word.scale, 13 * word.scale, word.text }
    assert(inside(r, S.card), what .. ": out of the card: " .. word.text)
    if not (S.input and inside(r, S.input)) then all[#all + 1] = r end
  end
  for _, list in ipairs({ all, touch }) do
    for i = 1, #list do for j = i + 1, #list do assert(apart(list[i], list[j]), ("%s: %s over %s"):format(what, list[i][5] or "input", list[j][5])) end end
    if #list == #touch then for _, b in ipairs(list) do assert(inside(b, window), what .. ": the touch of " .. b[5]) end end
  end
end

-- Walk with the arrows and collect every key and every row that comes into view.
local function walk(S, page, what)
  local keys, rows, seen, want = {}, {}, {}, 0
  local function look()
    for _, b in ipairs(S.boxes) do if b.id == S.focus then seen[b.id] = true; check(S, what) return end end
    assert(S.at_row and not S.focus and S.at_row >= S.first and S.at_row <= S.last, what .. ": the focus is out of view: " .. tostring(S.focus)); check(S, what)
  end
  for _, b in ipairs(S.boxes) do if not b.row then keys[b.id] = true end end
  for _, row in ipairs(page.rows or {}) do for _, k in ipairs(row.keys or {}) do keys[k.id] = true end end
  S.focus = nil
  for _ = 1, page.rows and #page.rows * 2 + 6 or 0 do
    S:move(0, 1); look()
    for i = S.first, S.last do rows[i] = true end
    local back = S.focus
    if back then
      for _ = 1, 4 do S:move(-1, 0); look() end
      for _ = 1, 4 do S:move(1, 0); look() end
      S.focus = back
    end
  end
  for i in ipairs(page.rows or {}) do assert(rows[i], what .. ": row " .. i .. " never comes into view") end
  if page.rows then for _ = 1, #page.rows * 2 + 6 do S:move(0, -1); look() end return keys, seen end
  -- the page with keys: from every key in every direction
  S:move(0, 1); look()
  local list = { S.focus }
  for _, id in ipairs(list) do
    for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
      S.focus = id; S:move(d[1], d[2])
      if not seen[S.focus] then look(); list[#list + 1] = S.focus end
    end
  end
  return keys, seen
end

local LONG = "Your internet provider shares your address with others, so friends cannot reach it. Use a phone hotspot."
local me = { id = "a", name = "WWWWWWWWWWWWWWWW", version = "emerald", me = true }
local function players(n) local list = { me }; for i = 2, n do list[i] = { id = "p" .. i, name = "TRAINER#" .. i, version = "leafgreen" } end return list end
local function hosts(n) local list = {}; for i = 1, n do list[i] = { id = "h" .. i, name = "HOST#" .. i, game = "gold", players = i, ok = i % 2 == 1, why = "Has another version of this app." } end return list end
local STATES = {
  { "off", {} }, { "looking", { text = "Looking for trainers nearby..." } }, { "connecting", { text = "Joining LEAF..." } }, { "error", { error = LONG } },
  { "online", { text = "You are online.", hosting = true, players = players(1) } },
  { "online", { text = "You are online.", hosting = true, players = players(3), hosts = hosts(3), door = "open", code = "ABCD-EFGH-JKMN" } },
  { "online", { text = "You play with WWWWWWWWWWWWWWWW and everybody who is near him.", hostName = "WWWWWWWWWWWWWWWW", players = players(32), hosts = hosts(32) } },
  { "online", { text = "You are online.", hosting = true, players = players(2), door = "failed", doorText = LONG } }, { "online", { text = "You are online.", hosting = true, players = players(2), door = "opening" } },
}

local count = 0
for _, size in ipairs(SIZES) do
  T.W, T.H, T.dots = size[1], size[2], size[4]
  T.files, T.models, T.name = {}, nil, nil
  local I = T.start(size[3])
  local S, Pages = I.screen, require("src.launcher.Pages")
  local function try(page, what)
    I.page, S.first = page, 1
    what = ("%dx%d %s %s"):format(size[1], size[2], page, what)
    T.look(); check(S, what); assert(page ~= "home" or S.last == 3, what .. ": the three rows are always in view")
    local keys, seen = walk(S, S.page, what)
    for id in pairs(keys) do assert(seen[id], what .. ": the focus never gets to " .. id) end
    count = count + 1
  end
  local function have(...) I.have = {}; for _, version in ipairs({ ... }) do I.have[version] = true end; I.ready = I.have.emerald end
  try("home", "empty"); assert(#S.boxes >= 3 and not I.ready)
  try("games", "empty"); try("online", "without a game")
  I.wrong = { emerald = "This is not the USA/Europe version.", stadium = "This is not Stadium 2 (USA or Europe).", colosseum = "Copying failed. Is there room for it?" }; try("home", "wrong")
  I.wrong = { rom = "This is another game.", red = "This is not the original USA version.", sapphire = "Unpacking failed. Try again." }; try("games", "wrong")
  I.wrong = {}; have("emerald", "leafgreen"); I.chosen, I.newer, I.stadium, I.hoenn = "leafgreen", "10.10.10", true, 135; try("home", "ready"); try("games", "ready"); I.newer = nil
  I.lefts.leafgreen, I.olds.leafgreen, I.olds.emerald = { at = 1735380000 }, true, true; try("home", "left"); assert(S.page.rows[1].id == "left"); try("games", "saves")
  I.wrong = { left = "A trade is still open. Press Play." }; try("home", "left wrong"); I.wrong, I.lefts.leafgreen = {}, nil
  I.saves = { version = "leafgreen", list = { { at = os.time(), name = "WWWWWWW", now = true } } }; try("saves", "one"); I.saves.done = true
  for n = 1, 5 do I.saves.list[n + 1] = { at = 1735380000 - n * 86400, name = "TRAINER", other = n == 2 } end; try("saves", "six"); I.wrong.saves = "There is no room on this device."; try("saves", "full"); I.wrong = {}
  I.jobs.game, I.progress, I.queue, I.models, I.stadium = { version = "red" }, 1, { { version = "gold" } }, .5, false
  T.state = { phase = "online", players = players(32), hosts = {} }; try("home", "busy"); try("games", "busy")
  I.starts = "emerald"; try("home", "one moment"); try("games", "one moment"); I.starts, I.jobs, I.queue = nil, {}, {}
  for _, version in ipairs({ "emerald", "red", "gold" }) do
    have(version); I.chosen = version
    for i, state in ipairs(STATES) do
      local s = { phase = state[1], players = {}, hosts = {}, door = "closed" }
      for k, v in pairs(state[2]) do s[k] = v end
      T.state = s; try("online", version .. " " .. state[1] .. " " .. i)
    end
  end
  for _, f in ipairs({ { kind = "name", text = "WWWWWWWWWWWWWWWW" }, { kind = "code", text = "ABC" }, { kind = "code", text = "", wrong = "This code is not right. Check each letter and number." }, { kind = "code", text = "", wrong = LONG:sub(1, 90) } }) do
    I.field = f; try("field", f.kind); I.field = nil
  end
end

-- KEYS. From the first page to the games, down the list and back, with the keyboard
T.W, T.H, T.dots, T.files = 480, 340, nil, { ["emerald/rom-cache.complete"] = "yes" }
local I = T.start()
local S = I.screen
assert(I.ready); T.key("return"); assert(T.booted == "emerald"); T.booted = nil
T.key("up"); assert(S.focus == "play"); T.key("left"); T.key("left"); assert(S.focus == "games"); T.key("return"); assert(I.page == "games" and not S.focus)
for _ = 1, 12 do T.key("down") end; assert(S.focus == "sapphire" and S.last == 12); T.key("down"); assert(S.focus == "back"); T.key("down"); assert(S.focus == "rom" and S.first == 1)
T.key("pagedown"); assert(S.first == 5); T.key("pageup"); assert(S.first == 1); I:wheelmoved(0, -1); T.look(); assert(S.first == 2); I:wheelmoved(0, .4); I:wheelmoved(0, .7); assert(S.first == 1)
T.key("escape"); assert(I.page == "home"); T.key("escape"); assert(I.page == "home")
-- a key that is held: a step goes on, Enter counts once
T.press("games"); T.down.down = true; I:keypressed("down"); T.look(); assert(S.focus == "rom"); T.update(60); assert(S.focus ~= "rom" and S.first > 1); T.down.down = nil; T.update(); local at = S.focus; T.update(60); assert(S.focus == at)
T.press("back"); T.down["return"] = true; I:ignoreReturningPointer(); I:keypressed("return"); T.update(20); I:keypressed("return"); assert(not T.booted); T.down["return"] = nil; T.update(); T.key("return"); assert(T.booted)
-- a controller, with its cross and its stick
local pad = { on = {}, axis = 0 }
function pad:isGamepadDown(b) return self.on[b] end
function pad:getGamepadAxis() return self.axis end
I = T.start(); S = I.screen; I:gamepadpressed(pad, "dpup"); T.update(); assert(S.focus == "play"); I:gamepadpressed(pad, "dpleft"); T.update(); assert(S.focus == "online")
I:gamepadpressed(pad, "a"); T.look(); assert(I.page == "online" and T.log[#T.log] == "go"); I:gamepadpressed(pad, "b"); T.look(); assert(I.page == "home")
T.press("games"); pad.axis = .9; I:gamepadaxis(pad, "lefty", .9); I:gamepadaxis(pad, "lefty", .95); T.look(); assert(S.focus == "rom"); T.update(16); assert(S.focus ~= "rom"); pad.axis = 0; I:gamepadaxis(pad, "lefty", 0); T.update(); at = S.focus; T.update(30); assert(S.focus == at)
I:gamepadaxis(pad, "triggerleft", 1); assert(S.focus == at); I:gamepadpressed(pad, "guide"); T.press("back"); I:gamepadpressed(pad, "start"); assert(T.booted == "emerald")

-- THE ONLINE PAGE
T.state = { phase = "off", players = {}, hosts = {} }; I = T.start(); S = I.screen
T.press("online"); assert(I.page == "online" and T.log[2] == "game emerald" and T.log[3] == "go")
T.state = { phase = "online", hosting = true, hostName = "ME", text = "ok \195\169\n", players = { me, { id = "x", name = "\255<script>\0 and a very long name", version = {} } }, hosts = { { id = "h7", name = 5, game = "nothing", players = "many", ok = true } }, door = "closed" }
T.look(); assert(S.page.rows[1].name == "ok " and S.page.rows[3].name == "<script> and a" and S.page.rows[3].hint == "Pokemon")       -- what the others send is never trusted
T.press("join:h7"); assert(T.log[#T.log] == "join h7" and not S.page.rows[1].wrong); T.nearby.join = function() return nil, "This trainer is not here any more." end; T.press("join:h7"); assert(S.page.rows[1].wrong == "This trainer is not here any more."); T.press("door"); assert(T.log[#T.log] == "door"); T.press("back"); T.press("online"); assert(T.log[#T.log] == "game emerald")      -- already online
T.state.door, T.state.code = "open", "ABCD-EFGH-JKMN"; T.look(); T.press("copy"); assert(T.clip == "ABCD-EFGH-JKMN" and I.didCopy); T.press("shut"); assert(T.log[#T.log] == "shut")
T.kept = true; T.press("stop"); assert(T.log[#T.log] == "stop" and T.kept == false); T.press("go"); assert(T.log[#T.log] == "go"); T.press("play"); assert(T.booted == "emerald")
-- online stays on: the next start of the app goes online at once, but not without a game
T.kept = true; I = T.start(); assert(T.log[2] == "game emerald" and T.log[3] == "go" and I.page == "home")
local all = T.files; T.files = {}; I = T.start(); assert(not T.log[2], "no game yet"); T.files, T.kept = all, nil; I = T.start(); assert(not T.log[2]); S = I.screen; T.state.phase = "online"; T.press("online")
-- a code: from the keyboard, with the drawn keys, from the clipboard; a typing error gives a text
T.press("code"); assert(I.page == "field"); I:textinput(" "); assert(I.field.text == ""); T.update(); I:textinput("a"); I:textinput("bc-"); T.press("key:D"); T.key("space"); T.key("backspace"); assert(I.field.text == "ABC")
T.key("return"); assert(I.field.wrong == "A code has 12 letters and numbers."); T.clip = "My code is abcd-efgh-jkmx, come!"; T.press("paste"); assert(I.field.text == "ABCDEFGHJKMX" and not I.field.wrong)
assert(S.page.field.show == "ABCD-EFGH-JKMX"); T.press("ok"); assert(I.page == "field" and I.field.wrong:match("^This code")); T.press("del"); T.press("key:N"); T.press("key:N"); assert(I.field.text == "ABCDEFGHJKMN"); T.key("return")
assert(I.page == "online" and T.log[#T.log] == "code ABCDEFGHJKMN")
-- a name: what others cannot show is left out, at most 16 signs
T.press("name"); assert(I.field.text == "RED#042"); T.update(); I:gamepadpressed(pad, "b"); assert(I.field.text == "RED#04"); for _ = 1, 6 do T.press("del") end; T.press("ok"); assert(I.field.wrong)
I:textinput("<b>\"Ash\"&\195\169 K. the very first"); assert(I.field.text == "bAsh K. the very"); T.press("ok"); assert(T.name == "bAsh K. the very" and I.page == "online")
T.press("name"); T.key("escape"); assert(I.page == "online" and T.name == "bAsh K. the very")

-- A MOUSE presses at once and shows where it is
local function middle(id) for _, b in ipairs(S.boxes) do if b.id == id then return S.x + (b.x + b.w / 2) * S.scale, S.y + (b.y + b.h / 2) * S.scale end end end
T.press("back"); I:mousemoved(middle("games")); assert(S.focus == "games"); I:mousemoved(1, 1); assert(not S.focus)
local x, y = middle("games"); I:mousepressed(x, y, 2); assert(I.page == "home"); I:mousepressed(x, y, 1); T.look(); assert(I.page == "games"); I:mousereleased(x, y, 1); assert(I.page == "games")
-- A FINGER presses when it leaves, and pulls the list
T.W, T.H, T.dots, T.picked = 844, 390, 3, nil; I = T.start(true); S = I.screen; T.press("games")
x, y = middle("red"); I:mousepressed(x, y, 1, true); assert(S.focus == "red" and not T.picked); I:mousemoved(x + 2, y - 3); T.look(); I:mousereleased(x + 2, y - 3, 1); assert(T.picked and I.picked == "red"); T.update(10); assert(not S.focus)
T.picked = nil; I:mousepressed(x, y, 1, true); I:mousemoved(x, y - 100); T.look(); assert(S.first == 3 and not S.focus); I:mousemoved(x, y - 1000); T.look(); assert(S.last == 12); I:mousereleased(x, y - 1000, 1); assert(not T.picked)
I:mousereleased(x, y, 1)
-- what a finger was doing on the page before does not count here
T.press("back"); x, y = middle("play"); assert(x); I:mousereleased(x, y, 1); assert(not T.booted)
print(count .. " pages; pages tests passed")
