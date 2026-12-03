# WebGPU driver audit — SDFGI/VoxelGI 3D-storage-compute divergence

Read-only audit of the patched engine tree `/tmp/godot48-rc1` (Godot 4.8-rc1 `7c97c29779` +
Fast Godot patch stack; `patches/0004-webgpu-driver.patch` + `patches/0005-engine-renderer-patches.patch`).
Written by `driver-auditor` (task-2). No source was modified.

**Tree state note.** `/tmp/godot48-rc1` is *not* byte-identical to the repo patch stack:
`diff` of the patch-0004 driver against the tree shows exactly one local change — the
3D `texture_get_data` fix (whole-volume readback) at
`drivers/webgpu/rendering_device_driver_webgpu.cpp:2794-2950`. `gi.cpp` additionally carries the
in-progress `[GIPAR]` parity-dump instrumentation (`gi.cpp:54-350`, lead/task-3). Everything
else I cite below is the same code that produced the known divergent A/B. Line numbers are
from the current `/tmp` tree.

Confidence tags: **[CODE]** = read directly in the source; **[SPEC]** = required by the WebGPU
spec (checked against w3.org/TR/webgpu); **[HYP]** = inference that still needs an experiment.

---

## (a) Pipeline map — SDFGI SDF generation and the exact WebGPU driver entry points

### a.1 Resource creation (`GI::SDFGI::create`, `gi.cpp:767`)

| Resource | Godot format / type / usage | WebGPU physical result | Driver code |
|---|---|---|---|
| `render_albedo` `gi.cpp:799` | `R16_UINT`, 3D 128³, `SAMPLING\|STORAGE\|COPY_TO\|COPY_FROM` | **R32Uint** (16-bit storage is never valid in WebGPU) | `_promote_storage_format` `:3238-3293` (`R16Uint→R32Uint` `:3278`); promotion on `texture_create` `:2064-2076` |
| `render_emission`, `render_emission_aniso` `:802-804` | `R32_UINT` 3D | R32Uint | unchanged |
| `render_occlusion[0..7]` `:809-811` | `R8_UNORM` 3D | R8Unorm (tier1 present in Chrome/Metal per handoff) | `_promote_storage_format:3245-3248` |
| `render_geom_facing` `:817-822` | `R32_UINT` 3D + storage (atomic only if `SUPPORTS_IMAGE_ATOMIC_32_BIT`) | R32Uint; on WebGPU **read_write** storage image (`NO_IMAGE_ATOMICS` path in the shader) | `has_feature`: `SUPPORTS_IMAGE_ATOMIC_32_BIT=false` `:11186-11187`; BGL access from WGSL scan `:5583-5608` |
| `render_sdf[0/1]` `:821-822` | `R8G8B8A8_UINT` 3D | RGBA8Uint | unchanged |
| `render_sdf_half[0/1]` `:829-830` | `RGBA8_UINT` 3D 64³ | RGBA8Uint | unchanged |
| `occlusion_data` `:557-559` (in `create`) | `R16_UINT` 3D `128×256×512`, shareable view `R4G4B4A4_UNORM_PACK16` | R32Uint; the `R4G4B4A4` view is **unreachable** (`pixel_formats_webgpu.h`: `DATA_FORMAT_R4G4B4A4_UNORM_PACK16 → Undefined`) but on WebGPU `light_float=true` substitutes a 1×1 dummy (`gi.cpp:560-570`) | `_promote_storage_format:3278`; dummy via `light_float` (`gi.cpp:839`) |
| `cascade.sdf_tex` `:900` (per cascade) | `R8_UNORM` 3D 128³, `SAMPLING\|STORAGE\|COPY_*` | R8Unorm | `:3245` |
| `cascade.light_data` `:901` | `RGBA16F` 3D on WebGPU (`SDFGI_LIGHT_FLOAT`, `gi.cpp:839-845`) | RGBA16F | — |
| `cascade.light_aniso_0/1_tex` `:903-904` | RGBA8_UNORM / RG8_UNORM | unchanged | — |
| `cascade.solid_cell_dispatch_buffer_call` | storage buffer with `DISPATCH_INDIRECT` | ok — `command_compute_dispatch_indirect` `:10537-10552` | — |

### a.2 Voxelization: `RenderForwardClustered::_render_sdfgi` (`render_forward_clustered.cpp:3382`)

* Called from `GI::SDFGI::render_region` (`gi.cpp:2461`, call at `:2482`) once per pending region,
  with 3 axis-aligned orthographic passes (`render_forward_clustered.cpp:3412-3455`).
