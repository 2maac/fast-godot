# Opt-in WebGPU shader baking for HTML5 Fast exports

Status: **2026-12-05 — opt-in export option (default off) in the `4.8-rc1` patch stack**
(`2b2630811a0`). A web bake roughly doubles the PCK; it removes the runtime
shader-translation/Tint cost of a cold load (measured on the TPS demo: launch→level
running **54.6 s → 13.9 s** on a fresh Chrome profile). Warm-cache loads are unchanged.
Details and numbers below.

This document is engine reference material. Build/state rules stay in the top-level
[README](../README.md).

## 1. Why

An HTML5 Fast build never baked shaders before this option: every shader stage has to be
compiled by glslang to SPIR-V and translated by Tint to WGSL in wasm, then compiled by
the browser (WGSL→MSL/HLSL + PSO). On a cold browser profile that dominates the load —
the TPS demo spent ~31 s of Tint translation alone and ~42 s from pressing Play to a
playable level. Warm profiles hide most of it behind caches (compiled-SPIR-V shader
cache + persistent WGSL cache in IndexedDB), but every engine-stack update changes the
WGSL cache namespace, so returning visitors pay the cold cost again after each update.

The shader baker already produced shader containers for the native PC platforms by
compiling every embedded shader variant in the editor. The WebGPU container can carry
the translated WGSL next to the raw SPIR-V, so the runtime can hand Dawn a ready WGSL
module and never call Tint. That is what this option exports.

The 2026-12-01 stack had web baking on by default and removed it because the packed
shader cache roughly doubled the download. This re-introduces it as an explicit
per-preset choice with the same trade-off.

## 2. How it works

1. **Preset option.** `HTML5 Fast → Shader Baker` maps to
   `shader_baker/enabled` in `export_presets.cfg` (default `false`). With it on, the
   web exporter pushes the `shader_baker` export feature and reports `"webgpu"` as the
   bake target driver (`platform/web/export/export_plugin.cpp`), which activates the
   editor's `ShaderBakerExportPlugin` for this export.
2. **Bake in the editor.** The baker iterates every embedded shader version and, through
   the normal scene-customization pass, the materials in every exported scene, compiles
   their variants and serializes WebGPU shader containers. The containers store the raw
   SPIR-V *and* the WGSL produced on the host by `spirv_preprocess` + Tint
   (`drivers/webgpu/rendering_shader_container_webgpu.cpp`, compiled with
   `WEBGPU_BAKE_WGSL` in every editor). Shader variants with specialization constants are
   baked with WGSL `@id` override declarations, so one baked module serves all
   specializations (`HEADER_FLAG_WGSL_SPECIALIZATION_COMPLETE`).
3. **Packed cache.** The containers are added to the PCK as
   `res://.godot/shader_cache/<shader>/<group-sha256>/<version-sha1>.webgpu.cache`
   (169 files / 389.4 MB for the TPS demo).
4. **Runtime.** `ShaderRD::_load_from_cache()` opens those files instead of compiling;
   `RenderingDeviceDriverWebGPU::_shader_build()` uses the baked WGSL and skips
   `_spv_to_wgsl_cached()` (Tint). The `WebGPU` singleton's `get_stats()` exposes
   `wgsl_baked_hits`.

## 3. Why the editor must be started with `FAST_SHADER_BAKE_TARGET=webgpu`

A shader-cache file is named after a hash that covers the shader source, the variant
defines **and the driver-feature-dependent general `#define`s** (image atomics, half
float, side-effect-only fragments, point size, descriptor arrays, ...). The exporting
editor normally builds its renderer with its own native device (Metal/Vulkan), so its
group hashes differ from the WebGPU build's and every baked file is missed at runtime —
the bake would silently be useless.

`FAST_SHADER_BAKE_TARGET=webgpu` (read once when the process creates its
`RenderingDevice`) makes `RenderingDevice::has_feature()` and
`texture_binding_arrays_supported()` answer with the WebGPU driver's feature set:
no `SUPPORTS_HALF_FLOAT`, no `SUPPORTS_FRAGMENT_SHADER_WITH_ONLY_SIDE_EFFECTS`, no image
atomics, no multiview/VRS, no MetalFX, no buffer device address, no Vulkan memory model,
no depth resolve, no point size, and no texture binding arrays. The renderer then builds
the same general defines the web build uses, so the baked cache hashes match exactly.

Because the renderer feature set is fixed at editor startup, the exporter **rejects** a
bake when the variable is missing (`_get_shader_baker_mismatch()`), rather than shipping
a mis-baked PCK. The variable is only for the exporting editor; it compiles nothing into
the template (a browser process never has it set).

A **clean export** is also required: the editor reuses converted scenes between exports,
and the baker's per-material pass only runs for resources it actually re-customizes.
Delete `<project>/.godot/exported` and `<project>/.godot/shader_cache` when toggling the
bake (or after changing the bake target) so every scene and material is visited again.
Otherwise only the embedded/default shaders are baked.

