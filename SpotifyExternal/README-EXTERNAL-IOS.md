# External iOS

Free Fire TH patch deck for iPhone, rebuilt from the TryStore shell.
Product identity is **External iOS**, developer **GREGG HACK**.

## Identity

| Field | Value |
|---|---|
| Display name | External iOS |
| Developer | GREGG HACK |
| Bundle identifier | `com.gregghack.externalios` |
| App Group | `group.com.gregghack.externalios` |
| Product / executable | `ExternalIOS` |
| URL scheme queried | `freefireth`, `localdevvpn` |
| Target app | `com.dts.freefireth` (Free Fire TH) |
| Marketing version | 1.0.0 (build 1) |
| Deployment target | iOS 16.0 |

Opening the app shows the bundled `externalios.mp4` entry film, then the
four-tab shell: **Home**, **Patches**, **Status**, **Cleaner**.

## Design

The UI is a dark Spotify-grade surface: `#0B0B0C` page, `#141416` cards,
one green accent (`#1ED760`), SF Pro type, 18–28 pt continuous corners, and
green-on-black apply capsules. No rounded display faces, no wide tracking on
body copy, no decorative gradients on functional controls.

- **Home** — the 3D character is the centre, holding a fixed pose unless
  dragged. Four patch nodes float around the
  body: `DRAG` above the head, `CUELLO AIM` on the left neck, `CUELLO BALAS
  MAGICAS` on the right neck, `PECHO` on the chest. Each node carries its own
  apply capsule and live state dot. Below: applied strip, deck card, live
  SceneKit character bay, device vitals.
- **Patches** — `Loadout / Visuals / Antenna` segmented control, body-map card,
  selected-package detail with a full-width apply control, then the package
  list for the active category.
- **Status** — chain readiness, backend inventory (kernel, bad_query,
  worse_query, pairing tunnel), verified iOS builds.
- **Cleaner** — the original limited cleaner, repainted to the shared palette.

## Bundled patch library

`ThreeOneOSFive/Patches` contains 20 schema-2 packages, all targeting
`com.dts.freefireth`:

| Package | Placement |
|---|---|
| `PECHO` | chest |
| `CUELLO AIM` | neck |
| `DRAG` | above head |
| `CUELLO BALAS MAGICAS` | neck / antenna |
| `PECHO ACTUALIZADO` | chest |
| `CUELLO OB55` | neck |
| `PECHO SIN CABEZA` | headless chest |
| `AVATAR TXT` | avatar |
| `HOLO AZUL` | weapon shader |
| `HOLO BLANCO CELESTE` | weapon shader |
| `HOLO PERSONAJE AMARILLO` | character shader |
| `HOLO PERSONAJES` | character shader |
| `HOLO RAIMBOW` | weapon shader |
| `HOLO RAIMBOW V2` | weapon shader |
| `HOLO VERDE` | weapon shader |
| `By GueboXit EFECT` | weapon shader |
| `Sangrienta By GueboXit` | weapon shader |
| `calabaza By GueboXit2` | weapon shader |
| `Smoke Nebula` | weapon shader |
| `CARABELA By GueboXit` | weapon shader |

The seven avatar indexer packages (`PECHO`, `CUELLO AIM`, `DRAG`,
`CUELLO BALAS MAGICAS`, `CUELLO OB55`, `PECHO ACTUALIZADO`,
`PECHO SIN CABEZA`) are rebuilt on the current FF NORMAL stock
`assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D` from the TryStore drop's
bone overrides. Each payload is a ~16 KB UnityFS bundle and targets
`Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D`.

Rebuild everything with:

```bash
GH_ANTENA="$PWD/antena" GH_SHADERS="$HOME/Downloads" python tools/gh_pack.py --all
```

`GH_ANTENA` must point at `antena/`, containing `pecho/`, `cuello/`,
`drag/`, `magica/`, `ob55/`, `actualizado/`, `sin_cabeza/`, each holding
`assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D`. Regenerate those payloads
from the current stock and drop with:

```bash
python tools/rebuild_assetindexers.py
```

That script reads `GH_AVATAR_STOCK` (default
`~/Downloads/assetindexer.dPZCmLmuumo4oaLW5H6oNbHz1EI~3D`) and `GH_DROP`
(default `../trystore-all-basebone`). `GH_SHADERS` must contain the
folders `EFECT/`, `Sangrienta/`, `calabaza/`, `Smoke Nebula/`, `CARABELA/`,
each holding `shaders.BMhRmCsrcU9ZiRDgeggTMr1deoc~3D`.

## Characters

The two real meshes ship in the app bundle:

- `ThreeOneOSFive/CharacterModels/rouk` — 6,196 faces, 4,077 verts, 7 maps.
- `ThreeOneOSFive/CharacterModels/sakura` — 8,993 faces, 6,515 verts, 6 maps.

`scripts/copy_debug_character_models.sh` runs as a post-resources phase and
copies the folder into `ExternalIOS.app/CharacterModels`. It is enabled by
default; set `JVZTXN_BUNDLE_CHARACTERS=0` to skip it.

`CharacterVault` resolves the bundle copy first in local mode, so no licence
or feed round-trip is needed for the mesh. `CharacterStageView` parses the
companion `.mtl` and pins every `map_Kd` to a real texture URL through
`.assetDirectoryURLs`, which prevents white materials.

## Preview

`ui-preview/index.html` is a static reproduction of the three primary screens
using frames rendered from the actual OBJ/MTL meshes:

```bash
python tools/render_character.py            # rebuilds the 36-frame turntables
cd ui-preview && python -m http.server 8138
```

`ui-preview/irl-preview.png` is the current full mock.

## Build and sign

No macOS toolchain exists on the machine this was prepared on; the project is
source-complete and has not been compiled here.

1. Open `ExternalIOS.xcodeproj` in Xcode 16 or newer on macOS.
2. Set the signing team on the `ExternalIOS` target.
3. Create or select a provisioning profile for `com.gregghack.externalios`.
4. Enable the App Group `group.com.gregghack.externalios` on the target and in
   the profile. A wildcard profile cannot carry an App Group.
5. Confirm the `Copy Debug Character Models` script phase is present after
   `Copy Bundle Resources`, and that the `Patches` folder reference is in the
   resources phase.
6. Build for a physical device. A full re-sign is required whenever the bundle
   identifier or App Group changes.

Local mode is on (`ExternalConfig.localMode = true`): bundled packages decode
through their public content key, so the licence gate and remote feed are not
required. The licence machinery is still compiled and still gates remote
packages if local mode is turned off.

## Retained internals

The patch container format is unchanged:

```
3105PATCH\0 + binary plist envelope
AES-256-GCM payload, AAD "3105PATCH/v2/payload/<UUID>"
```

The feed host and `x-trystore-signature` headers are retained because the
package format and the worker contract use them. Everything user-facing —
names, bundle identity, App Group, keychain services, launch film, icon —
carries the GREGG HACK namespace.
