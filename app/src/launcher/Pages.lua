-- Emerald 3D: what is on the pages of the launcher. Each function makes the table that Screen.lua draws, from the state of
-- the launcher `I` (src/import/RomImporter.lua) and, for the online page, of src/nearby/Nearby.lua. GPL-3.0.
local GameVersion = require("src.core.GameVersion")
local Keep = require("src.launcher.Keep")
local Phone = require("src.launcher.Phone")
local Roms = require("src.launcher.Roms")
local Pages = {}
local MB = 1024 * 1024
local PICK = Phone.on and "Tap to choose a ROM" or "Drop your ROMs here"

-- Emerald is what this app is about; the others in the order of the engine.
Pages.GAMES = { "emerald" }
for _, version in ipairs(GameVersion.ORDER) do if version ~= "emerald" then table.insert(Pages.GAMES, version) end end

-- Text that came over the network: only signs that our font can draw, and not too many.
local function clean(text, most) return (tostring(text or ""):sub(1, most or 200):gsub("[^\32-\126]", "")) end
local function game(version) local info = GameVersion.VERSIONS[version]; return info and info.displayName or "Pokemon" end

-- A row that waits for a ROM: a key, or how far the copy or the unpacking is.
local function file(I, row, busy, ready)
  row.wrong = I.wrong[row.id]
  if busy then row.status, row.hint, row.wrong = busy[1], busy[2]
  elseif I.copied and I.picked == row.id then row.status, row.hint, row.wrong = ("%d MB"):format(I.copied / MB), "Copying the file."
  elseif ready and not row.wrong then row.status, row.good, row.hint = "Ready", true, ready
  else row.keys = { { id = row.id, label = "Choose", strong = row.needed } } end
  return row
end

-- How far a game is, for a row of it: nil when nothing goes on.
local function unpacking(I, version)
  local job = I.jobs.game
  if job and job.version == version then
    return { ("Unpacking %d%%"):format(I.progress * 100), job.again and "Getting ready for this version." or "This is needed only once." }
  end
  if I:waiting(version) then return { "Waiting", "The other game goes first." } end
end

local function gem(I, page)
  page.fill = I.jobs.game and I.progress or next(I.have) and 1 or 0
  return page
end

function Pages.home(I)
  local models, job, play = I.models, I.jobs.game, I:playable()
  local page = { home = true, newer = I.newer, drop = PICK, foot = {}, rows = {
    file(I, { id = "emerald", name = "Pokemon Emerald", needed = not play and not job, hint = Phone.on and "USA/Europe version. You need this one." or "USA/Europe version. Drop it here." },
      unpacking(I, "emerald"), I.ready and "Ready to play in 3D."),
    file(I, { id = "stadium", name = "Pokemon Stadium 2", hint = "Optional: 3D models (Kanto, Johto)." },
      I.jobs.stadium and { "Checking", "One moment." }, I.stadium and "3D models for Kanto and Johto."),
    file(I, { id = "colosseum", name = "Pokemon Colosseum", hint = "Optional: 3D models (Hoenn)." },
      models and { ("%d%%"):format(models * 100), "You can play while this goes on." }, I.hoenn > 0 and "3D models for Hoenn."),
  } }
  if I.ready and I.stadium and (models or I.hoenn > 0) then page.drop = nil end      -- no more ROMs to ask for
  local left = play and not I.wrong.emerald and not unpacking(I, "emerald") and I:left(play)
  if left then                                  -- in the place of "Emerald is ready": three rows fit on every screen
    page.rows[1] = { id = "left", name = "Go on where you stopped", hint = "Not saved: " .. Keep.when(left.at) .. ".", wrong = I.wrong.left, keys = { { id = "left", label = "Go on", strong = true } } }
  end
  local state = I.nearby.state()
  local people = state.phase == "online" and #(state.players or {}) or 0
  page.foot[1] = { id = "games", label = job and job.version ~= "emerald" and ("Games %d%%"):format(I.progress * 100) or "Games" }
  page.foot[2] = { id = "online", label = people > 0 and ("Online (%d)"):format(people) or "Online" }
  if play then page.foot[3] = { id = "play", label = I.starts and "One moment" or "Play " .. Roms.short(play), strong = true } end
  return gem(I, page)
end

