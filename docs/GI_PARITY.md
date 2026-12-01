# SDFGI / VoxelGI native-vs-WebGPU parity (deep-debug harness)

Status: **2026-12-01, parity round 1** — SDF *production* is now bit-identical between
native Metal and the WebGPU driver; SDFGI *consumption* (multi-cascade sampling) and the
light volumes are still divergent and are the next work item. This document describes
the reproducible A/B setup, what each side produces, and the bugs found so far.

## Why this exists

The 2026-12-01 handoff fallback ("WebGPU SDFGI does not match native — the web demo uses
the baked LightmapGI instead") was based on screenshot luminance and a single SDF-volume
mean. That measurement could not say *which* stage diverged, and (see bug 1 below) it was
not even measuring the same data on both sides. This harness compares the actual GPU
buffers the SDFGI pipeline produces, on both drivers, with the same engine code.

## 1. Minimal comparison scene

`demos/gi_parity/` — self-contained Godot 4.8 project, all-procedural (no imports):

* 16x6x16 room, 14 meshes, 3 lights (shadowed directional "sun" through a doorway, two
  omnis), emissive ceiling panel, three albedo-diverse boxes; hidden `VoxelGI` with a
  runtime `VoxelGI.bake()` path; fixed camera; SDFGI `cascades=4`,
  `min_cell_size=0.25`, `bounce_feedback=0.33`, occlusion on, `y_scale=100%`.
* Deterministic run: fixed frame count (240), no animation, 1280x720, `[PARITY]` markers
  (`init/ready/frame/final/quit`), scene digest for cross-platform asset identity.
* Native: `./run_native.sh sdfgi` (also `voxelgi`, `lightmap`, `none`, and
  `key=value` overrides for `sdfgi_*`).
* Web: `"HTML5 Fast"` Grit preset exporting to `exports/web/`; serve with
  `/tmp/fg-verify/serve_coop.py` and drive headless Chrome with
  `/tmp/fg-verify/cdp.mjs`, e.g.

  ```
  cdp.mjs --url 'http://127.0.0.1:8396/index.html?gi=sdfgi&frames=240&quit=1&tag=web' \
          --tag gipar-web --wait-region 'GIPAR\] done tag=light' --quiet-console
  ```

## 2. Engine-side `[GIPAR]` dump (deep-level debug data)

Opt-in via project settings (already set in `demos/gi_parity/project.godot`):

```ini
rendering/gi/parity_debug=true        ; also env FAST_GI_PARITY_DEBUG=1
rendering/gi/parity_light_frame=180   ; frame for the converged-light dump
```

When enabled, `GI::SDFGI` snapshots the shared voxelization/ping-pong buffers with GPU 3D
copies after cascade 0's first full (`DIRTY_ALL`) update — they are overwritten by later
cascades and WebGPU readback is frame-deferred, so snapshots are the only way to read
cascade 0's intermediate state. The dump then polls `RD::texture_get_data` at frame
boundaries and prints one line per buffer:

```
[GIPAR] tag=first_update frame=3 tex=sdf_c0 size=128x128x128 bytes=2097152 \
        hash=00f6e9fd0accd34e mean=35.587 nz=0.9909 solid=0.0091 slices=47.619,42.177,...
```

* `hash` = FNV-1a 64 over the raw volume (bit-exact comparison).
* `slices` = 16 sampled per-z means; jump-flood position volumes report `used`, mean
  position and per-slice used fractions; light volumes report decoded luminance (native
  packed RGBE8985 and WebGPU RGBA16F are decoded to the same unit).
* Buffers dumped: `render_albedo` (r16ui), `render_geom_facing`, `render_emission`
  (r32ui), `jfa_half0/1` (64^3), `jfa_full0/1` (rgba8ui), `sdf_c0`, `sdf_c1` (r8unorm),
  `occlusion0_c0`, and at `parity_light_frame`: `light_c0`, `light_aniso0/1_c0`.

Compare the logs mechanically:

```
python3 tools/gi_parity_cmp.py native.log web.console.log
```

The same dump works on any RenderingDevice backend and prints to the engine log on
native and to the browser console on WebGPU.

## 3. Round-1 result (2026-12-01, Apple M5, Chrome 158 / Dawn-Metal)

First honest native-vs-WebGPU buffer diff (fixed readback, no per-frame SDFGI
re-creation, fixed 3D clears):

| buffer | result |
|---|---|
| `jfa_half0`, `jfa_half1` | **bit-identical** |
| `jfa_full0`, `jfa_full1` | **bit-identical** |
| `sdf_c0` | **bit-identical** (`hash=00f6e9fd0accd34e` both) |
| `sdf_c1` | **bit-identical** (after the encoded-zero-clear fix) |
| `render_emission` | bit-identical |
| `render_albedo` | stats within 0.17 %, hash differs — known benign race: plain `imageStore` last-writer-wins on floor/wall seams that share a voxel, draw order differs per run (also varies run-to-run on native) |
| `render_geom_facing` | stats within ~4 %, hash differs — WebGPU uses the `NO_IMAGE_ATOMICS` read-modify-write fallback instead of `imageAtomicOr`; only affects facing bits (0.009 of voxels) |
| `occlusion0_c0` | differs — occlusion image arrays are flattened to element 0 on WebGPU (occlusion is disabled for rendering there) |
| `light_c0`, `light_aniso0_c0` | differ — WebGPU is much dimmer at the same lit-voxel count; under investigation (see next steps) |
| `light_aniso1_c0` | means agree within 1.5 %, hash differs |

So the **SDF distance volume that ray-marching consumes is now identical** between the
drivers: voxelization, jump flood (half-size + full-size), and the distance store all
match bit-for-bit. The remaining GI divergence is in consumption (see below) and light.

## 4. Bugs found and fixed by this work

Driver (`drivers/webgpu/`, patch 0004):

1. **`texture_get_data` ignored 3D depth** — copied only slice 0 into a
   `row_pitch*mip_h` buffer while native copies the whole volume. Every full-volume
   readback comparing "WebGPU's SDF volume" was actually comparing slice 0 with the
   native volume. Fixed: whole-volume copy + per-slice conversion (also added a proper
   R16Uint→u16 readback conversion; the old generic path byte-clamped it).
2. **3D texture clears only wrote slice 0** — the `wgpuQueueWriteTexture` fallback looped
   mip/array-layer only. SDFGI's shared voxelization volumes and per-cascade light
   volumes are cleared between cascades, so stale voxels from the previous cascade
   remained in z≥1 (shorter SDF distances → light leaks). Fixed: render-attachment
   clears use a 3D view + `depthSlice` per slice, fallback loops z.
3. **Zero clears were not ordered against the frame's command stream** — the fallback
   `wgpuQueueWriteTexture` executes immediately while the graph-recording command buffer
   holding earlier raster/JFA work is only submitted at frame end, so the clear ran
   *before* work it must follow. SDFGI cascade 0 was fine (zero-initialised volume) but
   cascade 1 was built over cascade 0's voxels (`sdf_c1` 23 % shorter). Fixed: zero
   clears are encoded as `copyBufferToTexture` from a persistent zero-filled buffer.

Engine (`servers/rendering/`, patch 0005):

4. **SDFGI was re-created every frame on WebGPU** — `SDFGI::create()` lowered
   `uses_occlusion=false` for the WebGPU fallback, but `sdfgi_update()` compares
   `sdfgi->uses_occlusion` against the Environment setting and re-creates SDFGI on
   mismatch. With occlusion enabled that was every frame, so cascades could never
   converge (this is a better explanation of the "keeps brightening / never matches"
   symptom than the SDF itself). Fixed with a separate `uses_occlusion_config` value used
   only for the re-creation check.

## 5. Remaining divergences (next work items)

These are documented in `docs/WEBGPU_GI_PIPELINE_AUDIT.md` with file:line evidence.

1. **Descriptor arrays are flattened to element 0 on WebGPU.** The SPIR-V preprocessor
   (`flatten_binding_arrays`), the WGSL `binding_array` fallback and
   `uniform_set_create` (binds `ids[0]` only) silently keep one texture of a
   `texture3D arr[N]` binding. SDFGI ray-marching therefore samples cascade 0's
   SDF/light/aniso for *every* cascade in `gi.glsl`, `sdfgi_integrate.glsl` and
   `sdfgi_direct_light.glsl`; VoxelGI samples instance 0 for every instance; the
   occlusion arrays collapse to one image. Fix plan: per-index bindings for the SDFGI
   cascade arrays (sampled textures fit in `maxSampledTexturesPerShaderStage=48`) with
   explicit sampling helpers, and a packed-atlas or per-index refactor for the
   occlusion storage-image arrays (storage-texture limit is 8 per stage).
2. **Light volumes** differ (WebGPU far dimmer at the same lit-voxel count). To isolate
   format from computation, next run should force the RGBA16F light path on native via a
   debug setting and compare `light_c0` directly, then bisect `sdfgi_direct_light` vs
   `sdfgi_integrate`.
3. **Compute-pass usage guard** does not classify read-only storage textures as reads
   (`_note_compute_set_usage`); benign on Dawn (per-dispatch synchronization scopes are
   required by the WebGPU spec) but latent.
4. **Occlusion on WebGPU** is disabled by the `SDFGI_LIGHT_FLOAT` fallback; re-enabling
   it faithfully needs the array fix above.
5. VoxelGI: runtime bake + single instance should work (single-instance arrays degrade
   harmlessly); multi-instance VoxelGI needs the same per-index work. Not yet measured in
   this harness.

## 6. Reproduce

```sh
# Engine tree (patched stack), native instrumented build
cd /tmp/godot48-rc1 && STAGE_EDITOR=0 ./tools/build-editor.sh

# Native capture
cd demos/gi_parity && GODOT=/tmp/godot48-rc1/bin/godot.macos.editor.arm64 \
    LOG=/tmp/gi-parity-native.log ./run_native.sh sdfgi frames=240

# Web capture: sync the instrumented tree into the shared toolchain source, export, serve, run
# (see docs/WEBGPU_HANDOFF.md for the toolchain/hosting recipe; the Grit export rebuilds the
#  wasm from ~/fast_godot_toolchain/engine/source, so it must be synced first).

# Diff
python3 tools/gi_parity_cmp.py /tmp/gi-parity-native.log /tmp/gi-parity-runs/gipar-web.console.log
```

Current work-in-progress engine files are snapshotted under `out/gi-parity-wip/` (not
committed; the patch stack will be regenerated from the patched tree once the remaining
fixes land).
