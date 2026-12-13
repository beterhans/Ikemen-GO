# PLAN — Adopt upstream palette fix (#4269), keep zoom working

**Branch:** `beterhans-IntelMac-v1`
**Date:** 2026-12-13
**Status:** ⚠️ Step 1 rebase done + #4269 works (palettes OK), but in-game test found the
`3e9d8f93` base ALREADY contains a camera-model + motif/rendering rewrite (beyond the
excluded `fef80be9…9e075c65` tail) that breaks the zoom formula AND the select grid.
**User decision 2026-12-13: stay on December base, rework the features (Step 2 now ACTIVE).**

---

## 1. Goal

Upstream merged **PR #4269** (2026-12-12), which fixes our issue #4257
(high-group SFF palettes, e.g. DBFCI group 30200) the *official* way:
DEF `palN = group, index` → `selectableKeys` map, on-demand ACT loading,
sprite-`0,0` fallback. Our own fix (commit `6e049ae4`) is now superseded.

We want to:
1. **Roll back** our palette changes (`6e049ae4`).
2. **Adopt** upstream #4269 so the `pal1 = 30200, N` def entries we added
   to MISAKA (and other DBFCI chars) actually work.
3. **Keep the zoom technique working** — upstream's Dec-12 camera refactor
   (`fef80be9`…`9e075c65`) broke the `type = zoom` pin-the-player formula
   (see LLM_Wiki `IKEMEN-GO Camera & Zoom`). The refactor landed *before*
   #4269, so it can be excluded while still taking #4269.

The two concerns are **separable**: #4269 touches no camera code.

## 2. Key facts (verified)

| Item | Value |
|---|---|
| Current HEAD (before rebase) | `6e049ae4` (our palette fix — to be dropped) |
| July merge-base | `f1085032` (2026-07-26) |
| Our commits ahead / already-upstream / unique | 167 / 143 / **24** |
| Rebase target (pre-camera-refactor) | `3e9d8f93` (Dec 12 10:21, parent of `fef80be9`) |
| Camera refactor to EXCLUDE | `fef80be9`…`9e075c65` (8 commits, by PotS) |
| #4269 merge commit | `b12ac08a` (do **not** cherry-pick the merge) |
| #4269 parent | `48cf75e1` (Dec 11) |
| #4269 commits to cherry-pick | `48cf75e1..526915ac` = **11 commits**, no camera |
| None of our 24 unique commits touch zoom/camera | confirmed |

### #4269 commits (cherry-pick order)
```
fc2a6710 feat: map palette slots to SFFv2 palettes        <- the #4257 fix
802cae1d feat: override motif portraits from character defs
bd96e94f feat: override motif offsets and scale from character defs
badc8b17 fix: fall back to sprite 0,0 for SFFv2 portrait palettes
a7061799 fix: lifebar face.anim
8066caf6 feat: override lifebar portraits from character defs
1678cfe7 feat: apply character palette to ranking portraits
f6fd35c3 feat: save palette slots in ranking records
dd78b8f6 feat: use recorded palettes for ranking portraits
32627b84 fix: hide round.default.anim during the single-round call
526915ac fix: inherit applypal for secondary portraits
```

## 3. Step 1 — palette fix now, camera excluded  (DO NOW)

1. **Safety:** record HEAD `6e049ae4`; working tree clean (only untracked
   `.DS_Store` / `*.old`). Rebase is recoverable via reflog + `fork` remote.
2. **Rebase** our branch onto `3e9d8f93`:
   `git rebase --onto 3e9d8f93 f1085032 beterhans-IntelMac-v1`
   - Git skips the 143 already-upstream commits, replays our 24 unique.
   - **Drop `6e049ae4`** when the rebase reaches it (`git rebase --skip`).
   - Resolve conflicts — main surface is **`external/script/start.lua`**
     (our scrollable select-grid +148/−53 vs upstream rewrite +1115/−641):
     keep our fork feature, re-apply grid logic onto the new start.lua.
     Other likely conflicts: `system.go`, `image.go`, `script.go`, `char.go`,
     `motif.go`, `fightscreen.go`, `render*.go` (Vulkan-Intel fix), build
     scripts, docs.
3. **Cherry-pick #4269:** `git cherry-pick 48cf75e1..526915ac`
   - Base is one day from #4269's parent → mostly clean.
   - Possible small conflicts in `system.go` / `char.go` / `state_clone.go`
     (Dec-12-morning commits touched those). Resolve keeping #4269's side.
4. **Build:** `GOEXPERIMENT=arenas go build -o /dev/null ./src/` (compile
   check), then `PKG_CONFIG="pkg-config --define-prefix" bash
   build/build_macos.sh universal --deploy`.
5. **Test (Arm Mac after `bash sync_to_armgame.sh`):**
   - MISAKA select screen: palette menu lists group 30200 (36 pals); choosing
     pal N recolors the anim-0 standing sprite with 30200,N. In-game OK.
   - A DBFCI char **without** group-1 workaround pals previews its own group.
   - **Zoom:** the `type = zoom` pin-the-player move still pins correctly
     (old camera semantics preserved).
6. **Docs:** update `AGENTS.md` (palette section → upstream #4269 approach;
   note camera-refactor exclusion + why) and both wiki pages
   (`IKEMEN-GO Palette System & Group Auto-Detection` → superseded by #4269;
   `IKEMEN-GO Camera & Zoom` → note fork excludes the refactor).
7. **Commit & push** to `fork/beterhans-IntelMac-v1`.