* Framebuffer: on WebGPU `SUPPORTS_FRAGMENT_SHADER_WITH_ONLY_SIDE_EFFECTS=false`
  (`driver:11179-11185`) → a throwaway `RGBA8_UNORM` colour attachment + `USE_ATTACHMENT` shader
  variant (`render_forward_clustered.cpp:3451-3475`; shader variant `scene_shader_forward_clustered.cpp:663-672`;
  pipeline framebuffer format `:4853-4865`, SDF pipeline version `:5121-5128`).
* Fragment shader `MODE_RENDER_DEPTH+MODE_RENDER_SDF` (`scene_forward_clustered.glsl:3012-3109`)
  writes through storage images:
  `albedo_volume_grid` r16ui write (`scene_forward_clustered_inc.glsl:442`),
  `emission_grid`/`emission_aniso_grid` r32ui write (`:443-444`),
  `geom_facing_grid` r32ui **read_write** (`:445` — on WebGPU via `NO_IMAGE_ATOMICS`
  imageLoad+imageStore, `scene_forward_clustered.glsl:3046-3050`).
* Driver entries: `command_bind_render_uniform_sets` → `uniform_set_create` (`:6097`) →
  `_get_compatible_bind_group` (`:6645`) because the render-pass uniform set is created from the
  *default material* SDF variant (`render_forward_clustered.cpp:4308-4316`) but drawn with each
  material's own pipeline; bind-group entries for `UNIFORM_TYPE_IMAGE` at `:6391-6407`.

### a.3 Compute preprocess: `GI::SDFGI::render_region` (`gi.cpp:2461`)

One RD compute list (`gi.cpp:2519`, first dispatch `:2526`, final `compute_list_end` `:2789`),
every stage separated by `compute_list_add_barrier` (`gi.cpp:2583,2591,2630,2650,2668,2680,2690,2701,2717,2735,2772`):

1. SCROLL / SCROLL_OCCLUSION (`compute_list_dispatch_indirect`, `gi.cpp:2526`) — scrolls the packed
   `ProcessVoxel` list into the next frame's albedo/facing/light/occlusion.
2. `MODE_INITIALIZE_JUMP_FLOOD_HALF` (`gi.cpp:2622-2630`): reads `render_albedo` (bit0 = solid),
   writes `render_sdf_half[0]`.
3. `PRE_PROCESS_JUMP_FLOOD` half-size: 2 regular passes then break (`gi.cpp:2632-2660`);
   `PRE_PROCESS_JUMP_FLOOD_OPTIMIZED` half-size: 4 passes (`gi.cpp:2661-2674`). Ping-pong sets
   `jump_flood_half_uniform_set[0/1]` (`gi.cpp:1080-1105`).
4. `PRE_PROCESS_JUMP_FLOOD_UPSCALE` (`gi.cpp:2676-2683`): reads `render_sdf_half[0]`, writes `render_sdf[0]`
   (uniform set `gi.cpp:1107-1130`; `passes = nearest_shift(128)-1 = 7` so `(passes&1)?0:1 == 0`).
5. one full-size `PRE_PROCESS_JUMP_FLOOD_OPTIMIZED` pass (`gi.cpp:2685-2691`, set index 0:
   reads `render_sdf[0]`, writes `render_sdf[1]`).
6. `PRE_PROCESS_OCCLUSION` — 8 dispatches writing `dst_occlusion[params.occlusion_index]`
   (`gi.cpp:2706-2718`).
7. `PRE_PROCESS_STORE` (`gi.cpp:2778-2784`): reads `render_sdf[(passes&1)?1:0] = render_sdf[1]`,
   `render_albedo`, `src_occlusion[8]`, `src_light`, `src_light_aniso`, `src_facing`; writes
   `dst_sdf` = `cascade.sdf_tex` (r8unorm) and `dst_occlusion` = `occlusion_data`.
   Distance encoding (`sdfgi_preprocess.glsl:948-975`): `d = (p.xyz != pos) ? 1+length(p.xyz-pos) : 0`,
   `d /= 255`, `imageStore(dst_sdf, pos, vec4(d))` → the r8unorm byte is ≈ (distance+1).

