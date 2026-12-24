# Lessons (L-nn)

Mistakes that cost a round, and still apply. Per lesson `Cause:`, `Fix:` and optionally `Rules:`. Ids never change (gaps are
retired lessons). Add with `tools/knowledge/learn.py lesson`. Full wording before 2026-11-04: archief/knowledge-2026-11-04/.

### L-05 Scene cells keep the kind under c.shape.kind
Cause: cache cells have no c.kind; a test on it never matches, so before and after look identical.
Fix: read c.shape.kind; identical before/after shots mean the test is wrong, not the fix.

### L-06 A capture run can fall back to 2D without the change being wrong
Cause: transient QA-copy state; dark Flash caves always fall back in QA; a trainer spotting the player or an entry dialog drops all later cases of the run to 2D; a new local named `Objects` in Gen3Scene shadows the NPC module.
Fix: treat a run with unexpected fallbacks as void and rerun; check `active true` counts in run.log; quiet spots, one map per run when in doubt.
Rules: R-23

### L-07 A dark slab beside tall rock on water is its shadow
Cause: the shadow map moves shadows west and north with height (ShadowMap.KX/KZ), so a rim's shadow on water looks like a flat riser.
Fix: look from the far side with the low camera before "fixing" a face.

### L-14 pairs() order is random per run
Cause: LuaJIT randomises pairs() over string-keyed tables per process, so floods and groupings over cells["x:y"] changed from load to load.
Fix: make every flood or grouping order-independent; two dumps of the same code must be identical.

### L-16 zsh and macOS gotchas
Cause: the tool shell is zsh: no export -f, a word starting with `=` expands, unquoted $VAR does not split (use ${=VAR} or an array), an unquoted `--include=*.md` is a glob error; macOS has sed -i '' and no `timeout`; Pillow is in user site-packages.
Fix: quote globs, put parallel workers in a script file, run the image tools with python3 without -I.

### L-19 A tall object appears north of where it stands
Cause: a tall object projects north over the cells behind it on screen (Petalburg Woods: the exit tile stood up south of the player).
Fix: find the drawing cell with a probe (quads above a height in a box) and trust its cells, not the picture.
Rules: R-29

### L-42 A local defined below its caller is a nil global
Cause: a `local function` declared after its caller is a global lookup there (nil at run time); the unit tests never load the draw path, so they pass.
Fix: forward-declare the local above its caller; the smoke test for the draw path is a QA run's log (fallback 0).

### L-43 Measure the layer before fixing the guess; warm QA before comparing
Cause: a cost guess was wrong (allocations in VoxelHull.build, not texture uploads); the first run of a QA copy is ~1.6x slower.
Fix: time the layer in parts before choosing a fix; run before and after the same day with the same probe and discard the first run.
Rules: R-29

### L-44 Bench two Lua modules in separate processes
Cause: two versions of hot code in one LuaJIT process share the trace cache, and machine load swings a reading 2-3x.
Fix: one module per process, three runs each, keep the best.

### L-49 The mod sandbox hides debug, os.getenv and plain require
Cause: lib/ modules run in a sandbox: `debug` is nil (debug.traceback -> scene fallback), os.getenv sees nothing the QA command sets, a plain `require` of a mod module never resolves. Drivers (EM_DRIVER) do have `debug`.
Fix: load mod modules with V.require, use a module flag (M.log=true) for diagnostics, put hooks in a driver or tools/probe_main.lua.

### L-50 dead.py counts by name, so common names look used
Cause: tools/deadcode/dead.py counts any `.update` or `.apply` anywhere as a use of every module's `update`/`apply`; it also counts tests as users, so test-only helpers look alive.
Fix: tools/deadcode/deadq.py counts `M.f` only through aliases of M; grep qualified (`Name\.update`); check tests/ before calling a function dead.
Rules: R-45

### L-51 Too many QA runs or background shells vanish silently
Cause: more than ~4 waiting tools/qa_tryp.sh runs drop out without a run.log; a Bash run_in_background task dies after ~2 min.
Fix: at most 3 runs at once (xargs -P3); start long sweeps with nohup and wait with Monitor.
Rules: R-27

### L-53 Rocks are a per-cell priority chain, not stacked systems
Cause: Gen3Scene picks ONE rock system per cell: cave wall -> Gen3Cave, c.blocks -> Gen3Blocks, else Gen3Mass or Gen3Terrain -> Gen3Rock -> Hills; on pinned maps Blocks takes almost every rock cell.
Fix: count cells per system before merging or removing one (docs/dubbel-werk.md).
Rules: R-46

### L-54 A QA shot can catch the whole-area build half done
Cause: qa_tryp shoots ~80 frames after the 3D turns on; the whole area finishes around frame 50-100, so a shot can show only the near part and look like a regression.
Fix: rerun with wait 300 or compare two base runs before calling a missing area a regression; measure with S.streaming (completed/buildMs).
Rules: R-23,R-29

### L-55 Same source can give different LuaJIT bytecode
Cause: luajit -bs output depends on hash order for some files (stadium2 pack.lua, battle_fx_runtime.lua), so 'bytecode equal' cannot prove a comment-only edit.
Fix: prove comment-only edits with git diff -U0 (no changed line outside '--' comments) plus the test suite.
Rules: R-29

### L-56 A pcall-wrapped data load fails silently
Cause: Gen3Relief and Gen3Elevation loaded tables in pcall(V.require,...): a wrong name or path turns the feature off with 0 fallback and no error.
Fix: after moving or renaming a data file, compare QA pixels on maps that use it (two base runs + new); drop the pcall when the file always ships.
Rules: R-29

### L-57 Recipe tables can name tilesets Emerald does not have
Cause: data/gen3_stairs.lua had 55 of 57 recipes for pairs Emerald lacks (player_house, house, *rom_082d*); static greps on module names missed it.
Fix: check every pair name in a table against the native manifest (~/Library/Application Support/pokemon-love2d-rseqa/emerald/data/generated/gba/native/manifest.lua); mind labels the mod sets itself (InteriorDiorama gives the Abandoned Ship secondary 'rom_082d4d94').
Rules: R-44

### L-58 Another session commits your staged files
Cause: two sessions in one checkout: `git add -A` or `commit -a` takes the other's staged files (also git rm/git mv stage). Happened twice (63e4710, 0cf0897). The mod/ tree may hold another party's uncommitted work.
Fix: stage nothing for later (use rm/mv); commit only your own paths: git commit -m ... -- <paths>; check git status before and never add or install what you did not change.

### L-59 Pinned caves: black holes and domes after pinning
Cause: Gen3Scene caveWall/rock draw branches skip Gen3Blocks.append, and Mass.prepare runs after Blocks.prepare so Mass still drew domes.
Fix: branch (caveWall|rock + c.blocks -> Blocks.append) and mass.blocksOwned on pinned caves.

### L-60 Mod settings live only under MODS, not in the options menu
Cause: engine 0.3.99: the Emerald options menu builds its rows locally, so a mod replacing Rows.build never shows; only the ui.options.rows hook works (the Stadium 2 ROM line).
Fix: look at what Petya sees: MODS -> Emerald 3D Voxel Mod -> options = the mod.options:define schema; read it with a driver (ModManager.show + openOptions, print m.optionRows).

### L-61 Odd-sized maps are padded by one row or column
Cause: native_pack pads an odd side to even by repeating the last row/column, so l.width/l.height can be one more than the art (Granite Cave 1F 42x15 vs 42x16); an exact size check silently skipped 72 of 96 height maps.
Fix: compare per-cell data to the true size and clamp x,y to the last row/column (Gen3Elevation height-map branch, Gen3Blocks.arrowRamps).
Rules: R-29

