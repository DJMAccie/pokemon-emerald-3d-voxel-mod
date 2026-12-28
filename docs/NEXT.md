# What comes next

Plans of 28 December 2026 that are not built yet. Done from them: the sea of Route 125 (A1) and Mt. Chimney (20,40) (A4), friends in the overworld, the faster first map, four battlers in 3D, tests on every push.

## Saves
### 2. Never lose your adventure (to build: new `app/src/launcher/Keep.lua`, about 90 lines, one module for both halves)
- Player: a. the phone closes the app or you close the window: the launcher offers "Go on where you stopped (14:32)". b. "Go back": the last 5 copies of your save.
- Evidence, RAN: play to 777777 money, app to the background: 0 disk writes, CONTINUE has 1000. NEW GAME by a sister and two SAVEs: main and .bak are both hers, the old adventure is gone.
  The sketch (scout/solid/keep.lua) wrote a separate file for all 11 games; the real save stayed equal in 24 of 24 cuts per game.
- a. `Keep.leave(game)`: runs the game's own save code with the file name redirected to `saves/<game>/left.lua`. Called in main.lua at love.quit (game running), at love.visible(false), and on phones at
  love.focus(false). At most once per 5 s. It NEVER writes the real save.
  - Allowed only when `game:quickSaveAllowed()` AND somebody really plays. That second check is needed: in Gen 1 and 2 quickSaveAllowed says yes at the title screen
    (`Game.lua:1426`, `Game2.lua:1063`) and an empty game would be offered. Also not when a link or a trade is open (`Link.isOpen`, the journal), not for the arena or a cart.
  - In a battle, a menu or a script nothing is written; an older left.lua stays. Say this in the text of the commit; do not try to save there.
  - Every real SAVE deletes left.lua (also the save inside a trade), so a traded POKéMON cannot come back that way. left.lua is offered only when it is newer than the save.
  - "Go on" = copy of the real save into (b), left.lua becomes the save, start the game. Play leaves everything as today and does not delete it; the next SAVE does.
- b. `Keep.before(name, old, new)`: one line at the three places that make the .bak (`SaveData.save`, `writeSlotIn`, `gen2/Save.save`). Keeps the old file in `saves/<game>/back/` when the last copy is of
  another day, when the trainer (name + id) is another one, or when `Keep.next()` was called (before a link opens and before WONDER TRADE). At most 5 per slot, but the last copy of another trainer is never the
  one that is thrown away. A damaged main file must not replace a good .bak.
- Limits: one save with full boxes is 1 MB and 32-36 ms here (RAN): only when leaving, never during play. Full disk: skip without a message, the real save goes first.
- Tests: `app/tests/keep_test.lua` with the fake disk of scout/solid (all 11 games; cut at every step; full disk; title screen; link open; SAVE deletes left; sister case; 7 copies -> 5); a row in pages_test.
- Online files: `app/assemble.sh`, `app/src/import/RomImporter.lua`, `app/src/launcher/Pages.lua`, one line each in `Field3.lua` and `Wonder.lua`. FRIENDS changes the same files now: start when it is merged.
- Owner: swipe the app away on a real Android phone and iPhone and look if the row is there. Not proven that iOS gives the app that moment.


## Second wave: nothing of this table is built (WORLD: see docs/online)
| Part | What the player gets | Start of the copy |
|---|---|---|
| WORLD | Random Wonder Trade with real players, live play with the whole world, a friend far away with 6 letters. Everything built and tested here, but CLOSED: `World.DOORS` is empty until the owner has a Cloudflare account. While it is empty no row, text or button about it is shown, nothing connects, and Wonder Trade is the local one. One address in one line opens it. | newcopy2 |
| GB | Red, Blue, Yellow, Gold, Silver, Crystal: START > ONLINE, and friends that walk in the overworld with name and following Pokemon where the game has a picture for it. Press A: TRADE / BATTLE. Red/Blue/Yellow see each other, Gold/Silver/Crystal see each other (only on maps of the same id and size). | newcopy2 |
| ROOMS | Union Room, Trade Center and Colosseum in 3D (Emerald) with names, icons and the trainers of generation 1 and 2; signs above the head (heart, ?, !, music note) that friends see, in the overworld and in the Union Room. | newcopy2 |
| SAVFILE | Your own cartridge save (.sav) in, and any save out again, on computers and phones, for all 11 games. | newcopy |