Shader-side storage-image declarations involved:
`sdfgi_preprocess.glsl:15-16` (r16ui src_color, rgba8ui dst_positions),
`:37-38` (rgba8ui JF ping-pong), `:56-58` (`uimage3D dst_occlusion[8]`, r32ui src_facing),
`:83-93` (STORE inputs incl. `image3D src_occlusion[8]`, `writeonly image3D dst_sdf`,
`writeonly uimage3D dst_occlusion`), `:153-155` (SCROLL_OCCLUSION `dst_occlusion[8]`).
WGSL translation: SPIR-V preprocess (`spirv_preprocess.cpp:3556-3583`), Tint, then textual
rewrites in the driver (`rendering_device_driver_webgpu.cpp:4424-4931`): `r16uint→r32uint`
(`:4492-4512`), `r8unorm→r32float` only when tier1 absent (`:4430-4448`; tier1 **is** present in
Chrome/Metal per handoff), read_write split `:4620-4770`, read→sampled `:4772-4930`.

### a.4 Dispatch/barrier plumbing (what a "barrier" becomes)

* `RenderingDevice::compute_list_add_barrier` = **end the RD list and begin a new one**
  (`servers/rendering/rendering_device.cpp:7596-7611`); `compute_list_end` only resets CPU state
  (`:7618-7626`) — it does **not** call the driver.
* Driver begins a WebGPU compute pass lazily on the next compute-pipeline bind
  (`command_bind_compute_pipeline` `:10234-10251`), and ends it when a render pass starts,
  when the rw-shadow sync runs (`:7046-7050`), when the PC ring flushes (`:8222-8269`), or at
  command-buffer end. Multiple RD compute lists therefore share one WebGPU compute pass unless
  `_compute_pass_usage_guard` splits it.
* `_compute_pass_usage_guard` (`:10415-10520`) splits the pass when the *next* dispatch writes a
  subresource that the current scope read, or reads one that the current scope wrote
  (`_tex_use_overlaps` `:10345-10360`). Usage classification is `_note_compute_set_usage`
  (`:10389-10413`): `written` iff `storageTexture.access ∈ {WriteOnly, ReadWrite}`, `read` iff
  `texture.sampleType` is a real sample type. **Read-only storage textures are classified as
  neither** (see H5).
* `wgpuComputePassEncoderDispatchWorkgroups` `:10533`; indirect `:10550`.

### a.5 Consumption of the SDF volume (ray march)

* `GI::process_gi` (`gi.cpp:4392`) binds, per cascade set 0:
  binding 1 = **array of 8 `cascade.sdf_tex`**, binding 2 = 8 `light_tex`, 3/4 = 8 aniso
  (`gi.cpp:4518`, `:4531`, `:4544`, `:4557`). Shader declares them as arrays:
  `gi.glsl:25-28` `uniform texture3D sdf_cascades[SDFGI_MAX_CASCADES]` etc.,
  used at `gi.glsl:415` and `:431` (`textureLod(sampler3D(sdf_cascades[i], …))`).
* Direct-light/integrate compute shaders: `sdfgi_direct_light.glsl:11` +
  `:412`, `sdfgi_integrate.glsl:13-16` (used at `:231,260-262`) — same array pattern;
  arrays bound in `gi.cpp:1131-1140` (direct light, `sdf_cascades` only) and `:1382-1412` (integrate, four arrays).
* Scene shader per-pixel VoxelGI: `scene_forward_clustered_inc.glsl:416`
  `uniform texture3D voxel_gi_textures[MAX_VOXEL_GI_INSTANCES]`, bound 8× in
  `_setup_sdfgi_render_pass_uniform_set` (`render_forward_clustered.cpp:4185-4196`).

### a.6 Instrumentation/readback path

* `RD::texture_get_data` (`rendering_device.cpp:3006`): native (Metal/Vulkan) path copies
  **every depth slice** (`texture_region_size.z = MAX(1u, tex->depth >> i)`, `:3060-3066`) into a
  tight `get_image_format_required_size(..., depth, ...)` buffer (`:3100-3110`).
* WebGPU path is routed to the driver (`:3026-3033`, `API_TRAIT_TEXTURE_GET_DATA_VIA_DRIVER`);
  driver implementation `:2794-2950`. In the *shipped patch stack* this copied **one slice**
  (`patches/0004-webgpu-driver.patch`, the hunk around `extent = { mip_w, mip_h, 1 }`,
  `origin = {0,0,p_layer}`); `/tmp` has the local whole-volume fix (`:2811-2814, 2841-2865,
  2927-2933`). The `[GIPAR]` printer assumes a full volume
  (`gi.cpp:159-203`: `voxels = width*height*depth`, indexes `p_data[z*slice_voxels+i]`).

---

## (b) Ranked hypotheses + the cheapest falsifying experiment

