# Ikemen-GO — project notes (branch `beterhans-IntelMac-v1`)

## Branch rule (important)
**Every change we make is committed to the current branch
(`beterhans-IntelMac-v1`). Never create a new branch** for our edits — commit
and push to the current one. Only the user asks for a new branch.

## Upstream sync / rebase notes
Track what has landed upstream so a future rebase/merge of `origin/develop`
doesn't re-apply or conflict on already-merged work.

- **PR #4245** — `fix(vulkan): downscale glTF model textures larger than the device limit`
  - **MERGED** into upstream `develop` on **2026-12-07** (merge commit `21e236f`).
  - Fixes #4050: on macOS/Vulkan, MoltenVK aborts the whole process on a glTF
    stage texture larger than the GPU's `maxImageDimension2D`. The fix queries the
    device limit and downscales oversized model textures before upload.
  - Files: `src/model.go`, `src/render.go`, `src/render_vk.go`.
  - The same change exists locally as commit `97d7cba2` on the (now-deleted) PR
    head branch `fix/oversized-model-texture` — it was **never** on
    `beterhans-IntelMac-v1`. When merging upstream `develop` this fix arrives from
    upstream; do **not** cherry-pick `97d7cba2` again.
  - ⚠️ Expect a conflict with `37668c4c` (Intel uniform-buffer alignment), which
    touches the same `render_vk.go` / `model.go` code.

## Build (macOS)
| Goal | Command |
|---|---|
| Intel | `bash build/build_macos.sh intel` |
| ARM | `bash build/build_macos.sh arm` |
| Universal (Intel + Apple Silicon) | `bash build/build_macos.sh universal` |

Add `--deploy` to copy the built `I.K.E.M.E.N-Go.app` into `../Ikemen_GO_game/`
(the previous app is moved aside as `I.K.E.M.E.N-Go.app-old-<stamp>`).

**Build gotcha:** the prebuilt deps' `.pc` files carry a stale prefix from the
machine that built them, so `pkg-config` paths are wrong. Build with:
```sh
PKG_CONFIG="pkg-config --define-prefix" bash build/build_macos.sh universal --deploy
```

**Build caches are regenerable:** `build/universal-deps/`, `lib/`, `bin/` and the
root `I.K.E.M.E.N-Go.app/` are build outputs, not source. They were cleaned on
**2026-12-08** (repo 925M → 50M). `build_macos.sh` rebuilds `universal-deps`
automatically on the next build (first run downloads Homebrew bottles, needs
network + the local x86_64 Homebrew), then refreshes `lib/`. Don't commit them.

**Build gotcha (deps version drift):** `make_universal_deps.sh` lipo-joins the local
x86_64 Homebrew dylibs with the current arm64 bottles by **exact filename**. If the
local brew is behind (e.g. ffmpeg 9.0.2 vs bottle 9.1), the build dies with
`ERROR: arm64 copy of libX not found in Y bottle`. Fix: `/usr/local/bin/brew upgrade`
the outdated formulas (check `brew outdated`) before rebuilding.

**Test:** run `../Ikemen_GO_game/I.K.E.M.E.N-Go.app` directly. Do **not** run
`Ikemen_GO.command` or the `I.K.E.M.E.N-Go_arm.app` / `_Intel.app` bundles —
those are stable releases.

## Command: "update main ArmMac"
When the user says **"update main ArmMac"**, push the current update from the
**local** game folder to the **Arm Mac's** game folder by running:

```sh
bash sync_to_armgame.sh            # sync now
bash sync_to_armgame.sh --dry-run  # preview only
bash sync_to_armgame.sh --build    # build universal app, deploy locally, then sync
```

Behaviour (see `sync_to_armgame.sh`):
- Copies **engine/scripts/data only**: `I.K.E.M.E.N-Go.app` + `external/` +
  `data/` + launchers.
- **Never deletes** anything on the remote (no `--delete`).
- **Never overwrites** a remote file newer than the local one (`-u`), so the
  remote's newer `data/select.def` etc. are preserved.
- **Never touches** `chars/`, `stages/`, `font/`, `sound/`, `video/`, `save/`,
  `cache/` — the Arm Mac holds the newer/larger character collection and fonts.

