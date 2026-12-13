
<p align="center">
  <a href="https://ikemen-engine.github.io/">
    <img src="https://github.com/user-attachments/assets/0dcd7ae1-5c9d-44e1-aa32-9ec4b9ed3952" style="width: 699px" alt="IKEMEN GO Logo"/>
  </a>
</p>

# Ikemen GO — `beterhans` fork

This is a personal fork of [Ikemen GO](https://github.com/ikemen-engine/Ikemen-GO)
(branch **`beterhans-IntelMac-v1`**). It tracks upstream closely, so this README
only describes **what the fork changes**. For the engine itself — features,
gameplay, installation, credits and licenses — see the
[upstream README](https://github.com/ikemen-engine/Ikemen-GO/blob/develop/README.md)
and the [project wiki](https://github.com/ikemen-engine/Ikemen-GO/wiki).

## What this fork changes (vs upstream)

### Intel macOS builds
Upstream only publishes ready-to-use builds for **Apple Silicon** macOS. This
fork also builds and ships a **universal** (`x86_64` + `arm64`) macOS app bundle
(`build/build_macos.sh universal`).

### macOS defaults to Vulkan 1.3
On macOS, fresh configs now default to the **Vulkan 1.3** renderer (bundled
MoltenVK), which runs on both Intel and Apple Silicon. The **OpenGL 3.3**
renderer is still available — set `RenderMode = OpenGL 3.3` under `[Video]` in
`save/config.ini`.

### 3D model stage fixes (macOS / Vulkan)
glTF 3D stages (e.g. `VP2_Dipan_Castle`) now load and render on macOS Vulkan:
- **Oversized textures** larger than the GPU's `maxImageDimension2D` (32768 on
  Apple Silicon, 16384 on Intel) are downscaled before upload — Metal otherwise
  aborts the whole process (`SIGABRT`) instead of failing gracefully.
- **Uniform-buffer alignment**: the model program's dynamic uniform-buffer
  offsets are 32-byte aligned, as Metal requires. Previously they were not, so
  Intel GPUs read garbage uniforms and 3D stages rendered as a solid/garbled
  colour (Apple GPUs happened to tolerate it).

### Zoom camera (pin-the-player)
Characters in this fork's content keep the fighter pinned on-screen during
supers/criticals with a `type = Zoom` `Pos` formula (`fvar(22)` = zoom level;
~442 char files, e.g. `Ryu/States/Helpers.st`). Upstream's Dec-2026 camera
rewrite broke that formula two ways:

1. `computeCamera()` replaced 1.0.0's `apply()`, moving zoom `pos` from **world
   units** to **screen units**.
2. `screenPosX/Y()` became zoom-aware (read `zoom.resultPos`), changing the
   formula's `Pos Y` input.

This fork **reverts both to 1.0.0 semantics** (commit `7f417ede`, no content
change needed): `screenPosX/Y` use the base `cam.ScreenPos`, and
`computeCamera`'s body is 1.0.0's `apply` again — while keeping the
`resultPos`/`resultScale` cache for `drawCamera`/storyboard. Safe because the
formula uses `CameraBound=0`/`StageBound=0` (bound paths never run) and
`zoomanchor` is off. Details: `plan.md` Task A and the wiki page
`concepts/ikemen-go-zoom-pin-the-player`.

### Scrollable character-select grid
In the motif's `system.def`, `[Select Info]`:
- `rows` / `columns` — the **visible** viewport.
- `totalrows` / `totalcols` — the **full** (scrollable) grid size (`0`/omitted → = `rows`/`columns`).
- `scroll` — `none` (default) | `vertical` | `horizontal` | `both`.

The viewport scrolls automatically to keep the cursor visible.

```ini
[Select Info]
rows = 10
columns = 8
totalcols = 24       ; full grid 10 x 24; 8 columns visible, scrolls horizontally
scroll = horizontal
```

### select.def keywords
Put these on their own line under `[Characters]` (each occupies one grid cell):
- `randomselect` — the "?" random slot.
- `dummyslot` — empty cell (cursor can land on it; background drawn).
- `skipslot` — skipped cell (cursor can't land; no background).
- `dummyrow` — **fork feature** — fill the rest of the current row with empty cells.
- `skiprow` — **fork feature** — fill the rest of the current row with skipped cells.

`dummyrow` / `skiprow` put the next character at column 1 of the next row, handy
to align the roster to a fixed grid/background.

### Faster startup with large rosters
`[Config] BootLoadingMode` in `save/config.ini`:
- `0` = Off — load every character portrait at boot (slow with many characters).
- `1` = Wait — load in the background, but wait before the select screen.
- `2` = Immediate — enter menus/select immediately and load portraits, palettes
  and stage previews in the background.

Fresh configs default to **`2`**.

### Tooling
- `build/build_macos.sh {intel|arm|universal} [--deploy]` — one-command macOS build.
- `build/add_to_select.sh` — add/validate characters and stages in `select.def`.
- `sync_to_armgame.sh` — push the engine + data to another Mac (never touches
  the character/stage collections or `data/select.def`).
- macOS builds pin `APP_VERSION=1.0-b1` (shown on the title screen); override
  with `APP_VERSION=… bash build/build_macos.sh …`.

## Build (macOS)

```sh
PKG_CONFIG="pkg-config --define-prefix" bash build/build_macos.sh universal --deploy
```

Add `--deploy` to copy the built `I.K.E.M.E.N-Go.app` into `../Ikemen_GO_game/`.
See [BUILDING.md](./BUILDING.md) for other platforms.

## License

Same as upstream: the engine is MIT, bundled screenpack assets are Creative
Commons. See [LICENCE.txt](LICENCE.txt).