Never two systems for one job (R-46). Nothing that works for a player now may stop working. Old saves and settings stay good.

## C. The owner's computer or eyes first
| What | Why it waits |
|---|---|
| Save file in and out (.sav: your own cartridge save in 3D, from Mac to phone), about 45 lines | Best next one. The engine can do it, our launcher dropped it. A whole round trip needs the ROM; the pickers need both phones. Needs item 2 (copy first) |
| Android app built on GitHub (ready: R/.github/workflows/android.yml) | The compile was never seen. Put it in with item 3, start it once by hand on GitHub; keep it only when it is green |
| Real import time, frame times, battery, Route 120 | Only a real phone with a ROM. Measure after item 1, not before |
| A heart, ? or ! above your head for friends, about 10 lines | Which button, also on touch: his taste. After FRIENDS |
| A crash report with version and device that the player can send | Text and address are his choice. "Copy log" exists already |

## D. Not now, and why
- Hand buildings of the near view to the full view: 6 to 8% at most, and who owns the mesh becomes a source of bugs.
- A speed rig of 160 lines in CI: the new index test counts the same thing (files read per building) in 24 lines, without a graphics card.
- 3D that jumps between 3D and 2D (RenderRecovery): only seen with an error that we made ourselves, never on the 519 maps. Do it when a player reports it.
- Shared wild Pokémon (`configure` in `mod/wilds/lib/gen3/init.lua`, about 119 lines of that file, and what only it needs in `mod/wilds/lib/shared_simulation.lua`; SCOUT: only a test calls it): decide when FRIENDS is merged. Not needed there -> that part goes (R-46). Never the whole file: it makes all wild Pokémon.
- 3D trade scene, packed model files, number keys for cells, saving every minute: no small change, or no gain that was measured.
- Saving over the real save when you leave: no. Closing without saving to try again is normal play.


## Rocks and heights: what the check of all maps found
A. CERTAIN, MISTAKE IN THE DATA
1. ROUTE 125, whole map. Only outdoor map never reviewed (its JSON says "generator: tools/heightmaps.py --complete"). 49 sea cells stand at 1, 2 or 3 instead of 0: blocks of water upright in the sea. Height 3: (19,3-5),(18,6-9). Height 2: (19,19),(24,20-22),(63-64,20). Height 1: (0,23),(1,23),(0-1,25),(35,0),(38,3),(61,19),(62,22),(14-15,8),(17,10-11),(11-13,11),(22,0-2),(54-56,1),(62-64,31),(4-7,14),(42-45,4),(60-64,8).
   Wrong numbers: certain. Visible: only with the real map, because lowWater/fallingWater (Gen3BuildCells.lua:380,:439) repair water with collision only. If they stay, 23 sides are open: the water loop in Gen3BuildScene.lua (~352-368) closes to lower water/sea rock, not to lower land.