### H1 — [CODE, high confidence] WebGPU clears only **slice 0 of 3D textures**, so SDFGI's shared voxelization volumes are never reset between cascades and its per-cascade light volumes are never reset at all.

Evidence:
* `command_clear_color_texture` (`driver:7499-7609`). For 3D SDFGI textures the
  `RenderAttachment` fast path is not taken (their usage is
  `SAMPLING\|STORAGE\|COPY_TO\|COPY_FROM`, `gi.cpp:794`), so the `wgpuQueueWriteTexture` fallback runs:
  it loops only over `mip` and **array layer** (`:7569-7570`), computes `w*h`, and issues
  `wgpuQueueWriteTexture(..., extent = {w,h,1})` at `origin = {0,0,layer}` (`:7600-7607`).
  A 3D texture has `array_layers == 1`, so **z=1..127 are never written.**
* `create_clear_texture` (`gi.cpp:755-763`) passes `p_layers = p_format.array_layers == 1`, and is
  harmless only because WebGPU zero-initialises fresh resources.
* Runtime clears that matter:
  * `gi.cpp:2473-2479` — when the region moves to a new cascade, `render_albedo` /
    `render_emission` / `render_emission_aniso` / `render_geom_facing` (one shared 128³ volume
    reused for every cascade) are cleared. Only slice 0 is actually cleared on WebGPU.
  * `gi.cpp:2786-2788` — after a cascade's SDF rebuild, `cascade.light_tex`,
    `light_aniso_0_tex`, `light_aniso_1_tex` (3D) are cleared. Only slice 0 is actually cleared.
* Native clears the whole volume: Vulkan `vkCmdClearColorImage` with
  `layerCount=1` clears all 3D depth slices by spec (`drivers/vulkan/rendering_device_driver_vulkan.cpp:5242-5257`);
  Metal attaches the 3D texture to a render pass whose load-action clear covers the full volume
  (`drivers/metal/metal3_objects.cpp:481-521`, `is3D → layerStart=0`).
* Consequence: from the second update onward, `render_albedo` still contains 127/128 of the
  *previous cascade's* voxelized geometry when the current cascade's SDF is built → the solid set
  fed to the jump flood is a union of two cascades → the SDF distance to the nearest (false) solid
  is systematically **shorter** — exactly the reported 12.3→4.3/255 collapse. The same mechanism
  leaves stale light in 127 light-volume slices after each rebuild, which the static/dynamic light
  passes only partially overwrite per frame (`process_offset/process_increment`,
  `gi.cpp:1688-1698`) → progressive brightening, amplified by `bounce_feedback`.

**Sharp, testable prediction for the re-measured dump.** ``sdf_c0`` **slice 0 should match native**
(it is the one slice the clear does reset), while slices ``z >= 1`` should be systematically
shorter on WebGPU; equivalently, ``render_albedo``'s solid fraction per slice should be equal on
slice 0 and higher on WebGPU for ``z >= 1`` after the environment has updated more than once.
Cascade 0 is contaminated from the *second* update onward (its clear leaves cascade N-1's
geometry in slices 1..127); the very first DIRTY_ALL update still has a zero-initialised volume, so
a first-update dump is not expected to show this.

Cheapest experiment (no native rebuild):
1. Web-only: change the writeTexture fallback loop to `for z in 0..tex->depth` (or add a
   `z_count = dimension==3D ? depth : layer_count`), rebuild web only, re-run the parity scene.
   Prediction: SDF distance mean and the leak/brightening both move to native.
2. Even cheaper, zero-rebuild diagnostic: add one `[GIPAR]` entry for `render_albedo` immediately
   *after* the `cascade_prev != cascade` clear (`gi.cpp:2479`) for cascade 1; on WebGPU slices
   1..127 will be non-zero (stale), on native all zero. Same for `cascades[0].light_tex` after
   `gi.cpp:2788`.

### H2 — [CODE high / impact high] 3D texture **arrays are flattened to one binding**, so every cascade of every SDFGI ray-march samples cascade 0's SDF/light volumes (and every VoxelGI instance samples instance 0).

Evidence:
* SPIR-V preprocess `flatten_binding_arrays` (`spirv_preprocess.cpp:2841-3131`): strips the
  `OpTypeArray` of a handle type (`:3013-3020`), strips the `OpAccessChain` selecting an element
  (`:3031-3038`) and rewrites its result to the base variable id (`:3109-3113`) — **the index is
  dropped**. Runs for every stage before Tint (`prepare_for_tint:3578`).
* Second line of defence in WGSL text: `binding_array<T,N> → T` and `var[expr] → var`
  (`driver:4551-4618`, explicitly "degrades to single-element access").
