# Spotify External

Free Fire TH patch deck for iPhone. Product identity **Spotify External**,
built on the External iOS shell.

## Identity

| Field | Value |
|---|---|
| Display name | Spotify External |
| Bundle identifier | `com.gregghack.externalios` |
| App Group | `group.com.gregghack.externalios` |
| Product / executable | `ExternalIOS` |
| Target app | `com.dts.freefireth` (Free Fire TH) |
| Deployment target | iOS 16.0 |

The target and executable names are unchanged on purpose: renaming them means
touching every build phase, the scheme, and the signing profile. The user-facing
name is what ships.

## Interface

`preview/index.html` is the design source, written from zero: five surfaces
(`HOME`, `ARSENAL`, `SENTINEL`, `SYSTEM`, and the package sheet) on a `#050506`
base with one green accent (`#1ED760`), SF Pro Display, and a single 16 px
gutter shared by the header, headlines, cards, and dock.

The layout is editorial, not a settings list:

- **Home** — full-bleed character stage: aurora wash, twin orbit rings, rim
  light and backlight, body pins on drag / cuello / pecho, `04/20` deck meter,
  apply pill, then a gradient loadout rail and the sentinel strip.
- **Arsenal** — 46 px headline, search field, slot chips, and a two-column
  patch grid with gradient art tiles, package metadata, and per-patch switches.
- **Sentinel** — 96 integrity ring, nine-row check list, license and device-key
  panels, and a full-width run-scan action.
- **System** — device card, route / library / diagnostics rows, storage split,
  signed feed panel, build verification, and an update check.
- **Package sheet** — bottom sheet over the dimmed home: gradient patch art,
  payload / format / state grid, target path, checksum, arm and restore.

Depth and motion, all in CSS/SVG so the stills keep it:

- drifting aurora, slowly rotating orbit ring, live pulse, film grain
- hero backlight, rim light, contact shadow, and masked fade into the page
- body pins with hairline leader lines and a glass label
- gradient patch cards with soft-light highlights and a masked carousel edge
- glass dock with an active pill, raised apply pill, and sheet spring-in

Regenerate the screens and the studio mockups:

```bash
cd preview
python shoot.py      # 430x932 @2x -> shots/ (5 surfaces)
python mockup.py     # -> mockups/spotify-external{,-wide,-detail}.png
```

## Patch library

`ThreeOneOSFive/Patches` holds 20 schema-2 packages targeting
`com.dts.freefireth`. The five weapon shader packages (`By GueboXit EFECT`,
`Sangrienta By GueboXit`, `calabaza By GueboXit2`, `Smoke Nebula`,
`CARABELA By GueboXit`) each replace
`Documents/contentcache/Optional/ios/gameassetbundles/shaders.BMhRmCsrcU9ZiRDgeggTMr1deoc~3D`
with its 1,650,997-byte dump payload. The seven avatar indexer packages
(`PECHO`, `CUELLO AIM`, `DRAG`, `CUELLO BALAS MAGICAS`, `CUELLO OB55`,
`PECHO ACTUALIZADO`, `PECHO SIN CABEZA`) are rebuilt on the current FF NORMAL
stock `assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D` from the TryStore drop's
bone overrides and unpacked into `antena/`:

```
antena/pecho/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/cuello/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/drag/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/magica/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/ob55/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/actualizado/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
antena/sin_cabeza/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
```

Each is a ~16 KB rebuilt UnityFS bundle and becomes one replacement rule at

```
Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D
```

Rebuild the avatar payloads from the current stock and drop, then rebuild the
whole library and verify it:

```bash
python tools/rebuild_assetindexers.py
GH_ANTENA="$PWD/antena" GH_SHADERS="$HOME/Downloads" python tools/gh_pack.py --all
python tools/verify_patch_library.py
```

`rebuild_assetindexers.py` reads `GH_AVATAR_STOCK` (default
`~/Downloads/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D`) and `GH_DROP`
(default `../trystore-all-basebone`). `verify_patch_library.py` opens every
package with its own public content key, checks schema, manifest digest,
project name, and bundle targeting, and confirms the seven avatar payloads are
byte-identical to the `antena/` source bundles and target the dPZC path.
Current run:

```
20 of 20 packages opened; 0 problem(s)
```

## Player outfit lookup

Home carries a `PlayerOutfitLookupCard` under the hero stage. It looks up a
numeric Free Fire UID through `ExternalConfig.playerIntelEndpoint`
(`PlayerIntelService`), keeps a local roster in `player_intel_roster_v2`, and
stores the selected UID in `intel_last_uid`. The selected player's assembled
outfit GLB is downloaded by `GarmentDownloader` into `Caches/Garments`
(`outfit-<fnv1a>.glb`, 48 MB cap, GLB header checked) and handed to the
existing `CharacterStageView`, which shows the assembled figure in place of
the bundled character with a fixed pose (no idle auto-rotation; a horizontal
drag can still turn it). Parsing happens off the main thread through
`GLBSceneLoader`; a rejected GLB is dropped from the cache and the stage offers
a retry. The card's **Refresh clothes** button re-reads the selected profile and
drops the cached GLB so the outfit is downloaded again even when its URL is
unchanged.

## Characters

`ThreeOneOSFive/CharacterModels/rouk` (6,196 faces, 4,077 verts) and
`.../sakura` (8,993 faces, 6,515 verts) ship in the bundle.
`scripts/copy_debug_character_models.sh` runs as a post-resources phase and
copies them into `ExternalIOS.app/CharacterModels`; set
`JVZTXN_BUNDLE_CHARACTERS=0` to skip it.

## Build

No macOS toolchain exists on the machine this was prepared on, so the project is
source-complete and has not been compiled here.

1. Open `ExternalIOS.xcodeproj` in Xcode 16 or newer.
2. Set the signing team on the `ExternalIOS` target.
3. Use a provisioning profile for `com.gregghack.externalios` with the App Group
   `group.com.gregghack.externalios` enabled. A wildcard profile cannot carry it.
4. Confirm `Copy Debug Character Models` runs after `Copy Bundle Resources` and
   that the `Patches` folder reference is in the resources phase.
5. Build for a physical device.

Local mode is on (`ExternalConfig.localMode = true`): bundled packages decode
through their public content key, so no licence or feed round-trip is needed.
The licence machinery is still compiled and still gates remote packages when
local mode is off.

## Patch container

```
3105PATCH\0 + binary plist envelope
AES-256-GCM payload, AAD "3105PATCH/v2/payload/<UUID>"
```
