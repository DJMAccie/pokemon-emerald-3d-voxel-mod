-- Emerald 3D: what is on the pages of the launcher. Each function makes the table that Screen.lua draws, from the state of
-- the launcher `I` (src/import/RomImporter.lua) and, for the online page, of src/nearby/Nearby.lua. GPL-3.0.
local Keep = require("src.launcher.Keep")
local Phone = require("src.launcher.Phone")
local Pages = {}
local MB = 1024 * 1024
local PICK = Phone.on and "Tap to choose a ROM" or "Drop your ROMs here"

-- Text that came over the network: only signs that our font can draw, and not too many.
local function clean(text, most) return (tostring(text or ""):sub(1, most or 200):gsub("[^\32-\126]", "")) end

-- A row that waits for a ROM: a key, or how far the copy or the unpacking is.
local function file(I, row, busy, ready)
  row.wrong = I.wrong[row.id]
  if busy then row.status, row.hint, row.wrong = busy[1], busy[2]
  elseif I.copied and I.picked == row.id then row.status, row.hint, row.wrong = ("%d MB"):format(I.copied / MB), "Copying the file."
  elseif ready and not row.wrong then row.status, row.good, row.hint = "Ready", true, ready
  else row.keys = { { id = row.id, label = "Choose", strong = row.needed } } end
  return row
end

-- How far Emerald is: nil when nothing goes on.
local function unpacking(I)
  local job = I.jobs.game
  return job and { ("Unpacking %d%%"):format(I.progress * 100), job.again and "Getting ready for this version." or "This is needed only once." }
end

local function gem(I, page)
  page.fill = I.jobs.game and I.progress or I.ready and 1 or 0
  return page
end

function Pages.home(I)
  local models, busy = I.models, unpacking(I)
  local page = { home = true, newer = I.newer, drop = PICK, foot = {}, rows = {
    file(I, { id = "emerald", name = "Pokemon Emerald", needed = not I.ready and not busy, hint = Phone.on and "USA/Europe version. You need this one." or "USA/Europe version. Drop it here." },
      busy, I.ready and "Ready to play in 3D."),
    file(I, { id = "stadium", name = "Pokemon Stadium 2", hint = "Optional: 3D models (Kanto, Johto)." },
      I.jobs.stadium and { "Checking", "One moment." }, I.stadium and "3D models for Kanto and Johto."),
    file(I, { id = "colosseum", name = "Pokemon Colosseum", hint = "Optional: 3D models (Hoenn)." },
      models and { ("%d%%"):format(models * 100), "You can play while this goes on." }, I.hoenn > 0 and "3D models for Hoenn."),
  } }
  if I.ready and I.stadium and (models or I.hoenn > 0) then page.drop = nil end      -- no more ROMs to ask for
  local left = I.ready and not I.wrong.emerald and not busy and I:left()
  if left then                                  -- in the place of "Emerald is ready": three rows fit on every screen
    page.rows[1] = { id = "left", name = "Go on where you stopped", hint = "Not saved: " .. Keep.when(left.at) .. ".", wrong = I.wrong.left, keys = { { id = "left", label = "Go on", strong = true } } }
  end
  local state = I.nearby.state()
  local people = state.phase == "online" and #(state.players or {}) or 0
  if I:saved() then page.foot[1] = { id = "saves", label = "Saves" } end
  table.insert(page.foot, { id = "online", label = people > 0 and ("Online (%d)"):format(people) or "Online" })
  if I.ready then table.insert(page.foot, { id = "play", label = I.starts and "One moment" or "Play Emerald", strong = true }) end
  return gem(I, page)
end