* Bind-group creation binds only `uniform.ids[0]` for `UNIFORM_TYPE_TEXTURE` (`driver:6171-6191`)
  and `UNIFORM_TYPE_IMAGE` (`:6391-6407`). No warning is emitted.
* Affected SDFGI/VoxelGI resources: `gi.glsl:25-28` (`sdf_cascades[8]`, `light_cascades[8]`,
  aniso arrays; arrays bound at `gi.cpp:4518-4580`), `sdfgi_direct_light.glsl:11`,
  `sdfgi_integrate.glsl:13-16`, `scene_forward_clustered_inc.glsl:416` (`voxel_gi_textures[8]`).
* Why it fits the symptom set: it corrupts only the *consumption* of the GI volumes, so (a) the SDF
  *production* can still be almost right, (b) LightmapGI (no 3D-texture arrays) is pixel-identical,
  (c) the documented light-path fallbacks make no difference, (d) rays for cascades 1..N sample
  cascade 0's volume with the wrong transform ⇒ arbitrary short hits ⇒ broad light leaks, and the
  multi-bounce feedback loop (`light_cascades[hit_cascade]` also reads cascade 0) makes it grow.

Cheapest experiment: native-only 2-line shader hack — change `sdf_cascades[i]`,
`light_cascades[i]`, `aniso0_cascades[i]`, `aniso1_cascades[i]` (`gi.glsl:415,431,260-267`;
`sdfgi_integrate.glsl:231,260-264`; `sdfgi_direct_light.glsl:412`) to index `0`; rebuild native
only and A/B against the reference native capture. If the native image then leaks/brightens like
WebGPU, H2 is confirmed. A WebGPU-only cheaper proxy: run with `sdfgi_cascades=1` on both
platforms — if WebGPU-4-cascade ≈ WebGPU-1-cascade but native-4-cascade ≠ native-1-cascade,
H2 dominates.

### H3 — [CODE high / measurement] The "SDF volume is shorter on WebGPU" datum is probably invalid: the *shipped* WebGPU `texture_get_data` returned one slice while native returned the full volume.

Evidence:
* Shipped patch-stack driver: `origin = {0,0,p_layer}`, `extent = {w,h,1}`,
  `buffer_size = row_pitch*mip_h`, `result.resize(w*h*rd_bpp)`
  (`patches/0004-webgpu-driver.patch`, `texture_get_data` hunk). `p_layer` is validated
  `< tex->layers` (`rendering_device.cpp:3017`) which is 1 for a 3D texture, so it is always
  slice 0.
* Native path returns the **full** `w*h*depth` volume (`rendering_device.cpp:3044-3110`).
* Any instrumentation that treats the returned Vector as a volume (the `[GIPAR]` printer does:
  `gi.cpp:160-202`) computes a full-volume mean on native and reads out of bounds / slice-0-only
  on WebGPU. "Mean 4.3/255" with "same solid fraction" is exactly what a one-slice buffer
  interpreted as a volume produces.
* `/tmp` already contains the fix (`driver:2811-2814, 2841-2865, 2927-2933`), so the next dump is
  the first trustworthy one.

Cheapest experiment: with the fixed readback run `[GIPAR]` on both platforms and compare
full-volume mean **and** the per-slice means for `sdf_c0`; additionally cross-check one value with
a compute-shader reduction written to a storage buffer (buffer readback is unaffected by this
bug). Prediction: with the fixed path, cascade-0 SDF slice-0 means agree, and H1 shows up as a
difference in higher cascade slices / at second-update frames instead. **Do not compare only
whole-volume means: the one slice that WebGPU does clear is exactly the slice the old
instrumentation measured.**

### H4 — [CODE] Occlusion storage-image **arrays** (`image3D dst_occlusion[8]`, `image3D src_occlusion[8]`) also collapse to element 0.

Evidence: `sdfgi_preprocess.glsl:57` (`dst_occlusion[8]` read_write), `:87` (`src_occlusion[8]`
readonly), `:153` (`dst_occlusion[8]`); writes/reads use `params.occlusion_index`/loop index
(`:975`, `:1005-1011`). After H2's flattening every one of the 8 occlusion dispatches writes
`render_occlusion[0]` and `MODE_STORE` packs the same texture 8×. Bound ids[0] only
(`driver:6391-6407`, uniform sets `gi.cpp:1010-1018, 1060-1075`).