### L-62 Cave bridges and stairs under a drawn height map
Cause: Victory Road bridge cells (layer 15 plus end caps, collision 43) got ramp arrows and pins and became boxes; Scene.isDeck refused collision 43; cave stair metatile 0x204 (elev 0) was no step. Dark caves also fall back to 2D in QA.
Fix: a layer-15 run plus its end caps stays a deck (no pin, no arrow); isDeck accepts layer 15 with collision 0 or >7; general__cave 0x204 is a step (PAIR_STEP_MIDS); QA drivers take EM_NODARK=1.
Rules: R-13,R-18,R-43

### L-63 QA shots are dark at night and qa_tryp wipes *.png in the outdir
Cause: the game follows the real clock (DayNight.hours); qa_tryp does rm *.png in the outdir.
Fix: daylight: a QA_SRC copy of DayNight.lua with 'do return 12 end'; low camera: a copy of em_views_driver.lua with C.pitch=EM_PITCH; keep reference shots outside the outdir.

### L-64 Counting the ink led to errors
Cause: agents took Petya's numbers as sacred even where the walls said otherwise (Route 103 1 vs 3, Mt Pyre 16 vs 19, Safari North 1 vs 5), and read side bands as straight slopes.
Fix: put doubtful spots to Petya as a crop (heights over the screenshot); follow the wall count if he does not know; slanted bands and pyramid rocks follow his arrows.
Rules: R-48

### L-65 QA without tour and camera 7 misses Petya's faults
Cause: Petya plays with tour=true and camera 7; QA ran without tour at level 4, so 2D flashes and missing neighbour maps did not show.
Fix: reproduce with EM_TOUR=1 and level 7 (em_views_driver, em_cross_driver); read modOptions in his options.lua.
Rules: R-23

### L-66 A mod folder must not use assets/generated
Cause: assets/generated is where the engine keeps the player's ROM-derived cache; modkit lint MK301 (and the community mod index CI) fail any mod shipping files there, and any lib file naming that path.
Fix: Ship art under another folder such as assets/water_runtime and run: python3 gen1recomp/tools/modkit.py lint <mod folder> and validate <mod folder> --strict for the mod.

### L-67 A mod's version must equal the release tag's x.y.z
Cause: The launcher updater and the mod index take a mod's latest version from the release tag (v0.1.0-alpha becomes 0.1.0) and compare it with the installed manifest version. 0.1.0-alpha sorts below 0.1.0, and 0.23.0 or 2.4.3 never trail a 0.1.x tag, so updates loop or never come.
Fix: Keep manifest.json, MOD_BUILD in mod/models/main.lua and exports.version in mod/wilds/main.lua at the release x.y.z; put alpha only in the tag and the GitHub prerelease flag; attach the one emerald_3d_voxel_mod-<x.y.z>.zip to the release (tools/build_release.sh).

### L-68 Fortree treehouse 'pillars' were cliff cells, not model strips
Cause: Tiles 0x22C/0x22E/0x234/0x236 beside each hut door classify as kind=cliff, so the scene drew rock-band pillars next to the model; deleting the model's own post strips did not remove them (found with scene.debugRaw via a probe driver)
Fix: Model flag flatten=true in BuildingVoxels.place turns claimed cliff cells into the model's flat shape; keepTrees=true keeps claimed tree cells (leaf-corner tiles) out of the bush-tree pass

### L-69 Fortree palm crown must sit over the trunk and use its own bark
Cause: The crown was centred on its own tile one cell north of the trunk (looked bent backwards) and the trunk sampled whole tile columns, which include the bush art beside the bark
Fix: Gen3Fortree.palmCrown centres on the trunk cell and builds a 2px voxel shell; prism() uses trunk-tile columns 3-13 only, scaled to the trunk width

### L-70 Fortree rope bridges: tile art is two layers, and three scene walls hid it
Cause: Bridge tile 0x256/0x24E is leaf art (under) plus planks/ropes (over layer, ts.overImageData); the scene drew it flat with a 3px slab, a 6px deck band wall and a 32px ground-coloured wall on the canopy cells south of it, and no floor under raised cells (pale backdrop showed under huts). os.getenv is nil inside lib code, so QA flags must be driver-side or edit a QA_SRC copy.
Fix: Gen3Fortree.bridge builds plank + rope boxes, Gen3Fortree.bridgeDrop lowers the leaf plane and the scene skips its over layer, deck band and canopy wall for bridge cells; Gen3Fortree.floor lays grass under raised cells. Scene hunks are in Gen3Scene (committed alone via update-index).

### L-71 Sootopolis ridges were drawn by a per-map masonry list, not the drawn arrows
Cause: Gen3Masonry (hand lists of top/face mids for EM_SOOTOPOLIS_CITY) took ~1000 ridge cells before Gen3Blocks.arrowRamps, so the height map's 45-degree ramps were never built and faces were vertical courses (Petya 2026-11-04: 'the ridges arent read'). Also only 12 of ~28 huts/houses got a model: BuildingVoxels family anchors demanded the door row, window variants (0x211/0x204/0x213, 0x225/0x237) never matched and drew as draped rock.
Fix: Gen3Masonry deleted with its Gen3Scene/Gen3Blocks hooks; BuildingVoxels.LOOSE matches only the roof row (209/20A/20B cone, 20E+25A box, 20D/20E/20F box2) and takes facade art from the cells. Side effect found: once huts left the one 931-cell rock mass, Gen3Blocks.faceMid's mass fallback (mass.blocksFace = face-like tile with most votes) picked ONE stray dark door tile (0x221, 1 vote of 245) for every face of the east masses, so ridges rendered navy with tan swirls (before: 0x210, 2 votes, dark grey). Fix: a fallback winner needs >=3 votes or a tenth of the mass, else the cell's own tan tile is the face (swept 38 QA maps: no other map has such a winner).
Rules: R-38,R-43,R-46,R-48

### L-72 Sootopolis railings lay flat on the rock block's lid
Cause: the railing tiles (0x240-0x243 bar, 0x246/0x247 bar+post corner, 0x262/0x263 post beside the stairs) are cliff cells that Gen3Blocks turns into rock blocks, with the tile art as the lid: a painted strip lying on the ground (Petya 2026-11-04: 'also do the railings'). The art is oblique: bar = top rows 2-5 (depth 4), face rows 6-13 (height 8); post = 6 px wide, top rows 0-4, end face rows 6-14. Posts overshot north when the bar was placed at rows 10-14: the footprint is the TOP rows.
Fix: Gen3Parapet (SPEC per tile) gives the block a plain floor lid (0x2D9, or rock 0x2E1 beside posts), rock faces (0x2E1) and stands bar/post boxes from the tile's own rows on top; hooked in Gen3Blocks.append (par). Not done: the stair-flank posts stay level while the stairs drop 16 px; the gate frame 0x251-0x253 around the pink door is still flat paint.
Rules: R-48

### L-73 Zero-context patches land insertions on the wrong line when others' hunks sit above
Cause: committing only my hunks of a shared file with `git diff -U0` + `git apply --cached --unidiff-zero` uses the WORKING-TREE line numbers; the other party's uncommitted hunks above shift them, so a pure insertion (my `if par then ... end`) landed after `return true` in HEAD's blob (8c93e280 did not compile, fixed in 0ab86896). Deleting hunks were fine because they carry the removed text.
Fix: after every partial stage, compile the STAGED blob (`git show :path > t.lua; luajit -bl t.lua`) before committing, and compile every `git ls-tree HEAD mod/lib` file after; if wrong, build the blob from HEAD in python and `git update-index --cacheinfo`.