-- The save and the copies of earlier days (src/launcher/Keep.lua).
function Pages.saves(I)
  local rows = {}
  for i, c in ipairs(I.saves.list) do
    local row = { id = "save:" .. i, name = clean(c.name, 16), hint = "Saved " .. Keep.when(c.at) .. (c.other and ". Another adventure." or ".") }
    if c.now then row.status, row.good = "Now", true else row.keys = { { id = "save:" .. i, label = "Go back" } } end
    rows[#rows + 1] = row
  end
  table.insert(rows, 1, { id = "about", name = "Your saves", wrong = I.wrong.saves, hint = I.saves.done and "Done. The save you had is in this list too." or "The last save of a day is kept, 5 in all." })
  return gem(I, { rows = rows, foot = { { id = "back", label = "Back" }, { id = "play", label = I.starts and "One moment" or "Play Emerald", strong = true } } })
end

-- The first row: how it goes, and what to do next.
local function status(s, others, note)
  if s.phase == "off" then return { id = "status", name = "You are offline.", hint = "Nobody can see you now.", keys = { { id = "go", label = "Go online", strong = true } } } end
  if s.phase == "error" then return { id = "status", name = "That did not work.", wrong = clean(s.error or s.text), keys = { { id = "go", label = "Try again", strong = true } } } end
  local row = { id = "status", name = clean(s.text), wrong = note }
  if s.phase == "looking" then row.hint = "Use the same Wi-Fi or hotspot as your friend."
  elseif s.phase == "connecting" then row.hint = "One moment."
  elseif others == 0 then row.hint = "Let your friend open this page too."
  else row.hint = "Press Play. On the same map you see each other walk." end
  return row
end

function Pages.online(I)
  local s = I.nearby.state()
  if not I.ready then
    return gem(I, { rows = { { id = "first", name = "First add Emerald", hint = "You need your own game to trade and battle.", keys = { { id = "emerald", label = "Choose", strong = true } } } },
      foot = { { id = "back", label = "Back" } } })
  end
  local players, on = s.players or {}, s.phase ~= "off" and s.phase ~= "error"
  local others = 0
  for _, p in ipairs(players) do if not p.me then others = others + 1 end end
  local rows = { status(s, others, I.note) }
  local function add(row) rows[#rows + 1] = row end

  add({ id = "name", name = clean(I.nearby.name(), 16), keys = { { id = "name", label = "Change" } },
    hint = s.hosting and Phone.on and others > 0 and "This is you. Keep this app open: the others need it." or "This is you." })
  for _, p in ipairs(players) do if not p.me then add({ name = clean(p.name, 16), status = "Here", good = true }) end end
  for _, h in ipairs(s.hosts or {}) do
    local n = tonumber(h.players) or 0
    add({ id = "join:" .. tostring(h.id), name = clean(h.name, 16), hint = n > 1 and ("%d players"):format(n) or nil, wrong = not h.ok and clean(h.why or "This app cannot join.") or nil,
      keys = h.ok and { { id = "join:" .. tostring(h.id), label = "Join" } } or nil })
  end
  add({ name = "Trade and battle", hint = "In the game: START, then ONLINE. Or upstairs in a Pokemon Center. You need 2 Pokemon." })

  add({ id = "code", name = "A friend far away", hint = "Type the code of your friend.", keys = { { id = "code", label = "Enter code" } } })
  if s.code and s.door == "open" then
    add({ id = "door", name = clean(s.code, 14), big = true, hint = "Tell this code to your friend.", keys = { { id = "copy", label = I.didCopy and "Copied" or "Copy", strong = true }, { id = "shut", label = "Close" } } })
  elseif s.door == "opening" then add({ id = "door", name = "Your own code", hint = "Asking your router. One moment.", status = "Wait" })
  elseif s.hosting or s.hostName and s.phase == "online" then
    local failed = s.door == "failed"
    add({ id = "door", name = "Your own code", hint = "Then a friend far away can join you.", wrong = failed and clean(s.doorText or "That did not work.") or nil, keys = { { id = "door", label = failed and "Try again" or "Get a code" } } })
  end

  if on then add({ id = "stop", name = "Stop playing online", hint = "Online stays on, also the next time, until you choose this.", keys = { { id = "stop", label = "Go offline" } } }) end
  local ready = s.phase == "online"
  return gem(I, { rows = rows, foot = { { id = "back", label = "Back" }, { id = "play", label = I.starts and "One moment" or "Play Emerald", strong = ready and others > 0 } } })
end

-- The page to type a name or a code. A code shows how many signs are still missing.
function Pages.field(I)
  local f = I.field
  local show, foot = f.text .. "_", { { id = "back", label = "Back" }, { id = "ok", label = "OK", strong = true } }
  if f.kind == "code" then
    show = (f.text .. ("_"):rep(12 - #f.text)):gsub("^(....)(....)(....)$", "%1-%2-%3")
    table.insert(foot, 2, { id = "paste", label = "Paste" })
  end
  return gem(I, { foot = foot, field = { kind = f.kind, show = show, wrong = f.wrong and clean(f.wrong, 90), label = f.kind == "code" and "The code of your friend:" or "Your name for the others:" } })
end

return Pages
