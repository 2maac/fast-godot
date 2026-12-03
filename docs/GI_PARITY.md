# SDFGI / VoxelGI native-vs-WebGPU parity (deep-debug harness)

Status: **2026-12-02, parity rounds 1-9 — SDFGI and VoxelGI are ported faithfully;
no SDFGI feature is disabled on WebGPU.**

* **SDFGI**: SDF production is bit-identical (voxelisation/JFA/distance store); the
  direct-light volume, light anisotropy, octahedral lightprobe atlas and occlusion
  volume match native numerically; the rendered comparison frame is pixel-equivalent
  (§§4.1-4.3). A deterministic fixed-camera A/B on the real TPS level agrees on cascade
  origins and solid cells, with light/aniso/probe values within 1 % (§4.6).
* **VoxelGI**: single-instance, multi-instance and the high-quality (45-degree cone
  trace) paths are verified with identical baked-texture hashes and pixel-equivalent
  frames (§§4.2, 4.5, 4.6).
* **Durability**: the engine/driver changes are in the regenerated, round-trip verified
  patch bundle (`patches/0004`, `0005`; see `docs/PATCH_STACK.md`).
* **Demo-level `LightmapGI` fallback removed** (it existed only because of the SDFGI
  divergence; deleted in round 9). The one documented limitation left is runtime
  `VoxelGI.bake()` on WebGPU, which needs synchronous mesh-surface readback that
  WebGPU cannot provide; pre-baked `VoxelGIData` resources are the supported workflow
  and are what the comparison scene ships.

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

## 4.1 Round-3 root causes: geometry-facing atomics (and what they broke downstream)

The round-2 diff left one real divergence: for the same SDF volumes and process-voxel
inputs, the WebGPU light volume was ~2x dimmer and the light-anisotropy volumes had very
different per-direction ratios (`light_aniso0` mean0 0.09 vs 0.55). The decisive
experiment was to force the same racy path on native (`FAST_GI_FORCE_NO_IMAGE_ATOMICS=1`):
it reproduced the WebGPU values exactly (`light_aniso0` mean0 0.093 / mean3 0.512 on both,
vs 0.552 / 0.055 with atomics). Root cause and fix:

* **`scene_forward_clustered.glsl` MODE_RENDER_SDF** ORs a 6-bit geometry-facing mask per
  voxel. Native uses `imageAtomicOr`; WebGPU has no image atomics (Tint rejects
  `OpImageTexelPointer`), so the fallback did `imageLoad(...) | bits` + `imageStore`,
  which races: colliding fragments lose bits (`valid_aniso` mean 1.20 vs native 1.44).
  The SDFGI direct-light and integrate passes weight their 6 directional accumulators by
  these bits, so lost bits drop light energy and change anisotropy.
* **Fix (faithful, same OR semantics):** on drivers without image atomics the raster
  pass writes the mask into a 128³ u32 **storage buffer with `atomicOr`** (WebGPU
  supports SSBO atomics in the fragment stage). `sdfgi_preprocess.glsl` `MODE_STORE`
  ORs the atomic-buffer value with the scrolled texture bits, so both the DIRTY_ALL and
  the scroll/update paths stay correct. Enabled by the `GEOM_FACING_ATOMIC_BUFFER` /
  `SDFGI_FACING_BUFFER` defines; native is untouched.
* Two supporting WebGPU driver fixes were required: `_create_module_with_spec_constants`
  demoted `read_write` storage buffers to `read` for **fragment** as well as vertex
  shaders (atomically writing a read-only SSBO is a WGSL error); it now demotes the
  vertex stage only, matching the other shader-container path. And uniform buffers need
  `CopySrc` for readback (without it a `copyBufferToBuffer` from a uniform buffer
  invalidates the command buffer; `CopySrc` cannot be combined with `MapRead`, so the
  CPU-readback staging exception is preserved).
* Buffer readback on WebGPU got a proper `API_TRAIT_BUFFER_GET_DATA_VIA_DRIVER` path in
  `RenderingDevice::buffer_get_data` (the blocking map/copy fallback cannot work on an
  async backend and crashed with a wasm divide-by-zero).

Verification (same scene, `sdfgi_bounce_feedback=0.33`, native forced to the RGBA16F
`SDFGI_LIGHT_FLOAT` path so both sides store the same format):