### L-74 Sootopolis gate frame is a hanging ring, not paint on the terraces
Cause: The 15 tiles round the cave door (0x251-0x253 top beam, 0x220/0x222 sides, 0x228/0x22A front corners, 0x230/0x232 legs, 0x229 front beam over walkable floor) are one stone cube-frame the art draws in oblique view; the 3D cells are a stepped cliff (48/32/16), so every beam lay flat on a lid of another height (Petya 2026-11-04: 'like a cube around the entrance, it hangs in the air, its now flat').
Fix: Gen3Parapet.GATE: one level ring at the back row's lid height (beams 5x5 px from the art's top rows, side beams over the y16 terrace, lintel bridging the door cell by 0x252 at x30), legs from the floor under the two front corners (0x228/0x22A cells), lids plain floor/rock/pink; the walkable 0x229 cells get the pink floor via Gen3Parapet.floorUV hooked at the uv line of Gen3Scene.build. Art rows were read as a pixel char map, not by eye. The door in the gate is the same two-tile cave entrance (R-50) with roles swapped: 0x221 is the HOLE, 0x25B the ARCH above it; the arch cell now keeps its plateau height (Gen3Parapet.keepsHeight skips Gen3Blocks.lowerArches) and its south face carries the hole (one course) and the arch band, so the notch is one cell deep and the warp tile sits at the hole's foot (Petya 2026-11-04: 'also a cave entrance, a hole and an arch above, two tiles').
Rules: R-48

### L-75 Sootopolis stair posts follow the flight on a sloped shoulder
Cause: The four flights (0x244/0x245, 16 px drop in one cell, two cells at (9,8)-(9,9)) have a post cell on each side (0x262 west, 0x263 east: rock block at the plateau height, hmap cell). The post was a level 5 px stub on that flat block while the stairs dropped beside it (Petya 2026-11-04, 'all three'). Heightmap (hmap) cells never get buildSlopes wedges, so the block stayed flat.
Fix: Gen3Parapet.shoulders (called in Gen3Blocks.prepare after buildRamps) gives each post cell next to a steps cell c.ramp={T,T,foot,foot}; appendRamp takes the rock lid (Parapet.lid compresses the art rows by 0.7071 so a pixel stays a pixel on the 45 degree slope) and rock faces and calls Parapet.append, whose sloped() builds a constant-height wall on the slope (width of the post it continues from the north, end face at the foot). The flight's own treads and the neighbour block's triangle wall (Gen3Blocks.append ramp branch) needed no change.
Rules: R-48

### L-76 Slateport Fan Club: back wall, hip roof on a box, front eave ledge
Cause: The exported model x_slateport_fanclub (quads f,x0,x1,h0,h1,z0,z1,px,py,shade; f 1 S,2 N,3 top,4 E,5 W) built its back and sides by repeating ONE front column of texels by height, so the back carried the window stripe, 1 px slots between 16 px segments, and the plan narrowed like a trapezoid down to the ground (Petya 2026-11-04: 'the back isnt done and the front needs a little ledge thingy').
Fix: Data edit only (no builder code): rectangle walls x1..79, z-39..0 up to the eave (h32); back and rear sides use the plain wall texels (grey base 0-6, navy line 1, yellow wall 7-23, navy 24-25, olive eave band 26-31); the stepped hip steps are clipped to h>=32 and a flat eave shelf (66,10) fills the corners the hip leaves open; the front eave band h25-31 is copied 4 px forward (z4) with a top at h32 and end caps, so the roof overhangs the facade. Texel colours were read from the ortho45 shot, not guessed.
Rules: R-08

### L-77 Slateport sailboats: mast bits are not hull
Cause: Gen3Boat.template classed every non-sail, non-green pixel as hull, so the mast pole and rigging pixels (cols 26-33, rows 5-23, cut off from the hull body by sail pixels) made hull columns 30 px long: deck planks and side walls sticking out of the boat like legs.
Fix: Gen3Boat.template keeps only the hull pixels 4-connected to the lowest hull pixel as T.hull; the rest become T.pole, still drawn as mast boxes. Dump the pixel classes (S/H/.) with a QA_SRC copy that prints them, not by eye.
Rules: R-29

### L-78 Slateport dry-dock boat: the top half lives in the tileset's top layer, and the hull is the art unfolded per column
Cause: The boat is the 3x2 metatiles 0x220-0x222/0x228-0x22A at x21-23,y35-36; the whole upper row is TOP-layer art (bottom layer there is plain grass), but the old kind='extrude' h=9 (Gen3Fence.extrude) read imageData only, so it extruded just the lower row's hull colours into a brown trough whose tan side skirt looked like a mud patch (Petya 2026-11-05: 'oh fix that boat as well'). The art is a 48x32 view from the south: far rim rows 0-2, inner far wall 3-11, floor 12-15, near rim 16-18, near planks 19-28, two props (cols 7-9 rows 18-27, cols 35-37 rows 21-30), a D-shaped stern rail.
Fix: Gen3DryDock (hooked as shape.dock in the extrude branch of Gen3Scene.build) composites bottom+top layer, floods the ground colours in from the border, and per column stacks the art's own rows with the 45 degree rule z=row+height: near planks as the south face (10 rows), 3-row rim ledges flat at the rim, the far wall's inner face (9 rows), the floor 1 px up, hidden floor strip, side quads from a per-column z/height profile, props as boxes; columns shorter than 8 rows (prow tip) are left out. The em_ortho_driver shot of the 3D matches the 2D art pixel for pixel. Dump a tile group as a char map with a QA_SRC probe that prints imageData and overImageData.
Rules: R-08,R-29

### L-79 Interior QA sweeps: ids, active flag, framing
Cause: A map id typed as EM_..._1_F (digit-letter split) does not load, Map.load still logs 'load true' and the shot shows the PREVIOUS map (log line says active false); the day driver names shots by x_y so maps collide; door-spawn shots crop big rooms (Dept Store 2F-5F show a corner) and QA_ZOOM does nothing at level 7.
Fix: Ids are EM_UPPER_SNAKE with the floor glued (..._1F); drop every shot whose [EM view] line says active false; use EM_INDEXED=1; for big rooms put the player at the room centre and shoot yaw 0 and 3.14159.
Rules: R-22,R-23