Impact today: on WebGPU `light_float → uses_occlusion=false` and `occlusion_texture` is a 1×1
dummy (`gi.cpp:560-570, 839-841`), so this does not reach the final image — but it corrupts the
`occlusion_data` dump and would matter if occlusion were re-enabled. Do not treat an occlusion
dump mismatch as evidence about the SDF.

Cheapest experiment: dump `occlusion_data` on both platforms; WebGPU will have the same 16-bit
value in all 8 cascade slots while native's differ.

### H5 — [CODE/SPEC] The compute-pass splitter never splits SDFGI's jump-flood ping-pong: read-only storage textures are not classified as reads. Correctness then depends on Dawn's per-dispatch barriers (which the spec requires, and Dawn implements), so this is likely *not* the cause — but it is a latent bug and worth confirming.

Evidence: `_note_compute_set_usage` `driver:10389-10413` — `writable` for WriteOnly/ReadWrite,
`sampled` for `texture.sampleType`, but a `texture_storage_*<F, read>` binding has
`texture.sampleType == Undefined` and `access == ReadOnly`, so the JFA's read of `src_positions`
is invisible to the guard. The JF ping-pong (read A write B, then read B write A) therefore stays
in one WebGPU compute pass. **[SPEC]** says "In a compute pass, each dispatch command is one usage
scope" (WebGPU §3.4.4 Synchronization) and the implementation must synchronize across usage scopes;
Dawn implements per-dispatch synchronization scopes (`dawn` commit 76732abf "Properly implement
per-dispatch synchronization scopes", which also added the D3D12/Vulkan storage-buffer barriers
between compute dispatches). So writes are ordered on Chrome/Dawn-Metal.

Cheapest experiment: add ReadOnly storage textures to the `read` set in `_note_compute_set_usage`
(recreating the split behaviour the driver intended) and diff `jfa_half0/1`, `jfa_full0/1`,
`sdf_c0`. Bit-identical output ⇒ hazards were fine; any change ⇒ the backend/browser did not
insert the per-dispatch barrier.

### H6 — [CODE] Readback staging/latency issues can still corrupt dumps even after the 3D fix: the WebGPU readback is frame-deferred, mip-0 only, `p_layer` ignored for 3D, and the whole-volume copy uses `rowsPerImage = mip_h` with a 256-byte-aligned row pitch.

Evidence: `driver:2794-2950` — cache key `(texture ^ layer<<48)` with one entry per texture; first
call returns empty; a second call in the same frame returns the *previous* snapshot
(`entry->has_data=false` after consumption, `:2877`); 3D reads always start at slice 0 and ignore
`mip`/`p_layer` (`:2924-2933`). The `[GIPAR]` poll must call `texture_get_data` until it returns
non-empty and must not assume the data is the current frame's.

Cheapest experiment: dump the same texture twice in one frame and compare hashes; also compare a
compute-shader-reduction value against the CPU mean for the same frame index.

### H7 — [CODE, low for this config] rw-split shadow path (only if `texture-formats-tier2` / `readonly_and_readwrite_storage_textures` are missing, i.e. not Chrome/Metal) approximates read_write storage images with a sampled shadow copy that is synced after each dispatch.

Evidence: `_wgsl_read_write_storage_supported` `driver:233-261` and format list `:208-229`
(`r8unorm` read_write needs tier2; `r32uint` is always allowed); split `:4620-4770`; shadow
creation/binding `:6537-6601`; post-dispatch sync `:6999-7130`. If a browser lacks the feature, the
SDFGI occlusion image (and the geom-facing RMW fallback) switches to a *copy* that is only synced
after dispatches — reads inside a dispatch see the pre-dispatch snapshot (native semantics allow
that too) but the copy is `texture_3d<f32>` sampled, which fails for R32Float without
`float32-filterable` and is then substituted with a blank fallback
(`uniform_set_create:6216-6224`), silently zeroing the data.

Cheapest experiment: Safari/Firefox (or force `has_texture_formats_tier2=false`) and dump
`occlusion0_c0`; expect zeros/garbage.

### H8 — [CODE, fragile but verified benign here] The WGSL scanners that pick BGL formats/dimensions are textual (`@group(...)`/`@binding(...)` + whitelist in `driver:4950-5307`); an unknown storage format name silently falls back to `RGBA8Unorm` (`:5243`, `:5599`).

For the SDFGI shaders the emitted text matches (I traced `texture_storage_3d<r32uint, write>`,
`<rgba8uint, read>`, `<r8unorm, write>`, `<r16uint→r32uint, …>`; dimension scan hits
`texture_storage_3d` at `:5017-5018`), so this is not the cause. It is the most likely place for a
silent future regression (baked WGSL vs runtime Tint text differences).