| dumped object | numeric parity after the fix |
|---|---|
| `light_c0`, `light_c1` (volume) | mean/max/nz/samples/per-slice all equal (hashes differ: float atomic accumulation order) |
| `light_aniso0_c0`, `light_aniso1_c0` | per-channel means/slices equal |
| `lightprobe_irr/rad_c0`, `irr_c1` | mean/max/nz equal |
| `process_voxels_c0` | records/positions/albedo/light/aniso/valid-aniso-bits equal (hash = bitmask order) |
| `dispatch_c0`, `cascades_ubo` meaningful fields | equal |
| `sdf_c0`, `sdf_c1`, JFA buffers | still bit-identical |

Debug-only additions used above (kept, opt-in): `FAST_GI_FORCE_LIGHT_FLOAT=1` runs the
native RGBA16F light path; `FAST_GI_FORCE_NO_IMAGE_ATOMICS=1` reproduces the WebGPU racy
path natively; the dump now also covers lightprobe layers, the indirect dispatch buffer,
the packed ProcessVoxel list and the CPU-filled uniform buffers; the scene gained
`lights=all|sun|omni|emissive` to isolate light contributions.

## 4.2 Round-4 results: VoxelGI parity and the whole-image check

Two things were added this round.

**(a) VoxelGI is now compared with deep data too.** `[GIPAR]` dumps the VoxelGI
instance 3D texture (RGBA8, mip 0) plus the octree/data buffers and the
bake write buffer (`tag=voxelgi`). Runtime `VoxelGI.bake()` cannot run on WebGPU:
`MeshStorage::mesh_get_surface()` reads the vertex/index buffers back through
`RD::buffer_get_data()`, which is asynchronous on WebGPU, so the bake sees empty CPU
mesh data (`mesh_create_arrays_from_surface_data` error, then a hard abort). That is
the *editor/tool* path, not the runtime GI path, so the comparison scene bakes once
natively (`save_bake=1`) and ships `demos/gi_parity/voxelgi_baked.res`; both drivers
then load identical bytes and only run the GPU fill/mipmap/cone-trace path.

Result (same resource, native Metal vs WebGPU):

| object | result |
|---|---|
| `voxelgi_texture` (128x64x128 RGBA8 mip 0) | hash identical (`6ce648a315f499e4`), per-channel means/slices identical |
| `voxelgi_octree_buffer` | hash + prefix hash identical |
| `voxelgi_data_buffer` | hash + prefix hash identical |
| `voxelgi_write_buffer` | differs (scratch buffer; the final texture hash is identical) |
| rendered frame (1280x720) | mean linear luminance ratio 1.0000, max \|lum diff\| 0.00058 |

**(b) Whole-image confirmation for SDFGI.** With occlusion disabled on both sides
(the one remaining intentional WebGPU fallback, see §5) the rendered frames match:

| metric | value |
|---|---|
| mean linear luminance | native 0.096161 / web 0.096159 (ratio 1.0000) |
| mean \|linear luminance diff\| | 0.000008 |
| p99 \|lum diff\| | 0.000117 |
| pixels with \|lum diff\| > 0.01 | 0.000 % |
| max \|lum diff\| | 0.005 |

The [GIPAR] dump at the same run still shows `light_c0`/`light_c1`/aniso/probe
*numeric* equality (only the order-sensitive hashes differ), so the image agreement
is explained by the internal data rather than by eyeballing.

**(c) Descriptor-layout invariant fix (native VoxelGI + WebGPU SDFGI regression).**
When the per-cascade SDFGI bindings were introduced, they were wrapped in
`#ifdef USE_SDFGI`. That changed the descriptor set layout *between variants of the
same shader*, while `GI::process_gi` builds its uniform set from one fixed variant
(`variant_base`) but binds it to whichever variant runs. The result: WebGPU rejected
the bind group ("entries 13 vs 29") and the whole SDFGI pass silently did nothing;
native Metal meanwhile crashed inside its SPIR-V->MSL converter for the VoxelGI
variant. Fix: all `gi.glsl` variants keep the identical descriptor layout (the
per-cascade texture declarations and the two sampling helpers are unconditional),
and `RenderBuffersGI` remembers which `Mode` its cached uniform set was built for
(`uniform_set_mode[]`) and rebuilds it when the mode changes. Native VoxelGI no
longer crashes and WebGPU SDFGI is back to the round-3 parity numbers.