### L-80 Merging mods into one: four traps
Cause: Putting three mods in one folder broke in four places: a part's main.lua returns a function, so chunkFor(rel)(mod) only CALLED the chunk and the entry never ran; mod.options:define REPLACES the schema, so the last part wiped the others' option defaults (every get() returned nil and wilds spawned nothing); two parts exported gen3 (world camera vs wilds state) and the second overwrote the first; install/require paths are the folder name, so every mods.<id>.lib require and mod:read path needs the subfolder.
Fix: Call entry function's result; wrap options.define in main.lua to merge rows; give each part its own export key (wilds = S); keep required_imports optional so a missing ROM does not make the whole mod invalid; grep for mod:read/':list(' and 'mods/' paths after moving trees.
Rules: R-38

### L-81 A QA run that cannot write its copy still reports shots
Cause: qa_tryp.sh copies the mod into ~/Library/Application Support/pokemon-love2d-rseqa-pN and swaps in the files under test. If the process cannot write that folder (a sandbox that only allows the repo), rsync/cp fail, the game boots the copy's INSTALLED mod instead, and the summary still prints the shot count and 'fallback 0' -- green numbers for code that was never loaded. The private copy also keeps no .tryp_swapped, so later runs sync a stale tree.
Fix: Read run.log: it must start with '[qa_tryp] identity ... files <the files you named>'; a run whose stderr has 'Operation not permitted' on the QA folder proves nothing. Re-run with full file access (or from outside a sandbox) and confirm the shots changed when the code did.
Rules: R-22

### L-82 Interior back wall: the shell wall belongs at the front of the art-wall panels, measured AFTER furniture and layout
Cause: Indoor wall art = roomWall columns (Gen3TileShape.layout): a 4 px panel at front=(last+1)*16, art on the front face. InteriorDiorama put the shell back wall at z0 or z0+1, i.e. behind the panels: a second wall with floor between (Littleroot houses: windows and stairs on a panel in front of the real wall). A first generic fix counted raw wall tiles from the map; but props (plants, cupboards) sit on wall-row tiles and are no column members, so in Frontier lounges/Tower/Pike/Palace the shell moved in front of the real panels and hid the wall art and the Palace door.
Fix: InteriorDiorama.fitWall(def,cells) runs in Gen3Scene after Furniture.extract + Shapes.layout and moves the shell only when EVERY top-row cell is a wall column with one and the same front (forward only, never over a prop row); Littleroot houses keep their explicit z0+2. Wall pieces (cabinet/fridge/counter/drawers/desk, recipe.wallPiece) get p.wallZ from Gen3Scene and Gen3PixelFurniture seats their back on it when it is within 16 px. Check any wall change with old-vs-new stills of the rooms whose [fit] line moved (tools/trailer.sh, EM_WALLS=1 prints [fit]/[walls]; EM_WALLS=2 grid, 3 per-cell prop/column).
Rules: R-22

### L-83 Dead-code removal broke the battle animation: safeCall calls a method by string
Cause: 160b71e3 removed Instance:playContext from model_api.lua as test-only; StadiumModels calls it as safeCall(actor.instance,'playContext',...), a string name no caller scan sees, and safeCall swallows the missing method. Every context switch failed: after a move the model froze on the clip's last frame, the next move restarted the 184-frame clip, hit/faint/sleep never played (the 'spastic Zigzagoon').
Fix: Before deleting an API method grep its name as a string too (rg "'name'|\"name\""); a safeCall that returns nil hides a missing method, so check with tools/drivers/em_animprobe_driver.lua (per-frame ctx/anim/frame, EM_PROBE_TAPS=150 to run moves). playContext restored, test asserts it.
Rules: R-45

### L-84 Trailer capture runs battle sprites and camera at about 19x speed
Cause: Gen3Battle, StadiumModels and BattleShots advance by love.timer.getDelta(), the real frame time; capturing one frame takes ~0.3 s, so sprite and move animations and camera cuts raced ahead of the game steps (Petya 2026-11-08: the 2D battle sprites feel sped up).
Fix: em_trailer_driver.lua returns 1/60 from getDelta to the battle files; re-record any battle shot made before that, and use shot.recordFrom to fit the 400 s cap.

### L-85 Interior shell and stairs z-fight: coplanar faces from layered boxes
Cause: InteriorDiorama.run drew the wall, base, chair rail, cap and 2 px end posts as boxes sharing the run's end planes and the 3.6 rail depth, and Gen3Stairs.appendWall gave every tread box a front face on the same plane as its riser quad: coplanar same-facing faces z-fight, so the stairs and the end of the left wall flickered in the trailer (Petya 2026-11-08: 'the stairs in may's home flicker, as well as the wall on the left').
Fix: End posts stand .05 past the run and .1 deeper (3.7); tread boxes skip their front face (the riser quad is that face). Find these with EM_ZFIGHT=1 tools/trailer.sh (lists coplanar same-facing overlapping shell quads; first shot must be a throwaway map so the probe is installed before the room builds); only the same-colour window bars may remain.

### L-86 Interior back-wall decor tops missing: the tileset's wall list lacks the row-0 tiles
Cause: Littleroot house 2F row-0 wall tiles (clock top, picture top, light band) are flat collision-7 cells because Gen3EmeraldInteriors' brendans_mays_house walls list lacks them, so only row 1 became a roomWall panel and row 0 stayed a floor plane behind the shell (Petya 2026-11-08: 'the clock is only drawn for the bottom half', then 'fix it on all indoor back walls'). A first generic rule (every flat wall-collision tile above a wall cell or furniture) also pulled in black corner tiles (Fortree, Pacifidlog), furniture tops (monitor, counters) and floating bands.
Fix: Gen3TileShape.adoptTops (runs first in layout): a flat collision-7 tile directly above a plain roomWall cell joins its column unless it is black (>=12 near-black pixels) or the column would be 3 rows; above furniture it joins only when its 9 top pixel rows are single-colour bands equal to a top band adopted in the same room and the whole tile is bands. Sweep: all 328 indoor maps, 4 change (May 2F, Brendan 2F, Reception Gate, Aqua Hideout 1F), 0 fallbacks, z-fight probe only same-colour window bars. Gen3TileShape's os.getenv is not the game's: set probes from the driver (M.probe), not from env vars inside lib/.
Rules: R-22

### L-87 Interior back wall: stair doorway cell and the tiles beside it were never drawn (grey gap)
Cause: Littleroot house 2F's stair doorway (tile 532/114 with 524 above) was neither a roomWall nor drawn by Gen3Stairs.appendWall (it returned early: 'the wall art already shows this doorway'), so the shell showed grey between the two yellow frame posts (Petya 2026-11-09, trailer stills: 'the door to the stairs is missing, the top is still grey; the backpanel downstairs isn't filled'). On 1F the wall left of the stairs stands one row lower in the map (rows 1-2, black above) and tiles 623/621 were flat, 622 only drew its lower half, so a band stub floated at floor height. Judged from one camera (L-86) this looked fixed.
Fix: Gen3Stairs.appendWall draws the 2F doorway tile on the wall face (z+16, 0..16) and Gen3TileShape.adoptTops adopts the tile above it; Gen3Stairs.flatten gives the 1F notch cells c.wallArt (top tile -> 16..32, base tile -> 0..16, 4 px of frame post trimmed with u0/u1); Gen3Scene draws c.wallArt as a quad at c.wallArt.front; InteriorDiorama.paintWall paints remaining flat collision-7 non-void tiles in the two rows above a shell face at (top+2)*16, and in home-theme rooms the wall behind furniture takes the row's nearest plain wall tile (labs and shops keep the shell colour: a fill there showed as a beige patch on grey). Sweep of all 328 rooms: 87 rooms change, 0 errors, no new z-fights. Rooms whose shell back sits at the top row (Dept Store, Safari entrance, Cycling Road gates, Herb shop: wall rows are floor fills) are NOT covered.
Rules: R-22

