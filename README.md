# Emerald 3D

Pokémon Emerald rebuilt as a 3D voxel world. You walk the same Hoenn, but the maps stand up in three dimensions,
with a camera you can turn. A free app for Mac and Windows, and also a mod for gen1recomp, the Gen 1-3 native
recompilation engine that it is built on.

**Version 0.3.2.** The whole of Hoenn is in 3D, every Gen 1-3 Pokémon walks the overworld, and 3D battles work.
Project page: <https://petyabouianov.com/emerald-voxel> · Code: <https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod>

**Trailer:** <https://petyabouianov.com/emerald-voxel#trailer> (gameplay, recorded in the game)

| | |
|---|---|
| ![Fortree City and its treehouses](https://petyabouianov.com/images/projects/emerald-voxel-shots/e3d-fortree.webp) | ![Wild Pokémon in the tall grass of Route 120](https://petyabouianov.com/images/projects/emerald-voxel-shots/v4-wild-pokemon.webp) |
| ![Walking up to a cave entrance on Route 116](https://petyabouianov.com/images/projects/emerald-voxel-shots/v4-cave-door.webp) | ![Inside Rusturf Tunnel](https://petyabouianov.com/images/projects/emerald-voxel-shots/v4-cave-inside.webp) |
| ![Flying on Charizard above Lilycove City](https://petyabouianov.com/images/projects/emerald-voxel-shots/e3d-fly-lilycove.webp) | ![A 3D battle drawn in game pixels](https://petyabouianov.com/images/projects/emerald-voxel-shots/v4-battle-pixels.webp) |
| ![The river of Route 119 from above](https://petyabouianov.com/images/projects/emerald-voxel-shots/e3d-route-119.webp) | ![Rustboro City at night, with the street lamps on](https://petyabouianov.com/images/projects/emerald-voxel-shots/e3d-rustboro-night.webp) |

## What it does

- **Voxel overworld.** Routes, towns, buildings, caves and interiors are built from Emerald's own tiles, block by block.
  Heights come from height maps checked tile by tile (165 maps), so cliffs, stairs and caves follow the art.
- **Free camera.** Several camera levels, from the classic overview to a close orbit and first person.
- **Pokémon in the overworld.** Wild Pokémon walk the routes and follow you as you move, and your lead Pokémon follows you.
  Birds circle in the sky, and Pokémon wander the towns, houses and Pokémon Centers.
- **All 386 Pokémon.** The option *Every Pokemon* (on by default) adds Gen 1-3 species, Kanto and Johto too, to the wild
  pools, and *National Dex* unlocks the National Pokédex from the start. Turn either off for plain Emerald.
  The nine starters can turn up, rarely, on any route, cave or water with wild Pokémon.
- **Rooms with real walls.** Indoor back walls, clocks, pictures, stair doorways and shop shells are drawn in all 328 interiors.
- **Day and night.** The sky follows your computer's clock: sun, moon, and street lamps that come on after dark.
- **Cinematic Fly.** HM Fly lifts into an aerial camera over the whole region.
- **No border flash.** Neighbouring maps are built before you reach the edge.
- **3D battles.** Pokémon #1-251 use Pokémon Stadium 2 models and #252-386 use Pokémon Colosseum models,
  both made from your own game files.
- **Trade and battle with people near you** (new, see below). On the same Wi-Fi or hotspot, between computers and phones.
- **Ten more games in the same app.** Red, Blue, Yellow, Gold, Silver, Crystal, Ruby, Sapphire, FireRed and LeafGreen
  play in their own 2D. Only Emerald is in 3D.

## Install

You need your own **Pokémon Emerald** ROM (USA/Europe version).

1. Download the app: [Mac](https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/releases/latest/download/Emerald-3D-mac.dmg)
   or [Windows](https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/releases/latest/download/Emerald-3D-windows.zip).
   There is a first test version for [Android](https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/releases/latest/download/Emerald-3D-android.apk) too.
2. Open it and drop your Emerald ROM on the window. The app unpacks it once, in a minute or two.
3. Press **Play**.

Optional, for 3D models of the Pokémon: drop your own **Pokémon Stadium 2** ROM (#1-251) and **Pokémon Colosseum**
disc image (`.iso`, `.gcm` or `.ciso`; #252-386) on the same window. For `.rvz`/`.nkit`, use Dolphin's *Convert File* to an
ISO first. Without them the game uses Emerald's own 2D sprites. More help: the
[guide](https://petyabouianov.com/emerald-voxel/guide/).

Windows warns about an unknown publisher, because the app is not signed there: *More info*, then *Run anyway*.

On Android, open the `.apk` on the phone and allow your browser or file app to install it. It has only run in an emulator so far,
not on a real phone: please [open an issue](https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/issues) if something goes wrong.

### As a mod in gen1recomp

Download `emerald_3d_voxel_mod-0.3.2.zip` from the [releases page](https://github.com/DJMAccie/pokemon-emerald-3d-voxel-mod/releases),
unzip it and copy the single folder `emerald_3d_voxel_mod` into the game's `mods` folder
(macOS: `~/Library/Application Support/pokemon-love2d/mods/`). Tested on gen1recomp 0.4.20. The game asks for Stadium 2 itself;
a Colosseum disc image goes in `mods/emerald_3d_voxel_mod/baseroms/`.

**No ROMs, game data or Nintendo models are included or ever will be.** The models and maps come from files you supply.
This is an independent fan project, not affiliated with Nintendo, Game Freak or The Pokémon Company.

## Play together

There is no server to run and no account. The app of one of the players is the meeting place, and another one takes over when that player stops.

1. Get on the same Wi-Fi, or let one phone make a hotspot. Everybody opens the same version of the app.
2. Press **Online** in the launcher, or START > ONLINE in Ruby, Sapphire, Emerald, FireRed and LeafGreen. The apps find each other in a few seconds.
3. Choose TRADE, BATTLE or UNION ROOM in that menu. In Red to Crystal you walk to the Union Room, upstairs in a Pokémon Center.

A friend who is somewhere else can join with a code, when your router lets the app open a door. Not every router does.

**Friends in your world.** Is a friend online and on your map or the one next to it, then you see them walk there, with their name and their Pokémon behind them. Stand next to them and
press A to trade or battle. Emerald, Ruby and Sapphire see each other, and so do FireRed and LeafGreen. Online stays on until you choose *Go offline* in the launcher.

**Never lose your adventure.** Does your phone close the app, or do you close the window without a SAVE, then the launcher offers *Go on where you stopped*. And *Games > Saves* has the last
save of each earlier day, 5 in all, also the one of a brother or sister who started a NEW GAME over it.

**Wonder Trade** works alone, without a connection: give a Pokémon away and get a random one of about the same level back. For now the game makes that one itself; it does not
come from another player. START > ONLINE > WONDER TRADE in Ruby, Sapphire, Emerald, FireRed and LeafGreen, START > WONDER in Red to Crystal. The game is saved at once and there is no way back.

The rules of the games stay: a trade needs at least two Pokémon in your party. Emerald trades with FireRed and LeafGreen only when both players are far enough in the game.
A trade between generations (Red with Emerald) needs a game of the other generation in both apps. A battle does not.
When the player whose app is the meeting place closes it, a battle that is going on stops. A trade is finished or undone afterwards, never half.

This works in our tests with made-up game data, on one computer. It has **not** been tried on real phones, on a real Wi-Fi network or with real ROMs yet.

## Known rough edges

- Playing together is new: see above for what has not been tried yet.
- The Windows app is new and has not been tested on a real Windows PC yet. Please open an issue if it does not start.
- Expect an odd edge here and there on cliffs, coasts and caves.
- A few Pokémon models have small faults (for example Pineco's eye).
- The first visit to a new region can stutter for a moment while layouts load.

## Credits and licence

Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC (https://github.com/bryanthaboi/gen1recomp).

The code in this repository is released under the [MIT licence](LICENSE), except the app in `app/`, which is
GPL-3.0 ([licences of the app](app/LICENSE.md)). The overworld sprites of the Pokémon are
not in this repository: the mod makes them on your computer from your own ROMs. Other third-party notes are in `mod/THIRD_PARTY_NOTICES.md`,
`mod/wilds/THIRD_PARTY_NOTICES.md` and `mod/models/hoenn/` (the Colosseum converter there is GPL-3.0-or-later).

## Repository layout

| Folder | What |
|---|---|
| `mod/` | The mod, installed in the game as `emerald_3d_voxel_mod`: `lib/` and `data/` build the voxel world, `models/` makes the 3D battle models, `wilds/` puts Pokémon in the overworld. |
| `app/` | The app for Mac, Windows and Android, and for iPhone (not released yet): the launcher, playing together (`src/relay/`, `src/nearby/`, `src/link3d/`) and the build scripts. |
| `tools/` | Install and release scripts, QA capture scripts and drivers, height-map and tile-rule generators. |
| `docs/` | Design rules and lessons (`docs/knowledge/`), and the hand-drawn height maps (`docs/elevation/`). |

## Working on the mod

You need a gen1recomp checkout next to the repo (or a path to one) and your own ROMs; see [CONTRIBUTING.md](CONTRIBUTING.md).

1. Edit `mod/lib/*.lua`.
2. Run the tests: `cd mod && tools/run_tests.sh <path-to-gen1recomp>`.
3. Look at the result in a private copy of the game, without touching your real install:
   `tools/qa_tryp.sh "Gen3Blocks.lua" /tmp/shots "{'EM_RUSTBORO_CITY',20,30}" 4`.
   The last line of `/tmp/shots/run.log` must say `fallback 0` (no map fell back to 2D).
4. Install into your game with `tools/install.sh` (close the game first; `--check` only compares).

## Testing the online play

`tools/test.sh` runs every test that needs no ROM; `tools/test.sh all` also lets two players, each in an own process, find each other and really trade and battle,
with cut lines and a host that stops. They need LuaJIT, LuaSocket and LÖVE, and take the engine from its tag. GitHub runs them on every push and every night.

## Building the app

Every script builds from the committed engine tag and your work tree, and writes to `dist/`. The top of each script names what it needs.

| Script | Makes |
|---|---|
| `app/build_mac.sh` | The Mac app. |
| `app/build_win.sh` | The Windows app. |
| `app/build_android.sh --release` | `Emerald-3D-android.apk`, signed with your own key. Without `--release`: a debug build, for tests only. |
| `app/build_ios.sh` | `Emerald-3D-ios.ipa`, not signed: AltStore or SideStore signs it on the player's side. With `--device` and `--team` it installs on your own iPhone, with `--testflight` it goes to your own TestFlight. |

The phone apps are new. The Android app ran in an emulator only, and the iPhone app has not been started on a device yet.
On a phone the world is drawn smaller when it cannot hold 60 frames a second (`mod/lib/PhoneScale.lua`), and the shadows of things that stand still are kept (`mod/lib/ShadowMap.lua`).