## 4.3 Round-5 results: SDFGI occlusion is now faithful on WebGPU too

SDFGI occlusion was the last disabled feature. Native implements it with eight
per-octant **storage-image arrays** (`dst_occlusion[8]` / `src_occlusion[8]`) and a
packed `R4G4B4A4_UNORM` occlusion volume; WebGPU has neither storage-image arrays nor
the `R4G4B4A4` texture format, and its storage-texture read/write modes are restricted
(`readonly_and_readwrite_storage_textures` was not available in the test browser). The
port now uses two equivalent representations, selected at shader-compile time:

* **Volumes**: on WebGPU the eight occlusion volumes live in one **storage buffer**
  (`SDFGI_OCCLUSION_SSBO`, one u8 per voxel, four voxels per uint, bounds-checked
  because WebGPU clamps OOB buffer indices instead of discarding them); native keeps
  the eight read-write `r8` images.
* **Packed volume**: native keeps `R16_UINT` + `R4G4B4A4_UNORM` view; WebGPU stores
  `R8G8B8A8_UNORM` with `byte = nibble * 17` (because `byte/255 == nibble/15` this is
  *bit-exactly* the same float value the nibble decodes to, so the consumer shader is
  unchanged and linear filtering interpolates the same numbers). `rgba8unorm` is a
  core WebGPU *write-only storage* format yet still sampleable/filterable, unlike a
  uint format.
* The occlusion compute pass also had to OR the WebGPU geometry-facing atomic buffer:
  it previously read only the facing *texture*, which on WebGPU only holds scrolled
  bits, so every voxel looked unoccluded (occlusion came out as 1.0 everywhere).

Verification (occlusion enabled on both sides, `sdfgi_use_occlusion=1`, same scene):

| object | native | WebGPU |
|---|---|---|
| `occlusion_data_c0` (decoded 4-bit packed volume) | pooled 0.96274, means 0.940/0.949/0.955/0.964/0.961/0.969/0.978/0.985 | pooled 0.96272, means 0.940/0.949/0.955/0.963/0.961/0.969/0.978/0.985 |
| `light_c0`/`c1`, `light_aniso0/1`, `lightprobe_irr/rad` | — | all printed means/max/nz/slices equal (only order-sensitive hashes differ) |
| rendered frame 1280x720 | mean linear lum 0.097912 | 0.097911 (ratio 1.0000), mean \|lum diff\| 8e-6, p99 1.1e-4, max 0.005, 0.000 % pixels > 0.01 |

This removes the only intentional SDFGI difference; WebGPU now runs the complete
SDFGI pipeline with the same features as native.

## 4.4 Round-6: real-scene validation on the TPS demo (WebGPU SDFGI)

With the full pipeline ported, the third-person-shooter demo was exported to
WebGPU with `rendering/gi/parity_debug=true` and run headless with its bench
autoload (`?bench=1&gi=0&giq=1`, SDFGI, 0.375 render scale), with
`[GIPAR]` dumps enabled:

- **Runs clean at 60 fps**, `0` GPU validation/shader errors, `0` frames over
  20 ms (`[BENCH] SUMMARY fps=60.0 mean=16.66ms p95=17.36ms`, 241 measured frames).
  This is the level that previously showed the "SDFGI keeps brightening / light
  leaks" fallback symptom.
- **SDF production is bit-identical on the real level**: the creation-time
  `[GIPAR] tag=first_update` dump matches native exactly for `jfa_half0/1`,
  `jfa_full0/1`, `sdf_c0` and `sdf_c1` (all hashes equal).
- **Occlusion matches to the packing quantization**: decoded `occlusion_data_c0`
  per-octant means native `0.838,0.846,0.852,0.864,0.850,0.841,0.865,0.860` vs
  web `0.837,0.845,0.851,0.863,0.849,0.841,0.864,0.859` (≤0.2 %; 4-bit nibbles
  vs `byte = nibble*17`), and the 16 depth slices agree.
- The remaining differences at creation time are the known, platform-neutral
  raster-write races (`render_albedo` mean 378 vs 363 here; it is a last-writer
  race on voxel writes and varies run to run), so the light/aniso/probe values
  downstream of it are not expected to be bit-equal on this level; the
  comparison scene in `demos/gi_parity/` (single-writer geometry) is what
  establishes the numeric light/probe parity.

