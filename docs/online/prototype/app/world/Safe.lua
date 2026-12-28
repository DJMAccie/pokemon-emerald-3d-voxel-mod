-- Emerald 3D: safe with strangers, the part in the app. Who we met, who we never want to see again, and lines of the world that the engine does not
-- know. A blocked trainer is hidden here and never paired by the relay. Kept in one small file on this device. GPL-3.0.
local Json = require("src.link.Json")
local Safe = { met = {}, blocked = {}, KEEP = 20 }
local store, secret

-- file: { read = function() -> text or nil, write = function(text) }; random = function(n) -> 0..n-1
function Safe.open(file, random)
  store = file
  local t = Json.decode(file.read() or "") or {}
  Safe.met, Safe.blocked, secret, Safe.warned = type(t.met) == "table" and t.met or {}, type(t.blocked) == "table" and t.blocked or {}, t.secret, t.warned == true
  if type(secret) ~= "string" or #secret ~= 32 then            -- a number of this app, made by chance: only our own relay sees it
    local out = {}
    for i = 1, 32 do out[i] = ("%x"):format(random(16)) end
    secret = table.concat(out)
    Safe.save()
  end
end
function Safe.save() store.write(Json.encode({ met = Safe.met, blocked = Safe.blocked, secret = secret, warned = Safe.warned })) end
function Safe.yes() Safe.warned = true Safe.save() end         -- "I understand", once

local function find(list, id) for i, p in ipairs(list) do if p.id == id then return i end end end
function Safe.hidden(id) return find(Safe.blocked, id) ~= nil end
function Safe.block(id, name)
  if Safe.hidden(id) then return end
  local i = find(Safe.met, id)
  table.insert(Safe.blocked, 1, { id = id, name = name or i and Safe.met[i].name or "TRAINER" })
  Safe.save()
  return { type = "e3d_block", id = id }                       -- to the relay, when we are there
end
function Safe.unblock(id) local i = find(Safe.blocked, id) if i then table.remove(Safe.blocked, i) Safe.save() end end

-- the line before the hello
function Safe.hello()
  local ids = {}
  for i, p in ipairs(Safe.blocked) do ids[i] = p.id end
  return { type = "e3d_me", who = secret, block = ids }
end

local ROWS = { plaza_state = { "members" }, plaza_delta = { "joined", "changed" }, lobby_list = { "entries" }, lobby_delta = { "added", "changed" }, direct_list = { "entries" } }

-- Every message of the world goes through here first. nil = the client does not see it.
function Safe.filter(msg)
  if msg.type == "e3d_note" then
    if Safe.note then Safe.note(tostring(msg.text or ""):sub(1, 200)) end
    return nil
  elseif msg.type == "invite_in" then
    return not (msg.from and Safe.hidden(msg.from.id)) and msg or nil
  elseif msg.type == "lobby_welcome" then Safe.me = msg.you and msg.you.id
  elseif msg.type == "match_start" then
    for _, p in ipairs(msg.players or {}) do
      if p.id ~= Safe.me then
        local i = find(Safe.met, p.id)
        if i then table.remove(Safe.met, i) end
        table.insert(Safe.met, 1, { id = p.id, name = tostring(p.name):sub(1, 16) })
        Safe.met[Safe.KEEP + 1] = nil
        Safe.save()
      end
    end
  end
  for _, key in ipairs(#Safe.blocked > 0 and ROWS[msg.type] or {}) do
    local rows = msg[key]
    for i = #(rows or {}), 1, -1 do if Safe.hidden(rows[i].id or rows[i].host) then table.remove(rows, i) end end
  end
  return msg
end
return Safe
