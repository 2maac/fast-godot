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

**Web backend (Forward+ on WebGPU only, no WebGL 2 / mobile web path)**
- WebGPU `RenderingDevice`/`RenderingContext` driver running Godot's Forward+ renderer in the
  browser ([[0004]](patches/0004-webgpu-driver/README.md)).
- Runtime SPIR-V→WGSL shader translation (vendored Tint), per-project HTML5 Fast templates; no
  shader bake ([[0003]](patches/0003-web-html5-fast-export/README.md),
  [[0006]](patches/0006-thirdparty-vendored/README.md)).
- Asynchronous render-pipeline compilation (on by default): hides browser PSO compilation behind
  the ubershader fallback ([[0004]](patches/0004-webgpu-driver/README.md)).
- A settings-only **WebGPU** section: browser-console diagnostics, frame/hitch profiler, perf
  telemetry, async-compilation control, warm-up; all off by default, no GDScript API.
- Web platform extras: `threads=yes` templates (COOP/COEP), Safari storage/cluster limits,
  occlusion culling (Embree), accurate refresh-rate probe, per-project wasm memory ceiling and
  pthread-pool sizing, PWA output ([[0003]](patches/0003-web-html5-fast-export/README.md)).

**Rendering**
- SDFGI and VoxelGI run on WebGPU with full parity (bit-identical SDF production, occlusion,
  multi-instance VoxelGI, 45° cone trace); only runtime `VoxelGI.bake()` is unsupported on web
  ([[0005]](patches/0005-engine-renderer-patches/README.md)).
- Realtime shadows (multi-light positional shadow atlas, dual-paraboloid omni), LightmapGI
  comparison fix.
- Upscalers: bilinear, nearest, FSR 1.0, FSR 2.2, MABA 3 temporal (mode 6, native + WebGPU),
  MetalFX (native Metal only); TAA/MSAA WebGPU paths.
- MABA 3 temporal upscaler as a first-class `Viewport.scaling_3d_mode` value (native + WebGPU).

**Scripting / native APIs**
- **Grit** AOT GDScript→C++ compiler, editor plugin and export wiring; per-project Fast export
  templates ([[0001]](patches/0001-modules-grit/README.md)).
- **CFFI** native-FFI module (14 classes, engine singleton) for editor and native templates; not
  built into web templates, and the HTML5 exporter refuses projects whose scripts reference it
  ([[0002]](patches/0002-modules-cffi/README.md)).
- GDScript-visible surface is otherwise unchanged: the only engine enum addition is the MABA 3
  scaling mode ([`Viewport.SCALING_3D_MODE_MABA`](patches/0005-engine-renderer-patches/README.md)).
  The former `WebGPU` singleton and engine dynamic-resolution API were removed.

**Packaging / identity**
- Per-project Fast templates for native (macOS/Linux/Windows) and HTML5 exports; no shared stock
  template zips ([[0007]](patches/0007-tools-fixtures-docs/README.md)).
- **V2 white-box PCK encryption**: authenticated streaming container (per-64 KiB GMAC tags,
  on-demand chunk decode), a fresh per-export pack key baked into a white-box AES-256 table network
  compiled into that export's template; native + web. V1/MD5 packs are refused — re-export
  templates and packs together ([[0005]](patches/0005-engine-renderer-patches/README.md)).
- Version identity is our own stack commit as a bare hash, `[<stack commit>]` (e.g.
  `4.8.rc.custom_build [c5b656dd06e]`); a trailing `+` means the patch bundle was uncommitted at
  build time ([[0099]](patches/0099-misc/README.md)).
- One build script for editor/native/HTML5 builds and exports, plus test/fixture tooling
  ([[0007]](patches/0007-tools-fixtures-docs/README.md)).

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