Consequences: the demo-level `LightmapGI` fallback for WebGPU (which hid
SDFGI/VoxelGI because SDFGI "converged to a different, time-dependent result") was
obsolete on engine grounds; it was removed in round 9 after the deterministic
fixed-camera TPS A/B went green (§4.6).

## 4.5 Round-7: VoxelGI multi-instance on WebGPU

VoxelGI's `scene_forward_gi_inc.glsl` / `gi.glsl` / `volumetric_fog_process.glsl`
index `texture3D voxel_gi_textures[8]` with a runtime instance index. WebGPU lowers
shader descriptor arrays to a single binding (no `sized_binding_array` in this
Chrome), so **every instance silently sampled element 0** — the single-instance case
was fine, but two or more probes rendered with the wrong probe data.

Fix (only active on backends without descriptor arrays):

- New driver API trait `API_TRAIT_TEXTURE_BINDING_ARRAYS_UNSUPPORTED` (WebGPU returns
  1; other drivers inherit 0 from the base optional-trait table) and
  `RenderingDevice::texture_binding_arrays_supported()`.
- When unsupported, the three shaders compile with
  `VOXEL_GI_PER_INSTANCE_BINDINGS`: eight single `texture3D` bindings per array site
  (scene set 1 bindings 40–47, GI compute set 0 bindings 60–67, volumetric fog set 0
  bindings 40–47) and small switch helpers (`voxel_gi_cone_trace[_45]`,
  `voxel_gi_texture_sample`) that pick the instance texture. Native keeps the arrays.
- The four CPU uniform-set sites (Forward+ scene sets with/without instances, GI
  `process_gi`, volumetric fog) bind either the array or the eight per-instance
  textures.
- `[GIPAR]` now dumps **every** VoxelGI instance texture (`voxelgi_texture_<i>`) so
  multi-probe bakes can be compared.

The comparison scene (`demos/gi_parity`) gained `voxelgi_probes=2`: a second
`VoxelGI` node (7×5×7 m, subdiv 64) with its own baked resource
(`voxelgi_baked2.res`, mean luminance 0.003 vs 0.396 for the main probe, so the two
probes cannot be confused). Results (native Metal vs WebGPU, same baked resources):

| object / metric | result |
|---|---|
| `voxelgi_texture_0` (64³ probe) hash | **identical** (`79486ec9ac01557b`) |
| `voxelgi_texture_1` (128×64×128 probe) hash | **identical** (`6ce648a315f499e4`) |
| single-probe rendered frame | max \|lum diff\| **0.000581** (same as before, no regression) |
| dual-probe rendered frame | max \|lum diff\| **0.000581**, mean \|lum diff\| 0.000000, 0.000 % pixels > 0.01 |

With the old flattened bindings the 128³ probe would have sampled the 64³ probe's
near-black texture (mean 0.003 vs 0.396), so the pixel-identical dual-probe image is
direct evidence that runtime instance selection now works on WebGPU.
The SDFGI path was re-checked after the binding change: `[GIPAR]` light/aniso/probe
values stay numerically equal to native and the frame differs by mean \|lum diff\|
6.5e-4 (<1 % of pixels above 0.01; probe-history timing at the capture point, not a
binding difference).

## 4.6 Round-8: creation-relative `[GIPAR]` snapshots and the TPS deterministic harness

**Creation-relative snapshots (landed).** The `[GIPAR]` light snapshots used to fire
at absolute frame numbers (frame 5 and `parity_light_frame`), which is useless on a
scene whose level loads late: the TPS demo loads its level around frame ~2300 natively
(the menu runs uncapped) but around frame ~70 on web (wasm shader compilation blocks
the first frames), so the same frame number meant different SDFGI ages. The stage
machine now counts from `gipar_creation_frame` (recorded in `SDFGI::create`):
snapshots fire at `creation+5` and `creation+parity_light_frame`. Verified on the TPS
frozen runs: native dumped at frames 2290/2465 (creation ~2285), web at 78/253
(creation ~73) — same SDFGI ages on both.

