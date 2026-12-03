# PLAN — Scrollable Character-Select Grid

**Branch:** `betterhans-IntelMac-v1`
**Date:** 2026-12-03
**Status:** ✅ Done — implemented, built as **1.0-b1** (universal), tested, committed & pushed.

---

## 1. Goal

Today the character-select screen shows a fixed grid of `rows × columns`
cells (default `10 × 8 = 80`). Collectors with more characters must shrink the
cells to fit everyone.

Make the grid **scrollable**:

- `rows` / `columns` → the **visible viewport** only.
- New params → the **full (scrollable) grid size** + **scroll direction**.
- Extra slots beyond the viewport become reachable by scrolling.

## 2. Design (confirmed with user)

New `[Select Info]` parameters (in the motif `system.def`):

| Param       | Type   | Default | Meaning |
|-------------|--------|---------|---------|
| `totalrows` | int    | `0`     | Total grid rows. `0` → = `rows` |
| `totalcols` | int    | `0`     | Total grid columns. `0` → = `columns` |
| `scroll`    | string | `none`  | `none` \| `vertical` \| `horizontal` \| `both` |

Semantics:
- `scroll = none` → behaves exactly like before (grid = viewport).
- `scroll = vertical` → `totalrows` rows tall, `columns` wide; viewport shows
  `rows` at a time.
- `scroll = horizontal` → `rows` tall, `totalcols` wide; viewport shows
  `columns` at a time.
- `scroll = both` → 2-D grid larger than the viewport in both axes.
- Cell index base changes from `columns` to `totalcols` everywhere.
- If `select.def` defines more slots than `totalrows*totalcols`, the total grid
  auto-expands (along the scroll axis) so every slot stays reachable.

Example:

```ini
[Select Info]
rows = 10          ; visible viewport
columns = 8        ; visible viewport
totalcols = 24     ; full grid = 10 x 24 = 240 slots
scroll = horizontal
```

## 3. Where the grid lives (analysis)

- **Go** — `src/motif.go` `SelectInfoProperties`: parses `[Select Info]` and
  exposes it to Lua as `motif.select_info`.
- **Lua grid build** — `external/script/start.lua` (~line 1587):
  `start.t_grid[row][col]` with precomputed x/y; built as exactly the grid size.
- **Drawing** — `start.updateDrawList()`: iterates the grid, caches a
  `staticDrawList`, rebuilt when `needUpdateDrawList`.
- **Cursor** — `start.f_cellMovement()` / `f_searchEmptyBoxes()`: clamp + wrap
  `selX/selY`; cell index = `selX + columns*selY` (`f_selectMenu`).
- **Slot padding** — `external/script/main.lua`: pads the grid to
  `rows*columns`.
- **Go `Select.AddChar`** has no hard cap — extra characters are loaded but
  never drawn (the limitation being fixed).

Key idea: keep `t_grid` at the **full** size with **absolute** x/y, track a
**viewport offset** (`scrollRow`/`scrollCol`), draw only the visible window, and
shift pixel positions by `f_getScrollOffset()`.

## 4. Files to touch

| File | Change |
|------|--------|
| `src/motif.go` | add `TotalRows`, `TotalCols`, `Scroll` fields |
| `external/script/main.lua` | read/normalize totals; pad to total slots; store on `main` |
| `external/script/start.lua` | scroll state, grid build, draw window, cursor clamp/auto-scroll |
| `data/ikemen1/system.def` (game folder) | commented example (optional) |

---

## 5. DONE ✅

**Backups created** (`.old`, index 01):
- `src/motif.go-01.old`
- `external/script/start.lua-01.old`, `external/script/main.lua-01.old`
- `../Ikemen_GO_game/external/script/start.lua-01.old`, `main.lua-01.old`

**`src/motif.go`**
- Added to `SelectInfoProperties`:
  - `TotalRows int32` → `ini:"totalrows" default:"0"`
  - `TotalCols int32` → `ini:"totalcols" default:"0"`
  - `Scroll string` → `ini:"scroll" default:"none"`

**`external/script/main.lua`**
- Reads & normalizes `totalrows`/`totalcols`/`scroll`
  (`selTotalRows`, `selTotalCols`, `selScrollDir`; bad value → `none`).
- Cell-key mapping during select.def parse uses `selTotalCols`.
- Padding loop pads to `main.selTotalRows * main.selTotalCols`, with
  auto-expand when `#t_selGrid` exceeds the configured total.
- Stores `main.selTotalRows`, `main.selTotalCols`, `main.selScrollDir`.

**`external/script/start.lua`**
- Scroll state init: `start.selTotalRows`, `start.selTotalCols`,
  `start.scrollDir`, `start.scrollRow = 0`, `start.scrollCol = 0`.
- `start.t_grid` built over the full total grid.
- `start.f_selGrid` cell→col/row mapping uses `start.selTotalCols`.
- `start.f_cellMovement` + `start.f_searchEmptyBoxes` clamp/wrap against
  `start.selTotalRows` / `start.selTotalCols`.
- Added helper `start.f_getScrollOffset()` → current viewport pixel offset
  (0,0 when not scrolled; derived from the top-left visible cell).
- `start.f_drawCursor` applies the scroll offset.
- `start.updateDrawList()` iterates only the visible viewport window and
  applies the offset (`px`, `py`).
- `start.f_selectReset` grid rebuild (`i > selTotalCols*row`) and startcell
  clamps use total dims.
- Added `start.f_canScroll(axis)` and `start.f_updateScroll()` (keeps every
  active cursor inside the viewport, pins non-scrolling axes to 0, clamps to
  `[0, total-visible]`).
