#!/bin/bash
# Put the game folder of the app "Emerald 3D" together: app/assemble.sh <new folder>
# = the pinned engine without its closed launcher (LICENSE.MD term 2) + our own files in app/src + the mod, built in.
# Run it with: "$(tools/engine/runtime.sh)" --fused <folder>
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; TAG=v0.4.20   # the engine: the one place that says so
[ "${1:-}" != --tag ] || { echo "$TAG"; exit 0; }                       # for the other scripts: app/assemble.sh --tag
OUT=${1:?usage: $0 <new folder>}
[ ! -e "$OUT" ] || { echo "$OUT exists already"; exit 2; }
CLOSED=(src/import/LauncherView.lua src/import/LauncherSettings.lua src/import/OnlinePanel.lua src/import/CartLabelArt.lua
  src/import/CartShape.lua src/import/RomImporter.lua src/mods/LauncherMods.lua assets/launcher assets/labels)
PACK=(main.lua conf.lua src data assets LICENSE.MD ':(glob)tools/rom_manifest*.json')   # what the engine packs itself (scripts/pack_love.sh)
mkdir -p "$OUT"; git -C "$E/gen1recomp" archive "$TAG" "${PACK[@]}" | tar -x -C "$OUT"
for f in "${CLOSED[@]}"; do rm -r "${OUT:?}/$f"; done       # stops when the engine moved one of them
rm -r "${OUT:?}/assets/logo"                                # logos of BOIS CLUB GAMES: not licensed to others (LICENSE.MD term 3); Emerald does not use them
# the updater, the mod shop and the bug report of the engine ask its makers' pages and nothing in our app uses them
for f in update/Check update/check_worker update/SwitchOta update/PatchNotes mods/ModIndex mods/ModUpdate core/IssueReport; do rm "${OUT:?}/src/$f.lua"; done
mkdir "$OUT/mods"
rsync -a "$E/app/src/" "$OUT/src/"
# every place with the text $2, which may have several lines, becomes $3; the whole text must be there
patch() { A="$2" B="$3" perl -0777 -pi -e '$n += s/\Q$ENV{A}\E/$ENV{B}/g; END { exit !$n }' "$OUT/$1" || { echo "$1: the engine changed, not found: $2"; exit 1; }; }
patch conf.lua 'or "pokemon-love2d"' 'or "emerald-3d"'                                        # our own save folder
patch src/core/Version.lua 'base = base or "gen1recomp"' 'do return "Emerald 3D" end'         # our own window title
patch src/core/Version.lua '  engine = "0.0.0-dev",' "  engine = \"${TAG#v}\","                  # two apps play together only when this is equal; the source code has no number
# the screen already makes a phone wait: the extra sleep of 1 ms only takes time away from a heavy frame
patch main.lua '  local SLEEP_FLOOR = 0.001' '  local SLEEP_FLOOR = 0.001
  local osName = love.system and love.system.getOS()
  local onPhone = osName == "Android" or osName == "iOS"'
patch main.lua '        love.timer.sleep(0.001)' '        if not (onPhone and visible and PresentSync.displaySyncConfirmed()) then love.timer.sleep(0.001) end'
# our maps take about 380 MB: at 256 MB the engine stops the game once for a full clean-up (over a second on a phone). The small steps per frame go on
patch src/core/Game3.lua 'Game3.GC_CEILING_KB = 256 * 1024' 'Game3.GC_CEILING_KB = (love and love.system and (love.system.getOS() == "Android" or love.system.getOS() == "iOS") and 512 or 256) * 1024'
# online play: with each other (src/nearby), never with the servers of the engine's makers
patch src/link/Net.lua '"relay.gen1re.com:7778"' '"127.0.0.1:7878"'
patch src/sync/SyncClient.lua '"https://sync.147.182.215.255.sslip.io"' '""'
patch src/sync/SyncClient.lua 'function SyncClient:send(method, path, body, opts)' 'function SyncClient:send(method, path, body, opts)
  if self.baseUrl == "" then return nil, "no server" end'
patch src/core/game3/link/trade.lua 'LT._syncClient = require("src.sync.SyncClient").new()' 'LT._syncClient = require("src.nearby.Outcome")'      # "did my trade happen?"
# a Pokemon that was caught a moment ago gets its secret number when the save is loaded: a trade that was cut off in between did not find it any more, and then one player had two and the other lost one
patch src/online/union/TradeTxn.lua '      tostring(tonumber(rec.otSecretId) or 0))' '      "")'
# two battles after each other at one table: the "I am done" of the slow player must not end the second battle
patch src/core/game3/link/battle.lua '  LB._peerOutcomes = {}
  LB._checked = {}' '  LB._peerOutcomes = {}
  local lk = link().link
  while lk and lk.take and lk:take(LB.MSG.OUTCOME) do end
  LB._checked = {}'