### Step 1 risks
- start.lua conflict resolution is the bulk of the work; the select-grid is a
  significant fork feature — re-apply carefully, test scrolling + dummyrow/skiprow.
- Cherry-pick may conflict in system.go/char.go/state_clone.go (small).
- After dropping `6e049ae4`, our auto-detection is gone; #4269 requires the
  def `palN = group, index` entries (already added to MISAKA). Other DBFCI
  chars may need the same def entries.

## 4. Step 2 — rework fork features for the Dec engine  (ACTIVE)

The Dec base (`3e9d8f93`) already contains the camera-model + motif/rendering rewrites,
so there's nothing to "merge" — we must adapt the fork features to the new engine:

**Task A — zoom pin-the-player formula. IMPLEMENTED 2026-12-13 (revert to 1.0.0 semantics).**
Decision: instead of re-deriving the formula for the new screen-space camera (would require
editing ~442 char files), **revert the engine to 1.0.0 zoom semantics** so the existing
`Pos = (…, (Pos Y + o)·scale·CameraZoom² − CameraPosY·CameraZoom)` formula works unchanged.
Verified the zoom sctrl, `CameraZoom`/`CameraPosY`/`screenpos` triggers, `DrawList.draw` render
formula, `cam.Pos[1]` (pre-multiplied by scale) and `boundY` are ALL identical 1.0.0 vs Dec —
the regression is exactly two upstream changes:
1. `computeCamera()` (Dec) replaced 1.0.0 `apply()`: pos moved world→screen units
   (`dy=(y/scl + curPos[1]/cam.Scale)·dscl` vs 1.0 `dy = y + curPos[1]/scl`), commits
   `8efc2c99`+`f05f7700`. → **reverted** `computeCamera` body to 1.0.0 `apply` (kept
   `resultPos`/`resultScale` caching for `drawCamera` + storyboard).
2. `screenPosX/Y()` made zoom-aware (read `zoom.resultPos`), commit `d632ba83` "like Mugen" —
   changed the formula's `Pos Y` **input**. 1.0.0 (and every other screenpos-edge trigger) use
   base `cam.ScreenPos`. → **reverted** both to `c.pos[i]·localscl − cam.ScreenPos[i]`.
Notes: `zoomanchorcorrection` conditional on `zoomanchor` in both (0 when off — our stages);
`BaseScale()`=1 default so X path matches; user formula uses `CameraBound=0`/`StageBound=0` so
the bound paths (MinScale/XBound differ) don't run. `MinZoomScale`/`YBound` now unused (harmless).
Build: universal `--deploy`. **CONFIRMED WORKING 2026-12-13** — user field-tested on Arm Mac
(Ryu super/critical zoom pin) after `sync_to_armgame.sh`; player stays pinned like 1.0. Commit `7f417ede`.

**Task B — select-grid perspective. RESOLVED 2026-12-13 (no engine change).**
Root cause: upstream `b2a041c9` "scale screenpack and text focallength by localcoord"
(+`1827036b`) made `Anim.Draw` do `fLength = a.fLength / a.localScale` (was: pass `a.fLength`
directly). The `ikemen1` screenpack (`localcoord 1280×720` → localScale 3) had `focallength 50`
for grid cells, so the Dec engine rendered ~3× stronger perspective than July. The grid is an
intentional 3D "fan/wall" design (`cell.*-0..9`: xangle 10, perspective, per-row scale/spacing) —
NOT a bug to "force flat". Fix: user copied the **latest nightly's `ikemen1` screenpack** (every
focallength ×3: cell 50→150, face2 400→1200, teammenu 200→600) and re-added `totalrows=64` +
`scroll=vertical`. Renders correctly on the fork engine (which already has `b2a041c9`). Old
screenpack kept as Arm Mac `data/ikemen1/system_bak.def`. Lua side was byte-identical old vs new
(updateDrawList/batchDraw/t_gridView) — break was purely the Go focal-length semantics.

**Tradeoff:** staying on Dec keeps #4269 + upstream fixes; the cost is reworking these two
features. Documented in AGENTS.md.

## 5. Verification checklist (Step 1)
- [x] Rebase completes; `6e049ae4` dropped; 21 fork commits + #4269's 11 replayed onto `3e9d8f93` (32 total).
- [x] `go build` clean.
- [x] Universal app builds + deploys (`x86_64 arm64`, old app moved aside).
- [ ] MISAKA select palette menu = 36 pals (30200), preview recolors. *(manual — Arm Mac)*
- [ ] DBFCI char w/o group-1 previews own group. *(manual)*
- [ ] In-game palettes correct. *(manual)*
- [ ] Zoom pin-the-player still works. *(manual)* → **FAILED 2026-12-13**: base `3e9d8f93`
  already has the new camera model (screen-space zoom `pos`, `groundLevelAt`, etc. from
  `90a85e3f`+), so the old formula computes wrong positions. The excluded range was only the
  refactor's tail. → moved to Step 2.
- [x] Select-grid scroll + dummyrow/skiprow still work. → **RESOLVED 2026-12-13**: the 3D
  perspective tilt was the screenpack's intended design; it rendered ~3× too strong because
  upstream `b2a041c9` divides focallength by localScale. Fixed by adopting the nightly `ikemen1`
  screenpack (focallength ×3) + re-adding `totalrows=64`/`scroll=vertical`. No engine change.
  (See Task B above.) Scroll + dummyrow/skiprow confirmed working by user.
- [x] Synced to Arm Mac (`sync_to_armgame.sh`).
- [x] AGENTS.md + both wikis updated.
- [ ] Pushed to fork. *(force-push needed — ahead 914 / behind 167; pending user go-ahead)*
