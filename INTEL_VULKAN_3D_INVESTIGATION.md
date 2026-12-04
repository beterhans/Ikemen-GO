# Intel Mac + Vulkan: 3D model stages — investigation & FIX

Date: 2026-12-04 · branch `betterhans-IntelMac-v1` · machine: Intel Mac, Intel UHD 630, macOS, MoltenVK 1.4.2

## Status: **SOLVED** ✅
3D model stages now render correctly on the **Intel Mac with the Vulkan renderer**.

## Problem
3D model stages (VP2_Dipan_Castle, MBTL_Prison_Tower_Hall, …) did not render on the
**Intel Mac + Vulkan**: the model appeared as a big solid-red / garbled red-blue mess.
OpenGL rendered them fine; Apple Silicon + Vulkan rendered them fine.

## Root cause
The dynamic uniform-buffer **offset alignment was never applied on non-discrete GPUs**.

* `Renderer_VK.NewVulkanDevice` reads `MinUniformBufferOffsetAlignment` (and other limits)
  **only inside `if DeviceType == DiscreteGpu`** (src/render_vk.go ~line 1610).
  Integrated GPUs (Intel UHD 630 **and Apple Silicon**) never enter that branch, so
  `r.minUniformBufferOffsetAlignment` stayed **0**.
* The model program packs many UBOs into one buffer with a stride of
  `uniformSize = max(UBO sizes) = 708` bytes (UBO0 size). Because the alignment was 0,
  every dynamic offset was a multiple of **708**, i.e. **not 32-byte aligned**.
* **Metal requires shader constant-buffer offsets to be multiples of 32 bytes.**
  Metal's validation layer said (with `MTL_DEBUG_LAYER=1`):
  ```
  Fragment Function(main0): the offset into the buffer _496 bound at buffer index 1
    must be a multiple of 32 but was set to 20532.     (and 47k more like it)
  ```
* **Apple Silicon GPUs silently tolerate the misaligned constant buffer; Intel GPUs do
  not** — they read the uniforms from a wrong base, so the model matrix / material / env
  data are garbage → the model renders as solid/garbled red-blue. (2D sprites worked
  because their UBO size, 128/256, happens to be 32-byte aligned.)

## Fix (3 small changes in `src/render_vk.go`)
1. **Read the limit for the *selected* device, whatever its type** (in the existing
   "selected device properties" block, ~line 1642):
   ```go
   r.minUniformBufferOffsetAlignment = uint32(selectedProps.Limits.MinUniformBufferOffsetAlignment)
   ```
   Now reports 256 on Intel (was 0). *This is the root-cause fix.*
2. **Round the model program's UBO stride up to a multiple of 32** (`CreateModelProgram`)
   so Metal's requirement holds regardless of the reported alignment.
3. **Same 32-byte floor in `AlignUniformSize`** (used by the shadow-map program).

## Verification (Intel Mac, Vulkan 1.3)
| Test | Before | After |
|---|---|---|
| VP2_Dipan_Castle | solid red / garbage | ✅ correct castle |
| MBTL_Prison_Tower_Hall | black + red/blue blocks | ✅ correct hall |
| Metal API validation (`MTL_DEBUG_LAYER=1`) | **47,190** alignment errors | **0** |
| 2D stage (interactivestage) | ok | ✅ ok (no regression) |
| MoltenVK `[mvk-error]` | 0 | 0 |
| Startup log | `Min uniform buffer offset alignment: 0` | `256`; `Model uniform buffer: raw minAlignment=256, stride=768` |

## Notes
* The earlier MoltenVK "attribute size > binding stride" error (unused vertex attributes
  bound to binding 0) is a **separate, real** bug (present upstream too). Fixing it did
  NOT fix rendering; it is not the cause. Left as-is.
* This pair of changes also makes the **Apple Silicon** path strictly more correct
  (its stride was 708, now 768) — it worked before only by tolerance.

## Renderer matrix for 3D stages (after the fix)
| | OpenGL 3.3 | Vulkan (MoltenVK) |
|---|---|---|
| Intel Mac (UHD 630) | ✅ renders | ✅ renders (fixed) |
| Arm Mac (M-series) | ✅ | ✅ (with the 40960-texture guard) |

## Related (already fixed earlier this session)
* Oversized model textures: glb embeds a `40960×680` PNG > Metal max (16384 Intel /
  32768 M5) → MoltenVK `SIGABRT`. Fixed by a downscale guard (`scaleTextureToLimit`,
  `maxModelTextureDim`). PR #4048 does NOT fix this (verified).