# our mod only draws and changes which Pokemon you meet, not how they fight or trade, so it may go online. Every other mod is asked as before
patch src/online/ArenaData.lua 'function ArenaData.modTouchesGameplay(loader, id)' 'function ArenaData.modTouchesGameplay(loader, id)
  if id == "emerald_3d_voxel_mod" then return false end'
patch main.lua '  if connect then pcall(connect.update, dt) end' '  if connect then pcall(connect.update, dt) end
  local nearby = package.loaded["src.nearby.Nearby"]
  if nearby then pcall(nearby.update, dt) end'
patch main.lua '  SwitchDiagnostics.onFocus(f)' '  SwitchDiagnostics.onFocus(f)
  local nearby = package.loaded["src.nearby.Nearby"]
  if nearby then pcall(nearby.focus, f) end'
patch main.lua '  if Studio then return Studio.wheelmoved(x, y) end
  if Importer then return end' '  if Studio then return Studio.wheelmoved(x, y) end
  if Importer then return Importer:wheelmoved(x, y) end'
# this row makes a window of 240x160, and then every picture that the mod made is empty
patch src/ui/game3/option_rows.lua 'local function add(row) rows[#rows + 1] = row end' 'local function add(row) if row.id ~= "faithfulRes" then rows[#rows + 1] = row end end'
# never lose your adventure (src/launcher/Keep.lua): a copy before another save takes its place, never a damaged .bak, and where he stopped when the app goes away
patch src/core/SaveData.lua '    if prev then fs.write(BACKUP_FILENAME, prev) end' '    if prev and require("src.launcher.Keep").before(fs, FILENAME, prev, data) then fs.write(BACKUP_FILENAME, prev) end'
patch src/core/SaveData.lua '    if prev then fs.write(bak, prev) end' '    if prev and require("src.launcher.Keep").before(fs, main, prev, saveTable) then fs.write(bak, prev) end'
patch src/core/gen2/Save.lua '    if prev then f.write(backup, prev) end' '    if prev and require("src.launcher.Keep").before(f, main, prev, save) then f.write(backup, prev) end'
patch main.lua '  Game:focus(f)
end' '  local os = not f and love.system.getOS()
  if os == "Android" or os == "iOS" then pcall(require("src.launcher.Keep").leave, Game) end
  Game:focus(f)
end'
patch main.lua '  Game:visible(v)
end' '  if not v then pcall(require("src.launcher.Keep").leave, Game) end
  Game:visible(v)
end'
patch main.lua 'function love.quit()' 'function love.quit()
  if Game and not Importer and not editorMode then pcall(require("src.launcher.Keep").leave, Game) end'