Cheapest experiment: log `wgsl_storage_tex_format` / `wgsl_tex_dims` / `wgsl_storage_tex_access`
for the 5 SDFGI preprocess pipelines + the SDF scene variant and check them against
`_promote_storage_format`.

---

## (c) Driver bugs/limitations I am confident about (independent of the SDFGI root cause)

1. **3D texture clear writes only one z-slice** — `driver:7551-7609` (`extent.z = 1`, loop over
   array layers only). Affects every 3D clear in the engine, not just SDFGI: SDFGI shared
   voxelization volumes, SDFGI light/aniso volumes, VoxelGI equivalent clears, any
   `RD::texture_clear` on a `TEXTURE_TYPE_3D`. This is THE top fix candidate.
2. **Descriptor arrays of handles are silently degraded to element 0** —
   `spirv_preprocess.cpp:2841-3131` + `driver:4551-4618` + `driver:6186-6190`/`:6394-6399`.
   SDFGI (`sdf_cascades[8]`, `light_cascades[8]`, aniso arrays), VoxelGI
   (`voxel_gi_textures[8]`), lightmaps (`lightmap_textures[N]`), occlusion images. No warning;
   `_get_compatible_bind_group` can additionally drop entries missing from the target BGL
   (`:6904-6917`).
3. **Versioned `read_write` storage image support**: r16uint is always promoted to R32Uint
   (`_promote_storage_format:3278`) and the WGSL rewritten (`:4508`); value-preserving for
   SDFGI's albedo (the packed value is 16-bit) — **not** a cause here, contrary to one of the
   task's candidate hypotheses. `r8unorm`/`rgba8uint` read_write additionally require tier2, and
   `r16*`/`r8*` storage requires tier1; with neither, the driver converts read-only storage to
   sampled textures (`:4772-4930`) and read_write to write+shadow (`:4620-4770`).
4. **Read-only storage textures are not tracked as reads** by the compute-pass splitter
   (`:10389-10413`). Benign on Dawn (per-dispatch synchronization scopes) but makes
   `compute_list_add_barrier` meaningless as far as WebGPU pass boundaries are concerned, and
   write-write conflicts are not checked at all.
5. **3D readback ignored the depth dimension until the local `/tmp` fix** (`:2794-2950`);
   array-layer readback for 3D still only reads from slice 0 with mip 0, and readback is
   one-frame deferred.
6. **No 2D views of 3D textures**: the driver compensates by substituting fallback textures
   (`uniform_set_create:6234-6239`) — i.e. a silent data-loss path if some renderer path relies
   on it (e.g. a format-override view).
7. `texture_get_copyable_layout` for 3D uses `wgpu_format_pixel_size(tex->format)` and
   `rows_for_size = mip_height` only (`:2742-2777`) — fine for its one use (2D readback sizing)
   but a trap for anyone extending it.

## (d) Suggested instrumentation points

1. `driver:7551` (`command_clear_color_texture`, non-attachment path): `WARN_PRINT_ONCE` when
   `tex->dimension == WGPUTextureDimension_3D`, and count calls. Cheapest proof of H1.
2. `gi.cpp:2479` / `gi.cpp:2788`: add a `[GIPAR]` entry for `render_albedo` (and
   `cascades[0].light_tex`) immediately *after* the clear, then compare per-slice means
   native vs web. Expect all-zero slices on native, stale slices on web.
3. `gi.cpp:377/390` (GIPAR): dump `sdf_c0`/`light_c0` for **cascade 1..N**, not only cascade 0
   (the current `_gipar_begin_light` only adds `cascades[0]`, `gi.cpp:368-392`).
4. `driver:6186` / `:6394` (`uniform_set_create` TEXTURE/IMAGE): log a warning with
   set/binding/`ids.size()` whenever `ids.size() > 1` and only `ids[0]` is bound — immediately
   lists every degraded descriptor array (sdf_cascades, light_cascades, aniso arrays,
   voxel_gi_textures, dst_occlusion, src_occlusion, lightmap arrays).
5. `driver:10389` (`_note_compute_set_usage`): count dispatches that are *not* split and log the
   number of `wgpuCommandEncoderBeginComputePass` calls per `render_region` (expect ~1 today;
   ~14 if read-only storage reads are tracked).
6. `driver:5243`/`:5287` and the dimension scan `:4950-5080`: one-time log of the derived BGL
   storage format/access/dimension for the 5 SDFGI preprocess pipelines.
