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
   `_spv_to_wgsl_cached()` (Tint). `webgpu/debug/stats_interval_ms` prints the
   `[WebGPU] stats` line that includes `wgsl_baked_hits`.

## 3. The editor must build its renderer with the WebGPU feature set — handled automatically

A shader-cache file is named after a hash that covers the shader source, the variant
defines **and the driver-feature-dependent general `#define`s** (image atomics, half
float, side-effect-only fragments, point size, descriptor arrays, ...). The exporting
editor normally builds its renderer with its own native device (Metal/Vulkan), so its
group hashes differ from the WebGPU build's and every baked file would be missed at
runtime — the bake would silently be useless. For a web bake the renderer therefore has
to be created with the WebGPU driver's feature set: no `SUPPORTS_HALF_FLOAT`, no
`SUPPORTS_FRAGMENT_SHADER_WITH_ONLY_SIDE_EFFECTS`, no image atomics, no multiview/VRS,
no MetalFX, no buffer device address, no Vulkan memory model, no depth resolve, no point
size, and no texture binding arrays. The renderer then builds the same general defines
the web build uses, and the baked cache hashes match exactly.

That feature set is fixed when the editor creates its renderer (shader group hashes are
computed then), so a plain per-export switch cannot change it. The editor handles this
automatically:

1. **At startup** (in `Main::setup2()`, before the rendering server exists), the editor
   reads `res://export_presets.cfg`; if any HTML5 Fast preset has
   `shader_baker/enabled=true`, it calls
   `RenderingDevice::set_shader_bake_target_webgpu(true)` and the process runs with the
   WebGPU feature set (the log prints "Shader Baker: emulating the WebGPU device feature
   set ...").
2. **CLI exports** (`--export-release`) are a fresh editor process, so they get this
   automatically — no environment variable, no wrapper script.
3. **In the editor GUI**, toggling the option shows the standard restart banner at the
   bottom of the Options tab — the one project settings use for restart-only settings:
   *"Changed settings will be applied to the editor after restarting."* with a
   **Save & Restart** button (the option's `PropertyInfo` is marked
   `PROPERTY_USAGE_RESTART_IF_CHANGED`; the button saves the presets and edited scenes,
   then reloads the editor). Exporting without restarting is rejected with a message
   saying the option takes effect after a restart, so a mis-baked PCK cannot be shipped.
4. **Restart-only modes are guarded:** a native Shader Baker export from an editor that
   is emulating the WebGPU feature set is refused (its bake would use the wrong defines);
   so is a `--headless` export (the shader baker needs a real renderer).

`FAST_SHADER_BAKE_TARGET=webgpu` is no longer needed; it stays as a manual override that
forces the feature-set emulation at startup (debugging/testing, or a project whose preset
file cannot be read). The detection itself compiles nothing into an exported template (a
browser process never emulates anything).

A **clean export** is also required: the editor reuses converted scenes between exports,
and the baker's per-material pass only runs for resources it actually re-customizes.
Delete `<project>/.godot/exported` and `<project>/.godot/shader_cache` when toggling the
bake so every scene and material is visited again; otherwise only the embedded/default
shaders are baked.

```sh
# 1. enable the option in the HTML5 Fast export settings, then click "Save & Restart"
#    (or, for a CLI export, just edit the preset and export)
# 2. one-time clean so materials are re-baked
rm -rf <project>/.godot/exported <project>/.godot/shader_cache
# 3. export: no environment variable, no --headless (the bake needs a real renderer)
GRIT_JOBS=6 ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  --path <project> --export-release "HTML5 Fast" /path/to/site/index.html
```

## 4. Measured effect (TPS demo, HTML5 Fast, threads=yes, V2 encrypted pack)

Environment: Apple M5, headless Chrome 158 / WebGPU, game served with COOP/COEP on
localhost, page clock used for phase timings (`webgpu/debug/frame_profile` enabled in the
project before exporting; earlier builds injected `--frame-profile` into the export's HTML
shell instead). *cold* = fresh Chrome profile and empty caches;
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

The automatic preset detection and restart flow (`6a72d5a49c0`) were verified with the
TPS demo: enabling `shader_baker/enabled` and exporting **without** an environment
variable prints the "Shader Baker: emulating the WebGPU device feature set ..." line once
and produces the same baked PCK (997,581,628 B) and the same runtime behaviour as the
earlier env-var build — 9 Tint translations (164 ms) and the 16 expected cache misses on a
verbose cold Chrome/WebGPU run. An editor GUI smoke run with the preset enabled starts
with the emulation line, exits cleanly and constructs the restart banner without a theme
warning (the export dialog is created during editor startup).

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
| `platform/web/export/export_plugin.{h,cpp}` | preset option `shader_baker/enabled` (restart-required), `shader_baker` feature, `get_shader_baker_driver()` returns `"webgpu"`, export-time validation of the bake target/editor renderer/headless |
| `servers/rendering/rendering_device.{h,cpp}` | WebGPU feature-set emulation for the exporting editor (`set_shader_bake_target_webgpu()`; `FAST_SHADER_BAKE_TARGET=webgpu` manual override) |
| `main/main.cpp` + `editor/export/editor_export_platform.{h,cpp}` | startup detection of a web preset with Shader Baker enabled (`project_has_web_shader_bake_preset()`) before the rendering server is created |
| `editor/export/project_export.{h,cpp}` + `editor/export/editor_export.{h,cpp}` | the export dialog's restart banner ("Save & Restart") for restart-required options, and the immediate preset save |
| `editor/export/shader_baker/shader_baker_export_plugin.cpp` | existing baker: compiles variants, customizes exported scenes/materials, packs the cache |
| `drivers/webgpu/rendering_shader_container_webgpu.{h,cpp}` | WebGPU container with baked WGSL + specialization-override handling (`WEBGPU_BAKE_WGSL`) |
| `drivers/webgpu/rendering_device_driver_webgpu.cpp` | runtime consumption of baked WGSL (`get_stage_wgsl()`, `wgsl_baked_hits`) |

## 7. Reproduce

```sh
# 1. Enable the option in the HTML5 Fast preset (export dialog → Save & Restart, or
#    shader_baker/enabled=true in export_presets.cfg for a CLI export).
# 2. Clean the editor's export caches so materials are re-baked:
rm -rf <project>/.godot/exported <project>/.godot/shader_cache
# 3. Export; the editor detects the preset at startup and emulates the WebGPU feature
#    set by itself (see §3):
GRIT_JOBS=6 ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  --path <project> --export-release "HTML5 Fast" /tmp/tps-baked/index.html
# 4. Check the pack carries baked containers:
#    .godot/shader_cache/.../*.webgpu.cache entries (the pack directory is encrypted;
#    the verification harness decrypts it with <project>/.godot/grit/generated/script_pack_key.txt)
# 5. Serve with COOP/COEP and run a fresh Chrome profile; a verbose run reports the
#    remaining "Shader cache miss" lines and "Tint translated SPIR-V" lines.
```