2. ROUTE 125 (19-23,5-9): stripes 3.5/3/3.5/3/3.5; 88 of 313 rock tops are not whole. Ramps are drawn 2.5:3.5 between floors of 3. Loose props too high in the sea: (67-68,10-11),(63-64,21) at 2; (0-1,38) at 1.5.
3. SHOAL CAVE HIGH TIDE INNER ROOM (8,27): the stair climbs 0:1 to (8,26), which is 0. The rock (6,27-30),(7,27),(9,25-27) stands as a loose wall of 1 in a flat floor. The low-tide map has it right (land 0, lower part -1); at high tide 24 lower cells were set to 0 too.
4. MT CHIMNEY (20,40): floor 5 behind the left half of the two-wide stair (20-21,41); (21,40) and (20,39) are 6. Left half flat against a bare wall of 1, right half climbs. Fix: (20,40)=6.
5. ROUTE 112 (27,15),(36,20),(34,36): one cell 1 lower than all four neighbours, a square hole. (35,35),(37,38) are the same, but the builder fills them if they are rock tiles.
6. PACIFIDLOG (15,31): one sea cell at 1 beside sea 0.
7. PACIFIDLOG south rock against ROUTE 131 and ROUTE 132, rows 32-39: 1-2 in Pacifidlog, 3-4 in both neighbours: a bare step of 1-2 at both seams. The owner's own marks conflict (Pacifidlog (4,32)=1,(7,34)=2; R131 (8,35)=3,(4,36)=4; R132 (71,37)=3,(77,36)=4), so he must choose.
8. EVER GRANDE (9,25): rock 10 between 11/12/13/13. The source says 9.75 where the row says ~12.
9. Half-course lips (small): Ever Grande (0,55),(23,79); Mossdeep (71,8),(78,25),(77,26); Chimney (1,15),(35,17); Pyre Summit (3,33); R119 (38,83-85); R122 (23,8); R126 (71,10),(75,13),(71,16); R127 (17,5),(62,6),(52,20),(35,21),(1,27),(43,34),(19,36),(76,38),(56,66),(57,67); Sootopolis (6,24); R112 (31,41).

B. BUILDER
10. fillPits (Gen3Blocks.lua:434-452) leaves a pit of 1-4 rock cells as soon as ONE neighbour is a higher floor instead of rock, or lies outside the drawing (:444). Player sees a dark square hole, 1 deep. Certain in code. Inside maps: Ever Grande (9,25),(11,33),(7,7); Chimney (12,5),(31,29),(31,35),(33,27); Sootopolis (57,2). Caves (need real tiles): Desert Underpass (75,8),(4,13),(112,13),(116,13),(35,14),(2-3,11),(43-44,14),(44,16-17); Shoal low inner (8,4); Artisan Cave B1F (42,21-23).
    At a map edge ~40 more, only with the real map (border cells decide). Deepest (2): Chimney (39,16),(0,19); also Altering Cave (31,9), Jagged (29,6),(29,11), Ever Grande (0,4-5),(0,11-12),(39,42-43).
11. Shelves of part of a course: 1,520 rock tops, e.g. 7.75/5.33/2.33 on the Mossdeep cliff (70-77,6-14); Mossdeep 199, BF West 184, R122 107, Pyre Exterior 101, Ever Grande 97, BF East 95. A cliff with more tile rows than courses was interpolated; courseTop (:409-433) repairs runs up to 3 tiles only. Certain geometry; ugly or fine = owner's taste.

C. OWNER'S LIST, ONLY WITH THE REAL ART (normal follow camera unless said)
12. R111 west edge (0,32-38),(0,40-58) against R112 (39,12-38): step of 1-2 along 27 rows; look west from R111.
13. R110 Cycling Road: (30,13) prop 3 deep, (24-25,11),(29-30,11) water 0 inside deck 3; stand on the deck.
14. Jagged Pass (14,14): rock raised to 6, half a course above the foot of stair (14,13).
15. High walls with no rock band: R112 (4,7) 15>6 east side (rotate camera; back of the mountain); Chimney (14,5) 11>7; Mossdeep (49,3), BF East (24,0), BF West (40,1) all 4>0; R127 (52,16) 3>0,(50,17),(45,19) 2>0; Meteor Stevens Cave (24,27) 6>3,(15,31) 2>0; Sootopolis (12,49) 2>0,(9,1) 12>10; R120 (25,22), R113 (75,14) 2>0.
16. Mirage Island: no longer flat in the data (EM_ROUTE130_MIRAGE, plateau 4, selected in Gen3PinData.lua:117). Confirm on Route 130 around (41,18); its rim (33,4),(50,4),(54,7-9) drops 4>2 without rock.
