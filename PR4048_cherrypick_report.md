# PR #4048 cherry-pick attempt — BLOCKED (architectural)

Date: 2026-12-04
Branch: `betterhans-IntelMac-v1`
Status: **not merged — attempt reverted, branch left clean.**

## Current Target
Import upstream PR #4048 (`df2e65a0`) into our fork **without merging all of `main`**.

## What PR #4048 is
Already MERGED upstream into `develop`. One commit, 24 files, +1270/-244:
- Android **Vulkan** support
- **iOS** build support (`src/util_ios.go`, `src/sdl_ios.go`, `build/build.sh`)
- **macOS/MoltenVK fix**: promote 24-bit textures → 32-bit
- `.gitignore` additions + Vulkan dep bump (`Eiton/vulkan` 2025-11-25 → 2026-09-24)

## Key finding — why it cannot be imported as-is
Our branch forked at `f1085032` and is **341 commits behind** the PR's parent.
The PR's `render_vk.go` (10406 lines) is built on top of ~341 commits of upstream
Vulkan/texture refactoring that our branch never received.

1. **`render_vk.go` is pristine fork-point code** in our branch (our fork never
   modified it). So every conflict is "our old file vs upstream file".
   A 3-way cherry-pick gives 5 conflicts:
   `go.mod`, `go.sum`, `src/system_sdl.go` (2 blocks), `src/render_vk.go`
   (6 blocks incl. a ~390-line one), `src/render_vk_swap.go` (DU — file absent).

2. **The only sane resolution for `render_vk.go` is to take the upstream file
   wholesale** (since ours is unmodified) — but that file immediately needs
   upstream API changes that are **NOT part of PR #4048**, e.g.
   - `Renderer` interface: `newCubeMapTexture` must return `(Texture, error)`
     (`src/render.go`), plus new `MarkNonSwappable()`
   - `Texture.MarkNonSwappable`, `Texture_VK.MarkNonSwappable`
   - `render_vk_swap.go` (upstream-only VRAM swap feature, referenced by
     `r.SwapInTexture` / `r.CheckMemoryBudgetAndSwap`)

3. **Every file that would have to be pulled is a file OUR fork already modified**
   (so a bulk "take upstream" clobbers our work):

   | file | our fork changed | upstream drift (base→PR) |
   |---|---|---|
   | src/render.go | YES | +206/-65 |
   | src/render_gl33.go | YES | +267/-147 |
   | src/render_gles32.go | YES | +214/-143 |
   | src/image.go | YES | +366/-191 |
   | src/model.go | YES | +79/-61 |
   | src/motif.go | YES | +297/-200 |
   | src/system.go | YES | +619/-308 |

   ⇒ Importing PR #4048 means 3-way-merging essentially **most of upstream
   `develop`** across these files. That directly contradicts the "without
   merging the whole main" constraint.

## Verify / reproduce
```sh
git fetch origin pull/4048/head:pr-4048
git cherry-pick -n df2e65a0        # 5 conflicts as listed above
git checkout df2e65a0 -- src/render_vk.go src/render_vk_swap.go
go build ./src                     # -> Renderer interface / MarkNonSwappable errors
```
Repro of the compile failure (Intel, universal-deps):
```
src/font_vk.go: impossible type assertion: gfx.(*Renderer_VK)
                *Renderer_VK does not implement Renderer (wrong type for method newCubeMapTexture)
src/render_vk.go:208: t.MarkNonSwappable undefined (type Texture has no field or method MarkNonSwappable)
```

## The macOS fix itself is small and portable (recommended alternative)
The only part relevant to an Intel Mac is ~30 lines in `render_vk.go`:
- `MapInternalFormat`: on `darwin`, map `24 → vk.FormatR8g8b8a8Unorm` (32-bit)
- new helpers `vkFormatBytesPerPixel(f vk.Format) uint32` and
  `rgbtoRGBABytes([]byte) []byte`
- use `format := t.MapInternalFormat(Max(t.depth, 8)); bytesPerPixel := vkFormatBytesPerPixel(format)`
  in `SetData`/`SetSubData`/`SetDataG`/`SetCubeMapData`/`SetPixelData` (+ `render_vk_swap.go`),
  and when `t.depth == 24 && bytesPerPixel == 4`, run `textureData = rgbtoRGBABytes(textureData)`.

Our HEAD `render_vk.go` already has `SetSubData`, `SetDataG`, `SetCubeMapData`,
`MapInternalFormat` (it currently maps `24 → FormatR8g8b8Unorm`) — so a targeted
back-port of just this fix is feasible without any interface changes.

Helper bodies:
```go
func vkFormatBytesPerPixel(f vk.Format) uint32 {
    switch f {
    case vk.FormatR8Unorm:            return 1
    case vk.FormatR8g8b8Unorm:        return 3
    case vk.FormatR8g8b8a8Unorm:      return 4
    case vk.FormatR16g16b16a16Sfloat: return 8
    case vk.FormatR32g32b32a32Sfloat: return 16
    default:                          return 4
    }
}
func (r *Renderer_VK) rgbtoRGBABytes(input []byte) []byte {
    result := make([]byte, 0, len(input)/3*4)
    for i, val := range input {
        result = append(result, val)
        if (i+1)%3 == 0 { result = append(result, 255) }
    }
    return result
}
```

## Next Steps
- [ ] Decide: (C) targeted macOS-only back-port (recommended) vs (B) full
      Vulkan-subsystem back-merge (≈ merging most of main — not recommended).
- [ ] If (C): patch `src/render_vk.go` (`MapInternalFormat` + bpp + rgb→rgba),
      build `intel`, then `universal`.
- [ ] Android/iOS/build.sh parts of the PR are not needed for the Intel Mac fork.