```sh
# one-time clean, then export (terminal; the editor needs a real renderer, so no --headless)
rm -rf <project>/.godot/exported <project>/.godot/shader_cache

FAST_SHADER_BAKE_TARGET=webgpu GRIT_JOBS=6 \
  ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  --path <project> --export-release "HTML5 Fast" /path/to/site/index.html
```

The variable must be present at editor **startup** (a GUI editor launched from Finder
cannot set it; launch it from a terminal for the bake export, or keep the preset off).

## 4. Measured effect (TPS demo, HTML5 Fast, threads=yes, V2 encrypted pack)

Environment: Apple M5, headless Chrome 158 / WebGPU, game served with COOP/COEP on
localhost, page clock used for phase timings (`--frame-profile` injected into the export
shell by the verification server). *cold* = fresh Chrome profile and empty caches;
*warm* = second launch on the same profile. "load" = Play → level resources loaded;
"add" = level instantiated + first frame; "warm-up" = the demo's 16 reveal steps.

| run | menu (nav→interactive) | load | add | warm-up | Play → running | launch → running |
|---|---:|---:|---:|---:|---:|---:|
| unbaked, previous stack (`2d025146601`), cold | 11.09 s | 18.81 s | 8.72 s | 14.45 s | 41.99 s | 54.60 s |
| unbaked, this stack, cold | 11.06 s | 18.10 s | 8.87 s | 14.29 s | 41.26 s | 53.84 s |
| **baked, this stack, cold** | **4.72 s** | **4.84 s** | **2.04 s** | **0.78 s** | **7.66 s** | **13.88 s** |
| unbaked, previous stack, warm | 4.71 s | 3.87 s | 1.54 s | 1.61 s | 7.03 s | 13.26 s |
| unbaked, this stack, warm | 4.68 s | 2.94 s | 1.76 s | 1.56 s | 6.26 s | 12.46 s |
| **baked, this stack, warm** | **4.27 s** | **4.72 s** | **1.95 s** | **0.86 s** | **7.53 s** | **13.31 s** |

* A cold verbose run of the baked build does **9** Tint translations (163 ms total) vs
  **631** (31.3 s) for an unbaked cold run.
* Remaining shader-cache misses are 16: 8 `SceneForwardClusteredShaderRD` material
  variants the bake did not see, and 8 FSR2 groups whose stages cannot be translated on
  the host (`quadSwapX` subgroup control flow; image atomics / 16-bit integer stages are
  skipped too). Those fall back to the runtime path.
* PCK: unbaked 597,042,172 B → baked 997,581,580 B (389.4 MB of
  `.godot/shader_cache/*.webgpu.cache`, 170 files); `index.wasm` unchanged
  (51,140,372 B). The baked build renders the unchanged scene correctly (screenshots
  match; 0 GPU/script errors).

## 5. When to use it

* **Use it** when cold first-load latency matters more than download size, or when the
  pack is cached by a service worker/PWA and the first paint experience is the goal.
* **Leave it off** for a public site where a ~1 GB download is unacceptable: the warm
  load is the same either way (13.3 s), so the doubled PCK only buys the cold path.
  This is the reason it is opt-in and off by default.
* The bake is not limited to the TPS demo: any HTML5 Fast project gets it through the
  same preset option. The bake size scales with the project's shader/material variety.

## 6. Files

| file | role |
|---|---|
| `platform/web/export/export_plugin.{h,cpp}` | preset option `shader_baker/enabled`, `shader_baker` feature, `get_shader_baker_driver()` returns `"webgpu"`, export-time validation of the bake target and editor renderer |
| `servers/rendering/rendering_device.{h,cpp}` | `FAST_SHADER_BAKE_TARGET=webgpu` feature-set emulation for the exporting editor |
| `editor/export/shader_baker/shader_baker_export_plugin.cpp` | existing baker: compiles variants, customizes exported scenes/materials, packs the cache |
| `drivers/webgpu/rendering_shader_container_webgpu.{h,cpp}` | WebGPU container with baked WGSL + specialization-override handling (`WEBGPU_BAKE_WGSL`) |
| `drivers/webgpu/rendering_device_driver_webgpu.cpp` | runtime consumption of baked WGSL (`get_stage_wgsl()`, `wgsl_baked_hits`) |

## 7. Reproduce

```sh
# 1. Enable the option in the HTML5 Fast preset (export_presets.cfg):
#    shader_baker/enabled=true
# 2. Clean the editor's export caches so materials are re-baked:
rm -rf <project>/.godot/exported <project>/.godot/shader_cache
# 3. Export with the WebGPU feature set emulated (see §3):
FAST_SHADER_BAKE_TARGET=webgpu GRIT_JOBS=6 \
  ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  --path <project> --export-release "HTML5 Fast" /tmp/tps-baked/index.html
# 4. Check the pack carries baked containers:
#    .godot/shader_cache/.../*.webgpu.cache entries (the pack directory is encrypted;
#    the verification harness decrypts it with <project>/.godot/grit/generated/script_pack_key.txt)
# 5. Serve with COOP/COEP and run a fresh Chrome profile; a verbose run reports the
#    remaining "Shader cache miss" lines and "Tint translated SPIR-V" lines.
```