7. Compare `[GIPAR]` `render_albedo` **solid fraction** per cascade-slice on both platforms: H1
   predicts the web solid fraction rises in the slices that are not re-rendered, which is the
   direct link to the "same solid fraction" observation being misleading.
8. `_get_compatible_bind_group` (`driver:6645-6917`): log when `filtered.size() !=
   adapted.size()` or when `_unused_storage_substitute` (`:6083-6095`) fires for a binding the
   shader actually uses — this is where a storage image can be replaced by a placeholder view.

## Appendix — WebGPU/Dawn facts used above

* **Usage/synchronization scopes** (synchronization): "In a compute pass, each dispatch command
  (`dispatchWorkgroups()` / `dispatchWorkgroupsIndirect()`) is one usage scope." A usage scope is a
  range of operations that "may execute in a concurrent fashion", so implementations must
  synchronize at scope boundaries. ⇒ dispatch→dispatch read-after-write is the implementation's
  job; Chrome/Dawn does it via per-dispatch synchronization scopes (dawn commit 76732abf
  "Properly implement per-dispatch synchronization scopes"; earlier D3D12/Vulkan patch
  "Insert storage buffer barriers between compute pass dispatches").
  <https://www.w3.org/TR/webgpu/#programming-model-synchronization>
* **3D textures and attachments/views**: WebGPU has no 2D views of 3D textures and 3D textures
  cannot be colour attachments (`colorAttachment.depthSlice` is only for 2D-array). The driver
  already encodes this fallback (`driver:6234-6239`).
* **Storage texel formats**: base WebGPU storage formats are r32*/rgba8*/rgba16*/rgba32*;
  `texture-formats-tier1` adds r8unorm/rg8unorm/r16float etc. as storage formats,
  `texture-formats-tier2` adds r8uint/r16uint etc.; the WGSL language feature
  `readonly_and_readwrite_storage_textures` is what enables `read`/`read_write` access.
  Per the project handoff, Chrome/Dawn-Metal provides tier1 + tier2 + rw storage, which is what
  the driver assumes when it keeps r8unorm physical (`_promote_storage_format:3245`).
* **Resource initialisation**: WebGPU zero-initialises freshly created resources, which is why the
  one-slice clear at *creation* time is benign and only the runtime clears (H1) matter.

## Resolution (2026-12-02)

This audit predates the parity work in `docs/GI_PARITY.md`; several findings are now
fixed in the WebGPU driver / RD renderer (patch stack regenerated, see
`docs/PATCH_STACK.md` 2026-12-02):

- **H2 (descriptor arrays flattened to element 0)** — SDFGI no longer uses texture
  arrays: each cascade is a separate binding (20–51) with explicit sampling helpers
  (`_sdfgi_append_cascade_textures` on the CPU side) in `gi.glsl`,
  `sdfgi_integrate.glsl` and `sdfgi_direct_light.glsl`. VoxelGI's
  `voxel_gi_textures[8]` is handled by the driver
  `API_TRAIT_TEXTURE_BINDING_ARRAYS_UNSUPPORTED` trait and the
  `VOXEL_GI_PER_INSTANCE_BINDINGS` shader variant (eight single bindings + switch
  helpers); single- and multi-instance rendering are both verified
  (`docs/GI_PARITY.md` §§4.2, 4.5).
- **H4 (occlusion storage-image arrays)** — implemented with WebGPU-compatible
  resources instead of arrays: eight per-octant volumes in one storage buffer
  (`SDFGI_OCCLUSION_SSBO`, shader-side bounds checks), packed occlusion volume as
  `R8G8B8A8_UNORM` with `byte = nibble * 17` (same floats as the native nibble decode
  after `byte/255`), and the occlusion pass ORs the geometry-facing atomic buffer.
  `uses_occlusion=false`, the 1×1 dummy texture and the `R4G4B4A4` view on WebGPU are
  gone; `occlusion_data` matches native (pooled 0.96272 vs 0.96274 on the comparison
  scene) and the full SDFGI image is pixel-equivalent.
- **H1/H3/H5 (3D readback depth, 3D clear, recreate-every-frame)** — fixed (whole-volume
  depth-aware readback, ordered zero-clear copies, `uses_occlusion_config` recreation
  check). SDF production is bit-identical.
- **Geometry-facing atomics** — the racy image load/store fallback was replaced by
  storage-buffer `atomicOr` (WebGPU has no image atomics); without it the direct-light
  energy/anisotropy diverged. See `docs/GI_PARITY.md` §4.1.