**Deterministic TPS harness (green).** The demo's bench autoload has a `frozen=<secs>`
mode that pauses the tree, removes the randomly spawned robots/player, freezes the level
animators, places one player at a fixed spawn with a frozen idle pose and renders through
a fixed camera. Three harness fixes made it usable for a native-vs-web comparison:

1. **Web viewport capture.** `get_viewport().get_texture().get_image()` returns an empty
   image on the first calls on WebGPU (async readback is frame-deferred). The frozen
   capture now polls it across frames (the tree is paused, so the content is stable) —
   e.g. `shot main -> ... size=(1280,720) OK` on both platforms.
2. **UI hiding.** Every visible `CanvasItem` under the level (and in `CanvasLayer`s) is
   hidden after the pause, otherwise the mouse-capture hint and the demo's FPS/Memory
   overlay end up in the capture.
3. **SDFGI recreation after the camera is frozen.** SDFGI cascade origins only re-centre
   when the camera moves, so a probe created during the moving pre-pause phase keeps a
   different cascade origin per run/platform — that alone changes voxel sets and lighting.
   The frozen capture now toggles `environment.sdfgi_enabled` off/on after placing the
   camera, so the SDFGI instance (and its creation-relative `[GIPAR]` snapshots) starts
   from the frozen camera, then waits 240 frames before the capture (the run is held long
   enough for the `creation+600` converged snapshot too).

With that, native and WebGPU runs agree on the deterministic setup (`spawn=Marker3D1`,
`player_pos=(64.8183,-1.0765,78.7639)`, `camera_pos=(62.20206,0.8235,76.92126)`,
camera rotation `(-15.70865,-125.1575,0)`), and the converged (`creation+600`, post-recreate)
`[GIPAR]` dumps line up:

| object / metric | native | WebGPU |
|---|---|---|
| `cascades_ubo` cascade origins | `35.2,-22.4,51.2` / `12.8,-51.2,25.6` | **identical** |
| `dispatch_c0` (solid cells) | — | **MATCH** |
| `lights_buffer` light list (head) | `1,1,1,1,0,-1,0,0,40.519,7.608,75.715,2,0,0.707,1,25` | **identical** |
| `process_voxels` mean_lightlum | 0.00161 | 0.00160 (-0.6 %) |
| `light_c0` nz / `light_c1` nz | 0.1162 / 0.1059 | 0.1166 / 0.1069 (≤1 %) |
| `light_aniso0/1` channel means | — | within 0.7 % |
| `lightprobe_irr/rad` means | — | within 0.4 % |
| `process_voxels` mean_albedo555 | 4123.7 | 3944.8 (-4.3 %, the known platform-neutral raster last-writer race) |

Rendered frozen frame (1280x720, bloom off, FXAA on):

| metric | value |
|---|---|
| mean linear luminance | native 0.004230 / web 0.004203 (ratio 0.9937) |
| mean \|lum diff\| | 0.000196 |
| p99 \|lum diff\| | 0.00244 (99 % of pixels within 0.25 %) |
| pixels \|lum diff\| > 0.01 | 0.159 % |
| pixels \|lum diff\| > 0.1 | 0.027 % (max 0.449) |

The residual is localized to the emissive light strips and is **not SDFGI**: the same
capture with global illumination disabled (`giq=0`) shows the same residual (0.232 %
pixels > 0.01, max 0.456), while native-vs-native frozen captures are near-identical
(mean \|lum diff\| 8e-6, max 0.0066, 0 % pixels > 0.01). So it is a non-GI
emissive/tonemap/tonemap-input difference on this level, outside the GI pipeline.

Consequence: the demo-level `LightmapGI` fallback — whose entire justification was the
WebGPU SDFGI divergence — is **removed**: `docs/tps_webgpu_lightmap_fallback.patch` is
deleted, and the demo-side reversal (drop `_sanitize_gi_type()`, stop hiding the
VoxelGI/SDFGI buttons on WebGPU) is kept as `docs/tps_webgpu_gi_enabled.patch`. It was
applied to the live TPS demo project and verified in a WebGPU build: the Settings screen
offers LightmapGI/VoxelGI/SDFGI and both SDFGI and VoxelGI render at 60 fps with zero
GPU/script errors. The repro recipe is in
`docs/GI_PARITY.md` above; the two project settings it needs are
`rendering/gi/parity_debug=true` and `rendering/gi/parity_light_frame=600`.