function Pages.games(I)
  local rows = { file(I, { id = "rom", name = "Add your own games", hint = Phone.on and "A ROM from the files of your phone." or "Drop one or more ROMs here." }) }
  for _, version in ipairs(Pages.GAMES) do
    local row = { id = version, name = game(version), hint = version == "emerald" and "In 3D. USA/Europe version." or GameVersion.generation(version) == 3 and "USA/Europe version." or "USA version." }
    local busy = unpacking(I, version)
    if I.have[version] and not busy and not I.wrong[version] then
      row.hint = I.starts == version and "Starts when the other game is unpacked." or version == "emerald" and "Ready to play in 3D." or "Ready to play."
      row.keys = { { id = version, label = "Play", strong = true } }
      if I:saved(version) then table.insert(row.keys, 1, { id = "saves:" .. version, label = "Saves" }) end
    else file(I, row, busy) end
    rows[#rows + 1] = row
  end
  return gem(I, { rows = rows, foot = { { id = "back", label = "Back" } }, drop = PICK })
end

-- The save of one game and the copies of earlier days (src/launcher/Keep.lua).
function Pages.saves(I)
  local rows = {}
  for i, c in ipairs(I.saves.list) do
    local row = { id = "save:" .. i, name = clean(c.name, 16), hint = "Saved " .. Keep.when(c.at) .. (c.other and ". Another adventure." or ".") }
    if c.now then row.status, row.good = "Now", true else row.keys = { { id = "save:" .. i, label = "Go back" } } end
    rows[#rows + 1] = row
  end
  table.insert(rows, 1, { id = "about", name = "Saves of " .. Roms.short(I.saves.version), wrong = I.wrong.saves, hint = I.saves.done and "Done. The save you had is in this list too." or "The last save of a day is kept, 5 in all." })
  return gem(I, { rows = rows, foot = { { id = "back", label = "Back" }, { id = I.saves.version, label = "Play " .. Roms.short(I.saves.version), strong = true } } })
end

-- Where the online part is in each game.
local function way(version)
  local gen = GameVersion.generation(version)
  if gen == 3 then return "In the game: START, then ONLINE. Or upstairs in a Pokemon Center." end
  return "In the game: upstairs in a Pokemon Center, the UNION ROOM. " .. (gen == 1 and "You need the Pokedex and 2 Pokemon." or "It opens after your first errand. You need 2 Pokemon.")
end

-- With which games this one trades, said before the players meet. These are the rules of the real games.
local RULES = {
  emerald = "Emerald, Ruby and Sapphire: at once. FireRed and LeafGreen: when you are Champion and their network machine works. Older games: in the UNION ROOM.",
  firered = "FireRed and LeafGreen: at once. Emerald: when both are Champion and your network machine works. All others: in the UNION ROOM.",
  ruby = "Ruby, Sapphire and Emerald: at once. All others: in the UNION ROOM.",
}
RULES.leafgreen, RULES.sapphire = RULES.firered, RULES.ruby
local function rules(version) return (RULES[version] or "All games: in the UNION ROOM.") .. " You need 2 Pokemon." end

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
  local play, s = I:playable(), I.nearby.state()
  if not play then
    return gem(I, { rows = { { id = "first", name = "First add a game", hint = "You need a game of your own to trade and battle.", keys = { { id = "games", label = "Games", strong = true } } } },
      foot = { { id = "back", label = "Back" } } })
  end
  local players, on = s.players or {}, s.phase ~= "off" and s.phase ~= "error"
  local others = 0
  for _, p in ipairs(players) do if not p.me then others = others + 1 end end
  local rows = { status(s, others, I.note) }
  local function add(row) rows[#rows + 1] = row end

  add({ id = "name", name = clean(I.nearby.name(), 16), keys = { { id = "name", label = "Change" } },
    hint = s.hosting and Phone.on and others > 0 and "This is you. Keep this app open: the others need it." or "This is you." })
  for _, p in ipairs(players) do if not p.me then add({ name = clean(p.name, 16), hint = game(p.version), status = "Here", good = true }) end end
  for _, h in ipairs(s.hosts or {}) do
    local n = tonumber(h.players) or 0
    add({ id = "join:" .. tostring(h.id), name = clean(h.name, 16), hint = game(h.game) .. (n > 1 and (", %d players"):format(n) or ""), wrong = not h.ok and clean(h.why or "This app cannot join.") or nil,
      keys = h.ok and { { id = "join:" .. tostring(h.id), label = "Join" } } or nil })
  end
  add({ id = "with", name = "You play " .. game(play), hint = way(play), keys = { { id = "with", label = "Other" } } })

  add({ id = "code", name = "A friend far away", hint = "Type the code of your friend.", keys = { { id = "code", label = "Enter code" } } })
  if s.code and s.door == "open" then
    add({ id = "door", name = clean(s.code, 14), big = true, hint = "Tell this code to your friend.", keys = { { id = "copy", label = I.didCopy and "Copied" or "Copy", strong = true }, { id = "shut", label = "Close" } } })
  elseif s.door == "opening" then add({ id = "door", name = "Your own code", hint = "Asking your router. One moment.", status = "Wait" })
  elseif s.hosting or s.hostName and s.phase == "online" then
    local failed = s.door == "failed"
    add({ id = "door", name = "Your own code", hint = "Then a friend far away can join you.", wrong = failed and clean(s.doorText or "That did not work.") or nil, keys = { { id = "door", label = failed and "Try again" or "Get a code" } } })
  end

  add({ name = Roms.short(play) .. " trades with", hint = rules(play) })
  add({ id = "mixed", name = "Trading between old and new games", hint = "Both of you need games of both generations in this app.", keys = { { id = "mixed", label = "Games" } } })
  if on then add({ id = "stop", name = "Stop playing online", hint = "Online stays on, also the next time, until you choose this.", keys = { { id = "stop", label = "Go offline" } } }) end
  local ready = s.phase == "online"
  return gem(I, { rows = rows, foot = { { id = "back", label = "Back" }, { id = "play", label = I.starts and "One moment" or "Play " .. Roms.short(play), strong = ready and others > 0 } } })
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
