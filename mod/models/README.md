# Battle models (mod/models/)

Reads the 3D Pokemon models out of your own game files and serves them to the world in `lib/`, which draws
Emerald's battles: Pokemon Stadium 2 for #1-251 (all Unown) and Colosseum for #252-386. Nothing of its own is
rendered here; there is no separate battle scene.

- ROM: the game asks once for your own **Pokemon Stadium 2 (USA)** ROM (MD5 `1561c75d11cedf356a8ddb1a4a5f9d5d`) and keeps it in
  the game's `mods/emerald_3d_voxel_mod/baseroms/`. No ROM or disc data ever goes in git.
- Colosseum models: `colosseum/<normal|shiny>/<dex>.dsm` in the game's mod folder (made from your own Colosseum disc;
  `lib/colosseum.lua`), not in git. `hoenn/job.lua` makes them in a thread (`worker.lua`) while the game runs: `disc.lua` reads
  the disc, `hsd.lua` a model on it, `colo2dsm.lua` writes the pack. These are a Lua port of GPL-3 code (`hoenn/NOTICE.md`).
  The Python version they were made from gave the same bytes; it is in the git history (commit 66651327, `hoenn/`).
- Code: `main.lua`, `lib/` (ROM reading, packs, renderer), `workers/`.
- Tests: `tools/run_tests.sh` (engine at `../../../gen1recomp`, ROM from the game folder); every red test is a failure.

## Credits

The research into Stadium 2's formats builds on the decompilation project
[pret/pokestadiumgs](https://github.com/pret/pokestadiumgs).
