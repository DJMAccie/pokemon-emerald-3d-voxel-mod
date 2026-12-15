# Launcher-onderzoek (taak 51, 2026-11-28)

Vraag van Petya: een eigen launcher, zodat een speler alleen zijn ROM importeert en klaar is.
Plus: "compatible met andere launchers, een builder: eigen rom erin, gemodde rom eruit" voor gba-emulators.
Status: alleen onderzoek. Er is niets gebouwd.

Let op: het juridische deel hieronder is geen juridisch advies. Het is een samenvatting van licenties en gangbare praktijk.

## 1. Feiten uit de code

1. **De mod is 100% Lua in gen1recomp.** Alles staat in `mod/` (lib, data, models, wilds) en draait in de LÖVE2D-engine.
   Er is geen enkele wijziging aan de ROM. De 3D-wereld, de camera, de volger, Fly, de gevechten: alles is engine-code.
2. **gen1recomp leest de ROM al zelf.** De speler kiest de ROM in het venster; de importer controleert de SHA-1
   (Emerald 1.0 US: `f3ae088181bf583e55daf962a92bb46f4f1d07b7`), maakt een cache en laat de ROM daarna los
   (`gen1recomp/README.md`, regels 64-102). De ROM-import werkt dus al zoals Petya wil.
3. **De mod installeren is nu de moeilijke stap.** De speler moet een zip uitpakken en een map kopiëren naar
   `~/Library/Application Support/pokemon-love2d/mods/` (`README.md`, Install).
4. **gen1recomp heeft al een mod-installer.** De MODS-tab heeft "Import mod .zip", updates via GitHub Releases
   (`src/mods/ModUpdate.lua:176`) en een tab "Find mods" die een openbare index leest
   (`src/mods/ModIndex.lua`, ingebouwde index `bryanthaboi/gen1recomp-mod-index`, nu 212 mods).
   Onze mod staat daar nog niet in (gecontroleerd 2026-11-28). `mod/manifest.json` heeft al `"github"`.
5. **Stadium 2 gaat al via de engine.** `mod/manifest.json` heeft `optional_imports` voor de Stadium 2 ROM (MD5-controle).
   De engine vraagt erom; de speler kiest het bestand.
6. **Colosseum is de lastige stap.** De speler moet zelf `make_hoenn_models.py` draaien (Python 3, ~2 min).
   Op Windows en op een Mac zonder Python lukt dat niet zonder hulp.
7. **Licentie gen1recomp** (`gen1recomp/LICENSE.MD`): GPLv3 met extra voorwaarden.
   - Term 1: elke afgeleide versie en **elke launcher** moet zichtbaar de credit tonen
     "Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC (https://github.com/bryanthaboi/gen1recomp)".
   - Term 2: **hun launcher is niet vrij.** `LauncherView.lua`, `LauncherSettings.lua`, `OnlinePanel.lua`, `CartLabelArt.lua`,
     `CartShape.lua`, `LauncherMods.lua`, de UI in `RomImporter.lua` en `assets/launcher/`, `assets/labels/` mogen
     niet in een fork of eigen pakket. Een fork moet een **eigen launcher** schrijven, met de credit.
     De import-, controle- en cache-logica in `RomImporter.lua` blijft wel GPL en mag je gebruiken.
   - Gevolg: een eigen app met gen1recomp erin = een GPLv3-fork. De broncode moet openbaar, met de credit.
     Onze mod-code is MIT; dat mag samen met GPL, het pakket als geheel valt dan onder GPLv3.

## 2. Opties

| # | Optie | Wat de speler doet | Werk (schatting) |
|---|-------|--------------------|------------------|
| A | Mod in de gen1recomp-index + "Import mod .zip" | gen1recomp downloaden, ROM kiezen, in "Find mods" op Install klikken | klein: 0,5-1 dag |
| B | Colosseum-modellen in de game zelf maken | in het spel de disc-image kiezen, wachten | middel: 3-6 dagen |
| C | Eigen app (fork van gen1recomp + mod, eigen launcher) | één app downloaden, ROM kiezen | groot: 2-4 weken + onderhoud |
| D | "Builder": `.gba` in, gemodde `.gba` uit (BPS-patch) | patcher draaien, spelen in elke emulator | groot, en zonder 3D |
| E | Andere launchers (RetroArch, EmulationStation, Playnite, Steam) | gen1recomp als "spel" toevoegen | klein: alleen documentatie |

### A. In de gen1recomp-index (aanbevolen als eerste stap)
- Een pull request naar `bryanthaboi/gen1recomp-mod-index` met onze mod (velden: id, title, author, version, repo,
  github, api, profile, thumbnail, summary). Daarna staat de mod in de tab "Find mods".
- Elke release op GitHub moet de zip als asset hebben (dat doet `tools/build_release.sh` al).
- Updates: de engine kijkt naar `releases/latest`. Een nieuwe release komt dan vanzelf bij spelers.
- Juridisch het veiligst: wij leveren alleen onze eigen code. De officiële gen1recomp-app doet de ROM.
- Beperking: de speler installeert nog steeds twee dingen (gen1recomp, daarna de mod), maar zonder mappen te kopiëren.