# our own mod can be switched on again but not off: the 3D is what this app is
patch src/mods/ManagerState.lua '    rows[#rows + 1] = { label = m.enabled and "DISABLE" or "ENABLE",
      action = function() self:beginToggle(m) end }' '    if not (m.enabled and m.id == "emerald_3d_voxel_mod") then
      rows[#rows + 1] = { label = m.enabled and "DISABLE" or "ENABLE", action = function() self:beginToggle(m) end }
    end'
patch src/mods/ManagerState.lua '  if not m then return end
  local want = not m.enabled' '  if not m or m.enabled and m.id == "emerald_3d_voxel_mod" then return end
  local want = not m.enabled'
patch src/debug/CrashScreen.lua '"GEN1RECOMP  /  GAME INTERRUPTED"' '"EMERALD 3D  /  GAME INTERRUPTED"'
patch src/debug/CrashScreen.lua '"Try disabling this mod, then restart the game."' '"Your last save is safe. Start the game again."'
# START > ONLINE in Ruby, Sapphire, Emerald, FireRed and LeafGreen. "normal" = not in a link room, the Safari Zone or the Battle Pyramid
patch src/ui/game3/start_menu.lua '  local status = game and game.modStatus' '  if kind == "normal" then table.insert(entries, #entries, { id = "online", label = "ONLINE" }) end
  local status = game and game.modStatus'
patch src/ui/game3/start_menu.lua '  elseif id == "mods" then' '  elseif id == "online" then
    StartMenu.close(true)
    require("src.link3d.Field3").open(StartMenu._game, session)
  elseif id == "mods" then'
# WONDER TRADE in the START menu of the games of generation 1 and 2 (generation 3 has it in ONLINE). No row in the Bug Catching Contest
patch src/ui/StartMenu.lua '  table.insert(items, { label = Strings("QUIT"), onSelect = function()' '  table.insert(items, { label = Strings("WONDER"), onSelect = function() require("src.link3d.Wonder").open(game, 1) end })
  table.insert(items, { label = Strings("QUIT"), onSelect = function()'
patch src/ui/gen2/StartMenu.lua '    local hidden = contest and (id == "pack" or id == "quit")' '    if id == "quit" and not contest then
      out[#out + 1] = { label = "WONDER", desc = "Random\ntrade", translateLabel = true, translateDesc = true,
        onSelect = function(game) self:close(); require("src.link3d.Wonder").open(game, 2) end }
    end
    local hidden = contest and (id == "pack" or id == "quit")'
# the app was closed in a link room that the player entered with START > ONLINE: he stands outside again
patch src/core/game3/save_schema_firered.lua '  rules.useContinueGameWarp(session)
  if' '  rules.useContinueGameWarp(session)
  require("src.link3d.Field3").loaded(session)
  if'
# when the host of the network changes, the client is away for some seconds: a desk where somebody waits for a partner waits with it
patch src/core/game3/link/union_room.lua '    if not L.online() then return finish(' '    if not L.online() and L.connectState() ~= "reconnecting" then return finish('
patch src/core/game3/link/union_room.lua '    if not L.online() then
      spec.cancel()' '    if not L.online() and L.connectState() ~= "reconnecting" then
      spec.cancel()'
patch src/core/game3/link/cable_entry.lua '    if not Link.online() then finish(' '    if not Link.online() and Link.connectState() ~= "reconnecting" then finish('
# Emerald trades with Ruby and Sapphire at once, as with the cable of the real games. The engine only knew the wireless club here
patch src/core/game3/link/family.lua '  rse = { [Family.VERSION.EMERALD] = true },' '  rse = { [Family.VERSION.EMERALD] = true, [Family.VERSION.RUBY] = true, [Family.VERSION.SAPPHIRE] = true },'
# friends who play nearby walk in your world (src/link3d/Friends.lua): a clock, rows for the list of what is drawn, their names, what carries them over the water,
# the A button when the game itself has nothing to do with it, and a short text. The quest log of FireRed goes into the save: it asks for the objects of the game only
patch src/core/game3/runtime.lua '  lazyReq("src.core.game3.void_fill").tick()' '  lazyReq("src.core.game3.void_fill").tick()
  require("src.link3d.Friends").tick()'
patch src/core/game3/objects.lua 'function Objects.forDraw()' 'function Objects.forDraw(gameOnly)'
patch src/core/game3/objects.lua '  for i = #list, n + 1, -1 do list[i] = nil end
  return list' '  local friends = not gameOnly and package.loaded["src.link3d.Friends"]
  if friends then n = friends.rows(list, n) or n end
  for i = #list, n + 1, -1 do list[i] = nil end
  return list'
patch src/core/game3/quest_log_recorder.lua 'in ipairs(O.forDraw()) do' 'in ipairs(O.forDraw(true)) do'
patch src/core/game3/field_view.lua '      a.frame = eo.customFrame' '      a.frame = eo.customFrame
      a.running = eo.running'
patch src/core/game3/field_effects.lua '  -- 2) Tall grass base pad
  local fx = FieldEffects._fx' '  local friends = package.loaded["src.link3d.Friends"]
  if friends then friends.under(camX, camY) end

  -- 2) Tall grass base pad
  local fx = FieldEffects._fx'
patch src/ui/game3/link_tags.lua '  if not active then return nil end
  local L = link()' '  if not active then
    local friends = package.loaded["src.link3d.Friends"]
    return friends and friends.tags(src) or nil
  end
  local L = link()'
patch src/core/game3/field.lua '    if not Hud.busy() then
      Field.interact(game)
    end' '    if not Hud.busy() and not Field.interact(game) then require("src.link3d.Friends").press() end'
patch src/ui/game3/ui_pass.lua '  local okPic, MonPic = pcall(lazyReq, "src.ui.game3.mon_pic")' '  local friends = package.loaded["src.link3d.Friends"]
  if friends then tryDraw(friends) end

  local okPic, MonPic = pcall(lazyReq, "src.ui.game3.mon_pic")'
rsync -a --exclude /tests --exclude /tools --exclude /docs --exclude __pycache__ --exclude .DS_Store --include '*NOTICE*.md' --exclude '*.md' \
  "$E/mod/" "$OUT/mods/emerald_3d_voxel_mod/"
cp "$E/LICENSE" "$OUT/mods/emerald_3d_voxel_mod/"; cp "$E/app/LICENSE.md" "$OUT/LICENSES-Emerald-3D.md"
echo "$OUT: engine $TAG, $(du -sh "$OUT" | cut -f1)"
n=$(git -C "$E" ls-files --others mod | grep -vcE '__pycache__|\.DS_Store') || true
[ "$n" = 0 ] || echo "DO NOT PUBLISH: $n files of mod/ are not in git (art of others, see .gitignore)"
