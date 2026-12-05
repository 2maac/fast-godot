# Fast Godot — Godot 4.8-rc1 patch stack

This repository holds **our changes to Godot 4.8-rc1 as an ordered patch stack** (not an engine
copy). Upstream base is Godot master commit `7c97c297793` ("Bump version to 4.8-rc"; `version.py`
status `rc`), pinned in [`patches/upstream.lock`](patches/upstream.lock). The shipped web backend is
**Forward+ on WebGPU only**; editor and native builds keep Godot's normal renderers.

Each patch layer lives in its own directory with its diff, its path list and a full technical
README:

```
patches/
  0001-modules-grit/              0001-modules-grit.patch  .layer  README.md
  0002-modules-cffi/              ...
  ...
  0099-misc/
  upstream.lock
tools/apply.sh                    apply the stack to a Godot checkout
tools/make-patches.sh             regenerate the stack from a patched checkout
```

## Features

- **Godot 4.8 Engine Patches** — the stack carries our changes as ordered patches on upstream Godot 4.8-rc1 (`7c97c297793`, [`patches/upstream.lock`](patches/upstream.lock)); each layer is a folder with its diff, path list and technical README in [`patches/`](patches/).
- **CFFI Module** — native FFI from GDScript (14 classes, one engine singleton) for editor and native templates; not built into web templates, and the HTML5 exporter refuses projects whose scripts reference it ([0002-modules-cffi](patches/0002-modules-cffi/README.md)).
- **Grit GDScript Compiler** — AOT GDScript→C++ compiler, editor plugin and export wiring used by every Fast export template ([0001-modules-grit](patches/0001-modules-grit/README.md)).
- **WebGPU Forward+** — the web backend runs Godot's Forward+ renderer on WebGPU only, with no WebGL 2 / Forward Mobile web path ([0003-web-html5-fast-export](patches/0003-web-html5-fast-export/README.md), [0004-webgpu-driver](patches/0004-webgpu-driver/README.md)).
- **Async Pipelines** — asynchronous render-pipeline compilation (on by default) hides the browser's WGSL→backend + PSO compile behind the ubershader fallback ([0004-webgpu-driver](patches/0004-webgpu-driver/README.md)).
- **SDFGI + VoxelGI** — full WebGPU parity: bit-identical SDF production, occlusion, multi-instance VoxelGI and the 45° cone trace; only runtime `VoxelGI.bake()` is unsupported on web ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md)).
- **Realtime Shadows** — multi-light positional shadow atlas and the dual-paraboloid omni path work on WebGPU, plus the LightmapGI comparison fix ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md)).
- **FSR 1/2 + TAA/MSAA** — bilinear, nearest, FSR 1.0, FSR 2.2 and MetalFX (native Metal) upscalers with WebGPU TAA/MSAA paths ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md)).
- **MABA 3 Upscaler** — MABA 3 temporal upscaler as a first-class `Viewport.scaling_3d_mode` value (mode 6, native + WebGPU) ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md)).
- **WebGPU Diagnostics** — a settings-only `webgpu/*` project section: browser-console diagnostics, frame/hitch profiler, perf counters, async-compilation control and warm-up, all off by default ([0004-webgpu-driver](patches/0004-webgpu-driver/README.md)).
- **White-Box Export Encryption** — V2 authenticated streaming PCK: per-64 KiB GMAC tags, on-demand chunk decode and a fresh per-export pack key baked into a white-box AES-256 table network, native + web ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md)).
- **Built in Tree Shaker** — editor build profiles and Grit script stripping drop unused engine content and scripts from Fast builds ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md), [0001-modules-grit](patches/0001-modules-grit/README.md)).
- **Threaded Web Builds** — `threads=yes` HTML5 templates (COOP/COEP) with a dedicated encrypted-pack decode pool for loader-task reads ([0003-web-html5-fast-export](patches/0003-web-html5-fast-export/README.md)).
- **Per-Project Fast Templates** — every Fast export compiles its own template into `<project>/exports/`; no shared or stock template zips ([0001-modules-grit](patches/0001-modules-grit/README.md), [0007-tools-fixtures-docs](patches/0007-tools-fixtures-docs/README.md)).
- **Native Exports** — macOS/Linux/Windows Fast presets alongside HTML5, each built per project from the same stack ([0005-engine-renderer-patches](patches/0005-engine-renderer-patches/README.md), [0099-misc](patches/0099-misc/README.md)).

Additional details not in the title list: version identity `[<stack commit>]` ([0099-misc](patches/0099-misc/README.md)), WebGPU settings/console and the persistent WGSL cache ([0004-webgpu-driver](patches/0004-webgpu-driver/README.md)), vendored Tint/SPIRV-Tools ([0006-thirdparty-vendored](patches/0006-thirdparty-vendored/README.md)), occlusion culling, PWA output, wasm memory ceiling and refresh-rate probe ([0003-web-html5-fast-export](patches/0003-web-html5-fast-export/README.md)), and the build/test tooling ([0007-tools-fixtures-docs](patches/0007-tools-fixtures-docs/README.md)).

## Apply the stack

```sh
git clone https://github.com/godotengine/godot ../godot
git -C ../godot checkout $(sed -n 's/^godot_commit *= *"\(.*\)"/\1/p' patches/upstream.lock)
./tools/apply.sh ../godot
```

Regenerate the bundle after editing the patched tree (add new paths to the owning `.layer` file
first; binary files are handled with `git diff --binary`):

```sh
./tools/make-patches.sh /tmp/godot48-clean
```

Then re-apply the regenerated bundle to a pristine checkout and confirm it still applies and
regenerates byte-identically. Build the editor with `tools/build-editor.sh` from the applied tree
(flags and toolchain requirements are in
[[0007]](patches/0007-tools-fixtures-docs/README.md)).

## Rules that keep the stack sane

- **The patch bundle is the source of truth.** Patch order is fixed; never renumber. A new or
  changed source file only enters the bundle if it is listed in the owning layer's `.layer` file,
  and the layer files must cover every changed file.
- After any regeneration, re-run the round-trip check (fresh checkout + apply + re-diff).
- Do not modify upstream `ResourceLoader::_run_load_task()`.
- Web is Forward+ on WebGPU only; diagnostics are project settings (no GDScript API for them).
- V2 PCK encryption is a hard format break: always re-export templates and packs together.
- Build trees live outside this repo; serialise heavy builds/exports; never run two exports
  concurrently. Do not copy build sizes/hashes into these docs — they belong to the build machine.