Paths:
- Local game folder: `../Ikemen_GO_game`
- Arm Mac game folder: `/Volumes/External_SSD/Games/MUGEN/Ikemen_GO_V1`
  (SMB mount of `hans@MacMiniM5p.local`'s `External_SSD`).

Reminder: to actually test on the Arm Mac the app must be a **universal/arm64**
build (use `--build`, or build `arm`/`universal` separately first).

## select.def special keywords (this fork)
Put these on their **own line** under `[Characters]` (each occupies one grid cell):

| Keyword | Meaning |
|---|---|
| `randomselect` | The "?" random slot. |
| `dummyslot` | Empty cell (box shown if `showemptyboxes=1`, cursor can move onto it if `moveoveremptyboxes=1`). |
| `skipslot` | Skipped cell — not drawn, cursor jumps over it (a gap). |
| `dummyrow` | **Fork feature** — fill the rest of the current row with empty cells (`dummyslot`: cursor **can** land, background drawn), so the next character starts at column 1 of the next row. |
| `skiprow` | **Fork feature** — fill the rest of the current row with skipped cells (`skipslot`: cursor **can't** land, no background), so the next character starts at column 1 of the next row. |

A "row" is `totalcols` cells wide (same as `columns` unless horizontal scrolling).

Do **not** use a lone `,` (MUGEN-style empty line): it mis-aligns the character data
in this engine (verified) — use `dummyslot` instead.

## Performance
- `[Config] BootLoadingMode` in `save/config.ini` controls portrait/palette/stage
  preloading: `0` = Off (sync — slow boot with many characters), `1` = Wait,
  `2` = Immediate (fast boot; assets stream in the background).
  The fork's shipped default is **2** (`src/resources/defaultConfig.ini`);
  existing `config.ini` files keep their own value.

## SFF palette groups (palGroup)
Characters whose SFF stores palettes in high groups (DBFCI framework: 30100–30700;
MISAKA also carries workaround pals in group 1 plus a 7-palette group 6000) need
group-aware palette handling (committed 2026-12-10 on this branch):
- `detectPalGroup()` (`src/image.go`): primary group from anim 0's first sprite
  (fallback 9000,0 → group 1). It must read `Sprite.palidxOrig`: `preloadSff()`
  clobbers `palidx` to a boolean (0/1) for 8-bit v2 sprites, so tracing `palidx`
  mis-routes detection to whatever group owns phys 0/1 (e.g. 6000).
- `Sff.palGroup` carries the detected group into select-screen lookups;
  `PaletteList.SelectablePalIndexGroup(n, group)` resolves palette n inside it
  (plain `SelectablePalIndex` stays group 1 for its other callers).
- `animPrepare` (`src/script.go`) clears a sprite's `.Pal` — so `animSetColorPalette`'s
  `paletteMap[0]` applies — when the sprite's real palette is the detected group's
  base palette; the old `palidx == 0` test alone misses high-group chars.
- In-game: `SelectChar.palGroup` → `CharGlobalInfo.palGroup` → ACT overwrite and
  RemapPal use the detected group (`src/char.go` loadPalettes, `src/system.go`
  loadCharacter).
- Truecolor (coldepth>8) sprites (e.g. MISAKA's 9000,0 face) can't be
  palette-swapped; inherent, not a bug.
- Character-script gotcha: `appendtoclipboard`/`Debug` text with fewer `%d` verbs
  than `params` silently drops trailing params (`OldSprintf` truncates) — a
  mislabeled debug line once looked like an engine PalNo bug.

## Tool: add characters/stages to select.def
```sh
bash build/add_to_select.sh [GAME_DIR] [--apply|--dry-run|-n] [--addalldef]
```
- Validates the entries already in `select.def` against `chars/` + `stages/`
  (missing files are listed and you're asked whether to remove them).
- Adds new content, grouped by the top folder (author / game):
  - **characters** — `; <author> characters` header, with a `skiprow` between
    groups; a valid char def has `name =` and `st =`; by default only the def
    matching the folder name is added (use `--addalldef` for all of them).
  - **stages** — `; <folder> stages` header; a valid stage def has `name =`;
    versions of the same stage are de-duplicated (best first:
    TrueHD `zoomin<=0.8` > HD `localcoord 16:9`/`4:3` > LowD > HiRes), each
    tagged `;Tag <class>[, <ratio>]`.
  - groups with no author/folder (`(root)`) are listed **last**.
- **Dry-run by default**; `--apply` writes (and keeps a `select.def.bak`).
  Reads are safe; it never deletes files, only edits `select.def`.
- Default `GAME_DIR`: the script's **own folder** if the script is placed inside
  a game folder (e.g. a copy named `add_to_select.command` you double-click),
  otherwise `../Ikemen_GO_game`.

See `build/add_to_select.md` for the internals (data flow, stage classes,
dedup keys, the fd-3/stdin prompt rule, gotchas).