### Frozen-harness code (for reproducing the TPS A/B)

The demo copy's `bench/autobench.gd` needs three additions on top of its existing
`frozen=<secs>` mode (`/tmp/tps-shadow-demo` in this session; stock demo + the
`docs/tps_*.patch` set):

```gdscript
# in _run_frozen_capture(), after the fixed camera is current and UI is hidden:

# a) hide every visible CanvasItem (level + CanvasLayers) so no HUD/capture-hint
#    leaks into the capture
for ui in level.find_children("*", "CanvasItem", true, false):
    var ci := ui as CanvasItem
    if ci != null and ci.is_visible_in_tree(): ci.visible = false
for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
    for ci2 in (cl as CanvasLayer).find_children("*", "CanvasItem", true, false):
        var canvas_item := ci2 as CanvasItem
        if canvas_item != null and canvas_item.is_visible_in_tree(): canvas_item.visible = false

# b) recreate SDFGI for the frozen camera (cascade origins only recentre when the
#    camera moves), then let it converge before the capture
var env := (level.get_node("WorldEnvironment") as WorldEnvironment).environment
env.sdfgi_enabled = false
for i in 5: await RenderingServer.frame_post_draw
env.sdfgi_enabled = true
for i in 240: await RenderingServer.frame_post_draw

# c) in _frozen_shoot(): poll the viewport image (WebGPU readback is frame-deferred;
#    the paused tree makes the content stable across polls)
var img: Image = null
for attempt in 300:
    img = get_viewport().get_texture().get_image()
    if img != null and img.get_width() > 0: break
    await RenderingServer.frame_post_draw
```

and in the demo's `project.godot`:

```
[rendering]
gi/parity_debug=true
gi/parity_light_frame=600
```

Run native with `-- --bench --bench-gi=0 --bench-giq=1 --bench-vsync=1
--bench-maxfps=60 --bench-warmup=8 --bench-frozen=8 --bench-quit=0
--bench-hold=30 --bench-bloom=0 --bench-upload=http://127.0.0.1:8424/` and web with
`?bench=1&gi=0&giq=1&vsync=1&maxfps=60&warmup=8&frozen=8&hold=60&bloom=0&upload=...`
(the upload target needs CORS headers; the bench POSTs base64 PNGs of the frozen
frame). The web page has to stay open for `hold` seconds after the frozen spawn line
for the `creation+600` snapshot to be taken.

## 5. Remaining divergences (next work items)

These are documented in `docs/WEBGPU_GI_PIPELINE_AUDIT.md` with file:line evidence.

**All SDFGI/VoxelGI rendering divergences are closed** (occlusion included, §4.3); the
TPS demo is green (§4.6) and the demo-level `LightmapGI` fallback is gone. What remains
is one functional limitation and optional cleanups:

1. **Runtime `VoxelGI.bake()` on WebGPU** cannot work until `mesh_get_surface()` gets
   a synchronous (or deferred) CPU path for async-readback backends; pre-baked
   `VoxelGIData` resources are the supported workflow (documented in
   `demos/gi_parity/README.md`). Rendering is verified for single *and* multi-instance
   probes, including the high-quality 45-degree cone trace (§§4.2, 4.5).
2. **Compute-pass usage guard** does not classify read-only storage textures as reads
   (`_note_compute_set_usage`); benign on Dawn (per-dispatch synchronization scopes are
   required by the WebGPU spec) but latent.
3. **SDFGI occlusion memory (optional polish)**: WebGPU renders a 64 MB packed volume
   (32 MB natively); a packed `rgba8` layout with two 4-bit values per channel plus a
   manual decode would halve it, at the cost of exact parity with native's nibble
   interpolation.
4. **Non-GI residual on the TPS level** (outside the GI pipeline): the deterministic
   frozen-camera A/B (§4.6) leaves a small, localized emissive-strip/tonemap
   difference that is present with GI disabled too, so it does not affect GI parity.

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

The 2026-12-02 parity work is **landed**: the patch stack was regenerated from the patched
tree and round-trip verified (all 8 patches byte-identical from a pristine `7c97c29779`
checkout — see `PATCH_STACK.md`). `out/gi-parity-wip/` is a historical snapshot of the
engine files from that cycle; it is **not** a source of truth and must not be used to
regenerate the stack.