### L-88 QA shell loops in zsh: an unsplit variable made rm -rf /tmp/ (wiped every scratch folder)
Cause: Bash tool runs zsh: `for r in "1 130 mc1"; do set -- $r; rm -rf /tmp/$3` does not word-split $r, so $3 was empty and the command was `rm -rf /tmp/`; three runs deleted every user-owned scratch dir in /tmp (t28 sweep scripts, task21-24b shots, /tmp/cov, other sessions' /tmp/t31 and /tmp/t32/src; nothing in git, no APFS snapshot to restore).
Fix: Run QA batches from a bash script file (side-session-notes/<id>/run_qa.sh pattern: #!/bin/bash, ${1:?}, refuse any outdir not matching /tmp/?*), never build an rm -rf path from a loop variable, and give tools/qa_tryp.sh a real FILES argument ("" for none, not "-").

### L-89 Concurrent sessions edit the same mod/wilds files: qa_tryp and install take the whole working tree
Cause: tools/qa_tryp.sh copies the named files from the working tree and tools/install.sh rsyncs all of mod/, so another session's unfinished hunks (Hoenn town Pokemon in wilds/lib/gen3/init.lua, shop walls in InteriorDiorama.lua) ride along into a QA run or an install, and a plain git add of the file commits them.
Fix: Before committing a shared file run git diff on it; stage only your hunks (git diff -U3 file > full.patch, keep your hunks, git apply --cached), and hold the install until the other work is committed or QA-checked.

### L-90 Interior back wall: shop-type rooms (shop tileset, stair doorway in row 1, general facility) had a bare shell wall and wall rows lying on the floor
Cause: Rooms of the building__shop tileset other than Marts (Dept Store 1F-5F, Safari Zone entrance, Cycling Road gates, Herb shop) were missing from the shell-back list in InteriorDiorama.profile (theme 'home', so no MART match), so the wall rows were flat floor tiles in front of a beige shell. Rooms with a stair doorway in the second wall row (Dept Store, Weather Institute, Stern's Shipyard, Space Center, Aqua Hideout, Mt Pyre, Devon Corp, Rustboro flats) have the shell face at (top+1)*16 (the doorway rule), which paintWall skipped, and door/elevator/panel tiles (collision 114/147/144) were never wall art in any room (Pokemon Center 2F doors, Battle Tent and Contest lobby doors, Trick House end). Found by a gap probe over all 328 rooms (unpainted flat cells in rows top..top+1), not by looking at one room.
Fix: InteriorDiorama.profile: secondary 'shop' moves the shell back to (top+2)*16 like Marts. InteriorDiorama.paintWall has two modes by lift = face - top*16: 32 as before; 16 (the doorway pulled the face one row forward): row top (and indoor columns there) become wall art on the face, the base row in front of the face becomes floor (groundMid = plain floor tile two rows on, else a neighbour's, else the profile floor) with its art on the face; furniture in the base row of home-theme rooms gets the plain tile of its row. The wall predicate is any flat cell with collision not 0/255 (door, elevator, panel included), stairs flights and wallKind doorways stay 3D. Sweep of 328 rooms: 76 rooms change, remaining gaps 0 (only void/255 cells), 0 fallbacks, no errors; before/after sheets /tmp/t31. Gap probe recipe: wrap InteriorDiorama.paintWall in the trailer driver and list flat cells of rows top..top+1 with no wallArt/prop/stairs/column.
Rules: R-22

### L-91 Wilds presentation: one-frame front-pic species (27 without HGSS art) crashed Presentation.apply and the leaked push dropped the 3D scene to 2D
Cause: Actors.front registers a one-frame sprite (24x24) for the species without HGSS art; Presentation.apply copied nine frames from every sprite, so draw got spr.quads[1..8]=nil on each S.update step. The error skipped love.graphics.pop, every failing step leaked one push('all'), and after ~127 steps Voxel3D hit 'Maximum stack depth' and the scene fell back to 2D (Route 120 seed 54). Task 32 only checked that P.sprite resolves an id for 386/386, never the apply pass, so it went unseen.
Fix: apply repeats frame 0 (spr.quads[i] or spr.quads[0]), builds the nine-frame copy inside a pcall that always pops, and keeps the source sprite if the copy fails. em_extras_driver runs S.update over rows of all 386 species and fails when any sprite is not nine frames or the pass raises (control without the fix: the 27 species fail; with it 386/386). A shared draw pass over a sprite sheet must not assume the frame count, and a push needs a pop on every path.

### L-92 Filling window boxes in the glass texel mask lights unrelated quads of model buildings
Cause: BuildingVoxels quads each sample ONE shared swatch texel (px,py) of the composed picture, so a texel inside a window box is also read by other quads (Petalburg gym sign letters, frame lines); lighting every texel of a pane bbox (GlassMask fill + merge of small comps) lit those and left Rustboro arched windows unchanged
Fix: Never widen the texel mask; give the pane-box quads their own twin texels (copies of their colour appended as extra picture rows, marked in the mask via m.twins) so only those quads light

### L-93 Night windows of model buildings lit only part of the pane (Rustboro '5' shapes)
Cause: The pane art holds dark slate reflections (66,74,107) and grey streaks next to the light glass; only the glass colour was in the mask, and model quads share colour swatches so the mask cannot be widened per texel (L-92). The same slate is the sash bar of house windows.
Fix: BuildingVoxels.twinPanes: per wall plane, box the lit quads (gap 2, max 24 px); unlit bluish quads (b>=g-4, b>=r, lum>=55) inside a box get a twin texel in extra picture rows, listed in m.twins for GlassMask; a column or row of the box without any glass is a sash bar and stays dark. Day picture unchanged (pixel diff), 8 night towns checked.

### L-94 Grass plateau dropped as a bare green wall; Lilycove beach had a 2-course sand spike
Cause: c.floor.bareDrop is never set since the height maps (52e02fda), so a floor drop used the floor's own top tile; the Lilycove JSON had the ledge corner one cell off ((41,34) E1:2, (42,34) SW)
Fix: Gen3Scene drop wall: a grass top (Gen3Blocks.grassTop) on a height-map cell dropping 8 px or more takes Gen3Blocks.ledgeFaceUV (nearest rock face); JSON corrected and rebaked with tools/heightmaps.py. Not swept over other maps yet when written.

### L-95 Route 112 cable-car poles lay along the rock slope
Cause: Only foot tile 0x264 was pinned to plain ground; shaft/head tiles 0x254 0x255 0x25C 0x25D and foot 0x265 (lavaridge) kept their baked pole art draped on cliff cells, and the west pylon (4,17) was missing from Gen3CableCar.MAPS.
Fix: Pin all six mids to poleFoot (plain ground) in Gen3EmeraldShapes and add pylon {4,17,15,9}; the model pole stands upright.

### L-96 Lavaridge onsen rim stones were big domes on top, small cobbles at the sides
Cause: Rim tiles (PINS.lavaridge 'rim', kind=rock) went through Gen3Cave.rockHull, which keeps the largest blob of non-ground pixels (nearly the whole tile) and builds ONE 16 px ellipsoid per tile; the art has two ~8 px stones per tile, and the side wall is the flat art, so tops looked twice as big as the sides.
Fix: shape.stones=true on the rim: Gen3Cave.stoneMasks splits the tile into its lit grey stone tops (lum>=.49, neutral grey only: grass, water and sand ground in the tile's transparent edge are not stones, they made teal bumps beside the Pokemon Center; 4-connected, >=6 px, plus a 1 px shade ring) and hullFor builds a small dome per stone (height 1:1 in voxels, own tones).
After: the rim tiles' bottom-layer art (ts.imageData, the 'u' layer) also holds the ground round the ring (sand left, grass right, rock above) and pool water, and the plateau wall stretches the whole tile art (its top row made a yellow/blue stripe). Gen3Cave.cleanTile repaints every non-grey pixel of the rim mids as staggered cobbles and uploads it with tileset_native.flush.

### L-97 Bevelled building corners: the drawing's corner panel is oblique, straighten it per column
Cause: Pokemon Center and Mart art draws the two front corner panels (columns 0-7, 56-63) obliquely: every line climbs 1 px per column outward. The model has real 45-degree stepped corners but painted each corner column with py=63-h clamped at the panel's base, so only the base moved and all lines ran diagonally (seen from the side, not from the front).
Fix: tools/buildings/deskew_corners.py: corner column c (0 outer, 7 at the front wall) takes py=56+c-h for h<25. The original generators (tools/buildings/centermart.py, hf.py) are gone: edit the baked quads (f,x0,x1,h0,h1,z0,z1,px,py,shade) with a script. Same fault, not fixed yet: the porch bevels of the 8 gyms and the corners of the Lilycove contest hall. install.sh takes the whole tree: with another session's unfinished lib file in the tree, copy only your own files to both game folders.
Rules: R-09

### L-98 Lilycove harbor: facade art on the roof, rock mound beside it
Cause: BuildingVoxels.DEEPEN moved the model's y0 up 3 rows but m.tiles (indexed from the box's first row, BuildingModels compose) still started at row 0, so the roof rows were painted with the facade tiles. Gen3Blocks.ROCK_PATCH (a pin-era hack, 2026-11-03) repainted 15 grass cells east and south of the harbor as ramp rock, which the height-map builder then raised as wedges 1-2 courses above the grass.
Fix: deepen shifts m.tiles down by its rows; the roof repeats the corrugated rows without the scalloped back row and lays the red eave (top 8 px of the facade's first tile row, DEEPEN eave=8) on the front edge; top must stay 32 (the export has no wall above it). ROCK_PATCH and rockPatch deleted: the height map already has grass 1 and 0:1 ramps there.
Rules: R-43,R-46

### L-99 Round trees looked like streaky blobs, not the tile's leaf clumps
Cause: VoxelHull.lathe painted each crown voxel with the art row of its own height (plus a row jitter), so the dome's top, which the camera sees most, stretched the top few art rows into rings and streaks and the art's dark lower band sat under the belly, out of sight (Petya 2026-11-10: 'make the trees look more like the original tile drawing pixel art').
Fix: The art looks down on the crown: a voxel m px from the axis takes the art row M.VIEW*m lower (eased so it never passes the lowest crown row) and the art column of the nearest of the four sides (box projection, seams continuous at the diagonals). JIT and the cap row are gone. Try paint mappings offline first: a 150-line Python port of the lathe rendered 4 variants x 6 views in one sheet, far cheaper than QA runs.
Rules: R-09

### L-100 Far trees looked stacked and changed with the camera zoom
Cause: NativeTreeArt.gen3 keyed its card cache by #art and the TOP tile only, so Lavaridge trees {0x210 over 0x218/0x211/0x21A/0x203/0x3B8} shared one card and whichever was built first (scene extent, zoom) decided every tree's art; and Gen3Boundary forced collision 7 on border tiles, so a crown tile (0x210) became a root tree of its own (crown over crown) above the tree below it (Petya 2026-11-10: 'sliced/stacked trees in the distance').
Fix: The card id lists every tile of the art; Gen3Boundary gives crown (over) tiles of Gen3TreeStamps.GENERAL collision 0 like the map does, so only the trunk tile roots a tree. Compare QA at zoom 0 and -2 with EM_TOUR=1 level 7: both must give the same trees.
Rules: R-23

### L-101 Pokemon Center roof: slotted hump on top read as sliced slabs
Cause: The baked model (data/buildings/pokemon_center.lua) extruded the roof art's skyline into a hump h37..44 over x17..46 with six 1 px slots down to h37 at the art's dark lines; from a low camera the slots' tan side faces looked like loose slices (Petya: 'sliced ridges').
Fix: tools/buildings/center_roof.py closes the slots only: a slot column rises to its lower neighbour, the faces inside the slot go, front/back faces get py=59-h. The hump stays (Petya 2026-11-10: 'the hump should stay, it should be solid'); a first try that flattened the roof was wrong. All Centers share this model; the Mart has no hump.
Rules: R-09

### L-102 Mossdeep rocks: teal slivers on rock tops and see-through hairlines between rock faces
Cause: Two things. (1) Gen3Blocks.append gives a FACE-band cell its own tile as lid; ledge tiles (0x070/0x078/0x088...) carry a grass strip and a grey foot shadow along an edge, which lay on the rock top as teal/grey slivers. (2) Rounded faces of one cell cut their fillet at heights that depend on their own drop (3 segments of R=min(4,drop/2)), so two faces meeting at an edge had different vertices along a curved edge: hairline cracks showing the sky through the hollow rock.
Fix: Gen3Blocks: a FACE lid whose tile is dirty (impure>PURE or >1% neutral grey) takes the most voted clean tile of the cells around it (ledgeFaceUV lid mode votes n.mid; also in appendRamp). face() cuts every face at the same offsets below its top (FILLET_CUTS) plus courses and breaks, and reaches SEAM=.25 px past its ends and under its foot; the lid reaches SEAM past dropped sides. Found by removing the lids in a QA_SRC copy (sky showed) and dumping the tile art from a driver (scene.debugRaw(x,y).ts.imageData). The grey strips left on step tops (52,26 and 56,28) were Gen3Blocks doorAt taking plain rock foot tiles (0x091, grey foot shadow) for cave doorways and painting the lid with a patch of that shadow; a survey of 14 maps showed it fired on ~60 rock tiles. doorAt now needs darkHole (tile pixels x7-8,y12-14 lum<.25); real doors kept: fallarbor 0x259, rustboro 0x09F, dewford/mauville 0x064, lavaridge 0x274/278/27A/27B/27C. Not checked close up: each real door after this change. grey() counts every pixel that is not warm rock (b>=r-.03).
Rules: R-29

### L-103 Sky crack at ramp wall edges
Cause: Gen3Blocks.rampWall walls had no overlap with neighbours (1 px sky at Sootopolis wedge)
Fix: reach 3*M.SEAM past true ends, under the foot, over the lid

### L-104 Grey slice and sky hairlines at cave entrances
Cause: Gen3Mass.door drew the whole threshold tile (grey step rows) flat on the floor; lids beside a higher wall ended exactly at its plane
Fix: door() crops to the tile's dark middle (.3-.7); lid reaches 1 px into a higher neighbour (Gen3Blocks ins)

### L-105 Cave door notch through the cliff
Cause: Gen3Blocks.lowerArches dropped the doorway cell to the threshold height, so the opening became a slot through the whole cliff; darkHole missed openings with a grey foot line (Route 111 tile 0x091)
Fix: Doorway cell keeps wall height (c.doorArch): south face = own tile (opening) one course, tile above (arch top) next course, rock above; floor-level doorways raised to the rock behind; darkHole also tests rows 8-10. M.DOOR_RECESS=true restores the old notch. Petya 2026-11-19: 'een tegel opening met daarboven een soort boogje'

### L-106 trailer.sh records old code unless EM_FILES names the changed lib files
Cause: tools/trailer.sh runs qa_tryp.sh, whose QA copy takes mods/ from main QA and only adds the lib files you name
Fix: EM_FILES="Gen3FlyOver.lua Gen3FlyPath.lua" tools/trailer.sh ... (2026-11-28: the Fly landing fix looked unchanged)

### L-107 Overview camera shows sky on high ground (levels 1-5)
Cause: Gen3Scene sets R.orbitGround only for its own viewProjection call; Voxel3D.begin calls viewProjection again after it is nil
Fix: keep the ground height until begin has run; check a camera change on Ever Grande City (18,6) and Mt. Pyre Summit at level 3 and 5, not only on flat maps

### L-108 active=true and fallback 0 do not prove a good picture
Cause: the sky-only views of Ever Grande City passed every automatic check of the sweep
Fix: look at the contact sheets of a sweep (grid of all maps) before calling it clean

### L-109 Map.load in a QA driver is not a door
Cause: a jump has no fade: 2D flashes, a held old picture and the Slateport 2D fallback (engine keeps 4 tilesets) showed up that a real door hides
Fix: time doors and crossings by walking with the key held, one game at a time, EM_SETTLE=900

### L-110 QA_ENGINE is needed to test another engine
Cause: /Applications/gen1recomp.app always runs the payload in <profile>/updates (0.4.0); on 0.4.13 a minimised window draws nothing
Fix: QA_ENGINE=gen1recomp-0.4.13 tools/qa_tryp.sh; compare shots at the same time of day, the light follows the real clock

### L-111 Lua memory grows 0.9 MB per map load
Cause: a __mode='k' cache whose value refers to its own key (cells, layout) is never freed: LuaJIT has no ephemeron tables
Fix: never store the key in the value (closures count too) or keep a small fixed number of entries; check with EM_GC=1 and the same maps in a loop

### L-112 Hitches while a scene streams
Cause: LuaJIT garbage debt, not one slow function: all allocation since the last step is paid at once by the engine's per-frame collectgarbage('step',1), 50-100 ms.
Fix: BuildBudget.collect() stops the collector and does small steps each frame. Measure hitches with ONE game running: a second game gave false spikes of 120-430 ms.

### L-113 Battle camera and giant Pokemon
Cause: Moving the camera back for Kyogre or Rayquaza puts it inside trees; every stage candidate then fails the sight test.
Fix: Widen the field of view (Gen3Battle.fit returns fov), keep the distance.

### L-114 Judge a battle picture at the moment the text is on screen
Cause: The trainer on the bottom edge looked right in one frame, but the text ran through the face and the cut showed while the trainer walked out.
Fix: Take a picture every 20 frames of the battle start (tools/drivers/em_review_trainer_driver.lua), in a narrow and a wide window.

### L-115 QA_ENGINE: first run on a fresh copy tests an old mod
Cause: A fresh p5-p8 copy is cloned from the engine's base profile, which holds old mods; only an existing copy was synced from main QA.
Fix: tools/qa_tryp.sh syncs the mods after every clone with QA_ENGINE. If a test shows old behaviour, compare the mod files in the copy first.

### L-116 Python sum() is not a plain sum
Cause: Since Python 3.12 sum() of floats corrects rounding errors (Neumaier), so a Lua port with a+b+c differs in the last bit.
Fix: Port it with the same correction (sum3/sum4 in mod/models/hoenn/hsd.lua), and compare the output byte for byte.

### L-117 A thread that still runs breaks the way back to the launcher
Cause: Closing the game restarts LOVE; a running or waiting thread keeps love.filesystem alive: 'Failed to initialize filesystem: already initialized', exit 1.
Fix: Every long thread gets a stop: registerProcessShutdown in src.core.SessionLifecycle (0.4.0 and 0.4.13) that tells the thread to stop and calls thread:wait().

### L-118 love.filesystem in the mod is not the real one
Cause: The mod sandbox gives a shim: writes go to a private store, io is absent. A love.thread has the real love.filesystem and io.
Fix: Do real file work of the mod in the thread (mod/models/hoenn/worker.lua); the mod reads the result with mod:list and mod:read.

### L-119 Torkoal invisible in battle, veils of triangles at Swellow and Deoxys
Cause: Colosseum packs made before 2026-12-16 placed a mesh with a rescued bone scale but divided by the near-zero one: corners saturate at +-32767 and the Torkoal header height is 1031033
Fix: hsd.lua/colo2dsm.lua use shapeScale; pack.lua repairs old packs while reading. Check a converter change with the header height AND a battle picture

### L-120 A driver sees no Stadium 2 model (model pack unavailable)
Cause: qa_tryp.sh restores the mods at every start: made sprites and hand-placed packs are gone, the Stadium 2 models unpack again
Fix: Wait in the driver for ex.status().state=='ready'; copy extra packs at the start of the driver

### L-121 Menu icons as overworld sprites lost their size (Charizard = Charmander)
Cause: The icons were scaled by whole pixels of the 2 px per unit copy, so only three sizes were possible
Fix: Draw the icon's own pixels and give the copy its own scale: spr.hd.unit = world units per pixel (presentation.lua pair, Gen3Scene actor)

### L-122 Menu icons blinked every 5 s when there is no 3D model
Cause: The sheet code asked for the missing model again every 5 s and showed nothing while it waited. The test replaced Sheets.get by a stub, so it never ran the real 'no model' branch.
Fix: Keep the icon while it asks again (missing[name] in sheets.lua). Test 'without models' with a profile that really has none: QA_ONLY=emerald or QA_ONLY=stadium with tools/qa_tryp.sh; em_extras_driver.lua knows both.

### L-123 A program with a space in its path exits 0 and prints nothing under perl exec
Cause: perl's 'exec @ARGV' with ONE argument is handed to the shell, which splits 'Emerald 3D.app' at the space; the run looked like a clean exit of the packed app
Fix: exec {$ARGV[0]} @ARGV; an empty log with exit 0 means the program never started

### L-124 Scenery between the outdoor maps (worldfill) is computed, never drawn or traced
Cause: the first fill was traced from a fan map of someone else, so it could not be in git or in a release; a player without it saw other map edges than Petya
Fix: tools/drivers/em_worldfill_driver.lua gives each empty cell the kind (forest, rock, sea) of the nearest map edge and the border trees of that map; run it again when map positions change

### L-125 Black band at the top of a room's back wall
Cause: the top wall-row tile carries 2-4 pure-black pixel rows of GBA void above the room
Fix: Gen3TileShape.blackTop finds them; Gen3Scene trims them like trimTop. One black row is an outline, half a tile is a doorway: leave those

### L-126 Secret base walls six tiles high
Cause: cave-type maps (mapType 9) get wall height max(field height)+64 in InteriorDiorama.forMap
Fix: profile.headroom (32 for secret bases); changing only the default height does nothing

### L-127 Setting a height on wall cells in a heightmap JSON did nothing
Cause: tools/heightmaps.py ignores type 'wall'
Fix: set type 'flat' with the height (Sky Pillar back walls)

### L-128 Sky Pillar entrance on Route 131 was a flat black square on sand
Cause: the map script always swaps in layout 319 (setmaplayoutindex) with the island; the heightmap was drawn for the base layout (sea)
Fix: heights for the alt cells in the map's JSON, and Gen3Elevation.ALT_PINS rect: pins there count only on swapped (overridden) cells, so the unswapped neighbour view stays flat sea. Decode alt layouts from native/layouts/alt_<id>.mid

### L-129 Cave door drawn as a slit through the whole wall
Cause: The heightmap marked the door cell and the cell above it as props at floor height (o0), so the wall had a one-tile gap up to the top (13 doors in Seafloor Cavern, Marine and Terra Cave). A door one level above the floor in front (Ever Grande 18,41) or on a half-level face (Route 114 8,63) also looked wrong: a tall dark slot or a flat dark block.
Fix: The door cell is the wall's face from the floor in front (N<h>:<h+1>), the cell above the next face (N<h+1>:<h+2>); Gen3Blocks then draws the arch with rock above. sethm.py writes JSON values, and heightmaps.py lifts some maps (Seafloor Room 3 by 2): compare the baked value with hm.py after baking. /tmp/slots.py-style scan: warp cell flat, W and E higher, N not higher.

### L-130 Screen asleep: every LÖVE run hangs after one frame
Cause: When the Mac's screen sleeps (pmset UserIsActive 0, e.g. early morning) love.graphics.present blocks. The game calls love.update once and then hangs, so QA, launcher kit and sweep runs print nothing and die at the perl alarm (exit 142; buffered stdout is lost). It looks like an app or LÖVE fault but is not.
Fix: Run caffeinate -d -u -t 900 & before the runs (wakes the screen, ends itself). Check with scratch/launcher/headless.lua: [first update] and then nothing means the screen is asleep.

### L-131 install.sh said 'Het spel draait' while no game was open
Cause: pgrep -f MacOS/love also matches a shell whose command text contains that path
Fix: compare the comm field of ps, not the full command line (tools/install.sh)

### L-132 Hot code swap gives false faults: reload the whole state, not the modules
Cause: Swapping mod/lib modules in a running game while some modules stay loaded leaves shared tree meshes with an old atlas: big trees got a wrong picture, and pictures looked like new faults
Fix: tools/em_server.py gives every code change a fresh Lua state in the same process (love.event.quit('restart'), 4 s); a mod that does not load returns its error, never a flat picture

### L-133 Every hop was twice as high as in the 2D game
Cause: spriteYOffset already holds the jump; Gen3Scene added jumpSpriteY() to it
Fix: playerRise() takes one or the other, like the engine's field_view.lua

### L-134 Stripes on the face of a 3D Pokemon (Kecleon, Torchic, Plusle)
Cause: The converted Colosseum pack loses the material scale of an eye/mouth strip
Fix: pack.lua FACE_FRAMES keeps the first frame (32 or 64 rows)

### L-135 A mod module silently sees nil for a loaded engine module
Cause: package.loaded in mod code is not the game's own table
Fix: require('src.core.game3.X'); run_tests.sh reports package.loaded in shipped files. A hook that never ran is new code once it does: look at it in the game (the battle wipe fell back to the flat map)

### L-136 Shiny colours by the difference alone give olive in place of silver or gold
Cause: The models of the Colosseum disc have other tints than the pictures in the ROM (Metagross teal, picture blue)
Fix: lib/shiny.lua: pairs of colours from front and front_shiny; find the colour by hue, and at a large change take the shiny colour itself, not the difference

### L-137 A flat floor tile has one height on the whole map
Cause: A cave floor tile (0x228) had ramps and heights 0 to 1.5 in the solved heightmaps, so the flat floor showed a dark staircase
Fix: One floor metatile = one height: list the cells of that metatile per map (tools/gridscan.py maps), set them all to flat 0; do not patch single cells

### L-138 Underwater maps are pits: exact corners from the tile art
Cause: The pins only read the south rims (0x20x-0x22x) of the seabed as edges, so the pits of the dive maps came out as raised rims
Fix: Under water the north rims (0x21E/0x284 bands) and the dark tile families are edges too: every darker family lies one or more courses lower. The 12 maps are exact: q tokens with four corners, no repairs (Gen3PinData). In STEPS mode c.ramp is nil: use c.arrow and c.base

### L-139 Trousers under a battle torso look loose
Cause: Trouser tops were 2-4 px wider than the shirt hem, and an arm outline went out-in-out; at game size both read as broken. The legs were judged alone, not with the torso.
Fix: Draw trousers as one body between four smooth contours that start one pixel inside the hem; draw an arm as one straight taper. Judge torso and legs together, enlarged.

### L-140 LOVE 12 (iPhone) draws 3D wrong with shaders of LOVE 11.5
Cause: Own vertex attributes get places from 0 and hit VertexPosition/TexCoord/Color; in a canvas y of the clip space points up.
Fix: Make every shader with own attributes or an own matrix through mod/lib/NewShader.lua (make); mod/tests/new_shader_test.lua checks it.

### L-141 3D Pokemon do not fit in the pixel world
Cause: Model textures are greyer than the sprites (Vigoroth), smooth shading and no outline; birds played one half of a beat back and forth; the depth of field blurred birds against sharp clouds; long bodies stood in furniture.
Fix: One pass for field, battle and legends (Gen3FieldPixels, UNIT 1/3): colours of the battle picture (BodyPalette, gain), outline. Flight = one whole beat of the clip (sheets.FLIGHTS first,len; drift closes the loop), then a glide; banking (M.BANK); TiltShift spots keep birds sharp; room() steps back from walls.

### L-142 Shaders: OpenGL ES (Android) reads pixel numbers at medium precision
Cause: The pixel stage defaults to mediump and lowp samplers; world positions and depth lose their digits. The Mac never shows it, only a phone or the emulator does.
Fix: Make every shader through NewShader.make: it names the precision. Look at a new shader once in the emulator (app/build_android.sh).

### L-143 Phones have no Lua JIT: heavy per-frame loops cost 5-10x more
Cause: LuaJIT is off on Android arm64 and absent on iPhone; per-frame tables and nested loops that the Mac hides take most of the frame.
Fix: Flat loops, cache per species or per bone, no tables per frame; long jobs (the 251 models) go to worker threads (export_pool.lua: 2 on a phone), which took minutes at 8 fps down to 30 s.

### L-144 Haze per vertex bends on long quads
Cause: Fog worked out at the corners of a quad of many cells is wrong in the middle, seen as a band in the distance on a tall screen.
Fix: Work the haze out per pixel from the distance to the eye (Voxel3D.lua airFog).

### L-145 A battle on a standing screen lost a Pokemon at the side
Cause: camera.fov in a battle belongs to the native 3:2 frame, not to the whole picture.
Fix: Gen3Battle.pictureFov(fov, vw, vh) turns it into the field of view of the picture; M.fit measures with the shape of that picture.

### L-146 On a phone the repeated sends of the same shader values and of posed points cost more than the drawing
Cause: No JIT on phones: every love call per figure per frame counts
Fix: Send a value only when it changed (DrawUniforms give), pose on the graphics card, no closures in the draw loop

### L-147 A full garbage collect at 256 MB probably gave the hitch of 1.5 s on entering a town
Cause: The engine forces a full collect at its ceiling; our scenes keep 350 MB alive
Fix: BuildBudget collects in small rounds of 1-2 ms; the app raises the ceiling to 512 MB on phones

### L-148 A speed profile of the world measured a battle
Cause: A trainer saw the player, or the battle of the last test was still on
Fix: Switch the sight of trainers off and print Battle.isActive() with every number; measure wall time, not instructions

### L-149 The lint skipped the end of four files without saying so
Cause: awk in a UTF-8 locale stops at the first byte that is not UTF-8
Fix: run_tests.sh sets LC_ALL=C; after a change to the lint, put a misspelt name at the end of a file and see it reported

### L-150 Tests ran on another engine than the one in the apps
Cause: install.sh and build_release.sh named gen1recomp/, a checkout of 0.3.52
Fix: Tests use gen1recomp-0.4.20; at a new engine tag (app/assemble.sh) change the folder in install.sh, build_release.sh and both run_tests.sh

### L-151 The kept shadows were drawn in every frame in towns with moving tiles
Cause: The engine has two pictures of each tileset (ts.image/imageAlt, overImage) and swaps them at every step of the water, so comparing the picture always says changed; tileset_anim.counter stays 0 on Emerald and says nothing
Fix: Compare the tileset (ts) for the lower picture, whose outline never changes; compare the picture only for overImage (flags, steam). Test: mod/tests/kept_shadow_test.lua

### L-152 A key made of tostring(object) finds the wrong thing later
Cause: The text of a table is its address. When the table is gone a new one gets the same address, so the cache gave the mesh of another sprite, and nothing in it was ever freed.
Fix: Use the object itself as the key of a table with weak keys (Gen3Scene meshesOf), and release the meshes in M.release.

### L-153 The 3D flowers never moved: tileset_anim.counter is always 0 in Emerald
Cause: Emerald tiles move in TilesetAnim.stepRse, per bank (TilesetAnim._pairs[pair].banks[i].frame); the counter belongs to FireRed. The picture of the plants was made once and kept.
Fix: Gen3Outdoor.image follows bank.frame of the banks that hold a plant and pastes only those 16x16 tiles in the same picture, so the kept shadows stay valid.

### L-154 Gen3Scene is split: where the pieces went
Cause: One file of 3486 lines built, drew and placed everything
Fix: Cells: Gen3BuildCells, pieces: Gen3BuildPieces, walls: Gen3BuildWalls, batches and meshes: Gen3BuildScene, figures: Gen3Figures, dust and emotes: Gen3FieldEffects, the shown scene: Gen3Shown. The probe is now Gen3Quads.probeBox / probeY. The vertex count of a map depends on the maps built before it (Pacifidlog, Route 131-133): compare old and new code in the same order from a fresh game

### L-155 Pixel look of a 3D body: work per texel, not per screen pixel
Cause: At level 7 a texel covers many screen pixels and each one ran up to five cells of four samples and fifteen colours
Fix: Draw the look into a small sheet with one pixel per texel, then enlarge it (Gen3FieldPixels): Petalburg 3.4 -> 1.2 ms. A smaller copy of the frame gave no gain (measured)

### L-156 Apple refuses the iPhone build after 'sent'
Cause: LOVE 12 names the camera and Bluetooth, so Info.plist needs NSCameraUsageDescription and NSBluetoothAlwaysUsageDescription; a refused build never shows in /v1/builds
Fix: Both texts are in app/ios/Info.plist; read the state and errors in /v1/apps/<id>/buildUploads after every upload