- `start.f_selectScreen` loop calls `f_updateScroll()` at the start of each
  frame and sets `needUpdateDrawList` when the viewport moves.
- `start.f_selectReset` resets `scrollRow/scrollCol` and re-runs `f_updateScroll()`.
- `start.f_selectMenu` cell index now `selX + selTotalCols*selY`.
- **Lua syntax verified** with `luajit -e "assert(loadfile(...))"` → OK.
- Game motif `data/ikemen1/system.def` set to `totalcols = 24, scroll = horizontal`
  for testing (backup `system.def-01.old`).

---

## 6. TODO ⬜ (remaining work)

1. ~~`start.f_updateScroll()`~~ ✅ done.
2. ~~Call sites in `f_selectScreen` / `f_selectReset`~~ ✅ done.
3. ~~`f_selectMenu` cell formula~~ ✅ done.
4. ~~Example config~~ ✅ done (test values active).
5. ~~Lua syntax check~~ ✅ done.
6. ~~Rebuild binary~~ ✅ done (Intel slice). **Gotcha:** the prebuilt deps'
   `.pc` files carry a stale `/Users/orion_ai/...` prefix from the machine that
   built them — build with `PKG_CONFIG="pkg-config --define-prefix"`.
7. ~~Deploy~~ ✅ done — repo `I.K.E.M.E.N-Go.app` copied to
   `../Ikemen_GO_game/` (old app saved as `I.K.E.M.E.N-Go.app-old-<stamp>`),
   edited `start.lua` + `main.lua` copied into the game folder.
8. **Test** — ⏳ static verified; interactive pending.
   - Verified: new binary recognises `totalcols`/`scroll`; grid builds to
     **10 × 24 = 240 cells** (`debug/t_grid.txt`); `t_selGrid` padded to 240;
     app launches with no Lua errors.
   - **Pending (user):** run `../Ikemen_GO_game/I.K.E.M.E.N-Go.app` and confirm
     the cursor auto-scrolls horizontally and reaches all 24 columns.
   - (Automated key injection was blocked by macOS Accessibility permission.)
9. **Update** `_agent/2026-12-03_1819.md` with final status.

## 7. Known caveats

- Existing `cell.*-<col>-<row>` projection overrides are keyed by **absolute**
  grid coordinates. So for the ikemen1 3-D motif:
  - **horizontal** scroll keeps rows `0..9` constant → projection stays correct;
  - **vertical** scroll applies row overrides only to absolute rows `0..9`
    (won't repeat per page) — a motif-side concern.
- Scrolling follows the active cursor(s); with players on different pages the
  last-evaluated cursor wins (acceptable for now).
- Extra characters beyond `totalrows*totalcols` remain unreachable (auto-expand
  mitigates this for defined slots).

## 8. Rollback

Restore from the `.old` backups (index 01) for `src/motif.go`,
`external/script/{start,main}.lua` (repo and game folder), then rebuild.

---

## 9. Fix (2026-12-03): projection-safe scrolling

**Problem:** when scrolling, the grid sheared/stretched into a stair shape.
**Cause:** the 3‑D `projection = perspective` transform is **position-dependent**
— `applyProjection()` (src/render.go) feeds the sprite's screen X (`rcx`) into the
frustum, so *moving* a cell changes its projected shape. Translating the whole
grid therefore shears each cell differently.

**Fix:** do **not** move the cells. The visible cells keep a **fixed geometry and
transform** (based on viewport position); scrolling only changes **which logical
slot each visible cell shows**.
- Added `start.t_gridView` (rows×columns) — geometry/transforms from viewport
  indices `(vc-1, vr-1)`, built once at load.
- `updateDrawList()` now loops `vr=1..rows, vc=1..columns`, maps each visible
  cell to logical `(scrollRow+vr, scrollCol+vc)` for its **content**, but uses
  `t_gridView[vr][vc]` for position and viewport indices for transforms.
- `f_drawCursor()` maps the cursor's logical `(x,y)` to viewport `(vx,vy)` and
  uses the same fixed geometry/transforms; returns early if off-viewport.
- `main.lua`: totals clamped to be ≥ the viewport.
- `f_getScrollOffset()` is now unused (kept for reference).

Effect: the unscrolled and scrolled grids look **identical in shape**; only the
characters in the cells change as you scroll — like a paging carousel.

---

## 10. Additional fork changes (2026-12-03)

- **`select.def` row keywords** (`external/script/main.lua`):
  - `dummyrow` — fill the rest of the current row with empty cells (`dummyslot`:
    cursor can land, background drawn).
  - `skiprow` — fill the rest of the current row with skipped cells (`skipslot`:
    cursor can't land, no background).
  Both place the next character at column 1 of the next row.
  (Also verified: `dummyslot`, `skipslot`, `randomselect` work; a lone `,` line
  mis-aligns the character data — don't use it.)
- **Faster boot with large rosters**: default `[Config] BootLoadingMode = 2`
  (`src/resources/defaultConfig.ini`). `2` = Immediate (enter menus/select right
  away and stream portraits/palettes/stage previews in the background), instead
  of `0` = Off (synchronous portrait load at boot).
- **Versioned macOS bundle**: `Makefile` + `build/build_macos.sh` set the app
  bundle `Info.plist` version from `APP_VERSION`.
- **Tooling/docs**: `sync_to_armgame.sh` ("update main ArmMac" incremental sync),
  `AGENTS.md`, and the README "Fork features" section.

Built & stored as **1.0-b1** (universal) and synced to the Arm Mac game folder.