### B. Colosseum zonder Python
- Nu: `make_hoenn_models.py` + `colo2dsm.py` + `hoenn/addon/` (GPL-3). Werk: de disc lezen en omzetten naar `.dsm` in Lua,
  als job in de engine (gen1recomp heeft `src/mods/Job.lua` en `optional_imports`).
- Daarna kiest de speler de Colosseum-disc net als de Stadium 2 ROM. Hash-controle zoals bij Stadium 2.
- Dit lost de grootste drempel op, voor optie A en C allebei.

### C. Eigen app ("Emerald 3D")
- Een fork van gen1recomp met de mod erin, een **zelfgeschreven** launcher (term 2), alleen Emerald, credit zichtbaar.
- Werk: eigen launcher-scherm (ROM kiezen, Stadium 2/Colosseum kiezen, opties), builds voor macOS en Windows,
  bijhouden met elke gen1recomp-release (die komt vaak; elke update = merge + test).
- macOS: zonder Apple Developer-account (99 USD/jaar) en notarisatie geeft Gatekeeper een waarschuwing.
  Windows: zonder code-signing-certificaat waarschuwt SmartScreen/Defender (gen1recomp heeft dat probleem al, README regel 115).
- Voordeel: één download. Nadeel: veel onderhoud, en we nemen de rol van gen1recomp over voor Emerald-spelers.
- Overleg met de makers van gen1recomp is verstandig voordat we een fork verspreiden.

### D. Builder voor gba-emulators
- Een `.gba`-patch kan **niets** van de 3D meenemen: geen voxelwereld, camera, volger, 3D-gevechten of Fly-camera.
- Wat wel kan, als aparte ROM-hack: alle 386 Pokémon in de wilde lijsten en de National Dex vanaf het begin.
  Daarvoor maak je een hack op basis van de decompilatie `pret/pokeemerald` en maak je daar een patch van.
  Dat is een nieuw project, los van deze mod (C-code, eigen testen). Het deelt geen code met `mod/`.
- Formaat: **BPS**, niet IPS. BPS bewaart een checksum van de bron-ROM en van het resultaat, dus een verkeerde ROM
  wordt geweigerd. IPS controleert niets, en 16 MiB is precies zijn grens (Emerald is 16 MiB: past net, geen ruimte om de ROM te vergroten).
- De builder zelf kan klein zijn: een webpagina of script dat de BPS toepast (er bestaan open-source BPS-patchers),
  na een SHA-1-controle van de Emerald-ROM.
- Advies: alleen doen als Petya los van de 3D een "Emerald met alle 386" wil. Voor de 3D-mod levert het niets op.

### E. Andere launchers
- gen1recomp start met `--game=emerald` direct in het spel, zonder launcher (`docs/guides/launch-options.md`).
- Daarmee kan het als "spel" in Steam (non-Steam game), Playnite, LaunchBox of ES-DE. Een korte handleiding in de README is genoeg.
- Echte RetroArch-core: niet mogelijk; gen1recomp is geen emulator maar een LÖVE2D-programma.
- Handhelds: gen1recomp heeft eigen builds (Linux ARM, Anbernic, Switch). Of de 3D daar snel genoeg is, is niet getest.

## 3. Juridisch (geen juridisch advies)
1. Nooit ROMs, disc-images, BIOS of daaruit gehaalde Nintendo-assets meeleveren. Dat geldt voor de app, de zip,
   de patch en de site. De speler levert alles zelf; wij controleren alleen de hash.
2. Een BPS-patch bevat alleen verschillen. Patches verspreiden is gangbaar in de ROM-hack-wereld, maar een patch met
   veel gekopieerde game-data erin is wel een risico. Houd de patch klein (code en tabellen).
3. gen1recomp-credit in de README, in de app en in elke launcher (term 1). Hun launcher niet kopiëren (term 2).
4. Namen: "Pokémon" en de logo's zijn merken van Nintendo/Game Freak/The Pokémon Company. Geen officiële logo's
   in een app-icoon of titel; houd de disclaimer "not affiliated" zichtbaar.
5. De overworld-sprites in `mod/wilds/assets/` zijn art van derden met eigen voorwaarden. Controleer die voor elke
   nieuwe vorm van verspreiding (app-bundel, index).

## 4. Advies
1. **Nu: optie A.** Mod in de gen1recomp-index. Kleine moeite, geen juridisch risico, en de speler hoeft geen mappen
   meer te kopiëren. Gen1recomp doet de ROM-import al ("alleen je ROM importeren").
2. **Daarna: optie B.** Colosseum-modellen maken in de game zelf. Dan is de hele flow: app, ROM, Install, klaar.
3. **Optie E** meteen als korte README-paragraaf.
4. **Optie C pas later**, en alleen na overleg met de gen1recomp-makers. Het kost weken en vraagt doorlopend onderhoud.
5. **Optie D niet voor de 3D-mod.** Alleen als apart project voor een 2D "Emerald met alle 386".

Keuze nodig van Petya: A (+B, +E) nu, of toch een eigen app (C), of ook de 2D-builder (D)?
