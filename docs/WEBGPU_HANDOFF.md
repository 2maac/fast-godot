# Fast Godot WebGPU handoff — 4.8-rc1 port

> **2026-12-02: BOTH pmndrs upscalers have been REMOVED (temporal mode 7, then
> spatial mode 6).** At the owner's request the pmndrs upscaler port is gone from
> the stack: the `PmndrsTemporal` and `PmndrsSpatial` effects, all their WGSL and
> SPIR-V modules, the `PMNDRS_TEMPORAL` (7) and `PMNDRS_SPATIAL` (6) enum values,
> the `rendering/pmndrs_temporal/*` settings, the FSR2-slot and spatial-upscaler
> seams, the `tools/pmndrs_wgsl_to_spirv` generator, and the TPS demo's "pmndrs
> Temporal"/"pmndrs Spatial" Settings buttons. Scaling modes 0-5 remain (bilinear,
> nearest, FSR 1, FSR 2, MetalFX) and `SCALING_3D_MODE_MAX` is 6. Every section
> below that mentions pmndrs, mode 6/mode 7, "milestone 1/2b" or the pmndrs port
> docs is **history, not current state**; those port docs were deleted. See the two
> removal sections below.

> **2026-12-02 (GI parity rounds 1-3):** the WebGPU SDFGI mismatch is being attacked with
> internal-buffer A/B dumps instead of screenshot luminance. On the fixed comparison scene
> (`demos/gi_parity/`) SDF *production* is **bit-identical** (`sdf_c0`/`sdf_c1`/JFA hashes
> match) and SDFGI *consumption* now matches numerically too: per-cascade sampled textures
> are bound one-per-cascade, and the WebGPU geometry-facing atomic fallback was replaced by
> a storage-buffer `atomicOr` (the racy imageLoad/imageStore fallback was losing facing bits
> and dropping direct-light energy/anisotropy). Supporting driver fixes: 3D readback depth,
> 3D clear depth/order, async buffer readback API trait, uniform-buffer `CopySrc`, and no
> fragment-stage read_write-storage demotion. **Round 5 (same day): SDFGI occlusion is
> ported and verified too** — occlusion volumes live in a storage buffer and the packed
> volume is rgba8 with `byte = nibble * 17` (exact same floats as native's nibble decode);
> decoded occlusion and the rendered image match native, so **no SDFGI feature is disabled
> on WebGPU any more**. **Round 4:** VoxelGI verified single-instance end-to-end (baked
> texture/octree/data hashes and image identical); its runtime bake cannot run on WebGPU
> because mesh surface readback is async (pre-baked `VoxelGIData` resources are the
> supported workflow, see `demos/gi_parity/README.md`). The patch bundle was regenerated
> from the parity worktree and round-trip verified (`docs/PATCH_STACK.md`, 2026-12-02).
> **Rounds 7-9:** VoxelGI multi-instance ported/verified (per-instance bindings, dual-probe
> frame pixel-equal) and the TPS demo was verified with a deterministic frozen camera (same
> cascade origins/solid cells, light volumes within 1 %, residual image diff localized to
> non-GI emissive strips); the demo-level LightmapGI fallback is gone. The only known
> remaining GI limitation is runtime `VoxelGI.bake()` on WebGPU (async mesh readback;
> pre-baked `VoxelGIData` resources are the supported workflow). See
> [`docs/GI_PARITY.md`](GI_PARITY.md),
> [`docs/WEBGPU_GI_PIPELINE_AUDIT.md`](WEBGPU_GI_PIPELINE_AUDIT.md).
>
> **Artifact refresh (2026-12-02, pmndrs removal):** the editor, both staged web
> templates and the published site were rebuilt from the reduced stack (both pmndrs
> upscalers removed; the positional-shadow fix from the 2026-12-02 section is
> included). The demo offers LightmapGI/VoxelGI/SDFGI on WebGPU and the standard
> upscalers (bilinear / nearest / FSR 1 / FSR 2), verified at 60 fps with 0
> GPU/shader errors. Current hashes are in the Environment snapshot rows below.

## 2026-12-02: pmndrs Spatial upscaler (mode 6) removed

After the temporal mode, the remaining pmndrs upscaler (spatial EASU + RCAS,
mode 6) was removed as well, so the stack contains no pmndrs code at all.

**Removed:**

- `servers/rendering/renderer_rd/effects/pmndrs_upscaler.{cpp,h}`,
  `pmndrs_upscaler_wgsl.h` and the generated `pmndrs_upscaler_spirv.h`
  (`RendererRD::PmndrsSpatial`).
- `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` /
  `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_SPATIAL` (mode 6). The enum is
  contiguous in 0..5 again: `SCALING_3D_MODE_MAX` = 6 (was 7), doc XMLs updated,
  and the `scaling_3d_mode` property-hint strings no longer list pmndrs modes.
- The spatial-upscaler seam in `renderer_scene_render_rd.{h,cpp}`: the
  `pmndrs_spatial` member, its creation/destruction and the mode-6 selection
  branch (with its FSR1 fallback warning); `renderer_viewport.cpp` render-size
  switch entry and Forward+-only setter gate; `rendering_server_enums.h`
  `scaling_3d_mode_type()` membership.
- `tools/pmndrs_wgsl_to_spirv/` (the WGSL→SPIR-V generator; no WGSL remains).
- The TPS demo Settings entry: button node, `pmndrs_supported` flag,
  supported-filter list, radio-state restore and save branch
  (`docs/tps_pmndrs_spatial_removed.patch`; the old
  `tps_pmndrs_spatial_button.patch` was deleted).
- `docs/PMNDRS_UPSCALER_SPATIAL.md`.

**Kept / behaviour:** bilinear, nearest, FSR 1, FSR 2 and the native MetalFX
moves are unchanged; the raw-WGSL compute path in the WebGPU driver stays as
generic driver infrastructure (no shader uses it from the renderer now). A TPS
demo profile that stored `scale_filter = 6` is reset to the configured default
by `Settings._sanitize_scale_filter()`; a raw engine project setting of 6 falls
into the viewport's unknown-mode branch (warning + 3D scaling disabled).

**Bundle:** `0005` **6,145,463 -> 6,022,524 B** (layer list 168 -> 164 paths: four
pmndrs effect files removed), `0007` **3,558,926 -> 3,543,676 B** (layer list 257
-> 251 paths: the six `tools/pmndrs_wgsl_to_spirv` files removed), `0004`
unchanged at 952,086 B; 1,797 changed files across the 1,806-path layer union; all
8 patches round-trip byte-identically from a pristine `7c97c29779` checkout.
Editor (45bf8a0d…), both web templates (a6f9c380… / 0b7eb2dd…) and the
published TPS site (wasm 50,744,355 B `d3b1d843…`, PCK 596,857,040 B
`a9e41f28…`) were rebuilt; verified on the rebuilt site: default bench 60 fps,
0 GPU-validation/shader errors, FSR 1 still runs at 60 fps, Settings lists only
Bilinear / FSR1 / FSR2, and no `pmndrs` string remains in either template wasm,
the site wasm, the site PCK or the installed editor binary.

## 2026-12-02: pmndrs temporal upscaler (mode 7) removed

The provisional pmndrs temporal upscaler is removed entirely, at the owner's
request, after it had been shipped opt-in for evaluation.

**Removed:**

- `servers/rendering/renderer_rd/effects/pmndrs_temporal.{cpp,h}` and
  `pmndrs_temporal_wgsl.h` (the `RendererRD::PmndrsTemporal` effect and its five
  vendored WGSL modules: reconstruct, depth-clip, exposure, accumulate,
  RCAS-temporal, reactive-alpha and shading-change).
- `Viewport.SCALING_3D_MODE_PMNDRS_TEMPORAL` /
  `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_TEMPORAL` (mode 7). The enum
  is contiguous in 0..6 again: `SCALING_3D_MODE_MAX` = 7 (was 8), and the
  `doc/classes/{Viewport,RenderingServer}.xml` entries are gone.
- The mode-7 seam: `renderer_viewport.cpp` device-format probe / output-size and
  upscale-ratio guards / MSAA-disable and Forward+-only gate; the FSR2-slot
  temporal call in `render_forward_clustered.cpp` (+ its per-render-buffer
  context, camera-cut detection, jitter/velocity parameter assembly); the
  `use_upscaled_texture` mode-7 term in `renderer_scene_render_rd.cpp`; the
  zero-velocity clear override for mode 7.
- The temporal SPIR-V blobs in `pmndrs_upscaler_spirv.h` (regenerated by
  `tools/pmndrs_wgsl_to_spirv/generate.sh`, now spatial-only: EASU + RCAS,
  62,325 B instead of 311,680 B) and the temporal WGSL extraction in the
  generator.
- Every `rendering/pmndrs_temporal/*` project setting (`detect_shading_changes`,
  `reactive_from_alpha`, `debug_view`, `camera_cut_*`, `max_upscale_pixels`).
- The TPS demo Settings entry: button node, supported-filter list, radio-state
  restore and save branch + the `pmndrs_temporal_supported` flag
  (`docs/tps_pmndrs_temporal_removed.patch`; the old
  `tps_pmndrs_temporal_review_button.patch` was deleted).
- The two research docs (`PMNDRS_TEMPORAL_PORT.md`,
  `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md`).

**Kept / behaviour:**

(pmndrs Spatial was then removed too — see the section above.)
- FSR 1, FSR 2 and the native MetalFX modes are unchanged.
- A project/browser that still stores `scale_filter = 7` is handled: the TPS
  demo's `Settings._sanitize_scale_filter()` resets it to the configured default
  (bilinear) because 7 is no longer in `supported_scale_filters()`; a raw engine
  project setting of 7 falls into the viewport's unknown-mode branch (warning +
  3D scaling disabled) instead of selecting anything.
- Bundle: `0004` **952,086 B**, `0005` **6,145,463 B** (down from 6,592,696),
  `0007` **3,558,926 B**; 1,813 changed files across the 1,816-path layer union
  (0005 layer list 168 paths; the three `pmndrs_temporal*` entries removed), all
  8 patches round-trip byte-identically from a pristine `7c97c29779` checkout.
  Editor, both web templates and the published TPS site were rebuilt from the
  reduced stack (BUILD.txt refreshed; the demo export no longer contains the
  temporal button). Verified on the rebuilt site: default bench 60.0 fps with 0
  GPU-validation/shader-translation errors; pmndrs Spatial (mode 6) still runs
  (480x270 -> 1280x720) with 0 errors; the Settings screen lists only Bilinear /
  FSR1 / FSR2 / pmndrs Spatial; no `pmndrs_temporal` symbols remain in either web
  template wasm or the site wasm, and the site PCK has no "pmndrs Temporal"
  string. GI and the positional-shadow fix are unaffected.

## 2026-12-02: WebGPU positional shadow fix — every spot/omni light casts shadows again (and OmniLight3D at all)

**Symptoms.** On the WebGPU web build the level only ever showed realtime shadows
from *one* positional light: the TPS menu (a handful of lights) had the
character/menu shadows, but in the level (26 lights) the player had no shadow;
`OmniLight3D` lights never produced a visible shadow at all, while directional
and spot lights looked correct in isolation. Independently of the GI method
(LightmapGI, SDFGI, VoxelGI) and of the pmndrs upscaler.

**Root cause — two WebGPU-specific bugs in the positional shadow path:**

1. **The whole positional shadow atlas was cleared on every shadow pass.** Each
   positional light renders its shadow into its own cell of a shared atlas
   attachment, and the renderer issues every one of those passes with
   `DRAW_CLEAR_DEPTH` so the cell starts fresh. Vulkan-derived backends restrict
   the load-op clear to the pass's *render area* (the atlas cell), so earlier
   cells survive. WebGPU render passes have no render area: `loadOp = Clear`
   always clears the **entire attachment**, so each positional pass wiped the
   shadow cells rendered by all previous lights — only the last positional
   light's shadow survived. A scene with a single positional light (the menu, or
   a one-light test) therefore looked correct, which is why this survived
   previous shadow verification.
2. **The forced dual-paraboloid omni path never flagged itself as used.**
   `OmniLight3D` defaults to the `Cube` shadow mode; the WebGPU driver cannot
   render cube shadow maps, so it forces the dual-paraboloid atlas path via
   `API_TRAIT_FORCE_OMNI_DUAL_PARABOLOID`. That trait only changed
   `light_omni_get_shadow_mode()`, never the `shadow_dual_paraboloid_used` /
   `shadow_cubemaps_used` flags that select the shadow pipeline set, and the
   default `Cube` mode kept marking the cubemap path as used. The DP shadow
   passes were queued but no DP shadow pipeline was precompiled, and the scene
   shader's shadow handling was wired for the cube path.

**Fix.**

- New driver API trait `API_TRAIT_RENDER_PASS_REGION_CLEAR_UNSUPPORTED` (WebGPU
  returns 1, every other backend inherits 0) and
  `RenderingDevice::render_pass_region_clear_supported()`.
- `RenderForwardClustered::_render_shadows()` now passes
  `render_pass_region_clear_supported()` as the positional shadow passes'
  `clear_region` flag. On WebGPU only the *first* positional pass clears (it
  clears the whole atlas, which is exactly what is wanted), later passes use
  LOAD, so every light's cell survives. Native backends keep the per-cell
  clear behaviour unchanged.
- `LightStorage` now marks the dual-paraboloid pipeline set as used when the
  driver forces DP, and coerces `light_omni_set_shadow_mode()` to dual
  paraboloid on those drivers, so the DP shadow pipelines are compiled and the
  cube path is never flagged.

**Verification (minimal per-light test scene, one page load → full matrix;
shadow-on vs shadow-off deltas, WebGPU vs native Metal on the same machine):**

| GI | light | WebGPU fixed | native (unchanged) |
|---|---|---|---|
| none | directional | 0.52 / 0.26 % | 0.52 / 0.26 % |
| none | spot | 0.10 / 0.06 % | 0.10 / 0.06 % |
| none | **omni** | **0.74 / 0.57 %** (was 0.00) | 0.75 / 0.59 % |
| sdfgi | directional | 1.41 / 0.26 % | 1.41 / 0.26 % |
| sdfgi | spot | 1.61 / 0.06 % | 1.60 / 0.06 % |
| sdfgi | **omni** | **0.56 / 0.57 %** (was 0.12) | 0.57 / 0.58 % |
| voxelgi | directional | 0.45 / 0.26 % | 0.45 / 0.26 % |
| voxelgi | spot | 0.11 / 0.07 % | 0.11 / 0.07 % |
| voxelgi | **omni** | **0.91 / 0.58 %** (was 0.25) | 0.92 / 0.60 % |

The omni shadow-on images are now WebGPU-vs-native identical to 0.016 mean
diff, and a two-spot-light scene (the case that exposed bug 1) is pixel-identical
between WebGPU and native. The published TPS web build carries the fix; its
in-level shadows are visually hard to measure automatically (the level is very
dark and the player spawn is random), so the check was the owner's browser
review of the rebuilt site — **passed 2026-12-02: shadows work and look fine**.

Bundle: `0004` 952,254 B, `0005` 6,592,696 B (other layers unchanged),
1,797 changed files / 1,806 layer paths, all 8 patches round-trip
byte-identically from a pristine `7c97c29779` checkout.

## 2026-12-01 (pragmatic fallback, **SUPERSEDED 2026-12-02**): WebGPU SDFGI does not match native — the web demo uses the baked LightmapGI instead

> **Superseded.** The SDFGI divergence described below was root-caused and fixed in the
> GI parity rounds (geometry-facing atomics, per-cascade bindings, occlusion port — see
> `docs/GI_PARITY.md`). A deterministic fixed-camera TPS A/B is green (§4.6 there), and
> `docs/tps_webgpu_lightmap_fallback.patch` has been deleted: WebGPU TPS demo builds keep
> SDFGI/VoxelGI selectable (the demo-side reversal, which removes the LightmapGI-only
> `_sanitize_gi_type()` and the hidden GI buttons, is kept as
> `docs/tps_webgpu_gi_enabled.patch`). The text below is kept as history.

**What we measured.** A deterministic fixed-camera A/B (same TPS demo, same settings, player and
robots removed so captures are repeatable, identical 1920x1080 resolution, headless Chrome 158 /
Dawn-Metal vs native Metal) shows:

- **LightmapGI: WebGPU and native are pixel-identical** (linear-luminance ratio 1.00 in every
  screen tile, mean abs diff 0.0004). Rendering, exposure, tonemapping and resolution handling are
  therefore fine.
- **SDFGI: stable on native, but wrong and time-dependent on WebGPU.** Native holds mean luminance
  0.0206 from 5 s to 50 s. Web starts at 0.0095 (18 s), grows to 0.024 (35 s) and plateaus around
  **0.05 (50 s+)** — i.e. it keeps brightening for about a minute and ends ~2.4x brighter, with
  broad light leaks on floors and edges. Repeat runs are deterministic; the growth needs SDFGI's
  multi-bounce feedback (`sdfgi_bounce_feedback=0` on WebGPU is stable at ~0.025 vs native 0.015).

**What was ruled out.** Forcing each WebGPU fallback on native Metal (the RGBA16F
`SDFGI_LIGHT_FLOAT` path, the non-atomic geometry-facing path, the attachment-only SDF pass)
reproduces the native image exactly, so those documented fallbacks are not the cause. Clamping
RGBA16F values to the packed RGBE range and even emulating the full E5B9G9R9 quantisation in the
float path changed nothing. `texture-formats-tier1` is present in Chrome/Metal (tier2 and read-write
storage textures too); forcing it off made the output worse, not better. Instrumented readbacks show
the WebGPU pipeline runs (light cascades, probes, GI buffer and the raster albedo/geom-facing
volumes are populated), but the SDF distance volume itself differs: native cascade-0 slice-0 mean is
12.3/255 while WebGPU's is 4.3/255 (same solid fraction), so rays terminate far too early and pick
up nearby bright surfaces — the source of the leaks. That points at SDF voxelisation/jump-flood
differences on the WebGPU driver and needs a separate deeper investigation.

**Pragmatic fix (demo level, engine unchanged).** SDFGI on WebGPU is treated as experimental: the
TPS demo now sanitises the GI type on the `webgpu` driver to **LightmapGI** at startup and hides the
SDFGI/VoxelGI buttons in the web Settings screen (`docs/tps_webgpu_lightmap_fallback.patch`). Native
drivers keep all three GI methods. This makes the web build render the same as native (the verified
identical path) instead of showing a divergent, slowly-brightening SDFGI. Engine-side SDFGI code is
untouched, so the feature remains available for future work; the web bench autoload can still force
`gi=0` for engine experiments.

**Published site refreshed** from the clean stack plus this demo fallback (the Grit AOT-compiled demo
scripts changed, so the wasm changed too): `index.wasm` **50,969,266 B** sha256 **`05badd2a…`**,
`index.pck` **596,858,928 B** sha256 **`9fb69d07…`**. Browser check of the published build:
`[DEMO] WebGPU: using LightmapGI (SDFGI/VoxelGI hidden in Settings)` logged,
`[BENCH] SUMMARY fps=60.0 mean=16.66 ms`, 0 GPU validation / shader errors. Editor and web
templates are unchanged (same documented hashes); only the site PCK and its Grit-compiled wasm
changed.

## 2026-12-01 (final): SDFGI looked broken — the demo's disabled depth prepass starved the SDFGI region pass

**Problem.** The same level, demo settings and driver rendered a bright, correctly bounced
SDFGI scene with the official 4.8-rc1 editor + official TPS demo, but an almost unlit scene
(only direct light and emissives; SDFGI never converged) with our editor + our TPS demo copy.
The MetalFX fix above does not touch SDFGI, and the requested code comparison shows our SDFGI
code is equivalent to upstream on native Metal — so neither was the cause.

**Root cause (isolated by controlling every variable).** With *one* engine binary, the
official demo clone rendered correctly and our demo copy rendered dark; keeping our copy's
assets but restoring the official `project.godot`/`menu/` scripts fixed it. Instrumenting the
loaded `Environment` showed the only relevant difference: SSAO was enabled in the working runs
and disabled in the dark ones. Forward+ renders SDFGI/VoxelGI pending regions inside
`_needs_post_prepass_render()`/`_post_prepass_render()`, which only execute inside the
`if (depth_pre_pass)` block, and
`depth_pre_pass = force_depth_pre_pass || scene_shader.depth_prepass_enabled`. The TPS demo
sets `rendering/driver/depth_prepass/enable=false` (the documented web-perf experiment) and
our `menu/settings.gd` fix correctly keeps SSAO/SSIL off for that config, so no force flag
remained: SDFGI stayed `sdfgi_enabled=true` but its cascades silently never updated. The
official demo only looks fine because its un-fixed `apply_graphics_settings()` re-enables SSAO
HIGH even when the menu says "Disabled" (non-chained `if`), which forces the prepass.
Upstream 4.8-rc1 contains the same latent behaviour: a project with the prepass disabled and
no SSAO/SSR/SSIL/contact-shadow forcing it gets no GI updates.

**Official-code comparison (our SDFGI vs upstream `7c97c29779`), as requested.** The delta is
WebGPU-gating; native Metal takes the upstream path:
- `environment/gi.cpp`: the atomic usage bit is requested only when
  `RD::SUPPORTS_IMAGE_ATOMIC_32_BIT` exists, and the `SDFGI_LIGHT_FLOAT` RGBA16F light/probe
  textures, dummy occlusion binding and forced `uses_occlusion=false` only exist when that
  feature is missing. Metal reports it for Apple6+ (so the M5 takes upstream's packed-UINT +
  occlusion path); only WebGPU takes the float fallback.
- `sdfgi_direct_light.glsl` / `sdfgi_integrate.glsl`: `SDFGI_LIGHT_FLOAT` imageStore branches;
  the light-distance sentinel changed `1e20 -> 1e6` on both paths (no visible difference).
- `gi.glsl`: integer voxel-GI binding pin (dummy `texelFetch` only for `grid_size.x < 0`).
- `renderer_scene_render_rd.cpp` / `render_forward_clustered.cpp`: WebGPU pass/framebuffer
  adaptations for the SDF depth pass (colour framebuffer + explicit pass when side-effect-only
  fragment shaders are unsupported); the SDFGI region flow is unchanged from upstream.

**Fix.** `RenderForwardClustered::_render_scene()` now forces the depth prepass when
`using_sdfgi || using_voxelgi`, so a project that disables the prepass can no longer starve
GI (inline comment documents why). This deliberately diverges from upstream's latent bug; the
TPS demo keeps its prepass-off web tuning and SDFGI works again.

**Verified.**
- Native (Apple M5, Metal, fixed camera, identical settings, `depth_prepass=false`, SSAO off,
  `gi_type=SDFGI`): before = dark/unconverged; after = correctly lit, and our demo copy and a
  clone of the official demo render identically. `--bench` SDFGI run 118 fps, no GPU/shader
  errors.
- WebGPU (headless Chrome 158, Dawn-Metal, COOP/COEP, TPS HTML5 Fast, render scale 0.375):
  published pre-fix build SDFGI `draws/f` **~4 030-4 110** (no prepass) and a dark frame;
  fixed build SDFGI `draws/f` **~5 490-5 517** (forced prepass) with a fully lit frame,
  `[BENCH] SUMMARY fps=59.8-60.0`, **0 GPUValidationError / 0 shader errors**. The default
  lightmap-GI path is unchanged (`draws/f` 4 076-4 193), i.e. the prepass is only paid when
  SDFGI/VoxelGI is active.

**Artifacts (2026-12-01 18:55-18:57; the engine wasm changed, so the published site was
re-exported).** Bundle `0005` is **6,462,634 B** (other seven patches unchanged, 1,812 changed
paths / 1,817 layer union / `0005` 169; `roundtrip.sh` all 8 patches byte-identical):

- staged/installed editor `Contents/MacOS/Godot` **111,404,736 B**, sha256
  **`7a19391f…`**; `Fast_Godot_4.8-macos.zip` **58,438,446 B**, sha256 **`91bca588…`**;
- nothreads template zip **14,035,200 B**, sha256 `4593f7a1…` (`godot.wasm` 50,157,876 B,
  sha256 `26bf935e…`);
- threaded template zip **14,013,741 B**, sha256 `4ba5d2e0…` (`godot.wasm` 49,667,072 B,
  sha256 `f33f9ba8…`);
- published site re-exported: `index.wasm` **50,957,546 B**, sha256 **`73bde31a…`**;
  `index.pck` **596,858,368 B**, sha256 `2bcfa8ee…` (unchanged; the demo project was not
  modified). Site SDFGI re-check: `draws/f` 5 490-5 517, 0 validation errors.

The MetalFX section below lists that cycle's artifact hashes; the numbers here supersede them.

## 2026-12-01 (later): MetalFX spatial upscaler red output fixed — native-only, WebGPU build byte-identical

**Problem.** Selecting the TPS demo's *MetalFX Spatial* 3D scaling mode (mode 3, native
Apple Metal driver) rendered an almost black frame with red silhouettes instead of the
upscaled image. It had worked before the pmndrs upscaler work.

**Root cause.** Commit `a466d6b1505` ("webgpu: make the pmndrs upscalers first-class on
native drivers too") changed the spatial-upscaler slot in `renderer_scene_render_rd.cpp`
to route *every* spatial upscaler through a storage-capable RGBA16F intermediate whenever
the render target was not RGBA16F, and only then blit it to the target. That intermediate
is required by FSR 1 and pmndrs spatial (their shaders write an RGBA16F storage image) on
WebGPU and native. MetalFX — which is native-only — was not exempted:
`RenderSceneBuffersRD::ensure_mfx()` creates the MetalFX scaler for the *render target's*
format (upstream 4.8-rc1 behaviour), but the slot then handed `process()` an RGBA16F
texture, a format mismatch, so MetalFX wrote garbage. Upstream 4.8-rc1 simply calls
`spatial_upscaler->process(rb, source_texture, dest_texture)` for every spatial upscaler;
only the fork's FSR/WebGPU path ever needed the intermediate.

**Fix.** `renderer_scene_render_rd.cpp`: the RGBA16F intermediate is kept for the
storage-image upscalers, and MetalFX is exempted from it inside `#ifdef METAL_ENABLED`
(`spatial_upscaler == mfx_spatial` → upscale straight into the render target, i.e. the
upstream MetalFX path). No shared or WebGPU code path changes and no MetalFX/WebGPU files
are touched; the WebGPU build never creates MetalFX.

**Verified on macOS (Apple M5, Metal driver, TPS demo, Forward+, 1600x1000 window at
0.375 3D render scale, bench autoload):**

- mode 3 (MetalFX Spatial): full correct frame, **151 fps / 6.63 ms** mean, no GPU/shader
  errors; before the fix the same capture was black with red edges.
- mode 4 (MetalFX Temporal): correct, **151 fps / 6.63 ms** (was not broken).
- FSR 1 (mode 1) and bilinear (mode 0) unchanged: **150 fps**.
- **WebGPU untouched, proven byte-for-byte:** rebuilding the web template from the
  pre-fix stack and from the fixed stack produces identical engine wasm — nothreads
  `50,157,854 B` sha256 `9c1963bf…`, threaded `49,667,062 B` sha256 `fefb217d…` — because
  the fix is compiled out of web builds. The published HTML5 site was therefore **not**
  re-exported; its WebGPU output cannot change from this fix.

**Artifacts refreshed from `/tmp/godot48-rc1` (final stack + the MetalFX fix).** Bundle `0005`
was **6,461,092 B** at that point (other seven patches unchanged, 1,812 changed paths / 1,817 layer
paths / 0 uncovered; `roundtrip.sh` reports all 8 patches byte-identical):

- staged/installed editor `Contents/MacOS/Godot` **111,404,736 B**, sha256
  `38383b50…`; `Fast_Godot_4.8-macos.zip` **58,437,400 B**, sha256 `d98aa3ae…`;
- nothreads template zip **14,035,108 B**, sha256 `2759b69e…` (wasm above);
- threaded template zip **14,013,753 B**, sha256 `1d2498ab…` (wasm above).

The template hashes differ from the ones recorded in the previous cycle because the staged
zips predated the final stack state; rebuilding the *pre-fix* stack reproduces the new
template hashes exactly, so the MetalFX fix is not responsible. Rows below that list the
previous cycle's editor/template hashes are history; the published-site row is unchanged.

## 2026-12-01: pmndrs scaling modes are first-class on every RenderingDevice driver

**Problem.** Modes 6 (`PMNDRS_SPATIAL`) and 7 (`PMNDRS_TEMPORAL`) only existed on the
WebGPU driver: their shaders are WGSL run through the raw-WGSL compute path
(`RD::shader_create_from_wgsl`, gated by `SUPPORTS_RAW_WGSL_COMPUTE`, WebGPU-only), so
the renderer only instantiated the effects under that feature, the viewport layer fell
back to FSR 1 / no scaling on native, and the TPS demo hid the Settings buttons unless
the driver was `webgpu`. Running the demo from the editor (native Vulkan/Metal) therefore
had no pmndrs upscalers, and selecting a mode needed WebGPU-specific special cases.

**What changed.** The 10 canonical WGSL modules (EASU, RCAS, reconstruct, depth-clip,
exposure, accumulate, RCAS-temporal, shading-change, reactive-alpha, debug) are now
**precompiled to SPIR-V** and committed:

- `servers/rendering/renderer_rd/effects/pmndrs_upscaler_spirv.h` —
  `pmndrs_<module>_wgsl_spv[]` / `..._spv_size` arrays (SPIR-V 1.0, entry point `main`,
  workgroup from the WGSL, the authored `@binding(N)` numbers, no debug info), 311,680 B
  for all 10 modules (the filename must not contain `.gen.`: Grit source seeding skips
  every `*.gen.*` file, treating it as a build product);
- generator `tools/pmndrs_wgsl_to_spirv/` (Rust + **naga 27**: WGSL frontend →
  SPIR-V backend). `generate.sh` extracts the WGSL from the two effect headers, compiles
  it, and rewrites the generated header; `Cargo.lock` is committed. The blobs are
  committed so normal engine builds need neither Rust nor network access.

The effects now pick the path at runtime: **raw WGSL when
`SUPPORTS_RAW_WGSL_COMPUTE`** (WebGPU), otherwise **`RD::shader_create_from_spirv()`**
per pass (native Vulkan/Metal/D3D12). Reflection/binding numbers are identical on both
paths, so the uniform sets and all pass wiring are unchanged. The WebGPU-only gates were
removed from `renderer_scene_render_rd.cpp` (mode-6 effect creation),
`render_forward_clustered.cpp` (mode-7 effect creation), `renderer_viewport.cpp` (mode-7
device probe) and both effect constructors; the effects still self-gate on the texture
formats/usages they need (so a device that cannot host them keeps falling back like
before). The TPS demo's Settings screen now offers both buttons on **every Forward+**
RenderingDevice driver (previously `driver == "webgpu"`), and the engine API is the plain
enumerated mode — `Viewport.scaling_3d_mode = 6` / `= 7` works like FSR 1/2 on native
exports and HTML5 alike, with no caller-side checks.

Also fixed: the mode-6 spatial upscaler skipped on native with `destination texture is
not a storage-capable RGBA16F image`. The post-process slot only substituted a
storage-capable RGBA16F intermediate when the render target lacked the storage bit —
native render targets can be storage-capable but RGBA8. The substitution now triggers
whenever the render target is not RGBA16F **or** not storage-capable (FSR 1 needs the
same format, so this also fixes its native path).

**Verified natively** (macOS 27 / Apple M5, editor binary as the game, TPS demo,
Forward+ on Vulkan/MoltenVK, 1600x1000 window, render scale 0.375, 165 Hz display):

- **mode 6 (spatial):** `[PMNDRS] spatial upscaler running (EASU+RCAS) 600x375 ->
  1600x1000, 200x125 groups`; `[BENCH] SUMMARY fps=165.0 mean=6.06 ms p95=6.44 ms
  max=7.07 ms over20ms=0`.
- **mode 7 (temporal):** `[PMNDRS] temporal upscaler running
  (reconstruct/clip/reactive/exposure/shading-change/accumulate/RCAS) 600x375 ->
  1600x1000`; `fps=165.0 mean=6.06 ms p95=6.53 ms max=6.65 ms` (an earlier run that
  hit the first-use pipeline compile: 158 fps / 6.33 ms), 0 validation/shader errors.
- The native Settings screen now shows both buttons (capture:
  `~/Library/Application Support/Godot/app_userdata/Godot Third-Person Shooter Demo/bench_nativeui_menu.png`).

The WebGPU path is unchanged (HTML5 still runs the WGSL directly); the SPIR-V blobs add
~300 KB of source and ~80 KB to the native editor binary. (Exit-time MoltenVK pipeline
cache messages and the demo's pre-existing `ParticlesShaderRD were never freed` warnings
are unrelated.)
## 2026-12-01: HTML5 exports never bake shaders — the Shader Baker option is removed

The HTML5/Web export path no longer offers or performs shader baking. **There is no
`shader_baker/enabled` export option any more** (removed from the editor's export
dialog), and the web platform deliberately reports no shader-baker driver, so the
editor's `ShaderBakerExportPlugin` never activates for a web export: no export time bake
directory, no baked WGSL in the PCK. Removed together with the option:

- the `shader_baker` export feature and the option definition
  (`platform/web/export/export_plugin.{h,cpp}`);
- the export-time bake-renderer mismatch guard (there is no bake to mismatch, so the
  "`--rendering-method` must match `rendering_method.web`" requirement is gone with it;
  the rendering-method validation itself stays — Forward+ only);
- the WebGPU driver's "the baked shader cache has no WGSL for this renderer … re-export
  with `--rendering-method`" startup warning, which would now always fire;
- the `shader_baker/enabled=true` keys in the fixtures/demo presets (a stale key in an
  existing preset is ignored, like any removed export option).

**Consequences for web builds (all expected):**

- **The PCK shrinks**: the TPS demo goes from 1,046,489,792 B baked to ~596 MB
  unbaked (the baked WGSL and specialization data dominated the pack).
- **Shaders are translated/compiled at runtime on first load**: the first load is
  slower (the TPS bake previously cut ~15 s of Tint work and the Forward Mobile-era
  first-use hitches were 0.5-1 s each), and `[PERF] create` reports the runtime
  `baked=`/`spec_modules=` numbers instead of baked hits. Steady-state fps is
  unaffected — shader translation was always a load-time cost.
- **No `requirements.cfg` shader manifest in the PCK**, so the renderer-selection gate
  falls back to the unbaked default (`RenderForwardClustered::get_device_requirements()`
  without a manifest: 44 sampled textures/stage and the other resources unconstrained)
  instead of the baked per-project maxima.
- Applies to every HTML5 Fast export, including the published site and the review
  builds. Native platforms are untouched: the macOS/Windows/Linux/Android Fast presets
  keep their Shader Baker option (it is unrelated to the web path).

**Historical note:** the bake-related sections below (the 2026-11-29 shader-bake
renderer mismatch + guard, the specialization-`override` bake, the cached-bake hitch
investigation and every `requirements.cfg` mention) describe that feature as it existed.
For HTML5/Web they are history after 2026-12-01; read them as background, not as the
current export configuration.

## 2026-11-30: Forward Mobile removed — Web export is WebGPU/Forward+ only

The web backend runs **Forward+ on WebGPU only**. Forward Mobile is no longer
part of the HTML5 codebase (the editor and native exports keep the Mobile
renderer unchanged), and there is no WebGL 2 web export: Project Settings >
Rendering > Renderer > Rendering Method > Web has the single labelled option
**`webgpu(forward_plus)`** (stored value `forward_plus`, also the default). The
change is carried by patch `0001`/`0003`/`0004`/`0005`/`0007`:

- **Web template**: `platform/web/detect.py` defaults
  `forward_mobile_renderer: False`, so every web build contains exactly one
  RenderingDevice renderer (Forward+); a `platform=web webgpu=yes` build with
  another RD renderer enabled is rejected at configure time. `tools/grit_build.py`
  builds every HTML5 Fast web template with `webgpu=yes opengl3=no` plus the
  same flag, so a project export cannot compile a second renderer or a WebGL
  template.
- **Renderer selection**: `rendering/renderer/rendering_method.web` is the single
  labelled option `webgpu(forward_plus):forward_plus`, default `forward_plus`.
  `main.cpp` rejects a rendering method the running build did not compile (this
  also covers a stale `.web` override in an exported project); stock native
  builds/editors still contain every renderer, so their behavior is unchanged.
- **Export**: the HTML5 Fast platform (`platform/web/export/export_plugin_fast.h`),
  Grit's web export path (`modules/grit`) and the base web export platform
  (`platform/web/export/export_plugin.cpp`) accept only `forward_plus` in the UI
  validation and the scripted export path, always request the `webgpu` driver,
  and keep the shader-bake guard/messages Forward+ only (the bake target is
  always `forward_plus`).
- **WebGPU driver**: removed the Forward Mobile shader-precompile set
  (`scene_forward_mobile.glsl`, `tonemap_mobile.glsl` and their general defines),
  the draw-batching/first-instance driver traits with their
  `rendering/webgpu/disable_batching` toggle, the mobile renderer includes in
  `renderer_compositor_rd.cpp`/`material_storage.cpp` (the mobile scene shader
  data is no longer linked into the wasm), and the mobile-only runtime
  workarounds. The renderer-selection fallback instantiates Forward+ when the
  build contains no other RD renderer; the mobile fallback warning is native-only.
  `drivers/webgpu/README.md` documents Forward+ as the only web renderer.
- **Reverted to upstream**: the 4.7-era web-driven changes to the native
  Forward Mobile renderer (`render_forward_mobile.*`,
  `scene_forward_mobile*.glsl`, the mobile tonemap subpass workaround) are gone,
  so native Forward Mobile exports are not affected by the web work.

**Legacy values and the labelled-enum fix (2026-11-30).** A briefly shipped
build offered a second web option, and Godot's string-enum inspector did not
parse the `Label:value` hint syntax (only integer enums did), so picking a
labelled option stored the whole entry text
(`webgl(gl_compatibility):gl_compatibility`) and the export window then refused
the preset. Two changes keep such projects working without re-picking:
`editor/inspector/editor_properties.cpp` now parses `Label:value` for string
enums (the dropdown shows the label, the setting stores the value), and
`ProjectSettings::normalize_web_rendering_method()` maps legacy web values
(`gl_compatibility`, the removed `mobile`, and the labelled enum text) to
`forward_plus` at project load and in every web-export/grit read path; the
project file is rewritten with the canonical value on the next save.

**Verified 2026-11-30** with the installed editor (`4.8.rc.custom_build.7c97c2977`):
- Project Settings reports the single hint
  `webgpu(forward_plus):forward_plus`.
- An HTML5 Fast export emits `renderingDriver: "webgpu"`; the wasm contains the
  WebGPU driver and Forward+, no GLES3 and 0 `Forward Mobile` /
  `SceneForwardMobileShaderRD` strings; export exit 0.
- A project whose `project.godot` still carries the legacy
  `webgl(gl_compatibility):gl_compatibility` value is normalized to
  `forward_plus` (verified with the TPS project and the installed editor) and
  exports the WebGPU build instead of being rejected.
- The web template builds cleanly for `threads=no` and `threads=yes`
  (`platform=web target=template_release webgpu=yes opengl3=no optimize=speed`).

Resume doc. Last updated 2026-12-01 (**shipping state: the 4.8-rc1 stack plus the pmndrs
spatial/temporal upscalers as first-class scaling modes 6/7 on WebGPU *and* native
SPIR-V drivers, the HTML5 export path with the Shader Baker removed (pack size roughly
halved), the WebGPU shadow fixes and the owner-verified temporal milestone 2b — the
installed editor, both staged web templates and the published site were rebuilt from this
stack and verified on native and HTML5; Forward Mobile is removed from the HTML5/WebGPU
backend and Web export is WebGPU/Forward+ only with the single webgpu(forward_plus)
setting**; see the environment snapshot). Mode 7 stays opt-in (no shipped preset selects
it); the owner confirmed on 2026-12-01 that it shows no ghosting. The remaining known items
are follow-ups, not blockers: F4 textured-sky rotation ghosting, moving-content quality
measurements, the display-size cost guard tuning and the fixed-camera quality A/B.
The previous state was the 2026-11-29 ~17:40 staged editor rebuilt with the
Forward Mobile `@id` override bake, so shader compiles happen at export; the
web/mobile shader-bake renderer mismatch fix, Safari Forward+ support and the
data-driven renderer requirement gate are earlier state; the 18:31 LightmapGI
fix commit below is history. **The stack is rebased onto Godot 4.8-rc1** —
upstream `godotengine/godot` master
**`7c97c29779`** ("Bump version to 4.8-rc", `version.py` status `rc`), 86
commits ahead of the previous
4.8.0-beta pin `67421f36e5`. Upstream has **no git tag named `4.8-rc1`** (its
tags stop at `4.7.2-stable`), so "4.8-rc1" is our name for that master rc-state
commit. The repo is **tag-free**: **all tags were deleted on 2026-11-28**, and
the two branches are **`4.8-rc1`** (current stack, repo default since
2026-11-28) and **`4.7.2`** (history only). The bootstrap therefore fetches
the patch-stack archive from the **branch**
(`…/archive/refs/heads/4.8-rc1.tar.gz`; patch `0001`). The old `4.8-beta5`
branch and tag were removed the same day — their commits survive as ancestors
of `4.8-rc1` (last beta5 tag `a7a5aefbe2`, branch tip `5da498f468f`).
**Forward+ is the only renderer on the WebGPU device
(Forward Mobile was removed from the HTML5/WebGPU backend on 2026-11-30; the
native renderers are untouched), SDFGI is enabled on the WebGPU device, and
pmndrs/upscaler milestone 1 (spatial EASU+RCAS) is implemented and
browser-verified as a first-class Viewport scaling mode (mode 6).** The
pmndrs/upscaler **milestone 2 (temporal path) was attempted and then fully
reverted** (2026-11-28): the owner's browser test showed severe ghosting, the
temporal code was removed (not just the UI), and the stack is back to the
spatial-only mode-6 state plus the SDFGI layer-completeness fix. The two
temporal research docs are kept as archived research, clearly marked
**IMPLEMENTED THEN REVERTED — NOT SHIPPED**. **Web platform (2026-11-28):
occlusion culling is compiled into the web/WebGPU template (raycast/Embree
override in patch `0003`), and HTML5 `threads=yes` is FIXED and browser-
verified (opt-in: it needs COOP/COEP hosting, so the shipped TPS preset keeps
`variant/thread_support=false`).**

Repo state: the 4.8-rc1 rebase is **stack commit `76d82e9993`**
(it is the commit that carries the regenerated
`patches/` + `patches/upstream.lock` re-pin). Branch **`4.8-rc1`** is pushed;
the engine stack tip is now the 2026-12-01 realtime-shadow commit
`f0b6b64eb38` ("webgpu: fix realtime shadows — clamp the scissor to the
attachment, not the render area"), above the 2026-11-30 Forward+
steady-state perf commit `4782fd20133`, the 2026-11-29 WebGPU hitch-diagnostics
commit `edcc56dd97b` ("webgpu: add opt-in hitch diagnostics for the web driver
and frame profiler"), above the Forward Mobile override-bake commit `5c404c92e5e`, above the bake-renderer guard commit
`16728126b2f` ("webgpu: fix const-correctness in the web export bake guard",
with the guard commit `fb9c20d9253` below it; docs commits sit above), above the requirement-gate
commit ("webgpu: gate Forward+ on project shader requirements"), above the Safari-support commit ("webgpu:
support Forward+
on Safari"), the 2026-11-28 18:31 fix commit **`ac4e214f066`**
("webgpu: fix shadow comparison sampler (dynamic objects unlit), fix stale
template packaging"), the docs commits and the rebase. Fresh toolchain
installs fetch the patch-stack archive from that **branch**
(`refs/heads/4.8-rc1`; the bootstrap URL in patch `0001` names it) — the
repository has **no tags at all** since 2026-11-28. The old `4.8-beta5`
branch and tag were removed the same day (last tag `a7a5aefbe2`, the threads
fix; branch tip `5da498f468f`; their commits are ancestors of `4.8-rc1`).
Verify with `git ls-remote origin refs/heads/4.8-rc1`.
`patches/` is a self-contained portable bundle (patch files + `layers/` +
`upstream.lock`); the volatile build worktree is `/tmp/godot48-rc1` (detached
at upstream `7c97c297793`, with the whole stack applied as working-tree
changes — the tree itself is not committed; the old `/tmp/godot48` beta
worktree is retained as history). Editor version is now
`4.8.rc.custom_build.7c97c2977`. This file lives in `docs/` together with
`PATCH_STACK.md`, `WGSL_COMPUTE_PATH.md`, `PMNDRS_UPSCALER_SPATIAL.md`, the two
archived temporal research docs (`PMNDRS_TEMPORAL_PORT.md`,
`GODOT_TEMPORAL_UPSCALER_INTEGRATION.md` — NOT SHIPPED) and the archived
migration history.

Current state in one screen:

- **Godot 4.8-rc1 rebase (2026-11-28)**: stack applied to upstream master
  `7c97c29779` (86 commits above the old beta pin), editor
  `4.8.rc.custom_build.7c97c2977`. Verified: default rc1 TPS Forward+ WebGPU
  59-60 fps VSync (draws/f ≈5.5-5.6k), pmndrs spatial active, no occlusion
  warning, 0 GPU validation errors, 0 shader errors; threaded rc1 also clean
  (0 GPU/shader/worker errors), uncapped threaded 131.3 fps. Branch
  `4.8-rc1` created with the rebase (the repo is tag-free — all tags were
  deleted later that day); see the rc1 section and the environment snapshot.
- **Realtime shadows are FIXED on WebGPU (2026-12-01, patch `0004`)** — spot,
  omni and all four directional cascades now cast shadows. Root cause: the
  WebGPU driver clamped `setScissorRect` to the *size* of the RD render area
  while a shadow pass's scissor is an absolute atlas rect, so every shadow-atlas
  cell / directional cascade at x/y > 0 collapsed to a zero scissor and the pass
  rasterized nothing (0.0 depth = "lit" with reverse-Z + COMPARE_GREATER). The
  menu robot's cast shadow now matches native Metal (web-vs-native diff 0.04 %
  of the frame vs 33 % pre-fix); TPS level 0 validation errors, ~104 fps with
  shadows on at the 5K/fullscreen 0.375 settings. See the "WebGPU shadow-atlas
  scissor fix" section.
- Forward Mobile: **no longer part of the HTML5/WebGPU backend** (removed
  2026-11-30). The native Mobile renderer is unchanged and still builds in the
  editor/native templates; the Forward Mobile web results in the historical
  sections below (baseline 2026-11-26) are kept as history only.
- Forward+: TPS boots, full 3D level, 0 validation errors, 0 SPIR-V→WGSL
  failures, ~5.8k draws/frame at 60 fps (see `docs/webgpu_forward_plus_tps.png`).
- Forward+ extras verified 2026-11-27: **MSAA 4x** and **TAA** (both 0 validation
  errors, full level, ~60 fps). The MSAA/depth non-filtering-sampler bug reported
  from a real browser is fixed (see the dated note below).
- **FSR 1 and FSR 2 work on WebGPU** (browser-verified 2026-11-27, 960x540,
  Quality 1/1.5, 0 validation errors, 60 fps): FSR 2's B10G11R11 storage images
  are promoted to RGBA16F, its image-atomic/subgroup paths have WebGPU
  fallbacks, and FSR 1 upscales through a storage-capable intermediate before
  blitting to the non-storage render target. See the FSR section below.
- **SDFGI is enabled on WebGPU** (tag `529407b9fc`, 2026-11-27): the packed
  `R32_UINT`/`R16_UINT` storage textures were replaced by RGBA16F
  light-cascade/lightprobe storage+sample textures (`SDFGI_LIGHT_FLOAT`), the
  occlusion texture by a dummy float 3D binding with occlusion disabled, and
  the SDF pipelines are compiled against a colour framebuffer with an explicit
  colour pass on attachment-only drivers. Browser-verified 2026-11-27 17:19 on
  the TPS Forward+ export with volumetric fog off: 60 fps, 0 GPU validation
  errors, 0 shader errors. Remaining differences: SDFGI occlusion is disabled,
  and the packed light path is not bit-identical. See the Forward+ section.
- **pmndrs/upscaler milestone 1 works on WebGPU and is a first-class scaling
  mode** (browser-verified 2026-11-27 21:54 through the TPS settings button; the
  underlying effect was first verified 20:48-20:49): the spatial EASU+RCAS pass
  runs as hand-written WGSL compute through the new raw-WGSL RenderingDevice path
  (no SPIR-V, no Tint), selected as
  `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` = 6 (the
  `rendering/scaling_3d/mode` "pmndrs (Spatial - Fast)" option). The TPS demo's
  Settings → Resolution Scale Filter screen now has a dedicated **"pmndrs
  Spatial"** button (shown only on the WebGPU driver, applied live; re-added to
  the current demo copy 2026-12-01 — see the demo settings fixes section). At render
  scale 0.667, 960x540: 640x360 -> 960x540, `[PMNDRS] spatial upscaler running`
  logged, 59-60 fps, 0 validation/shader errors; the default FSR1 selection on
  the same build shows no running line and 0 errors. See the milestone-1
  section below.
- **pmndrs/upscaler milestone 2 (temporal path) — ATTEMPTED, REVERTED
  (2026-11-28), THEN RE-IMPLEMENTED AS MILESTONE 2b (2026-12-01), OWNER-VERIFIED
  (no ghosting).** The first slice (Viewport mode 7, `RendererRD::PmndrsTemporal` in the
  FSR2 slot) was built and browser-verified in automation but ghosted severely in
  the owner's test and was fully removed. The 2b retry **recovered that code from
  the revert commit's history** (the M2 and revert patch bundles diff the same beta
  base, so their delta is the temporal change), re-applied it to the 4.8-rc1 stack,
  and added the four required pieces: reactive mask (from the pre-tonemap colour
  alpha; a `1-alpha` polarity bug was caught by debug view 8 and fixed),
  shading-change detector, camera-cut reset, and deterministic jitter/velocity
  validation with a ground-truth A/B harness. Automated same-frame A/Bs show no
  ghosting, 0 validation errors and no fps regression; **the owner's subjective
  review is the shipping gate** and TPS particle content is unexercised. Mode 7 is
  opt-in (nothing selects it by default); mode 6 and the FSR1 fallback are
  untouched. See the "pmndrs/upscaler milestone 2b (temporal) — implemented
  2026-12-01" section.
- **Web/WebGPU occlusion culling is ENABLED** (2026-11-28; in the working
  `patches/0003`, committed next): upstream's web `detect.py` disables the
  raycast/Embree module
  (GH-70621), so web builds used the stub and printed "Occlusion culling is
  disabled at build-time"; the Fast Godot stack overrides
  `module_raycast_enabled: True`, so TPS's `use_occlusion_culling=true` +
  baked occluders now run the real CPU culling path. Cost: +1.18 MB wasm
  (template wasm 50,471,223 → 51,648,024 B) plus Embree's memory; no TPS win
  measured (the TPS test camera never has an instance fully covered by the
  baked occluder). See the web-platform section below.
- **HTML5 `threads=yes` is FIXED and browser-verified (2026-11-28), opt-in.**
  Threaded web templates now boot and play the TPS level at 60 fps VSync with 0
  GPU/shader/worker errors (uncapped 137.3 fps vs 124 fps single-threaded).
  Two fixes: upstream pthread flags restored in `platform/web/detect.py`
  (`-pthread` + `PTHREAD_POOL_SIZE=Module['emscriptenPoolSize']||8` +
  `MAXIMUM_MEMORY=2048MB`; the fork's legacy `-sUSE_PTHREADS`/pool=0 scheme
  caused the startup wedge), and `can_create_resources_async()` returns false
  under `WEBGPU_ENABLED` so threaded resource creation is queued to the
  render/main thread instead of calling emdawnwebgpu off-thread
  (`createTexture of undefined`). Threaded builds need COOP `same-origin` +
  COEP `require-corp` hosting, so the shipped preset keeps
  `variant/thread_support=false`; threading is an opt-in preset option. See the
  web-platform section.
- **LightmapGI dynamic objects are lit again on WebGPU (2026-11-28, patch
  `0004`)**: the driver replaced Godot's real `COMPARE_OP_GREATER` shadow
  comparison sampler with the `Less` dummy comparison sampler, which inverted
  the shadow test in Forward+, so dynamic (GI_MODE_DYNAMIC) objects in
  lightmapped scenes were fully shadowed/unlit; samplers created with
  `enable_compare` are now tracked and bound as-is. `0007` also fixes stale
  template packaging: a `threads=no` export could silently package a stale
  threaded/other-project template. The controlled Forward+ LightmapGI repro
  matches native Metal pixel-for-pixel in all five phases. **The staged
  web-template zips are still the pre-fix (12:36) artifacts**; the site was
  re-exported later with this fix and the Safari fixes (2026-11-28 23:54,
  threads+baked — see the Safari section).
- **Safari now runs Forward+ (2026-11-29)**: Safari's WebGPU exposes 44 sampled
  textures per shader stage (Godot's clustered gate required 48) and validates
  the 2025+ per-stage storage limits (default 8 storage buffers/stage), which
  `engine.js` was not requesting. Patch `0005` lowers the gate to 44 and patch
  `0003` requests the per-stage storage limits; with bilinear scaling, no AA and
  LightmapGI, the owner-verified threads=yes + shader_baker build runs Forward+
  in Safari (see the Safari section). The published site serves that build.
- **Renderer requirements are device- and project-driven (2026-11-29)**: the
  compositor asks `RenderForwardClustered::get_device_requirements()` for
  per-stage resource minima and compares each against `RD::limit_get(...)`
  (the texture count is no longer in the selection code); baked builds also
  read `res://.godot/shader_cache/requirements.cfg`, written by the shader
  baker as the max per-stage counts over all baked variants (TPS:
  textures=26, samplers=16, storage_buffers=11, storage_textures=8,
  uniform_buffers=5). The manifest's sampled-texture requirement is enforced
  (TPS: 26 -> Safari/Chromium both select Forward+); the other maxima are
  recorded only, because enforcing the baked worst case would wrongly fall
  back on Chromium (it exposes 10 storage buffers/stage while the TPS
  pipelines actually used fit). Verified in Safari 27.2 and Chromium 158.
- **Web shader bakes are per-renderer (2026-11-29; historical after the 2026-11-30 removal — the web target is Forward+ only now, so the bake target is always `forward_plus`).** The shader baker compiles the *editor's* active renderer, so a Forward Mobile web export produced from a Forward+ editor bakes Forward+ shaders. The 10:48 site build was exactly that (PCK: 96 `SceneForwardClusteredShaderRD`, **0 `SceneForwardMobileShaderRD`**), so the mobile build translated/compiled every scene shader at runtime — 1 s+ freezes on each new object and a 47 s load frame in Safari. Re-exported with `--rendering-method mobile`: 90 `SceneForwardMobileShaderRD` variants baked, `baked=` hits 82 -> 348, Safari load stall 47 s -> ~14 s. The web exporter now **refuses to bake when the editor renderer differs from `rendering/renderer/rendering_method.web`**, and the driver warns at startup if a PCK has no baked WGSL for the active renderer. Residual: Forward Mobile still compiles many Dawn/Metal pipelines at first sight (~250 at load, ~20 per combat burst in Safari, 50-130 ms each) — tracked in open issues. The demo project also gained a **web pointer-lock fix (2026-11-29)**: threaded web builds process DOM input too late for the browser's user-gesture requirement, so a DOM-level helper requests pointer lock inside the real input event (see the new section). See the new section.
- The Godot Web Server site export (`/Users/orangetek/site`) now (2026-12-01
  **12:31**) serves the **threads=yes + shader_baker TPS Forward+** build of the
  current stack: wasm 50,733,321 B sha256 `32cdb869…`, pck 1,046,489,792 B
  sha256 `57563c21…`, 1,560 `SceneForwardClusteredShaderRD` variants baked and
  0 Forward Mobile; a Chrome/WebGPU run reports Forward+ selected, 0 validation
  / shader errors and 60.0 fps (see the environment snapshot). The 2026-11-29
  Forward Mobile build it replaced is kept in `/tmp/site-pre-refresh`; the older
  `/tmp/manifest-test3/` and `/tmp/stutter/` backups were pruned with `/tmp`.

**2026-11-27 (later) — browser-reported validation error fixed.** A real-Chrome
report showed `Filtering sampler ... is incompatible with non-filtering sampler
binding` (ResolveShaderRD, thousands of cascaded errors) after enabling MSAA in
the demo settings. Root cause: combined sampler+texture layout entries stored only
the texture half in `bind_group_infos`, so the NonFiltering substitution for
MSAA/depth samplers never fired. The driver now records the required sampler type
per binding (`WGShader::sampler_binding_types`) and applies it at bind-group
creation and in the cross-shader rebind path. MSAA 4x and TAA are now
browser-verified with zero validation errors. TAA also needed its
previous-velocity buffer changed from RG16F to RGBA16F (WebGPU has no RG16F
storage format). The patch stack, staged editor and the Godot Web Server site
export were regenerated.

**2026-11-27 — Forward+ is working.** Forward+
(`rendering/renderer/rendering_method.web="forward_plus"`) now boots and renders
the TPS demo on the WebGPU device: zero WebGPU validation errors, zero
SPIR-V→WGSL failures, 60 fps (VSync) in Chrome for Testing/Dawn, full 3D level
(see `docs/webgpu_forward_plus_tps.png`). The patch stack was regenerated from
the same base commit plus working-tree changes, so the editor version stayed
`4.8.beta.custom_build.582d61902` (then; the current rc1 build is
`4.8.rc.custom_build.7c97c2977`); see "Forward+ on WebGPU (2026-11-27)" below
for what changed and the remaining limitations.

## Where to start (docs map)

| doc | status |
|---|---|
| `README.md` | repo mechanics (patch stack, tools, rules) |
| **this file** | current state (stack rebased to **Godot 4.8-rc1**): toolchain, build/export, Forward+ (incl. MSAA/TAA/SDFGI), the **WebGPU positional shadow fix (2026-12-02: spot/omni/multi-light shadows and OmniLight3D shadows)**, the WebGPU shadow-atlas scissor fix (2026-12-01), the LightmapGI shadow-comparison-sampler fix + template-packaging fix (2026-11-28 18:31), **Safari Forward+ support (2026-11-29)** (templates since rebuilt with the current stack), **web/mobile shader-bake renderer mismatch + export guard (2026-11-29)**, web occlusion culling, HTML5 threads (fixed, opt-in), browser verification, MSAA/ring fixes, encryption, open work. **Both pmndrs upscalers (mode 6 spatial, mode 7 temporal) were removed 2026-12-02**; all pmndrs sections in this file are history |
| `PATCH_STACK.md` (same folder) | what every patch layer contains; apply/regenerate commands |
| `WGSL_COMPUTE_PATH.md` (same folder) | raw-WGSL compute path in the WebGPU driver/RD: API, binding convention, as-built notes |
| ~~`PMNDRS_UPSCALER_SPATIAL.md` / `PMNDRS_TEMPORAL_PORT.md` / `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md`~~ | **deleted 2026-12-02** with the pmndrs upscalers (modes 6 and 7); the removal summaries are in this file's 2026-12-02 sections, the git history keeps the port research |
| `WEBGPU_DRIVER_MIGRATION.md` | archived history of the komm64 driver adoption (4.7) |

## What this repository is

The repo is a **patch stack**, not a Godot fork checkout:

- ~~`patches/4.7.2`~~ — the old 4.7.2 stack, **dropped and deleted 2026-11-26**
  from GitHub (as was `integrate/komm64-webgpu`). The project is consolidated on
  the 4.8 stack. The full-source `4.7.2` branch remains on the remote for
  history only (`origin/4.7.2` = `d8cb1fd77c`, a Godot 4.7.2 tree). The stale
  local branches `fresh`, `main`, `webgpu-4.8` and `port48` were deleted on
  2026-11-28; only `4.8-rc1` remains locally (and the `/tmp/godot48` worktree
  is kept as a detached checkout at `582d619026`).
- The 4.8 stack (branch `4.8-rc1`; the repo is tag-free — the previous
  `4.8-beta5` branch/tag are **removed** and history is kept through
  `4.8-rc1` ancestry) is a
  **self-contained portable bundle in
  `patches/`**: patch files (`0001-…0099-*.patch`), the `layers/*.files`
  regeneration lists and `upstream.lock` (the Godot pin) all live there;
  ported onto godot `master` @ `7c97c29779` (4.8-rc1 rc state; no upstream git
  tag for it). Copying `patches/` + `tools/apply.sh` reproduces the stack
  elsewhere. Only one active stack exists.
- `tools/apply.sh <godot-checkout>` applies the bundle (every `patches/*.patch`
  in order); `tools/make-patches.sh <godot-checkout>` regenerates it with
  `git diff --binary`
  (icons/splash/logo/SPIR-V fixtures are binary patches: 8 hunks in `0005`, 15
  in `0007`). The script was fixed 2026-11-26 (it lacked `--binary`, used
  bash-4-only `mapfile`, and rejected linked worktrees); its round-trip from
  `/tmp/godot48` is byte-identical to the committed patches.
- `patches/upstream.lock` pins the Godot base (inside the bundle).

| ref | commit | notes |
|---|---|---|
| branch `4.8-rc1` = `origin/4.8-rc1` | rebase stack commit `76d82e9993`; **engine stack tip is the 2026-12-01 realtime-shadow commit `f0b6b64eb38`** ("webgpu: fix realtime shadows — clamp the scissor to the attachment, not the render area"; the 2026-11-30 Forward+ steady-state perf commit `4782fd20133`, the 2026-11-29 hitch-diagnostics commit `edcc56dd97b`, the Forward Mobile override-bake commit `5c404c92e5e`, the bake-renderer guard commit `16728126b2f`/`fb9c20d9253`, the requirement-gate and Safari-support commits, the 2026-11-28 18:31 fix commit `ac4e214f066` and the rebase are below it; the demo/docs commits `a60866af110`/`41c817344df`/`ff3eaffb0c5` sit above) | **current stack branch** and the **only stack ref** — the repo is tag-free since 2026-11-28, so fresh toolchain installs fetch the stack archive from this branch (`refs/heads/4.8-rc1`; patch `0001`'s provisioner names it). Base: upstream master `7c97c29779` (4.8-rc1 rc state). Also the repo default branch (switched 2026-11-28) |
| ~~branch + tag `4.8-beta5`~~ — **both removed 2026-11-28** | was branch `5da498f468f`, tag `a7a5aefbe2` | previous stack refs (branch + lightweight tag sharing one name), deleted locally and on `origin` on 2026-11-28 because the beta5 stack is fully superseded by `4.8-rc1`. All stack, bootstrap and doc references now point at **`4.8-rc1`**. Their commits are **ancestors of `4.8-rc1`**, so nothing was lost: the threads fix `a7a5aefbe2` (last tag value) plus docs (`ed3dbf540e9`, `5da498f468f`). Earlier history: temporal revert, `cb0aa639c7` (superseded), `91a0a3e8e4` spatial mode 6, `d8b3d583ae` raw-WGSL + pmndrs spatial. Was the repo default branch until 2026-11-28 |
| `origin/4.7.2` | `d8cb1fd77c` | full-source **Godot 4.7.2** snapshot (single parentless commit), history only, not maintained |
| ~~tag `4.8-beta5-source`~~ | — | **release + tag removed 2026-11-26.** It held a parentless 4.8 source snapshot (`35e42f7d`, re-cut from the wrong 4.7.2 tree earlier that day) and the `fast-godot-4.8-beta5-src.zip` asset. Editors built before 2026-11-26 hardcoded that asset URL for first-use provisioning and can no longer bootstrap a fresh toolchain. New builds use Godot's repo + the `4.8-rc1` patch **branch** (the repo is tag-free since 2026-11-28) |

**Toolchain bootstrap (2026-11-26) no longer uses a source release.** New editor
builds download the patch stack **branch** archive (~8 MB), read `godot_commit` from its
`patches/upstream.lock`, download Godot's own source at that commit from
`godotengine/godot` (~76 MB), apply the stack's layers with `git apply`, and move
the result into `<toolchain>/engine/source` — see the Toolchain bootstrap
subsection under Build / toolchain. The old release asset and its tag were
**removed 2026-11-26**: editors built before that date hardcoded the asset URL
and can no longer provision a fresh toolchain (exports from machines that
already have a toolchain are unaffected).

## Environment snapshot (verified on this machine, 2026-11-28; **artifact rows refreshed 2026-12-02 09:00 for the SDFGI/VoxelGI parity stack**, patch sizes re-checked 2026-12-02)

| item | actual value |
|---|---|
| patch stack repo | branch **`4.8-rc1`** = `origin/4.8-rc1` — created/pushed with the 4.8-rc1 rebase (rebase stack commit `76d82e9993`; **engine stack tip is the 2026-12-01 realtime-shadow commit `f0b6b64eb38`** ("webgpu: fix realtime shadows — clamp the scissor to the attachment, not the render area"), above the 2026-11-30 Forward+ steady-state perf commit `4782fd20133`, the 2026-11-29 WebGPU hitch-diagnostics commit `edcc56dd97b`, the Forward Mobile override-bake commit `5c404c92e5e` (baked WGSL `@id(N)` overrides + web ubershader gate), the bake-renderer guard commit `16728126b2f`/`fb9c20d9253`, the requirement-gate and Safari-support commits and the 2026-11-28 18:31 fix commit `ac4e214f066`); the demo/docs commits `a60866af110`/`41c817344df`/`ff3eaffb0c5` sit above the engine stack, and the **pmndrs-temporal milestone-2b delta (+ F1/F2/F3 review fixes) is integrated as uncommitted working-tree changes** carried by the regenerated bundle. The repo is **tag-free** since 2026-11-28 (all tags deleted), so fresh toolchain installs fetch the stack archive from the **`4.8-rc1` branch** (`…/refs/heads/4.8-rc1.tar.gz`; patch `0001`'s provisioner names it). The old **`4.8-beta5` branch and tag were both removed 2026-11-28** (last tag `a7a5aefbe2`; branch tip `5da498f468f`; their commits are ancestors of `4.8-rc1`, so nothing was lost); the repo default branch is now `4.8-rc1` (switched 2026-11-28). Base/`upstream.lock`: upstream master **`7c97c29779`** (4.8-rc1 rc state; upstream has no git tag `4.8-rc1` — that is our name). Patch sizes (2026-12-02 final, GI parity + positional shadows, pmndrs temporal removed): `0001` **506,374 B**, `0002` 203,698 B, `0003` **52,689 B**, `0004` **952,086 B**, `0005` **6,022,524 B**, `0006` 15,133,768 B, `0007` **3,543,676 B**, `0099` **78,585 B**; **1,797 changed files** are covered by **1,806 layer paths** (`0001` 39, `0002` 53, `0003` 18, `0004` 34, `0005` **164**, `0006` 1,217, `0007` 251, `0099` 30), with 9 layer paths unmodified in the applied tree and 0 uncovered. `0004`/`0005` were regenerated for the shadow-atlas scissor fix and then for the milestone-2b mode-7 delta; the other patches are byte-identical across those regenerations, and the final bundle round-trips byte-identically from a pristine `7c97c29779` checkout (all 8 patches) |
| engine base | Godot `master` @ **`7c97c29779`** ("Bump version to 4.8-rc"; `version.py` major 4 / minor 8 / patch 0 / status `"rc"`), pinned in `patches/upstream.lock` — **86 commits ahead** of the previous 4.8.0-beta pin `67421f36e5`. Upstream tags stop at `4.7.2-stable`: there is no `4.8-rc1` git tag upstream, so "4.8-rc1" is our name for this master rc-state commit |
| object model | this repo is a **partial clone** of `godotengine/godot` with `blob:none` promisor packs, so Godot-history blobs are fetched from upstream on demand. The old local `port48` branch (deleted 2026-11-28; `/tmp/godot48` worktree kept detached) carried 87,467 commits not on `origin`, so full-source refs are pushed as single parentless snapshots instead (as `origin/4.7.2` is) |
| build worktree | **`/tmp/godot48-rc1`** — the pristine stack build tree, **holding the final shipping stack**: rebuilt 2026-12-01 from the `patches/` bundle, extended with the pmndrs-temporal milestone-2b delta + F1/F2/F3 review fixes and then the 2026-12-02 SDFGI/VoxelGI parity work (SDFGI per-cascade bindings, geometry-facing atomic buffer, occlusion SSBO/packed volume, VoxelGI per-instance bindings, `[GIPAR]` instrumentation) — detached at upstream `7c97c297793`; whole stack applied as working-tree changes: **1,797 changed files**, covered by the **1,806**-path `patches/layers/*.files` union (9 layer paths unmodified) with **0 uncovered**; no untracked files. It built the 2026-12-02 parity editor, both web templates and published site; re-create it with a fresh `7c97c29779` checkout + `tools/apply.sh` if `/tmp` is wiped. The old `/tmp/godot48` (4.8-beta5) and `/tmp/ref472` trees are gone with the 2026-12-01 `/tmp` prune (see "other worktrees") |
| patch round-trip | 2026-11-28 ~12:31: applying the full regenerated rc1 stack to a pristine checkout of `7c97c29779` (`/tmp/applytest-rc1`, all **1,790** layer paths staged) and re-diffing each layer with its `patches/layers/*.files` path list reproduces **all 8 `patches/*.patch` files byte-identically** (independently re-checked; that test used the 12:31 patch set, before the 18:31 fix regeneration). The rebase had exactly **one conflict**, in `servers/rendering/renderer_rd/shaders/forward_mobile/scene_forward_mobile.glsl`: resolved by keeping our `batch_instance_index` rename and taking rc1's new `.xyz` on `prev_data.inv_view_precision` / `data.inv_view_precision` (rc1 made those precision-aware vec4 accesses); every other stack file applied cleanly. **Re-verified 2026-11-29** for the Safari fix: the regenerated bundle applies to a pristine `7c97c29779` (`/tmp/applytest-safari`, 1,790 paths) and re-diffing every layer reproduces all 8 patches byte-identically. **Re-verified again for the requirement gate** (`/tmp/applytest-manifest`, 1,792 paths): apply clean, re-diff reproduces all 8 patches byte-identically. **Re-verified 2026-11-29 ~13:40 for the bake-renderer guard** on the same pristine tree (1,792 paths, all 8 patches byte-identical; `0003` 50,217 B, `0004` 896,501 B, `0007` 3,542,368 B). **Re-verified 2026-11-29 ~15:30 for the Forward Mobile override bake + ubershader gate**: the same pristine tree reset and re-applied cleanly, every layer re-diffed byte-identically (`0004` 915,851 B, `0007` 3,543,479 B; 1,792/1,792 layer paths covered, no new files). **Re-verified 2026-11-30 for the Forward Mobile removal**: the regenerated bundle applies to a pristine `7c97c29779` checkout (`/tmp/applytest-fp`) and re-diffing every layer reproduces all 8 `patches/*.patch` byte-identically (`0001` 508,787 B, `0003` 50,864 B, `0004` 918,180 B, `0005` 5,934,295 B, `0007` 3,558,999 B); the editor builds and boots, the Forward+ web template builds, an HTML5 Fast export emits `renderingDriver: "webgpu"` with Forward+ present and no GLES3/Forward-Mobile strings, and a project carrying a legacy `webgl(gl_compatibility):gl_compatibility` value is normalized to `forward_plus` and exports the WebGPU build. **Re-verified 2026-11-30 for the Fast export button fix**: the Fast platforms' "missing template is configured" strip now drops the template-path line that follows the `No export template found` sentence (the path alone used to be reported as a configuration error, which showed it in red in the Export dialog and disabled **Export Project** on a fresh project); the same regenerated bundle applies to a pristine `7c97c29779` checkout (`/tmp/applytest-fp`) and re-diffs byte-identically to all 8 patches (`0003` 51,315 B, `0005` 5,935,197 B, `0099` 30,189 B), the editor builds and boots, and `can_export` is true for a fresh `macOS Fast` preset (the dialog then shows only the notarization/ad-hoc warnings). **Re-verified 2026-11-30 for the export progress dialog ownership fix**: upstream 4.8's `ProgressDialog` Dock-progress hook is app global on macOS and rejects a subwindow, so a modal build progress started from the exclusive export window printed one `p_window != DisplayServerEnums::MAIN_WINDOW_ID` ERROR per step (4.7.2 predates the hook, commit `e6814ac0c58`); `ProjectExportDialog` now withdraws itself around blocking export/build operations so the progress belongs to the main window (probe on this stack: 7 errors visible vs 0 suspended), the same bundle re-applies to pristine `7c97c29779` (`/tmp/applytest-fp`) and re-diffs byte-identically to all 8 patches (`0005` 5,937,951 B). **Re-verified 2026-11-30 for the debug-symbol-export removal**: the native exporters' `debug/export_debug_symbols` option, its validation and export-time `.dSYM`/`.debugsymbols` copying, the Windows/Linux `.gnu_debuglink` patchers and the base official-symbols filename helper are deleted (HTML5 Fast never had the option; leftover preset keys are ignored); the same bundle applies to pristine `7c97c29779` (`/tmp/applytest-fp`) and re-diffs byte-identically to all 8 patches (`0005` 5,945,360 B, `0099` 68,394 B), the editor builds and boots, and neither Fast preset exposes the option while `can_export` stays true. **Re-verified 2026-11-30 for the custom-template removal**: `custom_template/debug`/`release` are gone from the native and HTML5 export windows (macOS/web option lists and visibility, macOS/PC/web validation and template resolution, the Windows/Linux custom-template architecture checks, the Grit plugin's preset `custom_template` juggling and the `doc_classes` members); the same bundle applies to pristine `7c97c29779` (`/tmp/applytest-fp`) and re-diffs byte-identically to all 8 patches (`0001` 506,374 B, `0003` 52,689 B, `0005` 5,945,438 B, `0099` 78,585 B), the editor builds and boots, neither Fast preset has the properties (a stale non-empty value in `export_presets.cfg` is ignored), `can_export` stays true, and real macOS Fast and HTML5 Fast exports complete with no custom template in the preset. **Re-verified 2026-11-30 for the Forward+ steady-state perf stack**: the regenerated bundle applies to a pristine worktree of `7c97c29779` (`/tmp/verify-perf-stack`) and re-diffing every layer with its `patches/layers/*.files` path list reproduces all 8 `patches/*.patch` byte-identically (`0004` **936,278 B**, `0005` **5,948,448 B**; tracked changed paths 1,802, unchanged; the five touched files are identical to `/tmp/godot48-rc1`). See `docs/WEBGPU_FORWARD_PLUS_PERF.md`. **2026-12-01 (final):** the bundle was regenerated for the pmndrs-temporal milestone-2b delta (+ F1/F2/F3 review fixes) and round-trip verified **byte-identically from a pristine `7c97c29779` checkout — all 8 patches** (`0004` 942,722 B, `0005` 6,461,092 B, the other six unchanged; **1,812 changed paths / 1,817 layer paths / 0 uncovered**, `0005` layer list 169). The old `/tmp/applytest-*` verifier trees were pruned with `/tmp`; the final check used a fresh pristine checkout |
| patch round-trip (2026-12-02) | re-verified for the SDFGI/VoxelGI parity stack: `tools/apply.sh` applies the bundle cleanly to pristine `7c97c29779` worktrees (`/tmp/verify-r6`, `/tmp/verify-r7`), re-diffing every layer with its `patches/layers/*.files` list reproduces all 8 `patches/*.patch` files **byte-identically**, and an rsync `--checksum` dry run shows the applied tree equals `/tmp/godot48-rc1` (0 differences). See `docs/PATCH_STACK.md` 2026-12-02 |
| layer completeness | all **1,812** tracked changed paths are covered by the **1,817**-path union of `patches/layers/*.files`; the five Forward Mobile renderer files reverted to upstream stay listed (`render_forward_mobile.{cpp,h}`, `scene_forward_mobile*.glsl`) but produce no diff, and no untracked files exist in the recreated 2026-12-01 worktree (the editor-regenerated `test_project/.godot` caches seen in earlier trees are outside the layer lists by design). `0004`'s layer list gained `tint_cli/core/os/os.h` and `tint_cli/core/string/ustring.h` (**34** paths, was 32); `0005`'s list gained `servers/rendering/rendering_shader_container.{h,cpp}` for the requirement gate (**162** paths, was 160) and later `core/config/project_settings.{h,cpp}` + `editor/inspector/editor_properties.cpp` for the labelled web-renderer enum fix (**165** paths, was 162; the three milestone-2b `pmndrs_temporal*` files took it to **168** on 2026-12-01); `0099`'s list gained the native export files touched by the debug-symbol removal (`platform/{macos,windows,linuxbsd}/export/export_plugin.*`, the three platform doc-class XMLs, `editor/export/editor_export_platform.cpp` and `editor_export_platform_pc.h`; **30** paths, was 19), and `0003`'s list gained `platform/web/doc_classes/EditorExportPlatformWeb.xml` for the custom-template removal (**18** paths, was 17). The per-layer round-trip check only diffs the *listed* paths, so still cross-check `git status` against the union |
| layer completeness (2026-12-02) | all **1,797** changed files in `/tmp/godot48-rc1` are covered by the **1,806**-path union of `patches/layers/*.files` (`0001` 39, `0002` 53, `0003` 18, `0004` 34, `0005` **164**, `0006` 1,217, `0007` 251, `0099` 30) with 0 uncovered |
| other worktrees | **the previous build/verification trees were pruned with `/tmp` on 2026-12-01** (`/tmp/godot48` history, `/tmp/ref472`, `/tmp/applytest*`, `/tmp/node-test`, `/tmp/chrome-test`, the old site backups). `/tmp` now holds what this cycle needs: **`/tmp/godot48-rc1`** (pristine stack build tree), **`/tmp/godot48-shadow`** and **`/tmp/godot48-temporal`** (the two concurrent engine-fix worktrees), **`/tmp/fg-verify/`** (verification harness: `cdp.mjs` Chrome DevTools driver, `serve_coop.py` COOP/COEP static server, `w1-refresh.sh` rebuild script, logs and screenshots under `/tmp/fg-verify/out`, `bin/flock` lock shim) and **`/tmp/site-pre-refresh`** (pre-refresh site for rollback); the owner-review build adds **`/tmp/tps-review-demo`** (demo copy with the mode-7 Settings button) and **`/tmp/site-review7`** (the mode-7 review export, served on :8321) |
| toolchain bootstrap | downloads `godotengine/godot` @ `7c97c29779` (~76 MB) + the `fast-godot` **`4.8-rc1` branch** archive (~8 MB) and applies the stack with the system **git**; `GRIT_ENGINE_PROBE=1` runs just this step headlessly. Patch `0001`'s provisioner `PATCH_STACK_REF` / `PATCH_STACK_ARCHIVE_URL` now name `4.8-rc1` (was `4.8-beta5`) |
| toolchain (single SDK) | `~/fast_godot_toolchain`, **19 GB** (engine source + 5.8 GB SCons cache + Grit profile trees): Emscripten 6.0.12, Python 3.12.16 (+ zstandard 0.25.0), SCons 4.11.1, MoltenVK 1.4.2, `engine/source` = 4.8-rc1 + the current (final) stack (**re-synced from `/tmp/godot48-rc1` inside the build lock before every build/export**; last sync 2026-12-02 09:00 for the GI-parity artifact refresh). It is the single source Grit builds editor and web templates from, so concurrent agents each rsync their variant in inside the lock and a build only reflects the stack synced in that window. Also `scons-cache`, `engine/source/out/grit-profiles/*` (seeded per profile on export) and `tint-cli-cache`. **Host dependency of the final stack:** Grit per-project web builds need `glslangValidator` on PATH (`/opt/homebrew/bin/glslangValidator`; `GLSLANG=` honoured) for the new `drivers/webgpu/wgsl_precompile.py` step. Heavy work serialises on `/tmp/fast-godot-build.lock` (macOS has no `flock(1)`; shim `/tmp/fg-verify/bin/flock`) |
| staged editor | `out/editor-staging/Fast_Godot_4.8.app` = **`4.8.rc.custom_build.7c97c2977`**, **rebuilt 2026-12-02 12:39** from the final stack in `/tmp/godot48-rc1` (GI parity + positional shadows, no pmndrs upscalers) (`tools/build-editor.sh` with `STAGE_EDITOR=0`, then the bundle copy + `xattr -cr` + ad-hoc `codesign`, then install into `~/Applications`). `Contents/MacOS/Godot` **111,207,664 B**, sha256 **`45bf8a0d…`**; raw `bin/` output is 111,857,864 B sha256 `fc664d93…`. `Fast_Godot_4.8-macos.zip` rebuilt 2026-12-02 12:39 (**58,379,839 B**, sha256 `d8dba0b4…`). Current shipping build; earlier builds are history |
| installed editor | `~/Applications/Fast_Godot_4.8.app` is **updated to the 2026-12-02 12:39 build** (`Contents/MacOS/Godot` 111,207,664 B, sha256 `45bf8a0d…`, boots `4.8.rc.custom_build.7c97c2977`). It staged, installed and exported the refreshed published site (2026-12-02 12:39, GI-enabled + threads=yes + positional-shadow fix, no pmndrs upscalers).
| web template | **Rebuilt 2026-12-02 12:36/12:38 from the final stack** (`/tmp/godot48-rc1`, `platform=web target=template_release webgpu=yes opengl3=no optimize=speed module_cffi_enabled=no forward_mobile_renderer=no`, `threads=no` / `threads=yes`, toolchain SCons cache). **Nothreads (default):** `out/editor-staging/godot.web.template_release.wasm32.nothreads.zip` **13,971,263 B**, zip sha256 **`a6f9c380…`** (`godot.wasm` 49,951,267 B sha256 `34e2b59d…`). **Threaded (opt-in):** `out/editor-staging/godot.web.template_release.wasm32.zip` **13,948,057 B**, zip sha256 **`0b7eb2dd…`** (`godot.wasm` 49,457,429 B sha256 `55a44fa1…`). Both string-checked: no `pmndrs` symbols remain.
| export test site | `/Users/orangetek/site` (the Web Server app's `root_dir`, served publicly as `godotexamples.com`) — **current build (2026-12-02 12:39, GI parity + positional shadows, no pmndrs upscalers)** is the **threads=yes, UNBAKED TPS HTML5 Fast Forward+** export of `/Users/orangetek/Downloads/tps-demo-4.5-90f2e38` with all three GI types selectable, `rendering/driver/depth_prepass/enable=false` and no "pmndrs" Settings buttons: `index.html` 5,890 B (`GODOT_THREADS_ENABLED=true`), `index.wasm` **50,744,355 B** sha256 **`d3b1d843…`**, `index.pck` **596,857,040 B** sha256 **`a9e41f28…`**. Browser check (headless Chrome 158, WebGPU/Dawn-Metal, COOP/COEP): `[BENCH] SUMMARY fps=60.0` for the default filter and for FSR 1, 0 GPU validation / 0 shader errors, Settings lists only Bilinear / AMD FSR 1.0 / AMD FSR 2.2, and no "pmndrs" string in the wasm, PCK or installed editor. `/tmp/site-pre-refresh-20261202` holds an older pre-fix copy for rollback |
| build record | `out/editor-staging/Fast_Godot_4.8_BUILD.txt` was **refreshed 2026-12-02 12:42** (**82,607 B**): header "state at 2026-12-02 12:39: pmndrs upscalers (modes 6+7) removed" with the editor raw/staged/zip sha256, both template zips + inner wasm, the published site html/wasm/pck, the 1,797-path/1,806-union stack stamp and the verification summary; the earlier 2026-12-02 cycles follow as history. Not part of `patches/` |
| source release | **removed 2026-11-26** (was tag `4.8-beta5-source` = `35e42f7d` + `fast-godot-4.8-beta5-src.zip`). New builds bootstrap from Godot's repo + the current patch **branch** (`4.8-rc1`; all tags are gone since 2026-11-28); editors built before the removal can no longer provision a fresh toolchain |

## 4.8 layer map

1. `0001-modules-grit` — Fast/Grit AOT compiler (adapted to 4.8 GDScript
   internals: GDType member maps, const MethodBind, parser resolved_type).
   **4.8-rc1 rebase + tag-free bootstrap (2026-11-28):** the Grit provisioner
   uses `PATCH_STACK_REF = "4.8-rc1"` and
   `PATCH_STACK_ARCHIVE_URL = …/archive/refs/heads/4.8-rc1.tar.gz` (the
   **branch** archive; all tags were deleted 2026-11-28), so fresh toolchain
   boots fetch the rc1 branch tip.
2. `0002-modules-cffi`.
3. `0003-web-html5-fast-export` — HTML5 Fast platform + web hooks. **Web
   occlusion culling enabled (2026-11-28)**: overrides upstream's
   `platform/web/detect.py` default `module_raycast_enabled: False` (Embree is
   heavy — GH-70621) to `True`, so the `raycast` module (CPU Embree) is compiled
   into web/WebGPU templates and
   `rendering/occlusion_culling/use_occlusion_culling` is honoured instead of
   hitting the stub. Embree is vendored in-tree (`thirdparty/embree`, 337
   tracked files) and wasm32 builds it with SIMD; cost ≈1.18 MB extra wasm plus
   Embree's memory. Remove the override to return to upstream's
   memory-optimized default. **HTML5 threads=yes fixed (2026-11-28)**: the
   `env["threads"]` block was restored to upstream's configuration (`-pthread`
   in CCFLAGS/LINKFLAGS, `-sPTHREAD_POOL_SIZE="Module['emscriptenPoolSize']||8"`,
   `-sMAXIMUM_MEMORY=2048MB`, plus the existing `PTHREAD_NO_RENAME` define and
   DEFAULT_PTHREAD_STACK_SIZE); the fork's legacy `-sUSE_PTHREADS=1` +
   `PTHREAD_POOL_SIZE=0` scheme had caused the threaded-startup wedge.
   **Safari support (2026-11-29):** `platform/web/js/engine/engine.js` now also
   requests the per-stage storage limits
   (`maxStorageBuffersIn{Vertex,Fragment}Stage`,
   `maxStorageTexturesIn{Vertex,Fragment}Stage`) alongside the legacy aggregate
   names; Safari validates the per-stage values (defaults 8/4) even though the
   adapter's aggregate limit is 44, so Forward+ pipeline layouts with 9 storage
   buffers in one stage were rejected. `0003` is now **46,620 B**.
4. `0004-webgpu-driver` — komm64/4.7 WebGPU driver rebased to 4.8
   (`buffer_flush(used_size)`, `buffer_map_ready`, `buffer_create_with_data`,
   readback/upload conversion, layered copy/init, per-stage SPIR-V version).
   Forward+ additions: compute-pass usage-scope splitting, Tint-risk bake
   pre-scan/`OpBitcast` rewrite, per-binding required sampler types
   (`sampler_binding_types`), real comparison samplers tracked and bound as-is
   instead of the `Less` dummy (2026-11-28; fixed unlit LightmapGI dynamic
   objects), texture-format/sample-type/fallback-view fixes,
   B10G11R11→RGBA16F storage promotion + WGSL rewrite (FSR 2 history), SDFGI
   integer sample-type pin for `GiShaderRD` binding 28 (Tint drops that unused
   declaration). **Raw-WGSL compute path** (pmndrs milestone 1): container
   `set_code_from_wgsl_compute()` fills reflection + per-stage WGSL and
   mechanically rewrites authored `@binding(N)` → `@binding(2*N)` (the driver's
   SPIR-V binding-doubling convention), plus a reflection↔WGSL pair check;
   `_shader_build()` recognises the raw stage marker (WGSL present, SPIR-V
   empty) and skips the Tint-output WGSL rewrites for it. (The M2 temporal
   attempt briefly added raw-WGSL sample-type auto-layout and depth-only views
   here; **both were reverted with milestone 2**.) **4.8-rc1 rebase
   (2026-11-28): added the standalone host-tool shims
   `drivers/webgpu/tint_cli/core/os/os.h` and
   `drivers/webgpu/tint_cli/core/string/ustring.h` (the pre-existing
   `core/templates/vector.h` shim now includes the ustring shim), fixing a
   latent fresh-build failure of `tint_convert_cli`: `spirv_preprocess.cpp`
   includes `core/os/os.h`/`core/string/ustring.h` and `spirv_preprocess.h`
   uses `String`, which the shim tree did not provide — old trees only worked
   because `bin/tint_convert_cli` was prebuilt. **Requirement gate
   (2026-11-29):** the WebGPU driver's `limit_get()` now also returns the
   per-shader-stage sampler/storage-buffer/storage-texture/uniform-buffer
   device limits (previously they fell through to 0), which the compositor's
   per-resource requirement comparison uses. `0004` is now **895,086 B**
   (893,686 B at the rc1 rebase; the 18:31 comparison-sampler fix added the
   sampler tracking) and its layer list is **34** paths (was 32).
5. `0005-engine-renderer-patches` — batching (`batch_instance_index`), shader
   container format override, driver traits, GDScript native-call hooks, export
   window, WGSL shader baker plugin, icons/splash, frame profiler. Forward+:
   HTML5 Fast accepts `forward_plus`; cluster builder plain-atomics +
   `USE_ATTACHMENT` fallback; scene-shader identity subgroup macros; FSR1/FSR2
   fp16 gating; FSR2 WebGPU paths (no image atomics / no subgroup SPD, rgba16f
   output) and the FSR1 intermediate blit; **SDFGI enabled on WebGPU** (RGBA16F
   light-cascade/lightprobe storage+sample textures via `SDFGI_LIGHT_FLOAT`,
   dummy float 3D occlusion binding with occlusion off, integer voxel-GI
   default, colour-framebuffer SDF pipelines with an explicit colour pass);
   volumetric-fog dead binding removed; TAA RGBA16F previous-velocity buffer for
   WebGPU storage compatibility. **pmndrs milestone 1**: raw-WGSL RD API
   (`WGSLUniform`/`WGSLShaderData`, `RenderingDevice::shader_create_from_wgsl()`,
   shared private `_shader_register()`, non-pure
   `RenderingDeviceDriver::shader_create_from_wgsl()` default-failing hook,
   `SUPPORTS_RAW_WGSL_COMPUTE` feature), the `RendererRD::PmndrsSpatial` effect
   (new `effects/pmndrs_upscaler{,_wgsl}.{h,cpp}` files) and the **first-class
   pmndrs scaling mode**: `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` and
   `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_SPATIAL` = 6 (appended after
   `SCALING_3D_MODE_NEAREST`, so pre-existing values are unchanged and `*_MAX`
   is 7), the `rendering/scaling_3d/mode` hint `pmndrs (Spatial - Fast):6`, the
   `doc/classes/{Viewport,RenderingServer}.xml` enum docs, the Forward+-only
   guard + spatial fallback semantics in `renderer_viewport.cpp`, and mode-6 →
   PmndrsSpatial selection with FSR1 fallback in `renderer_scene_render_rd.cpp`.
   The old `rendering/scaling_3d/pmndrs_spatial` bool setting was removed.
   **HTML5 threads fix (2026-11-28):**
   `servers/rendering/renderer_rd/renderer_compositor_rd.h`
   `can_create_resources_async()` now returns **false** under
   `#ifdef WEBGPU_ENABLED`, so threaded resource loading queues texture/buffer
   creation through the render-server command queue on the render/main thread
   instead of calling emdawnwebgpu from a pthread (which failed with
   "Cannot read properties of undefined (reading 'createTexture')"); that path
   is now in the `0005` layer list.
   **Layer completeness (kept):** the `0005` list is **160 paths** — 156 base
   paths + the three SDFGI files that had been missing from every layer list
   (`environment/gi.h`, `shaders/environment/gi.glsl`,
   `shaders/environment/sdfgi_integrate.glsl`), added so the stack can
   reproduce the SDFGI build, + `renderer_compositor_rd.h` for the threads fix
   (`0005` is 5,941,474 B for that reason). The M2 temporal effect/mode-7
   entries were removed with the revert. **Safari support (2026-11-29):** the
   clustered-renderer texture gate in `renderer_compositor_rd.cpp` is lowered
   from 48 to 44 sampled textures per stage so Apple WebGPU (Safari) selects
   Forward+ instead of the Mobile fallback. **Requirement gate (2026-11-29):**
   `RendererSceneRenderRD::DeviceRequirements` + `RenderForwardClustered::get_device_requirements()`
   replace the hardcoded texture count in `renderer_compositor_rd.cpp` with a
   per-resource comparison against `RD::limit_get()`; the shader baker writes a
   `requirements.cfg` manifest into `res://.godot/shader_cache/` with the max
   per-stage counts over all baked variants, and the clustered renderer enforces
   the manifest's sampled-texture requirement (other maxima are recorded).
   `0005` is now **5,957,901 B** and its layer list is **162** paths.
6. `0006-thirdparty-vendored` — Tint + SPIRV-Tools.
7. `0007-tools-fixtures-docs` — tools/, toolchain, test_project, docs; the
   2026-11-28 fix keeps threaded and `.nothreads.` template spellings separate
   in `grit_build.py` (a `threads=no` export could silently package a stale
   threaded template).
8. `0099-misc`.

## Build / toolchain

### Single toolchain

There is exactly **one toolchain** for the whole project (4.7.2 was dropped):

- Path: `~/fast_godot_toolchain` (~6.4 GB as of 2026-11-26, including the 4.7 GB
  `engine/source` copy and build caches), provisioned by
  `tools/toolchain/download_toolchain.sh` (the same script is in the 4.8 patch
  stack; the editor runs it automatically on first use).
- Contents: Python 3.12.16 + **zstandard 0.25.0**, SCons 4.11.1, MoltenVK 1.4.2,
  **Emscripten 6.0.12** (SHA-256 pinned emsdk tarball), and the 4.8 engine source
  tree at `engine/source`.
- No other SDK version is pinned or supported in this project: 6.0.12 is used
  for both editor-side building and Grit HTML5 Fast template builds. (Godot 4.8
  requires >= 6.0.1; the older 4.0.11 pin died with the 4.7.2 stack.)
- Grit builds use the engine source **inside** the toolchain
  (`engine/source`). It is re-synced from the 4.8 worktree after driver/tooling
  changes (see the `/tmp/godot48` note below); the 4.8 provisioner rejects any
  non-4.8 tree via the `version.py` minor check.
- The provisioning script sets `EMSDK_PYTHON` internally (via grit_build.py) to
  the toolchain's own Python 3.12; manual `scons platform=web` runs need
  `PATH=$HOME/fast_godot_toolchain/python/bin:$PATH` because macOS's python3 is
  3.9 and emcc refuses it. Verified 2026-11-26: `emcc --version` asserts under
  the system 3.9 and prints `6.0.12` once the toolchain python is first on
  `PATH`. `emsdk/.emscripten` still records a nonexistent
  `python/3.13.3_64bit` interpreter; ignore it — the toolchain is launched via
  `PATH`, not that config.

### Toolchain bootstrap (2026-11-26)

The first-use bootstrap (`modules/grit/editor/grit_provisioner.cpp`, patch 0001)
builds the toolchain's engine source the same way this editor is built:

1. download `https://github.com/2maac/fast-godot/archive/refs/heads/4.8-rc1.tar.gz`
   (~8 MB) — the patch stack from the `4.8-rc1` **branch** (the provisioner's
   `PATCH_STACK_ARCHIVE_URL`, patch `0001`; all tags were deleted 2026-11-28);
2. read `godot_commit` from its `patches/upstream.lock` (the single pin);
3. download `https://github.com/godotengine/godot/archive/<commit>.tar.gz` (~76 MB);
4. apply the archive's `patches/*.patch` files in order with the system
   `git apply` (the tree is a plain directory; the patches target the exact
   pinned commit);
5. validate `SConstruct` + `tools/grit_build.py` + `version.py` `minor = 8`, move
   the tree to `<toolchain>/engine/source`, then run its `download_toolchain.sh`.

Consequences:

- **git is required** on a machine that installs build tools (clear error
  otherwise); first-use downloads total ~84 MB;
- the source-release asset/tag were **removed 2026-11-26**; editors built before
  that date lose fresh-toolchain provisioning (existing toolchains keep working);
- **the `4.8-rc1` branch is what fresh installs fetch** (since the 2026-11-28
  tag-free switch): the provisioner downloads the branch archive
  (`refs/heads/4.8-rc1`; current tip `ac4e214f066`, the 18:31 fix commit, above
  the rebase stack commit `76d82e9993`) via patch `0001`. The old
  `4.8-beta5` branch and tag were removed 2026-11-28 (last tag value
  `a7a5aefbe2`, the threads fix; it was
  moved several times earlier that day: `529407b9fc` SDFGI tip → `91a0a3e8e4`
  spatial mode 6 → `cb0aa639c7` temporal → revert stack). Fresh installs now
  bootstrap the **4.8-rc1** driver/template (base upstream master
  `7c97c29779`) and read the self-contained `patches/` bundle. `4.8-rc1` is
  our branch name: upstream has no such git tag yet (its tags stop at
  `4.7.2-stable`), so the reference resolves only on this repo. Keep the
  branch pointing at the stack you ship; docs commits sit above the stack
  commit, and editor-only changes don't matter for template builds;
- `GRIT_ENGINE_PROBE=1` exercises just the source step headlessly
  (`GRIT_DOWNLOAD_NOW=1` still runs the whole toolchain bootstrap).

Verified 2026-11-26: the source step produced `engine/source` with 16,064 files
byte-identical to the built worktree (apart from the provisioner files of the
then-uncommitted change), and replaying the same download+apply+compare sequence
from a fresh Godot tarball reproduced all layers with zero mismatches.

Editor (macOS, from a checkout + applied stack):
```
scons platform=macos arch=arm64 target=editor \
  vulkan_sdk_path=$HOME/fast_godot_toolchain/moltenvk \
  tests=no debug_symbols=no angle=no production=yes
```
The current 4.8 build tree is the **volatile git worktree `/tmp/godot48-rc1`**
— detached at upstream `7c97c297793` (4.8-rc1) with the whole stack applied as
working-tree changes (**1,802 changed paths = the 1,802 layer-listed paths**;
the rebase used `git apply --3way` with one resolved shader conflict, see the
rc1 section). The old `/tmp/godot48` worktree (old `port48` branch, deleted
2026-11-28; tree kept detached at `582d619026`, the 4.8.0-beta stack) is
retained as history and is not used by rc1 builds. The
patch stack is the source of truth: regenerate from `/tmp/godot48-rc1`, or
apply the repo's `patches/*.patch` files to a fresh checkout of `7c97c29779`
if `/tmp` is wiped. Ancestors of the beta worktree (historical): bundle-lock
bootstrap `582d619026`, patches/ layout `cdc0907bf6`, ring hardening
`9267990dcd`, source bootstrap `130ed7f48d`, MSAA mitigation `a495fc3e93`,
pack-key port `834c3d4fc2`.

Staged build (gitignored): `out/editor-staging/`
- `Fast_Godot_4.8.app` (**`4.8.rc.custom_build.7c97c2977`**, Fast Godot icon,
  ad-hoc signed; **2026-12-01 15:34 no-bake rebuild**, 111,404,736 B,
  sha256 `d001ec22…`; raw `bin/` 112,056,088 B sha256 `672f9488…`) and
  `Fast_Godot_4.8-macos.zip` (58,439,725 B, sha256 `2b3757d9…`)
- `godot.web.template_release.wasm32.nothreads.zip` (default build; written
  2026-12-01 15:34, **14,035,104 B**, zip sha256 `ff1485b9…`; its
  `godot.wasm` 50,157,854 B sha256 `85d5f6dd…`; Forward+ only, threads=no)
- `godot.web.template_release.wasm32.zip` (**opt-in threaded build**;
  written 15:36, 14,013,752 B, zip sha256 `203c723a…`; its `godot.wasm`
  49,667,062 B sha256 `91fdd58b…`)
- `Fast_Godot_4.8_BUILD.txt` — **refreshed 2026-12-01 15:40** for the no-bake
  cycle (65,530 B): header "state at 2026-12-01 15:40: HTML5 exports no longer
  bake shaders", editor/template/site hashes, the rebuild recipe and the
  verification summary
The launchable install `~/Applications/Fast_Godot_4.8.app` is **updated to the
same rebuilt binary** (sha256 `d001ec22…`).
Note: the app folder's mtime can read like an old timestamp — use
`Contents/MacOS/Godot` mtime/version.

## Export flow (HTML5 Fast)

Preset platform `HTML5 Fast`. **HTML5 exports never bake shaders** (the
`shader_baker/enabled` option was removed on 2026-12-01 — see the section at the
top of this file), so the export needs no matching editor renderer, no
`--rendering-method` argument and no windowed editor; every web build
translates/compiles its shaders at runtime on first load. The launched project
must still have the web renderer setting
(`rendering/renderer/rendering_method.web`) set to `"forward_plus"` — the
HTML5/WebGPU backend is Forward+ only since 2026-11-30. Example:
```
GRIT_JOBS=6 Fast_Godot_4.8.app/Contents/MacOS/Godot --path <project> \
  --rendering-method forward_plus --rendering-driver vulkan \
  --export-release "HTML5 Fast" "<site>/index.html"
```
Exports go straight to the Godot Web Server site folder:
`~/Library/Application Support/Godot/app_userdata/Godot Web Server/site/`.
Results: test_project cold export 5m22s, warm 12s (SCons object cache + host
tint-cli cache); TPS demo Mobile export 2m37s. The TPS **Forward+** export bakes
~1524 shader-stage variants and takes ~3-4 min warm (up to ~6 min cold);
it boots at 59-60 fps with 0 GPU validation errors. The SDFGI verification
export (volumetric fog off) completed 2026-11-27 17:17 — its log bakes the
`Sdfgi*ShaderRD` WebGPU caches — and its browser run at 17:19 reported 60 fps
with 0 GPU validation errors and 0 shader errors (throwaway harness under
`/tmp/node-test/`). The current site export is the **4.8-rc1 default nothreads
build**: exported 2026-11-28 12:36:00 (`/tmp/export_rc1_default_final3.log`) into the
Web Server site folder — wasm 51,648,673 B sha256 `f28e7f77…`, pck 987,358,944 B;
the exported wasm is `Godot Engine v4.8.rc.custom_build.7c97c2977` and contains
the pmndrs spatial path, **no** temporal upscaler, and the real
Embree/RaycastOcclusionCull path. The **threaded rc1** build is opt-in and was
exported separately 2026-11-28 12:25 (`/tmp/export_rc1_threaded.log`) into
`/tmp/site-rc1-final-threaded` (wasm 51,133,278 B) for the verification run; it is
not published to the default site. Earlier exports remain as history: the
beta threads-fix build (2026-11-28 09:55:13, wasm `a3772909…`), the
occlusion-only build (02:15:57, wasm `e50a901b…`), the reverted spatial-only
build (00:54:36, wasm `98ac9e82…`), the M2 temporal build (00:28:52, wasm
`3fab49b3…`), the spatial-mode build (2026-11-27 21:53:27, wasm `3b25ba0b…`)
and the 20:47 bool-setting A/B (`/tmp/site-pmndrs`, `/tmp/site-fsr1`).

### Browser verification recipe (Forward+)

1. Export the TPS project with `--rendering-method forward_plus` (project setting
   `rendering_method.web="forward_plus"`) into the site folder above.
2. Serve it on a **fresh port** (`python3 -m http.server <port> --bind 127.0.0.1`
   from the site dir — never reuse a port that may still have an old server).
3. Open `index.html` in a Chromium with WebGPU (Chrome for Testing or Chrome/
   Brave with `--enable-unsafe-webgpu` if needed) and capture the console.
4. Expect: `Godot Engine v4.8.rc.custom_build.7c97c2977` (rc1 base),
   `WebGPU 1.0 - Forward+ - Using Device #0`, the TPS menu, then the level after
   PLAY; `[PERF] fps≈60 draws/f≈5.5-5.6k RingOF=0` in gameplay; and **0**
   `GPUValidationError` / `SPIR-V to WGSL failed` lines.
5. Repeat with the demo's settings screen to exercise MSAA 4x, TAA and SDFGI
   (all three were verified 2026-11-27 with 0 errors; SDFGI was verified with
   volumetric fog off and the GI type set to SDFGI). Enabling a setting persists
   it in the browser's `user://` config, which is why a previously-saved MSAA or
   fog setting can change what a plain reload runs.
6. To exercise the **pmndrs spatial upscaler**, use the TPS **Settings** screen:
   **Resolution Scale Filter → "pmndrs Spatial" → Apply**, then PLAY. The
   resolution scale must be below Native (a spatial upscaler at scale 1.0 is
   internally switched to mode OFF, so nothing runs). Expect the one-time
   `[PMNDRS] spatial upscaler active (EASU+RCAS, raw WGSL)` line and
   `[PMNDRS] spatial upscaler running (EASU+RCAS) 640x360 -> 960x540, 120x68
   groups` at 960x540, plus the usual 0 validation errors. The default FSR1
   selection on the same build shows only the `active` line (no `running` line).
   Verified 2026-11-27 21:54 with `/tmp/node-test/tps_pmndrs_button.js`; logs
   `/tmp/pmndrs_button_console.log` and `/tmp/mode_fsr1_baseline_console.log`,
   screenshot of the screen `/tmp/pmndrs_button_settings.png`. The button is
   demo-side code (not in the patch stack) and only appears when the web
   rendering driver is `webgpu`. At project level the same mode is
   `rendering/scaling_3d/mode=6` (`pmndrs (Spatial - Fast)`). **The "pmndrs
   Temporal" button/mode is gone after the 2026-11-28 revert**; a stale saved
   `scale_filter` >= `SCALING_3D_MODE_MAX` is sanitized back to FSR 1 by the
   demo (`settings.gd`), and the unknown-value fallback selects FSR 1.

7. For a revert build, also confirm the **absence** of the temporal mode in the
   served wasm and UI: the demo settings screen has only "pmndrs Spatial" in
   Resolution Scale Filter, and the wasm contains the
   `[PMNDRS] spatial upscaler running` string but **no**
   `temporal upscaler running` / `pmndrs_temporal` strings (checked 2026-11-28
   00:54 build, wasm sha `98ac9e82…`).
8. For the **occlusion-enabled** build (2026-11-28 onwards), confirm the
   console no longer prints `WARNING: Occlusion culling is disabled at
   build-time.` (0 occurrences in the final 40 s TPS run,
   `/tmp/final_occl_console.log`), and that the wasm contains
   `RaycastOcclusionCull`/`raycast_occlusion` strings (the real Embree path).
   TPS has `rendering/occlusion_culling/use_occlusion_culling=true` and a baked
   `OccluderInstance3D`; note that no TPS cull *win* was measured (see the
   web-platform section).
9. To test the **threaded** build: set the TPS export preset
   `variant/thread_support=true` and export (the editor passes `threads` to
   `tools/grit_build.py`, scons builds `threads=yes`, and the template loses the
   `.nothreads` suffix). Serve the export with `Cross-Origin-Opener-Policy:
   same-origin` + `Cross-Origin-Embedder-Policy: require-corp` (a plain static
   server will not work) and check `crossOriginIsolated === true` in the page
   before loading — otherwise SharedArrayBuffer/workers are unavailable. Expect
   the same as the nothreads build (60 fps VSync, 0 GPU/shader/worker errors,
   no occlusion warning); the final verification used `/tmp/serve_coop_log.py`
   on 127.0.0.1:8225 (`/tmp/threaded_final_console.log`). Remember the Grit
   stale-staging gotcha below when switching a profile tree between threads
   modes.

Grit build performance/cancel fixes in the 4.8 stack:
- host `tint_convert_cli` cached under `$toolchain/tint-cli-cache`
  (~/.cache/fast-godot/tint-cli fallback), serialized by a lock, capped to 6
  jobs, -O1;
- SCons objects shared across profile trees via `cache_path`;
- cancel (Esc) kills the whole process group, so compilers stop too.

## PCK encryption — white-box keystream (2026-11-26)

HTML5 Fast exports support encrypted PCKs again, with the 4.7.2 white-box design
ported to 4.8:

- `core/core_builders.py` generates `script_encryption_key.gen.cpp` from the
  **per-export pack key** (`GRIT_PACK_KEY`): a Chow-style white-box AES-256 table
  network (`_wb_make_tables`/`_wb_emit_tables`, random invertible byte encodings
  between rounds). The pack key never exists as bytes at runtime - a dump yields
  tables, a breakpoint yields one CFB keystream block. An editor/plain build (no
  pack key) instead emits the split-share key form so its editor-side code paths
  keep working.
- `FileAccessEncrypted::open_and_parse_keystream()` decodes the stock CFB stream
  through the provider (CFB decryption only needs AES **block encryption**),
  keeping the stock MD5 check. The stock editor-side writer is unchanged, so
  nothing in the export format moved.
- `file_access_pack.cpp` uses the keystream provider on both load paths when the
  build has no recoverable key; otherwise it falls back to the plain key.
- `core/grit_script_key.cpp` (the 4.8 shim with an all-zero key) is gone; the
  generated file supplies `script_encryption_key_{get,keystream_available,encrypt_block}`.
- Per-export wiring was already in the export plugin: with preset
  `encrypt_pck`/`encrypt_directory`, the plugin generates a fresh pack key,
  writes `script_pack_key.txt`, sets `GODOT_SCRIPT_ENCRYPTION_KEY`, and passes
  `GRIT_PACK_KEY`/`GRIT_WB_SEED` to the helper so the template is rebuilt for
  exactly that pack key (only the generated file's rebuild is triggered).

Verified: an encrypted `test_project` export contains no plaintext resource
paths, boots in Chrome/WebGPU with **0 errors and no key present**; an
unencrypted export is byte-identical to before the port (25,917,148-byte PCK)
and still boots.

Template-build caveat: encrypted builds of the **editor** (no pack key in the
environment) still compile, using the split-share key form; only Grit template
builds for an encrypted export get the table network.

## MSAA flicker — root cause and fix (2026-11-26)

Symptom: TPS demo flickered with MSAA 2x/4x in gameplay only (geometry
disappearing/reappearing, later confirmed as whole frames presenting black
except the 2D HUD); menu and MSAA-off were stable.

How it was found: a debug autoload orbiting a camera around the level Core in a
scratch copy produced a deterministic reproduction (2-10 black frames per 48 at
MSAA 4x, none with MSAA off), and per-frame driver counters showed the frames
were fully recorded - passes, draws and resolve attachments all present, **zero
GPU validation errors**.

Root cause: `PUSH_CONSTANT_RING_SIZE` was 512 KB = 2048 slots. A Core-facing TPS
frame issues ~2.2k draws, so the ring overflowed mid-frame. The overflow flush
ends the active render pass (which resolves its MSAA colour), submits, and
restarts the pass with `LoadOp_Load`; with MSAA that corrupts the resolved
target, so the frame presents without its 3D content. Without MSAA there is no
resolve target, which is why the bug never appeared there. Facing the Core is
the worst case because it has the most draws.

Mitigation (first step, 2026-11-26): the ring grew to 8 MB (32768 slots, ~15x
headroom). Verified with the orbit capture: before, 2-10 black frames per 48;
after, none and `RingOF=0`. User-verified in a real browser on TPS with MSAA 4x.

**Structural hardening (2026-11-26): the flush never runs from inside a pass.**
`_ring_pass_boundary()` runs before every render/compute pass: it measures the
pass that just ended, keeps `2x` the largest pass usage free (1 MB floor), and
when the next pass would not fit it freezes the shadow data, finishes the
encoder, submits **between passes** (no pass active) and resets the ring. A pass
therefore always starts with room for a pass like recent ones, so an
MSAA-resolving pass is never ended early. Residual: a *single* pass needing more
than the whole ring (>32768 slots — vs ~2.2k draws for a whole TPS frame) still
hits the old fallback, which now warns "overflowed inside a single pass" and
counts as `RingOF`.

Verification: the wasm template rebuilt clean and contains the new warning plus
the `passFlush=` DBGFRAME field; TPS was exported and the owner's browser check
passed (2026-11-26, re-verified through the 2026-11-27 Forward+ runs, where
`RingOF=0` in gameplay). For counters
enable `rendering/webgpu/debug_frames`: `passFlush` may be >0 on a heavy frame,
`ringOF` must stay 0. Verified separately that the moved `4.8-beta5` tag archives
(`529407b9fc` at the SDFGI/FSR tip, and `91a0a3e8e4` for the pmndrs stack) contain
the hardened driver patch (`_ring_pass_boundary` in `0004`) and the pmndrs/SDFGI
patches in `0004`/`0005`, so fresh toolchain installs of that era got the same
driver (all tags were later deleted 2026-11-28; `4.8-rc1` is the current
branch).

2026-11-27: Forward+ with MSAA 4x was also browser-verified end-to-end (full
level, 0 validation errors, ~60 fps) after the non-filtering-sampler fix described
in the Forward+ section — MSAA is no longer a Mobile-only verified path.

Diagnostics kept in the driver: `rendering/webgpu/debug_frames` prints per-frame
pass/draw/resolve/ring counters (including `passFlush`) to the browser console;
`rendering/webgpu/disable_batching` disables the batch/firstInstance traits and
was used to rule the batching path out.

## FSR 1 / FSR 2 on WebGPU (2026-11-27)

Both 3D upscalers now run on the WebGPU device. Verified with TPS in Chrome for
Testing/Dawn at 960x540, `resolution_scale` 1/1.5 (Quality), VoxelGI and
Forward+: `[PERF] fps≈60`, zero `GPUValidationError`, zero shader/SPIR-V errors,
and the selected upscaler actually active (`window.scaling_3d_mode` = FSR / FSR2).

FSR 2:

- B10G11R11 has no WebGPU storage texel format. The driver now promotes
  storage-usage B10G11R11 textures to RGBA16F and rewrites the WGSL storage
  declaration (`rg11b10ufloat`/`r11f_g11f_b10f` → `rgba16float`); FSR2's
  previous-colour history is the only user.
- FSR2's fp16 variants stay disabled when `SUPPORTS_HALF_FLOAT` is false, and the
  remaining WebGPU-hostile paths are compiled out: the image atomics in
  reconstruct-previous-depth (`imageAtomicMin/Max`) become a load/store, and the
  SPD luminance pyramid uses `SPD_NO_WAVE_OPERATIONS` + `SPD_NO_IMAGE_ATOMICS`
  (deterministic last-workgroup election, no subgroup quad swaps) when the
  device has no image atomics/subgroups.
- The app-controlled upscaled output is declared `rgba16f` in the FSR2 shaders,
  matching the Forward+ target; a format-less storage image is invalid WGSL.
- The effect is no longer skipped: `FSR2Effect::is_supported()` now probes true
  on WebGPU, and the viewport FSR2→FSR1 fallback no longer triggers. The
  fallback remains for devices that really lack B10G11R11 storage support.

FSR 1:

- FSR 1's RCAS pass writes its destination as a storage image, but WebGPU render
  targets (swap-chain textures) are not storage-capable. The renderer now
  upscales into a storage-capable RGBA16F intermediate and blits that to the
  render target; the old path remains for devices whose render target supports
  storage.

Performance: FSR 2 and FSR 1 both hold 60 fps (VSync) in the TPS run. FSR2's
WebGPU shaders are compiled at runtime (the offline bake uses the host's feature
set, so the WebGPU-gated defines do not match the baked cache) and are then
cached for the session; this affects startup, not the frame rate.

The first-class **`pmndrs Spatial`** scaling mode (mode 6) runs the **pmndrs
spatial upscaler** (milestone 1) in the same spatial-upscale slot; mode 1 is
real AMD FSR 1 again — see the pmndrs milestone-1 section below.

**2026-11-28 note:** during the temporal milestone-2 work FSR 2 was reported as
disabled / falling back to FSR 1 on the WebGPU build (its B10G11R11 storage
requirement), so it was not usable as a temporal A/B reference. The FSR 2 text
above is the dated 2026-11-27 record; re-check FSR 2 status if a future retry
wants it as a reference.

## pmndrs/upscaler spatial upscaler on WebGPU (milestone 1, 2026-11-27)

Milestone 1 is **implemented and browser-verified**: the pmndrs spatial path
(EASU → RCAS) runs as hand-written WGSL compute on the WebGPU device through a
new raw-WGSL RenderingDevice path (no SPIR-V, no Tint), selected by the
first-class `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` scaling mode (6) in the
spatial-upscaler slot. The design/spec docs are
`WGSL_COMPUTE_PATH.md` (driver/RD API as built) and
`PMNDRS_UPSCALER_SPATIAL.md` (vendored WGSL provenance, constants layout,
per-pass bindings, integration plan).

### What landed

- **Raw-WGSL compute path** (layer `0004` for `drivers/webgpu/`, layer `0005`
  for `servers/rendering/`; details in `WGSL_COMPUTE_PATH.md` §11):
  `RenderingDevice` gained a public `shader_create_from_wgsl()` with
  `WGSLUniform`/`WGSLShaderData` reflection structs, a private
  `_shader_register()` shared with the bytecode path, and the WebGPU driver
  implements the new non-pure virtual
  `shader_create_from_wgsl()` (all other drivers' default returns an invalid
  `ShaderID` + error). The new RD feature flag is
  `SUPPORTS_RAW_WGSL_COMPUTE` (true only on WebGPU). The WebGPU shader container
  factory `set_code_from_wgsl_compute()` fills reflection + per-stage WGSL and
  mechanically rewrites the authored `@binding(N)` to `@binding(2*N)` (driver
  convention: the SPIR-V preprocessing doubles bindings), checking every
  reflected binding has a matching declaration. The driver's `_shader_build()`
  accepts a stage with WGSL and empty SPIR-V (raw marker) and skips the
  Tint-output WGSL rewrites for it.
- **The effect**: `RendererRD::PmndrsSpatial` in the new
  `servers/rendering/renderer_rd/effects/pmndrs_upscaler.{h,cpp}`, with the
  WGSL embedded as C++ raw strings in `pmndrs_upscaler_wgsl.h` (vendored
  verbatim from pmndrs/upscaler **v0.6.0, commit
  `f6e52098edffb66e16298a30c53b4da37b4b7d7f`**, MIT + AMD FidelityFX notice
  included; no runtime shader files). One 96-byte `FsrConstants` payload per
  `process()` in a 256-byte UBO, 64-slot ring; EASU writes a render-res →
  display-res RGBA16F storage intermediate under render-buffer scope
  `PMNDRS/easu_output` (SAMPLING|STORAGE); RCAS writes the FSR1 slot's
  destination (WebGPU's existing storage-capable RGBA16F intermediate + blit);
  dispatch `ceil(display/8)` with 8×8×1 workgroups and a barrier between the
  two passes. Two one-time console lines: `[PMNDRS] spatial upscaler active
  (EASU+RCAS, raw WGSL)` when the effect is available, and `[PMNDRS] spatial
  upscaler running (EASU+RCAS) WxH -> WxH, NxM groups` the first time it
  actually upscales.
- **First-class scaling mode + selection** (layer `0005`):
  `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` = 6 and
  `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_SPATIAL` = 6, appended after
  `SCALING_3D_MODE_NEAREST` so all pre-existing integer values are unchanged
  (`*_MAX` is now 7); the `RenderingServer` enum is bound, the `Viewport`
  property hint shows `pmndrs (Spatial - Fast):6`, and both enums are documented
  in `doc/classes/{Viewport,RenderingServer}.xml`. The old
  `rendering/scaling_3d/pmndrs_spatial` bool setting was **removed** — no dual
  control: mode 1 is real AMD FSR1 again, mode 6 is pmndrs.
  `renderer_scene_render_rd.cpp` selects PmndrsSpatial for mode 6 when the
  effect reports available, otherwise warns once and renders the slot through
  FSR1; `renderer_viewport.cpp` enforces the Forward+-only guard in the
  `Viewport` setter ("pmndrs spatial 3D scaling is only available when using
  the Forward+ renderer"), and the existing spatial fallbacks apply in the
  render-buffer config: render scale 1.0 → internally mode OFF (nothing runs),
  scale > 1.0 → bilinear, `gl_compatibility` → bilinear (generic
  compatibility fallback), upscaler unavailable → bilinear. The effect object
  is only created when the device has storage textures and
  `SUPPORTS_RAW_WGSL_COMPUTE`, so non-WebGPU RD drivers never instantiate it.
  Sharpness reuses `rendering/scaling_3d/fsr_sharpness` with pmndrs'
  `s = 1 - x/2` mapping; the destination must be a storage-capable RGBA16F
  texture (otherwise the effect warns once and skips the frame).
- **TPS settings-screen button** (external test project, not in this repo): the
  Settings screen's "Resolution Scale Filter" row gained a **"pmndrs Spatial"**
  button between "AMD FSR 1.0" and "AMD FSR 2.2" (the MetalFX buttons are hidden
  on non-Metal platforms). It is hidden unless
  `RenderingServer.get_current_rendering_driver_name() == "webgpu"`, restores
  from the saved `user://` settings, and **Apply** switches
  `window.scaling_3d_mode` live (no restart). Screenshot:
  `/tmp/pmndrs_button_settings.png`; harness
  `/tmp/node-test/tps_pmndrs_button.js`.
- **Patch bookkeeping**: the committed milestone-1 stack (`d8b3d583ae`) was
  `0004` +247/−21 and `0005` +1288/−32 patch-file lines (three new
  `effects/pmndrs_upscaler*` files plus `renderer_scene_render_rd.h` in the
  `0005` layer list). The first-class-mode commit (`91a0a3e8e4`) adds `0005`
  +174/−41 and **six existing paths** to the `0005` layer list (150 → 156):
  `scene/main/viewport.{h,cpp}`, `servers/rendering/rendering_server_enums.h`,
  `servers/rendering/storage/render_scene_buffers.cpp`,
  `doc/classes/{Viewport,RenderingServer}.xml`. `tools/make-patches.sh` marks
  untracked layer-listed files intent-to-add (`git add -N -f`) so new files
  (including `*.gen.*`-ignored names) land in the patches.

### Verification (2026-11-27)

**First-class scaling mode (latest build, 21:43-21:56):**

- **Builds/exports**: web template rebuilt 21:43
  (`/tmp/mode_impl_web_build.log` → `scons: done building targets.`,
  1m58.8s) and native editor 21:47 (`/tmp/mode_impl_macos_build.log` → done,
  3m11s) from the synced toolchain engine source; TPS export at 21:53
  (`/tmp/export_mode.log`, 227 s) → `/tmp/site-mode` and the Web Server site
  folder (21:53:27). Site/template `index.wasm`: 50,470,376 B, sha256
  `3b25ba0b…`; pck 987,358,704 B. Staged editor sha256 `be477327…`; template
  zip sha256 `076dad47…`.
- **Live TPS button run**: `/tmp/node-test/tps_pmndrs_button.js` (Chrome for
  Testing 158.0.8127.88/Dawn, headless, 960×540, TPS Forward+, render scale
  0.667, volumetric fog off) — SETTINGS → Resolution Scale Filter →
  "pmndrs Spatial" → Apply → PLAY:
  `[PMNDRS] spatial upscaler running (EASU+RCAS) 640x360 -> 960x540, 120x68
  groups`; `[PERF] fps=59-60 draws/f≈5.7-5.8k RingOF=0`; **0**
  `GPUValidationError`, **0** shader/SPIR-V errors, 0 FSR-fallback lines.
  Log `/tmp/pmndrs_button_console.log`; screenshots
  `/tmp/pmndrs_button_settings.png` (button visible) and
  `/tmp/pmndrs_button_game1.png`.
- **Default FSR1 on the same build** (fresh profile): only the
  `[PMNDRS] spatial upscaler active` availability line, **no** `running` line,
  0 errors, 59-60 fps — `/tmp/mode_fsr1_baseline_console.log`.

**Underlying effect A/B (first verification, 20:48-20:49, before the scaling
mode; kept as history):** `/tmp/node-test/pmndrs_spatial_test.js` with the old
bool setting on/off produced the same `[PMNDRS] … running 640x360 -> 960x540,
120x68 groups` line, 59-60 fps and 0 errors, with near-identical gameplay
screenshots (pmndrs slightly different sharpening than AMD FSR1); logs
`/tmp/pmndrs2_console.log` and `/tmp/fsr1b_console.log`, screenshots
`/tmp/pmndrs2_game1.png` and `/tmp/fsr1b_game1.png`.

**Round-trip**: the regenerated stack (milestone-1 + first-class scaling-mode
commits) applies to a pristine `67421f36e5` checkout
(`/tmp/applytest`) and re-diffs byte-identically per layer — all 8 layers,
`0005` = 5,936,829 B, `0005` layer list 156 paths (see the Environment
snapshot).

### Remaining limits / next steps

- **Spatial only**: no temporal history, jitter, depth/velocity, exposure or
  shading-change. The temporal path (milestone 2) was implemented and then
  reverted after severe ghosting — see the milestone-2 history section; a retry
  is milestone 2b.
- **Post-tonemap placement**: the effect lives in the spatial-upscaler slot
  (display-referred RGBA16F, sRGB-encoded SDR) while upstream documents the
  spatial path for pre-tonemap linear HDR; tone-mapping A/B is still to be done.
- **Forward+ only**, and it needs a render scale below 1.0: at scale 1.0 the
  viewport logic internally switches spatial modes OFF, so no upscale runs;
  scale > 1.0 falls back to bilinear, `gl_compatibility` has the generic
  bilinear fallback, setting mode 6 on another rendering method is rejected by
  the `Viewport` setter with a warning (previous mode kept), and on non-WebGPU
  RD drivers the renderer uses FSR1 in the same slot with one warning.
- Sharpness reuses `fsr_sharpness` with `s = 1 - x/2`; upstream's
  `sharpness == 0` blit fallback is not implemented (RCAS always runs).
- Alpha is filtered by EASU and passed through by RCAS (matches upstream);
  multiview/multi-viewport use is untested (the constants ring covers it, but
  no test yet). The "pmndrs Spatial" button itself is TPS-demo code (external
  test project), not part of the patch stack.
- **Perf A/B against FSR1 on the fixed-camera harness has not been run yet**
  (milestone 3); fps figures above are VSync-capped gameplay numbers.
- FSR1 remains the fallback everywhere the effect is unavailable; the AMD FSR2
  path is untouched.

## pmndrs/upscaler milestone 2 (temporal) — attempted then REVERTED (2026-11-28)

**Not shipped. The temporal path was implemented, then fully removed the same
day after the owner tested it and reported severe ghosting** ("the ghosting is
terrible"). It was reverted in full, not tuned.

**What was built (now removed).** Between 2026-11-28 ~00:00 and ~00:35 the
temporal upscaler was implemented as Viewport scaling mode 7
(`Viewport.SCALING_3D_MODE_PMNDRS_TEMPORAL`), running pre-tonemap in the FSR2
slot inside `RenderForwardClustered`: `RendererRD::PmndrsTemporal`
(`effects/pmndrs_temporal.{h,cpp}` + `pmndrs_temporal_wgsl.h`, 5 WGSL modules
from pmndrs/upscaler v0.6.0), a per-render-buffers context (history/locks/
exposure ping-pong, dilated depth/motion/masks, atomic depth-scatter buffers),
the raw-WGSL driver extensions it needed (sampled-texture sample-type
auto-layout and depth-only aspect views), and a second TPS settings-screen
button "pmndrs Temporal". It was exported and browser-verified in automation
(mode 7 log, ~60 fps, 0 validation errors, automated still/motion captures) and
committed as `cb0aa639c7` / tag `4.8-beta5` on 2026-11-28 ~01:00.

**Why it was reverted.** In the owner's real browser test the temporal output
ghosted badly. The first working slice shipped without the parts a temporal
upscaler needs to avoid ghosting, and there was no reference implementation to
compare against:

- no **reactive mask** → transparent/particle ghosting;
- no **shading-change detector** → animated-lighting ghosting;
- **sky/background ghosting under camera rotation** (zero motion vectors there);
- no **camera-cut reset signal** (history resets only on render-buffer
  reconfigure/resize/mode switch);
- verification was automated captures only — **no human Subjective review**
  before it was called done;
- FSR 2 is not usable as a WebGPU temporal reference, so there was no
  ground-truth A/B target.

**What the revert did (verified 2026-11-28 ~01:00-01:25).** Deleted
`effects/pmndrs_temporal.{h,cpp}` and `pmndrs_temporal_wgsl.h`; removed mode 7
and `VIEWPORT_SCALING_3D_MODE_PMNDRS_TEMPORAL` from the RSE/Viewport enums,
Viewport/`RenderingServer` bindings and property hints, `renderer_viewport.cpp`,
`render_forward_clustered.{h,cpp}`, `renderer_scene_render_rd.cpp`,
`render_scene_buffers.cpp` and `doc/classes/{Viewport,RenderingServer}.xml`;
reverted the M2 raw-WGSL driver extensions (`wgsl_tex_sampled_with_sampler`
sample-type auto-layout, `_depth_only_view` depth-only views and the
`WGTexture::depth_view` field) in `drivers/webgpu/*`. Result: grep for
`PmndrsTemporal`/`PMNDRS_TEMPORAL`/`pmndrs_temporal` over `servers/ scene/
drivers/ platform/ modules/` → **0 hits**; mode 7 absent; `SCALING_3D_MODE_MAX`
= **7**; patch stack spatial-only (`0004` 891,250 B, `0005` 5,940,065 B, layer
list 159 paths, 0 temporal symbols in the patches; all 55/55 changed worktree
paths covered at that point — 57/57 after the later web-platform changes;
round-trip all 8 patches byte-identical). The kept SDFGI
layer-completeness files came from the same regeneration and stay (see the
environment snapshot). The TPS demo was re-exported spatial-only (temporal
button and all `menu.gd`/`settings.gd` temporal references removed; a stale
saved `scale_filter >= SCALING_3D_MODE_MAX` is now sanitized back to FSR 1) and
the editor/template/site rebuilt from the reverted tree.

**Archived research (kept).** The two temporal design docs are retained because
they contain the full contract for any future retry, clearly marked
**IMPLEMENTED THEN REVERTED — NOT SHIPPED**:
`PMNDRS_TEMPORAL_PORT.md` (pass graph, vendored WGSL, constants, bindings,
historical as-built notes) and `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md`
(mode-7 engine seam, jitter/velocity/depth contracts, historical as-built notes).
`WGSL_COMPUTE_PATH.md` §11 (the raw-WGSL RD API) is still current; its §12 was
added for the M2 driver extensions and therefore now records reverted work —
treat it as historical until it is cleaned up (that file is outside this
handoff's edit scope).

**Milestone 2b (future retry) must cover, at minimum:** reactive mask;
shading-change pass; camera-cut reset; deterministic jitter/velocity sign-scale
validation; a ground-truth A/B harness (a captured temporal reference sequence,
since FSR 2 is not available on WebGPU); human Subjective ghosting review before
shipping; and the deferred passes/limitations recorded in the archived docs
(every-texel exposure, moments, debug view, linear-depth mode, split-frame,
blit fallback at `sharpness <= 0`). Multi-view/XR remains unsupported.

## pmndrs/upscaler milestone 2b (temporal) — implemented 2026-12-01, owner-verified (no ghosting)

**Status: implemented, integrated into the stack, and the owner's subjective browser
review PASSED on 2026-12-01 ("no ghosting on mode 7 (pmndrs Temporal)"). The temporal mode
stays opt-in (mode 7 — no shipped preset selects it by default), and the F4
textured-sky rotation limitation below is still recorded as a known remaining item.**

**How the reverted milestone-2 code came back (2026-12-01).** The revert commit
`d5638f1b614` ("revert the pmndrs temporal upscaler (milestone 2) — spatial-only
stack") sits directly above the milestone-2 commit `cb0aa639c71`, and both commits'
`patches/` bundles are diffs against the **same** beta base `67421f36e5`. So their
difference is exactly the milestone-2 delta: split each bundle into per-file sections,
reconstruct the milestone-2 and pre-revert spatial states of the 14 modified paths from
the pristine beta-base files (`git cat-file blob 67421f36e5:<path>`; the whole-file
`drivers/webgpu/*` additions are extracted directly), diff spatial → milestone-2 to get
a ~700-line temporal delta, then apply that delta to the 4.8-rc1 stack worktree. Every
hunk applied (largest offset 78 lines in `render_forward_clustered.cpp`, from later
commits) — no rewrite from scratch. This restored
`servers/rendering/renderer_rd/effects/pmndrs_temporal.{cpp,h}` (1,146/103 lines),
`pmndrs_temporal_wgsl.h` (5 vendored WGSL modules), the raw-WGSL driver extensions
(sampled-texture sample-type inference for `textureLoad`-only `f32` bindings; depth-only
views for combined depth-stencil formats) and the full mode-7 engine seam.

**What 2b adds on top of the recovered milestone-2 code** — the four items the retry
was required to have (see the milestone-2 history section):

1. **Reactive mask.** Upstream `generate_reactive.wgsl` needs an *opaque-only* colour
   target that Godot's forward renderer does not produce; Godot's own FSR2 slot derives
   its reactive input from the alpha channel of the pre-tonemap colour
   (`get_internal_texture_reactive()` is an alpha-only view of `RB_TEX_COLOR`). WebGPU
   has no texture component swizzles, so a dedicated WGSL pass extracts the same channel
   and binds it to accumulate's `reactiveMask` (`FLAG_REACTIVE`), max-merged with an
   app-supplied mask. **A real bug was found and fixed here by debug view 8:** the first
   iteration fed `1 - alpha`, which saturated reactivity to 0.9 on every opaque pixel and
   silently disabled accumulation; the correct value is `clamp(scene_color.a, 0, 1)`
   (opaque → trust history). Debug view 8 is now black on opaque frames.
2. **Shading-change detector.** `shading_change.wgsl` re-vendored byte-identically from
   pmndrs/upscaler v0.6.0 (`f6e52098edffb66e16298a30c53b4da37b4b7d7f`), sha256
   `33710add…fd477` (17,969 B) matching the archived vendor fingerprint: half-resolution
   dispatch (one thread per 2×2 render block), host-domain luma history ping-pong,
   `r32float` response texture, `rgba32uint` per-block mean memory, multi-scale
   block-mean comparison with jitter-delta compensation, and
   `FLAG_SHADING_CHANGE`/`FLAG_SHADING_PRIME` (first frame seeds priors, publishes a
   neutral response). Wired between exposure and accumulate.
3. **Camera-cut reset.** The seam compares the current and previous camera
   transform/projection every frame; translation beyond
   `rendering/pmndrs_temporal/camera_cut_translation` (default 20 units), rotation beyond
   `.../camera_cut_rotation_degrees` (default 60), an FOV delta beyond 20° or an
   ortho/perspective switch sets `reset_accumulation` (`FLAG_RESET`) and logs
   `[PMNDRS] camera cut detected (rotation …, translation …, fov delta …) - resetting
   temporal history`. The first frame after context creation is excluded (the engine's
   `prev_*` camera data is not meaningful yet) and the FOV test is bounded to a
   physically plausible per-frame change. Verified: a test teleport fired
   `rotation 40.0 deg, translation 20.10` and post-cut frames matched ground truth.
4. **Deterministic jitter/velocity validation.** `debug.wgsl` re-vendored (sha256
   `4c99e9ad…`) exposing guide views via `rendering/pmndrs_temporal/debug_view` (0-8:
   motion vectors, disocclusion, depth, accumulation age, locks, exposure/luma, shading
   change, reactive), plus runtime per-item toggles
   (`detect_shading_changes`, `reactive_from_alpha`, `debug_view`) so one export can A/B
   each 2b item, and a frame-indexed deterministic freeze-frame test harness
   (`/tmp/temporal-test`) with static/pan/rotate/orbit/teleport/fast-pan camera paths.
   Guides validated: depth has 57 unique values, motion is non-uniform during a pan and
   exactly 0 on a static camera.

**Evidence (2026-12-01).** TPS Forward+ WebGPU export: `[PMNDRS] temporal upscaler
running (reconstruct/clip/reactive/exposure/shading-change/accumulate/RCAS) 640x360 ->
1280x720, frame 0 (reset)`; **0 GPU validation errors, 0 SPIR-V→WGSL failures, 0 JS
exceptions**; VSync 60.0 fps (mean 16.66 ms) vs mode 6 spatial 59.9 fps (16.70 ms) on
the same scene — no fps regression. Same-frame A/B on the deterministic synthetic scene
(mode 7 @0.5 vs native-resolution mode 0 ground truth, mode 0 bilinear and mode 6):
temporal-vs-GT mean 0.72/255, p99 7-8, 0.6 % of px >16, diffs edge-local only; **no
trails on static / slow-pan / fast-pan captures and no static-camera swimming**; camera
cut reset verified; per-item toggles measurably change the output. Captures, contact
sheets, diff maps and metrics: `/tmp/fg-temporal-evidence/` (`report/` — e.g.
`AB_static.png`, `AB_pan.png`, `AB_fastpan.png`, `AB_camera_cut.png`, `AB_toggles.png`,
`debug_views.png`, `metrics_2b.json`; `runs*/`, `tps/`).

**Ghosting verdict — owner-verified.** The owner reviewed the mode-7 build in a real
browser on 2026-12-01 and confirmed **no ghosting** ("i can confirm no ghosting on mode 7
(pmndrs Temporal)"), matching the automated same-frame A/Bs on the corrected-reactive
build. History: the first 2b iteration had the real reactive bug above (found by debug
view 8), and TPS particle/explosion content was not exercised — the synthetic harness's semi-transparent quad is the reactive test, and
(d) **moving-content quality remains behind the spatial path independently of the
jitter fix:** on an animated scene with a static camera (mode 7 vs native-res ground
truth, scale 0.5) mode 7 measures 0.8147/255 mean with 1.026 % of px >16 vs spatial6
0.5238 / 0.667 % and bilinear 0.2891; the jitter fix changed this by only 1.3 %
(0.8256 -> 0.8147), so the moving-cube ghost trail is a velocity/disocclusion quality
issue for the owner review, not a jitter-sign artefact (see
`/tmp/fg-temporal-review/analysis/ghost_anim_x3.png`).

**Known limitation — sky/background ghosting under camera rotation (F4, confirmed,
NOT addressed by 2b).** The archived contract's documented milestone-2 failure mode is
still present: the sky writes no motion vectors, the seam clears velocity to (0,0), and
the pmndrs accumulate pass has no reprojection-matrix/depth fallback (contract §7.6), so
continuous camera rotation smears the sky/background. Measured on a textured panorama
sky with a slow yaw (frozen frame, mode 7 vs ground truth, post-fix build): **mean abs
2.7251/255, 8.105 % of px >16, sky region 10.81** vs spatial6 0.6821 / 1.77 % (sky 2.15)
and bilinear 0.4164 / 1.90 % (sky 1.22) — ~4x worse, concentrated in the sky, with a
visible horizontal smear (`/tmp/fg-temporal-review/analysis/f4_sky_gt_tp_sp.png`). The camera-cut
reset does not fire for continuous (below-threshold) rotation. This is why mode 7 must
not be advertised as universally better: for scenes with a visible textured sky and
frequent camera rotation it needs a sky reprojection/motion-vector path or a
rotation-driven history damping before it ships. TPS's own level is not a good test of
this (its camera rotation needs pointer lock, so the mechanism test above was used).

**Build-breaking defect fixed during integration.** The delivered temporal tree did not
compile through the shared toolchain: `render_forward_clustered.cpp` used `Math_PI`
(undeclared in that TU) for the camera-cut FOV bound; the correct constant is
`Math::PI`. Fixed in the integrated tree (`scons platform=web … threads=yes` rc=0,
template built). The earlier "shared toolchain at 94 %" failure was this code defect,
not toolchain state.

**Bookkeeping.** Merged stack tree: **1,812 changed paths**, all covered by the
**1,817**-path layer union; `patches/layers/0005-engine-renderer-patches.files` gained
the three `pmndrs_temporal*` paths (**169** paths now). Regenerated: `0004` **942,722 B**
(was 936,748), `0005` **6,140,461 B** (was 5,948,448), all other patches byte-identical;
the bundle re-applies to a pristine `7c97c29779` checkout and re-diffs **byte-identically**
for all 8 layers. Mode 7 is appended (`SCALING_3D_MODE_PMNDRS_TEMPORAL` = 7,
`*_MAX` = 8) so existing project values are unchanged; mode 6 and the FSR1 fallback are
untouched.

**Perf — measured on the owner's 165 Hz display (6.06 ms budget).** Headless Chrome 158
pins rAF to 60 fps in this build **even with** `--disable-gpu-vsync
--disable-frame-rate-limit` (measured 60.3-60.8 fps), so headless cannot measure
headroom; all numbers below are headful runs at the real display cadence (TPS Forward+
review build, render scale 0.375, bench harness, two repetitions each, quiet machine):

- **1600x1000 window (display 1920x1200):** spatial mode 6 **164.2-164.9 fps, mean
  6.06-6.09 ms**; temporal mode 7 **165.0 fps, mean 6.06 ms, p95 6.7 ms, max 9.0 ms**
  in a clean run (an earlier run of the same build hit a one-time **332 ms** first-use
  temporal shader/pipeline compile and averaged 158.4 fps / 6.32 ms); bilinear
  **165.0-165.2 fps / 6.06 ms**. At this size **both fit the 165 Hz budget**, so the
  temporal cost is hidden by the cap — it is *not* visibly slower here.
- **2560x1440 window (display 3072x1728) — a regime where neither is capped:** spatial
  **155.1-163.4 fps, mean 6.12-6.45 ms**; temporal **117.2-117.6 fps, mean
  8.50-8.53 ms** (p95 9.6 ms). So the temporal path costs **≈+2.0-2.4 ms/frame** at
  this display size and **misses the 165 Hz budget** that spatial holds.

The equal-scale delta is the motion-vector pass (mode 7 only) plus three extra compute
passes — reconstruct/depth-clip chain and reactive at render res, shading-change at
half render res — and the guide set, with accumulate + RCAS running at **display**
resolution, so the cost grows with the display size, not only with the render scale.
Conclusion: temporal is a **quality mode whose per-frame cost is display-size
dependent** — free against the 165 Hz cap at ~1080p-class output, ~+2.2 ms/frame (below
165 Hz) at 1440p-class output; it additionally pays a one-time first-use compile hitch
(170-330 ms) on the first temporal frame. (The synthetic-harness runs in
`/tmp/fg-temporal-evidence/perf/` and an earlier contaminated measurement taken while
other builds were running must be ignored.)

**Output-size cost guard (2026-12-01, after an owner test at fullscreen 5K).** Because
the accumulate and RCAS passes run at **display** resolution, the temporal path's cost
is dominated by the output size, and at 5K fullscreen it is far worse than the
windowed numbers above. Measured on this machine's 5120x2880 panel, true fullscreen
(kiosk, render scale 0.375 -> 1920x972 internal, 5120x2592 output, TPS): **spatial mode
6: 76.5 fps / 13.06 ms; temporal mode 7: 45.5 fps / 21.97 ms (p95 22.58, 3 frames
>40 ms)** — 1.7x the frame time, about 60 % of the spatial upscaler's fps. That matches
the owner's report of "performance is half of the spatial upscaler" plus bad ghosting at
that configuration. Two guard rails were added to the shipped stack:

- **Automatic fallback above an output-size threshold.**
  `rendering/pmndrs_temporal/max_upscale_pixels` (default **9,000,000 px**, i.e. up to
  ~4K UHD; 5K's 13.3 M px is gated). Above it the viewport layer selects the spatial
  upscaler (mode 6) instead and prints a one-time warning naming the setting; set the
  setting to **0** to force mode 7 at any size. Re-measured after the guard at the same
  5K fullscreen configuration: **74.9 fps / 13.36 ms** (i.e. spatial performance, no
  temporal ghosting).
- **Upscale-ratio quality warning.** When the temporal path does run at more than ~2x
  per axis (render scale below ~0.49) it prints a one-time warning that thin,
  transparent and sky content may ghost and recommends a render scale of 0.5 or higher
  (<=2x, FSR "performance"-class ratios). This is the supported quality range; at 2.67x
  (0.375) the reconstruction/history error and the ghosting grow noticeably.

**Owner-review build (2026-12-01).** The TPS demo's Settings screen ships both
**"pmndrs Spatial"** and **"pmndrs Temporal"** buttons (mode 6/7, live Apply; FSR 1/2 stay
selectable for A/B). Per the owner's request the mode-7 build is the **only build served**:
it is what **https://godotexamples.com/** publishes, and the former `/temporal/` sub-copy
and the non-temporal export were removed. Current build (re-exported 2026-12-01 22:32 with the WebGPU GI fallback, unbaked,
including the output-size guard below): `index.wasm` **50,969,266 B** sha256
**`05badd2a…`**, `index.pck` **596,858,928 B** sha256
**`9fb69d07…`**. Its mode-7 console line is
`[PMNDRS] temporal upscaler running
(reconstruct/clip/reactive/exposure/shading-change/accumulate/RCAS) 600x375 -> 1600x1000,
frame 0 (reset)`, with 0 GPU validation / shader / JS errors in a headful Chrome 158 run.
The demo-side diff that adds the button is `docs/tps_pmndrs_temporal_review_button.patch`
(review tooling only — **not** part of the patch stack; the shipped demo has no mode-7
UI).

**Independent review fixes (2026-12-01, after the automated evidence).** An independent
static review of the delta against the archived contract (record:
`/tmp/fg-temporal-review/REVIEW.md`) found two seam bugs and hygiene issues, fixed in
the integrated tree: (a) the shading-change detector's prime flag was cleared every
frame even while the detector was disabled, so a runtime off→on toggle compared against
stale luma/block memory — the prime now stays pending while the detector is off; (b) the
camera-cut test ran on the first frame of a render-buffer set, where the engine's
`prev_cam_*` data is default-constructed (the source of the observed "bogus ~713° FOV
delta") and could log a spurious cut — it is now gated on context creation; plus hygiene:
`/tmp` vendor paths removed from shipped comments and the stale `1-alpha` reactive
comment corrected. Pre-fix evidence for the two seam bugs (from the independent review,
`/tmp/fg-temporal-review/REVIEW.md` §6): the first frame with mode 7 active logged
`[PMNDRS] camera cut detected (rotation 8.0 deg, translation 7.34, fov delta 713.2 deg)`
from the uninitialised `prev_cam_*` data (F3), and the first frame after re-enabling the
shading-change detector published a false response of brightness **32.03 with 15.54 % of
px >32** vs a 0.97 / 0.53 % control (F2). **Post-fix acceptance: F3 PASS** — 0 bogus
camera-cut lines in 12 runs, while a 30-unit/75° teleport still logs exactly one real
cut (rotation 75.0°, translation 30.07); **F2 PASS** — the first re-enabled frame is now
a prime frame with debug-view-7 brightness 0.00 vs the 1.07 control; **0 GPU validation
/ shader / SPIR-V errors** across all post-fix runs. A third finding — **the jitter x/y relative-sign inconsistency — was real and is
fixed** (it could not be decided from the code because it depends on the engine's
`flip_y` NDC convention, so it was measured): three engine builds differing only in the
`Parameters.jitter` conversion (A = the delivered `(x, -y)`, B = `(-x, -y)`,
C = `(-x, y)`) were exported and captured on identical frozen content at an identical
accumulation age (mode 7 @1.0, pure jitter/TAA mode, vs a native-res mode-0 ground
truth). A showed a systematic **half-pixel horizontal misalignment** (subpixel shift
−0.545 px x, mean abs 0.2424/255) with no motion — the inverted-x-jitter signature;
**B is the fix** (shift +0.062 px, best mean 0.2248), C leaves a −0.155 px y error
(mean 0.2335), and the error orientation in A sits on vertical edges (err·|Gx| 4.14 vs
3.49 for B). The shipped tree uses **B on both `jitter_pm` and `jitter_prev_pm`**; the
acceptance criterion is |x shift| < 0.1 px and mean ≤ 0.225/255 at scale 1.0 frozen.
**Post-fix acceptance: PASS** — (+0.062, +0.008) px shift, mean 0.2248/255, and the
fixed build's output is pixel-identical (max channel diff 0) to the independently
built variant-B experiment build, with bit-identical repeats. The owner-review build
below is re-exported from the fully fixed stack (cycle 3 + the output-size guard), so it
includes F1/F2/F3 and the guard.

**Opt-in, owner-verified.** Mode 7 is a selectable scaling mode (nothing selects it by
default) and now works on WebGPU and native SPIR-V drivers alike - it is gated only on
the device formats/usages the graph needs, and falls back like the spatial mode when
those are unavailable. The owner's review passed on 2026-12-01; the remaining known
items are the F4 textured-sky rotation ghosting, moving-content quality measurements and
the display-size cost guard, all documented above.

## WebGPU-native upscaler port (pmndrs/upscaler) — plan (milestone 1 done; temporal retry next)

**Goal:** replace/offer an alternative to the AMD FSR2 WebGPU path with
[`@pmndrs/upscaler`](https://github.com/pmndrs/upscaler), whose **engine-free core is
hand-written WGSL compute** and is designed around WebGPU's limits. This is a C++/Dawn
port, not an npm dependency: the package is TypeScript and our renderer is C++.

**Status (2026-11-28): milestone 1 (spatial path) is DONE and shipped. Milestone 2
(temporal path) was attempted, shipped briefly as mode 7, then fully reverted after
severe ghosting in the owner's browser test — it is NOT shipped; the next task is
milestone 2b (temporal retry) with the follow-ups listed in the milestone-2 history
section above. The archived contract lives in `PMNDRS_TEMPORAL_PORT.md` /
`GODOT_TEMPORAL_UPSCALER_INTEGRATION.md`.**

Why it is promising (from the repo's README, engine contract and architecture docs):

- `@pmndrs/upscaler/core` (`UpscalerCore`) takes a bare `GPUDevice`, plain inputs and a
  `FrameCamera`; no Three.js in the shaders. MIT licenced (AMD FSR EASU/RCAS derived,
  AMD notice included).
- It avoids exactly the features WebGPU lacks: **no storage-texture atomics**
  (reconstructed previous depth uses `atomicMin` on a storage *buffer*), **no
  subgroups**, **no f16 requirement**, and no B10G11R11 storage. Passes use 8×8
  workgroups. This sidesteps our current FSR2 fallbacks (`SPD_NO_WAVE_OPERATIONS`,
  `SPD_NO_IMAGE_ATOMICS`, reconstruct-depth load/store, B10G11R11→RGBA16F history
  promotion), which are the expensive part of the WebGPU FSR2 path.
- Its temporal pass graph is a fused FSR 2/3-style chain (reconstruct+dilate,
  exposure, shading-change, accumulate, RCAS) measured leaner than a literal FSR
  3.1.5 graph; the spatial path is a faithful EASU/RCAS WGSL port.
- It deliberately omits perf-only micro-optimizations (f16, tap packing, bind-group
  caching). We measured `shader-f16`/`subgroups` enabling on our current FSR2 and saw
  no gain, so expect the wins from the pass graph/shader structure, not from fp16.

### Integration shape

1. **Vendor the core shaders and constants layout. — DONE (milestone 1.)** Shaders are in
   `packages/core/src/shaders/` (one WGSL module per pass, assembled without
   `#include`); all passes share one 96-byte-payload `FsrConstants` UBO in a 256-byte
   buffer at `@group(0) @binding(0)`. The CPU writer
   (`packages/core/src/internal/ConstantsBuffer.ts`) must stay byte-identical to the
   WGSL layout. The spatial modules are vendored as C++ strings in
   `pmndrs_upscaler_wgsl.h` with provenance in `PMNDRS_UPSCALER_SPATIAL.md` §2.
2. **Add a raw-WGSL compute path to the WebGPU driver. — DONE (milestone 1), in a
   different shape than first recommended.** Rather than a private driver-level
   pipeline/dispatch API, the path is `RenderingDevice::shader_create_from_wgsl()`
   plus the WebGPU container factory `set_code_from_wgsl_compute()`; existing uniform
   sets, compute pipelines and compute lists are reused unchanged. See
   `WGSL_COMPUTE_PATH.md` §11 for the as-built API, the `@binding(N)`→`@binding(2*N)`
   convention and the rejected alternatives.
3. **Port `UpscalerCore` orchestration to C++. — Spatial part DONE (milestone 1);
   temporal part ATTEMPTED THEN REVERTED (milestone 2, retry = 2b).** The spatial
   graph (EASU → RCAS, constants write, ring, two dispatches) is
   `RendererRD::PmndrsSpatial`. The temporal graph — pass graph, ping-pong
   history, exposure, shading-change/reactive passes, `prepare()`/pipeline
   compilation, `configure()` reallocation, jitter, `encode()` — was implemented
   in a first working slice and then removed with the revert (it ghosted; the
   missing pieces are listed in the milestone-2 history section). Read the
   archived contract (`PMNDRS_TEMPORAL_PORT.md`) before retrying. The
   [engine contract](https://github.com/pmndrs/upscaler/blob/main/docs/engine-contract.md)
   is the spec; `examples/webgpu/hello` is the executable reference.
4. **Wire into the renderer. — DONE (milestone 1).** The spatial effect is an
   alternative `SpatialUpscaler` selected by
   `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` (mode 6) in
   `renderer_scene_render_rd.cpp`; the AMD FSR1 effect stays as the fallback.
   The FSR2 path is untouched.
5. **Make the core the single jitter source. — Attempted in milestone 2 (reverted);
   required for a retry.** `core.beginFrame()` returns this frame's offset (Halton
   sequence, render-pixel units, x right/y down; apply as `clip.x +=
   (-2x/renderWidth)*clip.w`, `clip.y += (2y/renderHeight)*clip.w`). The M2 slice
   reused the engine Halton jitter and mapped signs instead; deterministic
   jitter/velocity sign-scale validation is a required retry item. The history
   reconciles against exactly one sequence — do not mix sources.
6. **Inputs/outputs. — Milestone 1 uses only color in, RGBA16F storage out,
   post-tonemap. The M2 temporal slice used pre-tonemap color + hardware depth +
   motion vectors + a self-metered exposure, but shipped without a reactive mask
   or shading-change input; those are required retry items.** Temporal inputs:
   `color` rgba16f linear/HDR pre-tonemap; `depth` hardware depth (or `r32float`
   linear view distance with `depthMode: 'linear'`); `velocity` NDC
   current−previous, y up (use `motionScale` if our velocity convention differs);
   optional `reactive`, `reactiveOpaqueColor`, `exposureTexture`,
   `preExposureTexture`, `resetTexture`. `configure({displayWidth, displayHeight,
   qualityMode, path})` sets `renderWidth`/`renderHeight`; map our
   `resolution_scale`/FSR quality. Output is display-sized rgba16f; allocate it
   (and the guides) through a texture allocator returning our RD textures (require
   `TEXTURE_BINDING|STORAGE_BINDING`, one mip, one sample; r32float is not
   filterable). Submit the upscale after the scene pass and before presentation; the
   core can encode into our command encoder (queue order, one frame in flight).
7. **Camera facts. — Settled during the M2 attempt (kept for the retry): Godot 4.8
   Forward+ is reversed-Z, so `reversedDepth = true`.** `FrameCamera { near, far,
   perspective, projection, reversedDepth }`; `near`/`far` must be positive finite
   (no infinite far plane). Depth is hardware `[0,1]` (reversed-Z) or linear view
   distance in `r32float`; a mismatched input is an explicit dispatch error. The
   reversed-Z fact (and the correction to the archived doc's earlier standard-depth
   statement) is recorded in `PMNDRS_TEMPORAL_PORT.md` §5.6.

### Milestones

1. **Spatial path first** (`upscaleSpatial`, EASU/RCAS WGSL) — **DONE
   (2026-11-27)**: it runs as the first-class `pmndrs Spatial` scaling mode
   (`Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` = 6), browser-verified live from
   the TPS settings button at 21:54 with 0 validation errors and near-identical
   output to FSR1 (see the milestone-1 section). This also validated the
   raw-WGSL pipeline path with the smallest pass graph.
2. **Temporal path — ATTEMPTED, THEN REVERTED (milestone 2, 2026-11-28).**
   A first working slice (mode 7, FSR2 slot, reconstruct/depth-clip/exposure/
   accumulate/RCAS) was built and browser-verified in automation, but ghosted
   severely in the owner's browser test and was fully removed. **Retry =
   milestone 2b**, and it must add the missing pieces listed in the milestone-2
   history section (reactive mask, shading-change, camera-cut reset, deterministic
   jitter/velocity validation, ground-truth A/B harness, human review). The
   research contract is archived in `PMNDRS_TEMPORAL_PORT.md` /
   `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md`.
3. **Quality/perf A/B — PENDING (milestone 3)**: fixed camera and frozen level
   rotation (the TPS level rotates every 30 s — timing-based comparisons are
   invalid otherwise), equal `resolution_scale`/quality, measure the spatial mode
   vs FSR1 and the (future) temporal retry vs a captured reference, and check
   `GPUValidationError`/shader logs. The milestone-1/2 runs were VSync-capped at
   60 fps; the earlier fixed-camera harness measured the AMD FSR2 path at ~103 fps
   (uncapped) — historical anchor only, since FSR 2 is not usable on WebGPU.
4. **Keep the AMD paths as fallback — DONE**: FSR1 is the fallback whenever the
   pmndrs spatial effect is unavailable. FSR2 stays for devices that support it
   (it is not usable on WebGPU); the temporal slot is empty until a milestone-2b
   retry ships.

### Risks

- ~~New raw-WGSL pipeline infrastructure~~ — **landed and browser-verified in
  milestone 1** (see `WGSL_COMPUTE_PATH.md`); keep it isolated and covered by the
  binding/reflection checks when the temporal path adds more shaders/bindings.
- **Temporal ghosting is the #1 risk and it already killed milestone 2** (owner
  report: "the ghosting is terrible"). Do not ship a temporal retry without a
  reactive mask, a shading-change detector, camera-cut reset, a ground-truth A/B
  harness and human review. Jitter/velocity sign-scale errors silently double
  edges or smear history; validate them deterministically.
- Color-domain/placement: the spatial mode runs post-tonemap on display-referred
  RGBA16F; a temporal retry runs pre-tonemap like FSR2. The tone-mapping A/B is
  still open.
- Performance is unproven: milestone-1 runs were VSync-capped; the fixed-camera
  A/B against FSR1/FSR2 is milestone 3.
- The core is newer than the stable Three.js adapter; the spatial path is the
  smallest validated subset.
- MIT licence is compatible; the upstream MIT + AMD FidelityFX notices are
  already reproduced in `pmndrs_upscaler_wgsl.h` — keep them there.

References: [README](https://github.com/pmndrs/upscaler),
[engine contract](https://github.com/pmndrs/upscaler/blob/main/docs/engine-contract.md),
[architecture](https://github.com/pmndrs/upscaler/blob/main/docs/architecture.md),
[inputs and contracts](https://github.com/pmndrs/upscaler/blob/main/docs/inputs-and-contracts.md).
Local docs: `WGSL_COMPUTE_PATH.md` (raw-WGSL RD/driver path as built) and
`PMNDRS_UPSCALER_SPATIAL.md` (shipped spatial mode 6: vendored WGSL, constants,
bindings, integration plan). The temporal contract is archived in
`PMNDRS_TEMPORAL_PORT.md` and `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md` —
**IMPLEMENTED THEN REVERTED, NOT SHIPPED**, kept for a future retry.

## Forward+ on WebGPU (2026-11-27)

Forward+ is the second rendering method running on the WebGPU device (after
Forward Mobile). Verified with the TPS demo exported through HTML5 Fast in a
browser (Chrome for Testing 158 / Dawn, headless + WebGPU): the level renders
fully (player, environment, shadows, reflections, HUD), the console shows
**0 WebGPU validation errors** and **0 SPIR-V→WGSL failures**, and the build
holds 60 fps (VSync) at ~5.8k draws/frame in-game. Startup counters for the TPS
Forward+ export (warm shader cache in the PCK): `shaders=360/1556/338ms`,
`tint=309/7878ms` (runtime translations of the non-baked stages),
`render_pipelines=338/7843ms`, `compute_pipelines=198/656ms`; gameplay
`[PERF] fps≈60 draws/f≈5.7k RingOF=0`.

What had to change (all landed in the `0004`/`0005` layers; regenerate the stack
from a tree that contains them):

- **Bake safety.** Tint's SPIR-V reader aborts (editor crash / browser wasm trap)
  on `gl_HelperInvocation`, `OpImageTexelPointer` (image atomics), 16-bit integer
  types, unknown decorations and width-changing integer converts.
  `spirv_preprocess::scan_tint_risks()` now pre-scans every baked stage and skips
  translation for such stages instead of killing the bake; the preprocessor also
  rewrites same-width `Op[US]Convert` to `OpBitcast` and strips the `Volatile`
  decoration. The eight stages that are still skipped are FSR2/FSR1 fp16
  variants which the WebGPU device never compiles.
- **Forward+ shaders.** The cluster builder uses plain atomics (no subgroup
  election and no `gl_HelperInvocation`); the clustered scene shader uses
  identity subgroup-reduction macros plus `NO_IMAGE_ATOMICS`; the volumetric fog
  shader lost a dead `shadow_sampler` binding.
- **Feature-variant gating.** `ShaderRD` compiles every *enabled* variant, and
  Tint aborts on fp16 arithmetic, so FSR1/FSR2 disable their fp16 variants when
  `SUPPORTS_HALF_FLOAT` is false. FSR2 is skipped entirely when B10G11R11 storage
  images are unsupported (WebGPU); the viewport falls back to FSR 1 when the 3D
  scale differs from 1.0, otherwise to no scaling (a no-op FSR 1 pass would read
  and write the same texture subresource, which WebGPU forbids).
- **Attachment-less passes.** WebGPU requires at least one color or depth
  attachment. The cluster builder gets a real colour attachment (the
  `USE_ATTACHMENT` shader variant); SDFGI's SDF depth pass is compiled against a
  colour-framebuffer format with an explicit colour pass on drivers without
  fragment-shader-with-only-side-effects support.
- **Driver (0004).** Combined sampler+texture layout entries record the required
  sampler binding type separately (`sampler_binding_types`); MSAA/depth samplers
  need `NonFiltering`, and Godot always supplies a filtering sampler RID, so the
  driver substitutes its dedicated non-filtering dummy. This also applies when a
  uniform set created for one shader variant is rebound to another
  (`_get_compatible_bind_group`). Fragment-stage `read_write` storage buffers are preserved
  (only the vertex stage is demoted); unused colour targets emit
  `WGPUTextureFormat_Undefined`; sampler LOD clamps are non-negative; WGSL
  component types drive sampled-texture `sampleType` (Uint/Sint); the storage
  texture format table covers `rgb10a2unorm`/`rgb10a2uint`; texture views inherit
  the physical (promoted) format; `D32_SFLOAT_S8_UINT` is gated on the
  `depth32float-stencil8` feature; 8-bit integer storage formats are accepted;
  dimension/sample-type-correct fallback textures replace invalid 3D↔2D views;
  and **compute passes are split when the next dispatch would use one texture
  subresource with conflicting writable+read usages** (WebGPU validates this per
  compute pass).
- **Shell.** `platform/web/js/engine/engine.js` requests the adapter limits
  Forward+ needs (`maxStorageBuffersPerShaderStage`, storage textures, compute
  workgroup limits, inter-stage variables, ...) plus `depth32float-stencil8`.

Forward+ **MSAA 4x and TAA are browser-verified** (0 validation errors, full
level, ~60 fps; MSAA `draws/f≈5.8k`, TAA `draws/f≈5.6k`, both `RingOF=0`). MSAA
needed the per-binding sampler-type fix described above (real-Chrome report:
`Filtering sampler ... is incompatible with non-filtering sampler binding` on
`ResolveShaderRD`). TAA on WebGPU uses an RGBA16F previous-velocity buffer and an
RGBA16F TAA-shader binding, because RG16F is not a WebGPU storage texture format
(the device would otherwise promote it to RG32F and break the copy-shader write
binding).

Remaining Forward+ limitations (documented, intentional):

- **SDFGI is enabled** on WebGPU (tag `529407b9fc`, 2026-11-27). Its packed UINT
  storage textures (`R32_UINT` for light/lightprobe data, `R16_UINT` for
  occlusion) were replaced by RGBA16F light-cascade/lightprobe storage+sample
  textures (`SDFGI_LIGHT_FLOAT`); the occlusion texture is a dummy float 3D
  binding with occlusion disabled; on attachment-only drivers the SDF pipelines
  are compiled against a colour framebuffer with an explicit colour pass; and
  the GI `MODE_SDFGI` binding needs the integer `voxel_gi_buffer` default plus
  the driver-side pin of binding 28 to the integer sample type (Tint drops that
  unused declaration). Browser-verified 2026-11-27 17:19 on the TPS Forward+
  export with volumetric fog off: 60 fps and 0 GPU validation/shader errors. The
  editor-vs-HTML5 palette difference seen earlier was **volumetric fog**, not
  SDFGI: the TPS demo now leaves volumetric fog off on WebGPU, and with fog off
  the HTML5 palette matches the native editor. Remaining differences: SDFGI
  occlusion is disabled, and the editor's packed light path is not
  bit-identical to the RGBA16F path. Volumetric fog, SSAO/SSIL/SSR and VoxelGI
  work as far as these TPS runs exercised them.
- **FSR 1 and FSR 2 are available** on WebGPU (verified 2026-11-27, 60 fps,
  0 validation errors); see the FSR section above.
- **Bake cost**: Forward+ bakes ~1524 shader-stage variants (mostly clustered
  scene variants), ~3-6 min on the dev machine, versus ~200 for Mobile. Skipped
  stages are harmless (the device never compiles them).

Historical note: the studio-foundation 4.7.1 stack (patches 0001-0033) was built
locally on 2026-11-26 for comparison and could not run TPS in Forward+ (Tint
traps on image atomics, vertex-stage storage-buffer limits, resolve layout
mismatches, and their bake missed scene materials). Those four classes are each
addressed in our stack as described above; the comparison document is kept in
this file's history.

## Web platform (HTML5 Fast): occlusion culling enabled; threads=yes fixed and verified (opt-in) (2026-11-28)

### A. Occlusion culling is enabled in web/WebGPU builds (committed in `96a71a19bf`)

- **Background.** Godot's occlusion culling is implemented **only** in the
  `raycast` module (`modules/raycast`, CPU Embree). Upstream
  `platform/web/detect.py` forces `"module_raycast_enabled": False` for web
  with the comment "Embree is heavy and requires too much memory (GH-70621)"
  (upstream commit `8c40edf8c0`, "Web: Disable raycast module by default (no
  occlusion culling)"), so every upstream web template ships the stub:
  `renderer_scene_occlusion_cull.h` prints
  "WARNING: Occlusion culling is disabled at build-time." and TPS's
  `occlusion_culling/use_occlusion_culling=true` + baked `OccluderInstance3D`
  (`level/geometry/scenes/structure.tscn` → `occluder.occ`) did nothing.
- **Change.** Patch `0003` overrides `detect.py` to
  `"module_raycast_enabled": True` with an explanatory comment. Embree is
  vendored in-tree (`thirdparty/embree`, 337 tracked files, ≈4.4 MB of source)
  and builds for wasm32 with SIMD. Cost: template wasm
  **50,471,223 → 51,648,024 B (+1.18 MB, +2.3%)** plus Embree's runtime memory;
  remove the override to return to upstream's memory-optimized default.
- **Verification.** The template contains the real
  `RaycastOcclusionCull`/Embree path (`RaycastOcclusionCull|raycast_occlusion`
  strings present; 12 matches in the final rc1 wasm). The rc1 nothreads TPS run
  (`/tmp/rc1_final_default_console.log`) and the earlier beta runs
  (`/tmp/final_nothreads_console.log`, `/tmp/final_occl_console.log`) all have
  **0** "Occlusion culling is disabled at build-time" warnings, **0** GPU
  validation errors, **0** shader errors and 59-60 fps (5.5-5.6k draws/frame on
  rc1).
- **Measured culling yield on the TPS test camera: zero.** Temporary
  instrumentation (removed afterwards) showed the path active — scenario
  `instances=1`, HZ buffer **30×16** with `hz_min` dropping **4194.36 → 315.08**
  once the occluder was in view, ~530-1000 `is_occluded` AABB tests/frame — but
  `true=0` culls and draws/frame unchanged with the setting on vs off. The
  feature is compiled/working/available, but the TPS camera never has an
  instance AABB fully covered by the baked occluder, so there is no TPS demo
  benefit; a scene with genuinely occluded instances should benefit (not yet
  benchmarked). Upstream disabled it for memory reasons, so watch wasm heap on
  large scenes.
- **How to turn it off:** delete/revert the `module_raycast_enabled: True`
  override in `platform/web/detect.py` (patch `0003`) — the template returns to
  upstream's stub with the build-time warning and ~1.2 MB smaller wasm.

### B. `threads=yes` was broken, then FIXED and browser-verified (opt-in)

**History:** on 2026-11-28 ~01:30-02:20 a threaded template was built and
tested for the first time and it **wedged** (engine logged its init lines, then
the main thread stopped responding, loading overlay never hid, CDP
`Runtime.evaluate` timed out); it was documented as "broken / not shipped".
Later that morning (~09:20-09:56) both root causes were found and fixed, and
the threaded build is now **verified working** — it stays **opt-in** only
because it needs cross-origin-isolation hosting.

- **Root cause 1 — legacy pthread flags.** The fork's `platform/web/detect.py`
  had replaced upstream Godot 4.8's known-good `env["threads"]` configuration
  with legacy/unknown Emscripten settings (`-sUSE_PTHREADS=1`,
  `-sPTHREAD_POOL_SIZE=0`, `-sPTHREAD_POOL_SIZE_STRICT=0`,
  `-sWASM_MEM_MAX=2048MB`; `USE_PTHREADS` is a deprecated alias, `WASM_MEM_MAX`
  legacy). That compiled without the `__EMSCRIPTEN_PTHREADS__` macro and
  spawned every pthread lazily during startup, wedging the page while the main
  thread was inside the wasm entry point. **Fix:** restored upstream's
  configuration in `detect.py` — `-pthread` in `CCFLAGS` and `LINKFLAGS`,
  `-sPTHREAD_POOL_SIZE="Module['emscriptenPoolSize']||8"`,
  `-sMAXIMUM_MEMORY=2048MB` (plus the existing `PTHREAD_NO_RENAME` define and
  `DEFAULT_PTHREAD_STACK_SIZE`).
- **Root cause 2 — async resource creation on a pthread.**
  `servers/rendering/renderer_rd/renderer_compositor_rd.h`
  `can_create_resources_async()` returned `true`, so the render server's
  texture-create fast path (`FUNCRIDTEX*` macros in
  `servers/rendering/rendering_server_default.h`) executed
  `TextureStorage::texture_2d_initialize` immediately on the calling thread.
  Threaded scene loading therefore ran WebGPU calls on a pthread where the
  emdawnwebgpu `GPUDevice` JS object does not exist; workers died with
  `Uncaught TypeError: Cannot read properties of undefined (reading
  'createTexture')` and the TPS level load stopped. **Fix:** under
  `#ifdef WEBGPU_ENABLED`, `can_create_resources_async()` now returns **false**,
  routing resource creation (textures, buffers, ...) through the render-server
  command queue, which executes on the render/main thread (verified
  `create_thread=0`: no separate render thread is used).
  Both fixes are the only product changes; all temporary `[WGPU-DBG]`
  instrumentation was removed, and the final wasm contains none.
- **How it is built.** TPS export preset `variant/thread_support=true` → the
  editor passes `threads` to `tools/grit_build.py` → scons `threads=yes` → a
  template without the `.nothreads` suffix. Serve it with
  `Cross-Origin-Opener-Policy: same-origin` + `Cross-Origin-Embedder-Policy:
  require-corp` (e.g. `/tmp/serve_coop_log.py`) so `crossOriginIsolated ===
  true` (required for SharedArrayBuffer/workers).
- **Verification (2026-11-28; rc1 threaded run at ~12:25).** Threaded TPS
  export (rc1): menu → PLAY loads the full level, **59-60 fps with VSync**,
  draws/f ≈5.2-5.3k, **0 GPU validation errors, 0 shader errors, 0 worker
  errors**, and no "Occlusion culling is disabled at build-time" warning (the
  template also has raycast/Embree enabled). Evidence:
  `/tmp/rc1_final_threaded_console.log`, `/tmp/site-rc1-final-threaded`,
  `/tmp/rc1_threaded_final_server.log`; the previous beta run was
  `/tmp/threaded_final_console.log` (draws/f ≈5.2-5.6k). Uncapped measurement
  (Chrome for Testing, 960×540, `--disable-gpu-vsync
  --disable-frame-rate-limit`): **rc1 threaded 131.3 fps**
  (`/tmp/rc1_threaded_uncap2_console.log`); on the previous beta stack it was
  **threaded 137.3 vs single-threaded 124 fps (~+11% CPU headroom)**, and the
  default rc1 uncapped figure is measured after the rebase (not recorded here).
  Normal play is VSync-capped at 60 for both.
- **Deployment caveat — why it stays opt-in.** Threaded builds require
  cross-origin isolation headers (SharedArrayBuffer); a plain static host
  (`python3 -m http.server`, most simple hosting) will **not** work. The shipped
  TPS preset therefore keeps `variant/thread_support=false` (static-host
  friendly) and threading is a preset option for capable hosts. At 60 Hz there
  is 2x headroom single-threaded, so threads only matter for >60 Hz or
  CPU-heavier scenes.

### C. Artifacts / Grit gotcha

- The rc1 stack is regenerated and round-trip-verified on a pristine
  `7c97c29779` checkout (all 8 patches byte-identical, coverage **1,790/1,790**;
  `0003` 46,094 B, `0004` 893,686 B, `0005` 5,941,786 B at that point; current
  sizes are in the environment snapshot, after the 18:31 regeneration). The
  18:31 fix commit took `0004` to 894,675 B and `0007` to 3,542,292 B. Patch
  `0004` carries the tint_cli host shims that fix
  a latent fresh-build failure; `0005`'s layer list is 160 paths (`0004`'s is
  34 after gaining the two shim files).
- Templates (rc1): nothreads `godot.web.template_release.wasm32.nothreads.zip`
  (12:36:01, zip sha `c61caa74…`, wasm sha `f28e7f77…`) and the staged threaded
  `godot.web.template_release.wasm32.zip` (12:37:49, zip sha `f80d59e6…`; TPS
  export wasm 51,133,278 B in `/tmp/site-rc1-final-threaded`).
- **Grit template-staging gotcha:** switching a Grit profile tree between
  `threads=no` and `threads=yes` can leave stale shared web staging
  (`bin/.web_zip` and the non-suffixed template files), so a later **nothreads**
  export can silently package the **threaded** wasm. Clean the profile tree's
  `bin/` web artifacts (or rebuild after removing them —
  `/tmp/web_cleanup.log`) when switching variants.

## Godot 4.8-rc1 rebase (2026-11-28)

- **Base.** Upstream `godotengine/godot` master **`7c97c29779`** ("Bump version
  to 4.8-rc"; `version.py` major 4 / minor 8 / patch 0 / status `"rc"`),
  **86 commits ahead** of the previous 4.8.0-beta pin `67421f36e5`. Upstream
  has **no git tag `4.8-rc1`** (tags stop at `4.7.2-stable`), so "4.8-rc1" is
  our name for this master rc-state commit; `patches/upstream.lock` now records
  `godot_tag = "master (4.8.0-rc1)"` + `godot_commit = 7c97c29779…`.
- **Rebase mechanics.** The old stack was applied to a fresh worktree at
  `7c97c29779` with `git apply --3way`. Exactly **one conflict**: in
  `servers/rendering/renderer_rd/shaders/forward_mobile/scene_forward_mobile.glsl`
  rc1 made `prev_data.inv_view_precision` / `data.inv_view_precision`
  precision-aware vec4 accesses, while our patch's context expected the old
  form. Resolution: keep our `batch_instance_index` rename and take rc1's new
  `.xyz` on those two accesses. Every other stack file applied cleanly.
- **Latent host-build bug fixed (fresh builds).** `drivers/webgpu/tint_cli`
  (the standalone shim tree used to build the build-time `tint_convert_cli`
  host tool) lacked `core/os/os.h` and `core/string/ustring.h`, although
  `drivers/webgpu/spirv_preprocess.cpp` includes both and
  `spirv_preprocess.h` uses `String`. Old trees only worked because
  `bin/tint_convert_cli` was prebuilt, so a fresh worktree failed to build the
  tool. Fix (patch `0004`): added minimal
  `drivers/webgpu/tint_cli/core/os/os.h` and
  `drivers/webgpu/tint_cli/core/string/ustring.h` shims (a small `String` over
  `std::string` + `itos`), and the existing
  `drivers/webgpu/tint_cli/core/templates/vector.h` shim now includes
  `core/string/ustring.h`. `0004` became **893,686 B** at the rebase (was
  891,250; the 18:31 comparison-sampler fix took it to **894,675 B**) and its
  layer list is **34** paths (was 32).
- **Provisioner / bootstrap ref.** `modules/grit/editor/grit_provisioner.cpp`
  (patch `0001`) sets `PATCH_STACK_REF = "4.8-rc1"` and
  `PATCH_STACK_ARCHIVE_URL = https://github.com/2maac/fast-godot/archive/refs/heads/4.8-rc1.tar.gz`
  — the **branch** archive; the repository is **tag-free since 2026-11-28**
  (the URL was `…/refs/tags/4.8-rc1…` before that, and `4.8-beta5` before
  that), so fresh toolchain boots fetch the current `4.8-rc1` branch tip. The
  old `4.8-beta5` branch and tag were removed 2026-11-28 (their commits are
  ancestors of `4.8-rc1`). The repo default branch was switched from
  `4.8-beta5` to `4.8-rc1` on 2026-11-28. The change is +141 B in `0001`
  (508,734 → **508,875 B**); the editor was rebuilt at 13:24 so its embedded
  provisioner uses the branch URL.
- **Tag-free bootstrap switch + rebuild (2026-11-28 ~13:24).** `0001`'s
  `PATCH_STACK_ARCHIVE_URL` now fetches the archive from `refs/heads/4.8-rc1`;
  the stack was regenerated (`0001` 508,734 → **508,875 B**, +141 B) and
  round-trip verified on a pristine `7c97c29779` (`/tmp/applytest-rc1`: all
  **8 patches byte-identical**, **1,790/1,790** layer paths). The editor was
  rebuilt from `/tmp/godot48-rc1` at 13:24:38 (sha256 `9499ffae…`; embedded
  provisioner now contains `…/refs/heads/4.8-rc1.tar.gz`), restaged and
  reinstalled. **All tags were then deleted** locally and on `origin`
  (`4.8-rc1`, the Godot reference tags and `up-4.7.2`); the repository now has
  exactly two branches, `4.7.2` and `4.8-rc1`. The web templates are
  unchanged — the provisioner is editor-only code. Fresh bootstrap from the
  deleted-tag replacement (the branch archive) was re-verified with
  `GRIT_ENGINE_PROBE=1` on an isolated HOME (`/tmp/grit_engine_probe5.log`,
  ~13:37: "prepared engine source … + 4.8-rc1 patches", "engine probe ok").
- **Regenerated stack (rebase state).** `0001` **508,875 B**, `0002` 203,698 B,
  `0003` 46,094 B, `0004` 893,686 B, `0005` 5,941,786 B, `0006` 15,133,768 B,
  `0007` 3,541,650 B, `0099` 29,738 B; 1,790 layer paths total (1,790
  layer-tracked worktree paths, all covered; the later 18:31 fix commit
  regenerated `0004` → **894,675 B** and `0007` → **3,542,292 B**). Round-trip
  on a pristine `7c97c29779` reproduces all 8 patches byte-identically (that
  check was run on the rebase regeneration).
- **Builds/artifacts.** Editor `4.8.rc.custom_build.7c97c2977` (sha
  `9499ffae…`, rebuilt 13:24:38 for the tag-free bootstrap); nothreads template
  zip `c61caa74…` (wasm `f28e7f77…`), site published 12:36:00; threaded
  template zip `f80d59e6…` (TPS export wasm 51,133,278 B in
  `/tmp/site-rc1-final-threaded`). Details in the environment snapshot.
- **Runtime verification (Chrome for Testing, TPS Forward+ WebGPU).** Default
  rc1: 59-60 fps VSync, draws/f ≈5.5-5.6k, pmndrs spatial active, no occlusion
  warning, 0 GPU validation errors, 0 shader errors. Threaded rc1 (served with
  COOP/COEP, `crossOriginIsolated`): 59-60 fps VSync, draws/f ≈5.2-5.3k, same
  clean errors and warning, uncapped **131.3 fps**
  (`/tmp/rc1_threaded_uncap2_console.log`; previous beta stack: 137.3 threaded
  vs 124 single-threaded). The default rc1 uncapped figure is measured after
  the rebase (not recorded here).

## WebGPU shadow comparison-sampler fix — LightmapGI dynamic objects lit again (2026-11-28)

**Symptom.** In Forward+ on WebGPU, LightmapGI scenes rendered the baked static level
correctly but **dynamic objects (GI_MODE_DYNAMIC) were not lit**: characters walking
under a (baked, shadow-casting) Light3D stayed dark/dim even though the native Metal
build lit them. Static lightmapped geometry was unaffected, which is why the level
looked right and only the moving objects were wrong.

**Root cause.** `drivers/webgpu/rendering_device_driver_webgpu.cpp` bound *every*
shader slot declared as `sampler_comparison` with `dummy_comparison_sampler`
(`WGPUCompareFunction_Less`), replacing the real comparison sampler. Godot's
Forward+ shadow sampler is created with `enable_compare = true` and
`COMPARE_OP_GREATER` (its reverse-Z shadow convention), so the substitution
*inverted the shadow test*: surfaces that were lit sampled as fully shadowed. For
dynamic objects each shadowed Light3D contributes nothing (fully shadowed), while
static lightmapped meshes skip real-time light entirely — so only dynamic objects
went dark. No WebGPU validation or shader errors were emitted, which is why this
went unnoticed.

**Fix (patch `0004`).** Track samplers created with `enable_compare` in a
`HashSet<WGPUSampler>` and bind them as-is; only fall back to the dummy comparison
sampler when the bound sampler is not a real comparison sampler (the case the
dummy exists for). Applied in both the `UNIFORM_TYPE_SAMPLER` and
`UNIFORM_TYPE_SAMPLER_WITH_TEXTURE` paths of `uniform_set_create()`, with
registration in `sampler_create()` and removal in `sampler_free()`. `0004` is now
**894,675 B** (was 893,686).

**Verification (Chrome for Testing 158, WebGPU/Dawn, headless).** A minimal
Forward+ repro was built with the TPS demo's real baked LightmapGI probe data
(`level.lmbake`), a black environment, six dynamic capsules (real, unscaled SH
values) and TPS-like `BAKE_STATIC` omni/spot lights with shadows. Native Metal and
WebGPU captures were compared for five runtime phases (GI present, shadows on/off,
GI removed, lights off): **all five phases are pixel-identical** (mean abs diff
0.000, 0 differing pixels), and disabling shadows before the fix was the only thing
that restored the missing light. A plain real-time-lighting scene (no lightmap)
still matches native exactly after the fix, so the change does not regress regular
shadowing.

**Also fixed in `0007` (build hygiene, found while debugging).**
`tools/grit_build.py` packaged web templates by collapsing both the plain and the
`.nothreads.` spellings in the shared profile `bin/` into one dict, and the plain
(threaded) file won the last-write; a `threads=no` export could therefore silently
package a **stale threaded template built earlier for another project** (or an
older engine build). The packaging now keeps the two spellings apart and selects
the one matching the requested mode. `0007` is now **3,542,292 B** (was
3,541,650; +642 B, and the only intentional change is the `grit_build.py` fix —
the noisy, editor-generated `test_project/.godot` cache files committed earlier
are still packaged).

**Residual — resolved 2026-12-01, no source change.** The residual described in the
2026-11-28 text above was written *before* the 2026-12-01 shadow-atlas scissor fix
(`f0b6b64eb38`, patch `0004`); it was that bug's last remnant, not a separate
LightmapGI/shading defect. Re-measured on the current stack with an exact-frame,
deterministic harness (TPS copy renamed "TPS Shadow Bench", level paused, single
player at a fixed spawn with a parked animation pose, fixed camera, controlled
dynamic spotlight exercising the real-time positional-shadow path on a dynamic
object inside the lightmapped level; two native runs differ by mean 0.0000/255,
and the CDP screenshot capture path matches a native engine PNG to 0.0229/255, so
the two capture methods are interchangeable). 2560x1440, mean abs diff / % px with
any channel |d|>2:

- **post-fix web vs native, spot shadow ON: 0.0229 / 0.032 %** (max 12); character
  region 0.0167 / 0.003 % — capture-noise equivalence.
- **pre-fix** (same tree with only `command_render_set_scissor()` restored to the
  pre-12-01 `MIN(render-area, attachment)` clamp): **3.4048 / 6.458 %** (max 241),
  character region 9.7310 / 13.619 %, and the pre-fix web frame is pixel-identical
  to the native **shadow-off** frame (0.0224) — all positional shadow rendering
  disappears, which is the documented "web character brighter" symptom.
- Shadow contribution ON−OFF within one build is the same on both backends:
  native 3.3900 / 6.421 %, web 3.3891 / 6.417 %. Isolation deltas also agree
  (GI on−off 2.6082/63.45 % native vs 2.6117/63.43 % web; reflection probes
  0.3033/2.91 % vs 0.3051/3.02 %; 16-bit vs 32-bit positional atlas
  0.0806/0.459 % vs 0.0807/0.458 %; unshaded pixel-identical), so GI, reflection
  probes, atlas precision, material and tonemap paths are equivalent. An
  independently exported unbaked build of the same stack gives the same
  0.0229/0.032 %, so this is not a baked-build artefact.

Method, repro commands and the full number tables: `/tmp/fg-diffs/shadow-residual-report.md`
(the harness diff is `/tmp/fg-shadow/harness.patch`, diagnostic only). The 11-28
"1.35/255 web brighter" figure should be read as pre-scissor-fix history.

**Build/staging state after these fixes (2026-11-28 18:31).** The patch stack
carries both fixes — commit `ac4e214f066` regenerated `0004` (894,675 B) and
`0007` (3,542,292 B) — and the toolchain's `engine/source` was re-synced (driver
18:26, `grit_build.py` 18:30). The staged editor, web templates and the
published site are still the **pre-fix** 12:36-13:25 artifacts, so they do not
contain the comparison-sampler fix: a nothreads template rebuild + TPS Forward+
re-export to the Web Server site is still required. A first post-fix export went
only to a throwaway folder (threaded build, `/tmp/tpsfixsite`, 18:36; wasm
51,126,889 B, sha256 `095265cd…`) and was smoke-tested headless (menu → gameplay,
0 `GPUValidationError`); that is not a substitute for the full browser check
(full level, 60 fps, LightmapGI dynamic objects lit) or for publishing the
default nothreads site export. Later on 2026-11-29 the Safari fixes landed in
`0003`/`0005` and the site was re-exported as a threads+baked build (see the
Safari section); the staged web-template zips are still the 12:36 artifacts.

## WebGPU shadow-atlas scissor fix — realtime shadows visible again (2026-12-01)

**Symptom.** Realtime shadows were invisible in the HTML5 Fast / WebGPU export:
the animated robot in the TPS menu cast a clear shadow on native macOS/Metal but
none on web, and in the level the dynamic player received shadowing only from
some lights. Toggling `shadow_enabled` changed **zero** pixels of the web floor
(with the idle animation frozen the shadow-on and shadow-off frames were
bit-identical, while native differed by 6.6 % of the frame), yet the shadow
pass was submitted (web menu: 32 draws / 9 passes with shadows vs 24 / 8
without) and there were 0 WebGPU validation/shader errors.

**Characterization** (menu scene, runtime light variants in `bench/autobench.gd`,
frozen animation so only shadows differ; native Metal = ground truth):

| light under test | native | web pre-fix | web post-fix |
|---|---|---|---|
| menu `SpotLight3D` | cast shadow | **none** (on/off = 0 px) | cast shadow |
| added `DirectionalLight3D` | cast shadow | cast shadow (matches native to 21 px) | cast shadow |
| added `OmniLight3D` | cast shadow | **none** (on/off = 0 px) | cast shadow |

The split is positional atlas vs directional cascade 0: directional cascade 0
renders at atlas rect `(0,0)`, everything that failed renders at `x/y > 0`.

**Root cause.** WebGPU has no render "area": `setScissorRect` is validated
against the render pass **attachment** dimensions. `RenderingDeviceDriverWebGPU
::command_render_set_scissor()` clamped the scissor to
`MIN(render_area_width, framebuffer_width)`, where `command_begin_render_pass()`
sets `render_area_width = p_rect.size.x` (the RD region *size*, not its origin).
A shadow pass renders into a cell of a larger atlas texture: the menu spot cell
is `rect=(1024,0 512x512)` inside a 2048x2048 positional atlas (directional
cascades 1-3 sit at `(2048,0)`/`(0,2048)` etc. inside 4096x4096). The old clamp
gave `clamp_w = MIN(512, 2048) = 512`; the scissor origin `x=1024` was
`>= clamp_w`, so the driver emitted `setScissorRect(0,0,0,0)` and the whole
shadow pass rasterized nothing. The atlas kept its clear value 0.0; Godot's
reverse-Z convention + `COMPARE_OP_GREATER` then read 0.0 as "no occluder", so
the shadow term was 1.0 everywhere. Nothing else was wrong: the same shadow
pipeline, comparison sampler and WGSL work for directional cascade 0, and the
directional web shadow matched native nearly pixel-for-pixel.

**Fix (patch `0004`, `0004` 936,278 -> 936,748 B).** `command_render_set_scissor()`
now clamps only to the actual attachment texture dimensions (attachment texture
size; `framebuffer->width/height` for swap-chain framebuffers, which wrap the
surface with a null attachment entry), with the RD render area kept only as a
fallback when no framebuffer is known. The zero-the-rect path for a scissor
that starts outside the attachment is kept (a zero scissor is legal and means
"draw nothing").

![TPS menu cast shadow: native Metal vs WebGPU pre-fix vs post-fix](webgpu_shadow_fix_menus.png)

**Verification** (same 5120x2880 kiosk-fullscreen Dawn/Metal session, fresh
profiles): fixed web menu shadows-on vs shadows-off now differs by **975,145 px
(6.61 %)** vs native's 996,907 px (6.8 %) - the same cast shadow - and fixed web
vs native differ by only **5,331 px (0.04 %)**, all on robot edges (pre-fix the
native/web gap was 33 % of the frame). The omni variant's shadow appears too. TPS
level on the fixed build: 0 WebGPU validation errors, 0 shader errors, ~5.6k-3.9k
draws/f and ~104 fps (shadows on) / ~128 fps (shadows off) at the 5K fullscreen
0.375 settings - the fixed build's submission counters and CPU cost are
unchanged (the shadow passes were already submitted; they now rasterize). The
`[PERF]` depth-copy counter rises (14.5/frame with shadows on) because the
atlas/mip copies now have real depth writes to refresh.

**Note.** The earlier perf workaround "turn Shadow Mapping off on web" (see
`TPS_WEBGPU_VS_NATIVE_PERF.md`) is no longer a visual no-op: shadows-on now
shows shadows, so the ~1.35-1.6 ms shadow-atlas cost is a real quality/perf
trade-off. **Follow-up (2026-12-02):** this scissor fix only made a *single*
positional light's shadow visible; with several positional lights the whole
atlas was being cleared per pass (WebGPU has no render area) and OmniLight3D's
forced dual-paraboloid path never flagged its pipeline set. Both are fixed in
the "WebGPU positional shadow fix" section at the top of this file.

## TPS demo settings fixes — upscaler default and reversible shadow toggle (2026-12-01)

Demo-side fixes, applied to the demo project (the demo is not part of the patch
stack; the changes are kept for reference as
`docs/tps_settings_and_shadow_toggle.patch` and, applied on top of it,
`docs/tps_pmndrs_spatial_button.patch`):

- **A stale saved scaling filter made Settings look like FSR 2 forever.** The
  demo loads `user://settings.ini` (IndexedDB on web) and only fills *missing*
  keys, so an old value saved by an earlier build survived every launch: the
  PMNDRS spatial mode 6 that the old demo's "Bilinear" button used to store, a
  removed temporal upscaler mode, or a MetalFX mode on the WebGPU driver. The
  Settings screen's unknown-value fallback then selected **FSR 2**, so simply
  opening Settings and pressing Apply re-saved FSR 2 — the "settings always
  defaults back to fsr 2" report. `menu/settings.gd` now sanitizes the saved
  filter to a mode the screen can represent on the current driver (Bilinear
  default; MetalFX only on the Metal driver) and persists it, and the
  `menu/menu.gd` fallback selects Bilinear instead of FSR 2. Verified on the web
  build: seed `video/scale_filter=6` → the next load sanitizes it to 0 and
  saves it.
- **Shadow Mapping was not reversible in-session.** Disabling it turned
  `shadow_enabled` off on every light; re-enabling only re-applied the
  environment settings, so all lights stayed shadowless until a restart (the
  demo's own FIXME). `menu/settings.gd` now records exactly the lights it
  disabled and restores those when the setting is turned back on — lights that
  were already shadowless stay shadowless (the menu's `SpotLightBounce` stays
  `noshadow`), so the level's performance is not affected. Verified in Chrome
  and native Metal: toggle off → no cast shadow, toggle on → the cast shadow
  returns in the same session.
- **The `pmndrs Spatial` upscaler is selectable again (2026-12-01).** The fork's
  `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` (mode 6, raw-WGSL EASU+RCAS on
  WebGPU) had no button in the current demo copy, so a saved mode 6 could only
  be produced by the old broken button mapping. The Settings → Resolution Scale
  Filter row gained a **"pmndrs Spatial"** button again (shown only when the
  rendering driver is `webgpu`, hidden on Metal) and `menu/settings.gd` counts
  mode 6 as supported on that driver (so a saved 6 is kept instead of
  sanitized). Verified on the web build: opening Settings shows the button;
  selecting it applies `scale_filter=6` (`[PMNDRS] spatial upscaler active
  (EASU+RCAS, raw WGSL)` / `running 1920x1080 -> 5120x2880, 640x360 groups`),
  the value persists across reloads and the button shows as selected. Native
  Metal keeps the button hidden (mode 6 would fall back to FSR 1 internally).

## Safari support — Forward+ works (2026-11-28/29)

Safari on macOS 27.2 / Apple M5 (WebKit WebGPU) now runs the TPS demo on the
**Forward+ (clustered)** renderer, owner-verified with the published
threads=yes + shader_baker build. Two WebGPU capability mismatches had to be
fixed; both were found by probing Safari's WebGPU limits directly in the
browser (adapter/device limits + `pushErrorScope` validation captures):

- **Clustered gate vs Safari's 44 textures/stage.** `renderer_compositor_rd.cpp`
  required 48 sampled textures per stage (the Chrome/Dawn number); Apple WebGPU
  reports **44**, so the engine silently fell back to Mobile
  (`WARNING: Platform supports less than 48 textures per stage …`). Patch
  `0005` lowers the gate to 44. This is safe: the failing TPS Forward+ layout
  only used **17** sampled textures (the 48 figure was conservative).
- **Per-stage storage limits (the real blocker).** The 2025+ WebGPU spec splits
  storage limits per stage. Safari validates the per-stage values
  (`maxStorageBuffersIn{Vertex,Fragment}Stage`, defaults 8/4), even though the
  legacy aggregate `maxStorageBuffersPerShaderStage` advertises 44.
  `engine.js` only requested the legacy names, so once the gate was relaxed the
  Forward+ pipeline layout with **9** storage buffers in one stage was
  invalid: every draw spammed `GPUValidationError: setPipeline: invalid
  RenderPipeline` (first error: `Resource usage limits exceeded: …
  storageBufferCount(9) > maxStorageBuffers(8) …`). Patch `0003` now requests
  the four per-stage storage limits next to the aggregate ones.

**Validated configuration** (TPS demo, external test project at
`~/Downloads/tps-demo-4.5-90f2e38`):

- Forward+ web method, `variant/thread_support=true` (threaded builds require
  COOP/COEP hosting — the Godot Web Server app sends the headers),
  `shader_baker/enabled=true`.
- Demo defaults changed for the web/Safari target: **bilinear** 3D scaling
  (`rendering/scaling_3d/mode=0`, `Scaling3DMode` default `BILINEAR`), **no
  antialiasing** (`use_taa=false`, `msaa_3d=0`, `screen_space_aa=0`; demo
  TAA/MSAA/FXAA defaults were already off) and **LightmapGI** (the TPS baked
  lightmap; `GIType` default `LIGHTMAP_GI` instead of `VOXEL_GI`). This also
  cuts the shader variant count (shader bake 1,524 → 337 steps) and the runtime
  Tint load.
- Instrumented non-baked run with the same fixes/settings: Forward+ selected,
  the TPS level rendering at **44–45 fps** with `draws/f ≈ 5.3–5.6k` on a
  1600×1050 canvas, **0** WebGPU validation/uncaptured errors and 0 shader
  errors; only benign audio-sample warnings plus the pointer-lock rejection
  caused by the synthetic PLAY input (a real click supplies the gesture).
- The threaded+baked build (pck 987,140,736 B) is the build published at
  `godotexamples.com`; the owner confirmed it works in Safari.
- Chrome is unaffected: the extra per-stage limit requests are additive and
  Chrome/Dawn reports 48 textures/stage, so it stays on Clustered with the same
  shaders. (A post-fix Chrome run is still to be recorded here.)

**Caveats:** threaded builds only work on COOP/COEP hosts; baking grows the
TPS pck 596,833,460 → 987,140,736 B; the demo's saved `user://settings.ini`
overrides the new defaults in existing browser profiles (clear site data when
re-testing); if `godotexamples.com` stops responding, check the Godot Web
Server app is still listening on 8443/HTTPS (the app can stay running with the
listener stopped).

**Data-driven requirements (2026-11-29).** The compositor no longer contains a
texture count: `RendererSceneRenderRD::DeviceRequirements` is filled by
`RenderForwardClustered::get_device_requirements()` (unbaked fallback: 44
sampled textures/stage, other resources unconstrained) and, when present, by
the baker-written `requirements.cfg`. The baker computes per-stage maxima of
sampled textures, samplers, storage buffers, storage textures and uniform
buffers from every baked variant's shader-container reflection and writes them
into the PCK; the WebGPU driver now also reports the per-shader-stage
sampler/storage/uniform limits. At startup each populated requirement is
compared with the matching `RD::limit_get(...)` and a device below it gets the
Mobile fallback with the failing limit in the warning. Only the
sampled-texture requirement is enforced from the manifest today: Chromium
exposes 10 storage buffers per stage while the baked worst variant declares
11, so enforcing that would wrongly drop Chromium to Mobile. The other values
are logged and will be enforced once requirements can be scoped to the shaders
a project actually uses.

**Patch bookkeeping (2026-11-29):** `0003` **46,620 B**, `0004` **895,086 B**
(was 894,675), `0005` **5,957,901 B** (was 5,942,821); the other five patches
unchanged; layer paths **1,792** (`0003` 17, `0005` 162 — the two shader
container files were added). Round-trip: the regenerated bundle applies to a
pristine `7c97c29779` checkout (`/tmp/applytest-manifest`, 1,792 paths) and
re-diffing every layer reproduces **all 8 patches byte-identically**. Current
live build (`/Users/orangetek/site`, 2026-11-29 09:54): threads=yes +
shader_baker, `index.wasm` 51,129,799 B sha256 `bd24ffd5…`, `index.pck`
987,140,972 B sha256 `d78059cb…`.

**Patch bookkeeping (2026-11-29, Forward Mobile override bake +
ubershaders):** regeneration changed only `0004` (**915,851 B**, was 895,086)
and `0007` (**3,543,479 B**, was 3,542,368; the `webgpu/notes/`
precompile note gained a status banner). Layer paths stay **1,792** (`0004`
34, `0005` 162) with no new files; the full stack was re-applied to a pristine
`7c97c29779` checkout (`/tmp/applytest-manifest`, reset) and re-diffed
byte-identically for all 8 layers, and every changed worktree path is
layer-covered. The TPS Forward Mobile export rebuilt from the editor with these
patches is `index.wasm` **51,682,684 B** (nothreads) and compares as follows in
Chrome for Testing 158 / Dawn (headless single-process, same project and bake
cache): baseline `spec_modules=1006/46.2 s`, `tint=580/27.9 s`,
`render_pipelines=521/63.9 s` → override `spec_modules=0`, `tint=1/77 ms`,
`render_pipelines=523/11 ms`, `overrides=505`; the TPS mobile PCK grows
757,186,328 → 757,255,464 B (+69 KB). Full table and caveats in the
"Forward Mobile WebGPU: baked `override` constants + no ubershaders" section.

## Web shader bakes are per-renderer — mobile web exports were baked for Forward+ (2026-11-29, historical)

> **Historical note (2026-11-30).** Mobile web exports were removed with the
> Forward Mobile removal; the web target is Forward+ only, so the bake renderer
> must always be `forward_plus`. The mobile commands below are kept as history.

**Symptom.** The TPS demo's WebGPU **Forward Mobile** web build hitched far worse
than the Forward+ build on identical content: rendering a new object froze the
scene for ~1 s+ (blue bullets/explosions repeatedly), and in Safari the level
load alone stalled for minutes — one `[FRAME 71] 47189.7 ms` with
`viewports 23164.3` + `end_frame 22095.5`, and the page stopped logging while it
compiled. Forward+ stuttered only the first time an object type appeared.

**Root cause — the bake used the editor's renderer, not the web target's.**
`ShaderBakerExportPlugin` bakes the shaders registered by the *editor's active*
`RendererSceneRenderRD` (`ShaderRD::shaders_embedded_set_get()`). The demo has
`rendering/renderer/rendering_method.web="mobile"` and no desktop override, so
the editor ran Forward+. The 10:48 "mobile" export therefore baked **Forward+**
scene shaders: its PCK contained **96 `SceneForwardClusteredShaderRD` variants
and zero `SceneForwardMobileShaderRD` variants**. At runtime the mobile renderer
had to translate/compile its own scene shader for every material/flag
combination the first time it was drawn: Tint translation (~30–40 ms per stage
in Safari) + specialization-constant patching/specialized module (2 modules per
pipeline) + a Dawn/Metal render pipeline (50–130 ms each). `[PERF] create`
showed `baked=82` (only non-scene shaders hit the bake; a correct bake hits
348).

**Fix — export with the renderer the web build actually runs.** The bake
renderer follows the editor's `--rendering-method`, so the export command must
match `rendering/renderer/rendering_method.web`:

```
# Forward Mobile web export (rendering/renderer/rendering_method.web="mobile")
GRIT_JOBS=6 Fast_Godot_4.8.app/Contents/MacOS/Godot --path <project> \
  --rendering-method mobile --rendering-driver vulkan \
  --export-release "HTML5 Fast" <site>/index.html

# Forward+ web export (rendering_method.web="forward_plus")
GRIT_JOBS=6 Fast_Godot_4.8.app/Contents/MacOS/Godot --path <project> \
  --rendering-method forward_plus --rendering-driver vulkan \
  --export-release "HTML5 Fast" <site>/index.html
```

Re-exported mobile PCK: **90 `SceneForwardMobileShaderRD` variants** and
`requirements.cfg` (textures=12 / samplers=16 / storage_buffers=10 /
storage_textures=6 / uniform_buffers=3). Browser `[PERF] create` `baked=` went
**82 → 348**; Safari's 47 s load frame became ~14 s (plus a 9.5 s probes frame)
and gameplay started at ~25–34 s instead of minutes.

**Guards added to the patch stack (so it cannot silently regress).**
- `platform/web/export/export_plugin.{h,cpp}` (layer `0003`):
  `EditorExportPlatformWeb` now implements `get_export_option_warning()` and
  **refuses to export** (`EXPORT_MESSAGE_ERROR` + `ERR_INVALID_PARAMETER`) when
  `shader_baker/enabled` is set and the editor's rendering method differs from
  the project's web renderer, telling the user to export with
  `--rendering-method <web renderer>`. PC/macOS/Apple-embedded export platforms
  already had the equivalent warning; web was missing it.
- `drivers/webgpu/rendering_device_driver_webgpu.cpp` (layer `0004`): after the
  first 16 `SceneForward*` shaders, if none carried baked WGSL the driver warns
  that the PCK was probably baked for another renderer and to re-export with
  `--rendering-method`, so a mis-baked build is diagnosable from the console.
  Verified with the rebuilt editor (2026-11-29 13:48): a Forward+ export of the
  Forward Mobile project now exits with `ERROR: Export: The editor is using the
  "forward_plus" renderer, but this web export will run the "mobile"
  renderer...` and writes no artifacts, while the matching
  `--rendering-method mobile` export proceeds normally (90
  `SceneForwardMobileShaderRD` variants baked).

**Verification.** The regenerated bundle applies to a pristine `7c97c29779`
checkout (`/tmp/applytest-manifest`, **1,792 paths**) and re-diffing every layer
reproduces all 8 patches **byte-identically** (`0003` 50,217 B, `0004`
896,501 B, `0007` 3,542,368 B; `0007`'s +76 B is only editor-generated
`test_project/.godot` cache noise). Chrome for Testing 158 (WebGPU/Metal,
960×540, threads): correctly-baked build's steady-state firing burst is clean
(one >100 ms frame in 8 s). Safari 27.2 / Apple M5, single tab, quiet machine:
load and burst numbers above.

**Site artifact.** `/Users/orangetek/site` (the Web Server app's `root_dir`,
served publicly as `godotexamples.com` on :8443 with COOP/COEP and
`Cache-Control: no-store`) was replaced at **2026-11-29 15:22** with the
**threads=yes Forward Mobile export of the final stack**, i.e. the
specialization-`override` bake + web ubershader gate from the "Forward Mobile
WebGPU: baked `override` constants + no ubershaders" section, on top of the
earlier bake-renderer fix and the TPS web pointer-lock fix: `index.wasm`
51,165,051 B sha256
`cda30a4042e4f3ddcf6225cd854540ee58fffb3e1353003e8a9290bbb7cb66d8`,
`index.pck` 757,255,464 B sha256
`c79c597449fb692f76ee41f65c5424ffb2cdf94c8233a4828b6d24d85ee46927`.
The PCK packs 128 webgpu shader-cache files including 90
`SceneForwardMobileShaderRD` ones (all specialization-complete, `@id(N)`
overrides), so the `[PERF] create` line reports `spec_modules=0`,
`overrides≈500` and `tint=1/9x ms` (was `spec_modules=1006`, `tint=580/27.9 s`,
`overrides=0` on the previous 13:45 build). Verified over HTTP with
COOP/COEP in Chrome for Testing 158 (headless single-process, wrapper-driven
PLAY): full level, 0 GPU validation / 0 shader errors, no `spec_modules`.
The previous 13:45 build is backed up in `/tmp/site-override-backup/`; the
bake-fix-only build (13:27) is in `/tmp/stutter/site-bakefix-backup/`, the
mis-baked 10:48 build in `/tmp/stutter/site-broken-backup/`.

### TPS demo: pointer lock on the web (2026-11-29)

**Symptom.** On the web the mouse was sometimes not captured after a slow level
load, so the camera stayed frozen and the cursor roamed the page.

**Root cause.** Browsers require pointer lock to be requested inside a *user
gesture* (transient activation). The web export here is `threads=yes`, and the
threaded platform defers DOM input processing to the engine loop, so a
`Input.set_mouse_mode(MOUSE_MODE_CAPTURED)` from the menu's click handler runs
seconds later: Chrome DevTools tracing of the PLAY click showed
`navigator.userActivation.isActive=true` during the DOM event but
`isActive=false` when the engine finally called `requestPointerLock()` ~2.7 s
later, producing `pointerlockerror`. The same applies to the player scene's
`_ready()` capture. A non-threaded build can pass because its DOM callbacks run
on the engine thread.

**Fix (TPS demo project, not the patch stack).** Add a DOM-level capture helper
(`menu/menu.gd`, installed via `JavaScriptBridge.eval` at startup): capture-phase
`mousedown`/`keydown` listeners call `canvas.requestPointerLock()` synchronously
when `window.__tpsMouseCapture.want` is set, i.e. while a real input event is
being dispatched. The menu sets `want=false` and releases the capture when it
loads (so the UI has a cursor); PLAY (and the player scene) set `want=true`, so
the first click in gameplay acquires the lock (a key press also asks for it
from inside the keydown handler; the click path is the browser-verified one) —
no stale-gesture rejection possible. `player/player_input.gd` keeps a `capture_mouse()` retry and
shows a "Click to capture the mouse" hint while
`Input.get_mouse_mode() != MOUSE_MODE_CAPTURED` (Esc/tab-switch releases), and
`_input` re-captures on the first press.

The exact demo-side diff is archived in `docs/tps_web_pointer_lock.patch`
(apply with `patch -p1` inside the demo project; it touches only
`menu/menu.gd` and `player/player_input.gd`).

**Verification (headed Chrome for Testing, CDP trusted input).**
`requestPointerLock` now fires with `userActivation.isActive=true`; the lock is
held through gameplay, `document.exitPointerLock()` releases it, and the next
click recaptures it (the pointer-lock cooldown after an explicit release is
~1.25 s in Chrome). Key-driven requests can be rejected in automation with
`WrongDocumentError`, so the click path is the one to rely on/test. (Headless Chrome has no pointer lock at all, and the
`--enable-unsafe-webgpu` flag is unsupported/no longer needed on Chrome 158, so
the verification harness drops both.)

**Remaining cost — FIXED 2026-11-29.** Even correctly baked, WebGPU Forward
Mobile compiled many pipelines at first sight because its pipeline key carries
per-material/per-instance specialization bits (multimesh flags, projector/decal
mipmaps, lightmap bicubic, material debanding, shadow-sample counts): load ≈ 252
pipelines (12.6 s) + 470 specialized modules (12.2 s) + Tint (5.8 s) on Safari,
plus 0.5–4 s hitches on later material bursts. Both dominant costs are now
removed: the baker emits WGSL `@id(N) override` declarations (pipeline creation
passes the constants, no per-specialization Tint) and the mobile ubershader
fallback is disabled on web (it is pure overhead there because pipeline
compilation is synchronous). See "Forward Mobile WebGPU: baked `override`
constants + no ubershaders (2026-11-29)" below for the change and the measured
A/B. Pipeline prewarm turned out not to be needed: with the override path,
~500 render pipeline creations cost ≈11 ms of engine time and the level starts
at 59-60 fps without hitches. Measured in the verification table below: the
override bake accounts for ~65 s and the ubershader gate for ~32 s of the
~97 s reduction.

### Forward Mobile WebGPU: baked `override` constants + no ubershaders (2026-11-29)

**Status.** Implemented in patch `0004` and verified end-to-end (editor bake →
web export → browser run, 0 GPU validation errors, 0 shader errors, 59-60 fps).
Trigger: the per-material specialization cost measured in the Forward Mobile
bake section above (item 18).

**A. Bake WGSL `@id(N) override` declarations instead of re-running Tint per
specialization.**
- `spirv_preprocess::prepare_for_tint(p_bytes, p_freeze_spec_constants)` gained a
  mode that keeps the `SpecId` decorations: Tint's SPIR-V reader then lowers each
  specialization constant to a WGSL `override` declaration instead of folding
  its default value. The frozen mode (default) is byte-identical to before.
- New `spirv_preprocess::has_spec_constants()` (does this module have anything to
  specialize?) and `spirv_preprocess::scan_override_risks()` (mirrors Tint's
  `EmitSpecConstants` support: unsupported `OpSpecConstantOp` opcodes, `SpecId`
  on computed/composite spec constants, non-scalar spec constants and
  `WorkgroupSize` constant expressions abort Tint, so those modules must stay
  frozen). `scan_tint_risks()` still runs.
- `RenderingShaderContainerWebGPU::_set_code_from_spirv()` bakes every stage of a
  container with the SpecIds preserved when possible, and sets a new
  `HEADER_FLAG_WGSL_SPECIALIZATION_COMPLETE` bit in the container header (also set
  for modules that have no specialization constants at all — nothing to
  specialize). If ANY stage cannot be baked that way, the whole container falls
  back to the frozen bake and the flag stays clear: mixing frozen and override
  WGSL in one shader would be incorrect because the driver picks the path per
  shader. `WGPU_NO_OVERRIDE_BAKE=1` in the exporting editor's environment forces
  the old frozen bake, for A/B testing a single build.
- The driver uses the container flag as the authority (the old `@id(` text sniff
  could not distinguish "Tint dropped unused constants" from "baked frozen").
  Specialization-complete shaders pass their constants through
  `WGPUVertexState`/`WGPUFragmentState`/compute `constants` and reuse the base
  modules; everything else keeps the legacy patched-SPIR-V re-translation path
  (unbaked variants, frozen fallbacks, containers from older PCKs). The
  per-stage `stage_override_ids` filter and the Safari unreferenced-override
  workaround from the naga era are unchanged.
- `[PERF] create` now reports `overrides=<count>` (pipelines specialized through
  pipeline constants) next to `spec_modules` so a build's path is visible.

**B. No mobile ubershaders on web.** `RenderingDeviceDriverWebGPU::
get_driver_workarounds()` returns `disable_ubershaders = true`. Browser pipeline
creation is synchronous (`PipelineHashMapRD::compile_pipeline()` already
compiles on the render thread under `WEB_ENABLED`), so the ubershader fallback
never covers a background compile: when the ubershader is requested the
specialized pipeline has already been created synchronously, and the ubershader
variant is an extra shader module + pipeline per draw variant. The Forward
Mobile renderer then uses one synchronous specialized compile per new pipeline
instead of a specialized compile plus an ubershader compile.

**Measured A/B (TPS demo, Forward Mobile, nothreads export, Chrome for Testing
158 / WebGPU-Dawn-Metal, headless single-process, 960×540).** The same project
and the same baked shader-cache tree were used for all three runs; a wrapper
page dispatches the PLAY click 30 s after load (synthetic DOM mouse events reach
Godot's canvas handler). "Gameplay at" = first frame with >1000 draws after the
process started; ~30 s of that is the wrapper's fixed click delay.

| run | spec-constant bake | ubershaders | shaders | baked stages | spec modules | Tint | render pipelines | overrides | gameplay at |
|---|---|---|---|---|---|---|---|---|---|
| A: frozen | frozen | off (patched driver) | 132 | 208 | 1006 / 46.2 s | 580 / 27.9 s | 521 / 63.9 s | 0 | +103 s |
| B: overrides | `@id` overrides | off (patched driver) | 132 | 208 | 0 | 1 / 77 ms | 523 / 11 ms | 505 | +38 s |
| C: overrides + ubershaders | `@id` overrides | on (unpatched driver) | 201 | 346 | 0 | 1 / 88 ms | 727 / 12 ms | 709 | +70 s |

(Counters are cumulative from the engine's `[PERF] create` line. A→B isolates
the override bake: ≈65 s less time to gameplay, 1006 → 0 spec modules,
580 → 1 Tint conversions. C→B isolates the ubershader gate: ≈32 s less time to
gameplay, 69 fewer loaded shader variants and 204 fewer render pipelines.
The true pre-change configuration (frozen bake *and* ubershaders) was not
re-run; it is A plus C−B's ubershader cost, i.e. ≈135 s.) All three runs:
0 `GPUValidationError`, 0 shader errors, 59-60 fps in gameplay.

**Caveats.**
- The win requires a container that was *baked* with the overrides. A fresh
  export only bakes the material/shader versions the exporting editor
  instantiated (the export cache under
  `<project>/.godot/exported/<hash>/shader_baker/` accumulates coverage across
  runs and is merged into the PCK, which is how mature projects get full
  coverage). Variants without a baked container are compiled at runtime and take
  the legacy path — visible as a non-zero `spec_modules` count; the above
  baseline table shows what that costs. The low-coverage test project used to
  smoke-test the bake reports `spec_modules=14` from exactly those two
  runtime-compiled variants.
- The override bake writes slightly larger WGSL into the PCK (frozen WGSL folds
  constants away): TPS mobile PCK 757,186,328 → 757,255,464 B (+69 KB).
- The browser still compiles one pipeline per specialization — that work is
  unavoidable; the change removes the *engine's* per-specialization Tint
  translation and the second (ubershader) pipeline per variant.
- `WGPU_NO_OVERRIDE_BAKE=1` is bake-time only (editor environment); it does not
  affect the runtime.

### WebGPU hitch diagnostics (2026-11-29)

Opt-in instrumentation for "where do the pauses happen, and how does it compare
with Forward+?" (added to patch `0004`/`0005`; off by default):
- `[PERF] fps=...` gained `frame_max=<ms> avg=<ms> hitch>20ms=<n>/s
  hitch>40ms=<n>/s` — wall-clock frame time between render segments, so a
  single 500 ms stall is visible even though the 1 s FPS average stays at 60.
  It also reports `Submits/f=<n>` and `Replay/f=<n>` (actual
  `wgpuQueueSubmit` calls and render-pass command-replay batches per frame;
  Forward+ used to issue ~22 submits and ~21k wasm->JS command calls, the
  batching described in `WEBGPU_FORWARD_PLUS_PERF.md` brings that to 2 submits
  and ~22 replay calls — see that document).
- `[HITCH] f=<frame> dt=<ms> pso=+<n> specmod=+<n> mod=+<n> bg=+<n> passes=<n>
  draws=<n> tint=+<ms> ringOF=+<n> passFlush=+<n>` for every frame slower than
  `rendering/webgpu/hitch_log_ms` (0 = disabled). The counters attribute the
  frame that just ended to render pipelines created (`pso`), specialized shader
  modules (`specmod`), shader modules (`mod`), bind groups (`bg`), passes,
  draws, Tint milliseconds (`tint`) and push-constant ring flushes/overflows.
- `debug/settings/frame_profile=true` (project setting; web builds have no CLI)
  enables the existing per-phase `[FRAME]` breakdown for frames over 40 ms
  (`phys/proc/sync/scene_upd/particles/probes/viewports/canvas/end_frame/tail`
  plus per-frame `tex`, `buf`, `bg`, `pso`, `mod`, `submit` counts). The phase
  markers and the driver counters are now wired together (the driver previously
  never bumped the FrameProf counters, so `[FRAME]` always printed zeros).

**Measured with the instrumented TPS builds** (Chrome for Testing 158 /
WebGPU-Dawn-Metal, headless single-process, same walk-around harness that clicks
PLAY and walks/fires for ~2 min; the builds differ only in renderer — both
nothreads, both baked by the current stack):
- Forward Mobile: the override bake holds — `spec_modules=0`, `tint=1/79 ms`,
  506 pipeline-constant specializations at load; steady-state gameplay is
  59-60 fps, `frame_max` 19-21 ms, with **no** `[HITCH]` over 40 ms after the
  first ~2 s. The first seconds after the level appears contain the remaining
  stalls: 490 ms frame in `viewports` with **no** engine churn (browser-side
  first-use pipeline/shader compile), 355 ms (`pso=+1`), 46 ms (`pso=+33`),
  69 ms. Load/menu hitches: 863 ms (`pso=67 mod=92 tint=79 ms`), 238 ms
  (`pso=189 mod=82`), and the level-load frame 3.85 s (`probes` 2.0 s +
  `end_frame` 1.8 s, `pso=143`).
- Forward+ (web export with a *partial* bake cache in this test: 194 of 1558
  requested stages baked): much heavier load — one 22.3 s frame
  (`tint=8.9 s`, `specmod=+396`, `mod=+622`, `pso=+213`), then gameplay at
  59-60 fps whose first-second stalls are runtime Tint/specialized-module
  creation (392 ms and 427 ms frames with `tint≈270 ms`, `specmod=+4/+36`)
  rather than browser pipeline compiles. A fully baked Forward+ PCK removes
  those Tint stalls and leaves only the same browser-side pipeline compiles as
  Forward Mobile.

**Conclusion.** With the override bake in place, the remaining user-visible
pauses are browser-side pipeline compilation at first use of a new
material/instance specialization (350-500 ms per pipeline in Chrome/Metal;
Safari's per-pipeline cost is 50-130 ms but it creates more of them), plus the
level-load probe/GPU-sync phases. Engine-side Tint/specialized-module work is
gone for baked Forward Mobile (`spec_modules=0`). Forward+ as exported in this
test still pays runtime Tint because its bake cache was incomplete — that is
the pre-existing bake-coverage issue, not a renderer difference.

**Diagnostic builds served from the live site** (2026-11-29): the same threaded
baked configuration as the published site plus the two diagnostic settings, at
`/diag-mobile/index.html` and `/diag-fp/index.html` (landing page `/diag.html`);
they log the lines above to the console. `/diag-mobile/` was **refreshed
2026-11-29 17:41** with an export from the rebuilt editor (the verified
`index.pck` sha256 `4a54aac0…` / `index.wasm` `d68c8c42…`, served over HTTP with
`Cache-Control: no-store`, COOP/COEP); `/diag-fp/` is unchanged (15:53 build).
Remaining fix candidates for the
browser-side pipeline compiles: (a) prewarm the per-material/per-instance
pipelines during the loading screen (the engine already has the surface-cache
prewarm path, which currently only compiles ubershader variants), (b) create
pipelines with `wgpuDeviceCreateRenderPipelineAsync` (available in the
emdawnwebgpu port) and draw the baked ubershader variant until the specialized
pipeline is ready, so compilation happens off-frame, and/or (c) move
instance-dependent specialization bits (multimesh flags, light/projector/decal
counts) into the ubershader-style push-constant path so they stop creating new
pipeline permutations during gameplay.

### Shader compiles at export: the stale staged editor was the gap (2026-11-29)

**Symptom.** A Forward Mobile capture from a TPS HTML5 Fast export made with the
previously installed editor logged `[PERF] create: ... tint=99/4768ms baked=0
precompiled=40 disk=984 spec_modules=1506/9052ms overrides=0` and `[HITCH]`
lines with `tint=+27..232 ms` / `specmod=+N` throughout gameplay: 77 frames over
40 ms in ~80 s, worst 3.85 s (level load), with 40-900 ms stalls recurring while
playing.

**Root cause.** The staged/installed editor was the 13:48 build
(`cb5803fd…`), which predates the Forward Mobile override bake
(`5c404c92e5e`). Its shader baker stores frozen SPIR-V and no container WGSL, so
the (already current) web runtime had to Tint-translate and specialize every
shader at runtime — exactly what the override bake exists to prevent. Grit
rebuilds the web template from the toolchain engine source on demand, so the
runtime side already had the fix while the PCK did not; nothing failed until the
`[PERF] create` counters were read.

**Fix (2026-11-29 ~17:36).** Rebuilt the editor from the current stack
(`41848c71f81` on top of `edcc56dd97b`) in the `/tmp/godot48-rc1` worktree with
`tools/build-editor.sh`, staged it to `out/editor-staging/Fast_Godot_4.8.app`,
installed it in `~/Applications`, and re-exported the TPS HTML5 Fast Forward
Mobile build with `--rendering-method mobile --rendering-driver vulkan`. The
staged web-template zips were refreshed from the toolchain build
(`69167fca…` threaded / `72fa64f2…` nothreads) and `BUILD.txt` is refreshed.

**Verified export** (`/tmp/verify-baked2`): `index.wasm` 51,166,761 B sha256
`d68c8c42…` (version `4.8.rc.custom_build.7c97c2977`, the same template as the
current diag builds); `index.pck` 757,473,256 B packs 906
`SceneForwardMobileShaderRD` containers with **1,188 `@id(` override
constants** (0 Forward+ shaders) and `requirements.cfg` textures=12. Browser
`[PERF] create`: `shaders=132/606/238 ms tint=1/92 ms baked=208 precompiled=5
disk=0 spec_modules=0/0 ms render_pipelines=518/11 ms compute_pipelines=50/0 ms
overrides=500` — all shader translation/specialization is now an export-time
cost.

**Measured gameplay** (Chrome for Testing 158, headless single-process,
Dawn/Metal, fresh profile, 133 s capture, 97 s of gameplay): 59–60 fps,
`frame_max` ≈ 20 ms between stalls; 15 `[HITCH]` lines total — the level-load
frame 4.1 s (`probes` 2.35 s + `end_frame` 1.76 s, `pso=144`), one 380 ms
first-use browser pipeline compile (`pso=+1`), 242 ms at load, and 167/153/100 ms
— then clean. That replaces the 77-stall profile above.

**Residual, cannot be moved to export.** WebGPU exposes no serialisable
pipeline cache: Dawn/Metal compile inside the `createRenderPipeline` JS call at
load and on the first use of each new pipeline, and that is the only in-gameplay
compile cost left. The candidates listed above remain the way to move it to
load: prewarm during the loading screen (a pipeline-warm manifest baked at
export) and/or `wgpuDeviceCreateRenderPipelineAsync` while drawing an ubershader
variant.

## Open issues / next steps

1. ~~**MSAA flicker**~~ — **RESOLVED** (see the section above). Root cause was
   the WebGPU push-constant ring overflowing mid-frame; the flush broke the
   in-pass MSAA resolve. Fixed by an 8 MB ring (plus a one-shot warning).
2. **Push-constant ring flush — HARDENED 2026-11-26**, browser-checked by the
   owner ("the TPS export works fine").
   Flushes now happen only between passes (`_ring_pass_boundary()`), never from
   inside one, so a mid-frame submit can no longer interrupt an in-pass MSAA
   resolve. The whole-frame case that caused the flicker is fixed; residual is a
   single pass needing >32768 slots, which hits the old warned fallback
   (`RingOF`). Verify with `rendering/webgpu/debug_frames`: `passFlush` may be
   >0 on heavy frames, `ringOF` must stay 0.
3. **LightmapGI/GI probes**: **FIXED 2026-11-28** — dynamic objects were fully
   shadowed on WebGPU because the driver replaced Godot's comparison sampler with a
   `Less` dummy sampler (see the section above); patch `0004`. Probe capture now
   matches native pixel-for-pixel in the controlled Forward+ repro. The old
   "positional-shadow coverage on the fully lightmapped TPS scene differs (web
   brighter)" residual was **resolved 2026-12-01 by the shadow-atlas scissor fix**
   (`f0b6b64eb38`): post-fix web vs native on the lightmapped TPS level is
   0.0229/255 mean abs, 0.032 % of px — capture-noise equivalence (see the
   LightmapGI section's "Residual — resolved" paragraph).
4. **Perf comparison**: 4.8 TPS stats - shaders=168/607/247ms, tint=370/13.7s,
   baked=280, spec_modules=788/27.5s, render_pipelines=409/34s,
   draws/frame ~1750, fps 60. The 4.7.2 stack is no longer buildable from this
   repo, and the archived table in `WEBGPU_DRIVER_MIGRATION.md` compares the
   komm64/4.7 driver, not the 4.7.2 stack — treat the 4.8 figures above as the
   baseline unless an old 4.7.2 build turns up.
   **2026-11-30 — steady-state Forward+ gap measured and mostly closed.** The
   web build is CPU-submission-bound (~21k WebGPU API calls/frame; 22
   `queue.submit` calls/frame), not GPU-bound. Four changes landed:
   (a) mid-frame submits deferred into one `wgpuQueueSubmit` per frame
   (22 -> 2 submits/frame, `Submits/f` in `[PERF]`);
   (b) Forward+ instance-buffer flushes trimmed to the used byte range
   (2.17 -> ~0.85 MB uploaded/frame);
   (c) the hot render-pass encoder calls are recorded as a compact command
   stream and replayed by ONE JS call per pass (`EM_JS`
   `godot_webgpu_replay_render_pass`, ~21k wasm->JS command calls
   -> ~22 replay calls/frame, `Replay/f` in `[PERF]`);
   (d) engine `buffer_update()` staging uploads are coalesced per destination
   buffer until the next submit (63 -> ~6 `queue.writeBuffer` calls/frame,
   `WBuf/f` in `[PERF]`).
   Paired A/B in one browser session (vsync off, alternating builds):
   **960x540 139.7 -> 158.9 fps** (main-thread busy p50 6.98 -> 6.15 ms,
   -12 %) and **1920x1080 84.8 -> 91.2 fps** (11.39 -> 10.33 ms), 0 validation
   errors, frames pixel-similar. That is ~1.0-1.2 ms/frame of CPU recovered
   versus the pre-change build. A second experiment in the same document:
   turning SSAO off in the TPS project defaults is worth ~+8 % fps at 1080p
   (GPU-side). Follow-up diagnostics there: (i) duplicating ~2.2 MB/frame of
   upload traffic showed **no** measurable regression, so the push-constant
   ring's 1.33 MB/frame is not a bottleneck and no interface redesign is
   warranted; (ii) per-pass instrumentation shows a TPS gameplay frame is ~28 %
   depth prepass + ~47 % shadow atlas + ~28 % colour pass (5 420 draws), and an
   experiment with the prepass actually removed (both force paths off, SSAO off)
   cut draws to ~4 000 (−26 %) and raised 1080p from 94.2 to **137.8 fps
   (+46 %)** — the big remaining lever for web, conditional on the scene not
   using SSAO/SSR/SSIL/contact shadows/stencil (project setting
   `rendering/driver/depth_prepass/enable=false`). The TPS demo itself also had
   a settings bug that re-enabled SSAO even when the menu was set to "Disabled"
   (non-chained `if` → `elif` in `menu/settings.gd`); with that fixed,
   SSAO-off + prepass-off was verified end-to-end (`draws/f` 5 411 → 4 026,
   `RP/f` 22 → 21). A replay-loop `getJsObject()` cache was tried and measured
   neutral (reverted).
   Details, per-call attribution and the remaining levers are in
   `docs/WEBGPU_FORWARD_PLUS_PERF.md`; the diff is
   `docs/webgpu_forward_plus_perf.patch`, now folded into the patch stack
   (`patches/0004-webgpu-driver.patch` + `patches/0005-engine-renderer-patches.patch`)
   and applied to `/tmp/godot48-rc1` and the toolchain engine source.
5. The **4.7.2 stack is dropped** (2026-11-26): one toolchain, one engine line.
   No fixes are mirrored there; `patches/4.7.2` is frozen for history only
   (`origin/4.7.2` = `d8cb1fd77c`; the stale local `fresh` branch that pointed
   there was deleted 2026-11-28).
6. Bake-time noise: `Index p_pass out of bounds (draw_passes.size() = 1)` for
   particle shaders and a few leaked particle shader RIDs at editor exit; the
   exported build is unaffected so far.
7. `~/notarize-work/Fast_Godot.app` is an old 4.7.2 Developer-ID build with the
   stock icon; a Dock tile pinned to it shows the old icon. Either re-pin
   `~/Applications/Fast_Godot_4.8.app` or re-sign a refreshed copy.
8. ~~**Release/tag consistency**~~ — **FIXED, then RETIRED 2026-11-26.** The
   source asset was correct but the tag pointed at `d8cb1fd77c` (the 4.7.2
   tree); it was re-cut to a parentless snapshot of the `834c3d4fc2` tree
   (`35e42f7d`). Once the bootstrap stopped using it, the whole release was
   deleted (`gh release delete 4.8-beta5-source --cleanup-tag`), so neither
   ref nor asset exists on `origin` anymore. Only editors built before the new
   bootstrap used it.
9. **Toolchain bootstrap integrity**: the source step pins its inputs by commit
   and ref (`patches/upstream.lock`'s `godot_commit`, patch branch `4.8-rc1`,
   previously tags `4.8-rc1`/`4.8-beta5`) and applies
   them with system git, but nothing verifies the downloaded tarballs beyond
   HTTPS, and the patch **branch is mutable** (force-pushable; all tags were
   deleted 2026-11-28, so the branch tip is the only stack pointer). A silently
   moved branch changes what fresh installs build. Pinning the stack by commit
   inside the editor build is awkward (the commit containing the provisioner
   only exists after the build), so the practical guard is: never force-push
   the `4.8-rc1` branch silently, and keep the provisioner validating the
   resulting tree.
10. **Forward+ on WebGPU — WORKING, with limits (2026-11-27).** TPS boots and
    renders the full level at ~60 fps with zero validation errors; MSAA 4x, TAA,
    FSR 1 and FSR 2 were verified too (see the Forward+ and FSR sections).
    **SDFGI is enabled on WebGPU** (tag `529407b9fc`; browser-verified
    2026-11-27 17:19 on the TPS Forward+ export with volumetric fog off: 60 fps,
    0 GPU validation errors, 0 shader errors). The packed formats were replaced
    with RGBA16F light-cascade/lightprobe storage+sample textures
    (`SDFGI_LIGHT_FLOAT`), the occlusion texture is replaced by a dummy float
    3D binding with occlusion disabled, the SDF pipelines on attachment-only
    drivers are compiled against a colour framebuffer with an explicit colour
    pass, and the GI process MODE_SDFGI binding needs an integer
    `voxel_gi_buffer` default plus a driver-side pin of binding 28 to the
    integer sample type (Tint drops that unused declaration). The visual
    difference seen earlier when comparing the native editor SDFGI with HTML5
    was **volumetric fog**, not SDFGI: the TPS demo now leaves volumetric fog
    off on WebGPU, and with fog off the HTML5 palette matches the native
    editor. Remaining differences: SDFGI occlusion is disabled, and the
    editor's packed light path is not bit-identical to the RGBA16F path.
    Forward+ bake is ~1524 stages (~3-6 min).
11. **MSAA/depth sampler bindings + TAA (2026-11-27, later) — FIXED.** A
    real-Chrome run with MSAA enabled failed bind-group creation on
    `ResolveShaderRD` (`Filtering sampler ... NonFiltering`); combined
    sampler+texture layouts stored only the texture half, so the driver now
    records `WGShader::sampler_binding_types` and enforces it at creation and in
    cross-shader rebinds. TAA's RG16F previous-velocity buffer (no WebGPU storage
    format) was changed to RGBA16F. Both re-verified with 0 validation errors.
12. **Stack/artifact stamp (final, 2026-12-01 14:00; superseded by the 2026-12-02 parity artifact refresh — current hashes are in the Environment snapshot rows).** The current stack is the rc1 rebase
    (`/tmp/godot48-rc1` at upstream `7c97c29779`) with the 2026-11-30 Forward+ steady-state
    perf changes (`4782fd20133`), the 2026-12-01 realtime-shadow scissor fix
    (`f0b6b64eb38`) and the **pmndrs-temporal milestone-2b mode-7 delta + F1/F2/F3 review
    fixes** (uncommitted working-tree delta; bundle `0004` 942,722 B / `0005` 6,461,092 B,
    1,812 changed paths / 1,817 layer paths, round-trip byte-identical). Artifacts all report
    `4.8.rc.custom_build.7c97c2977`: staged/installed editor sha `d001ec22…` (built 16:06),
    nothreads template zip `ff1485b9…` (wasm `85d5f6dd…`), threaded template zip `203c723a…`
    (wasm `91fdd58b…`), and the published site written 16:07 (wasm `979091f3…`, pck
    `2bcfa8ee…`, unbaked, both pmndrs buttons) — **all consistent and verified on native and
    HTML5** (native modes 6/7 at 165 fps with 0 errors; HTML5 mode 7 with 0 validation
    errors). This is the final artifact stamp: mode 7 stays opt-in (no shipped preset selects
    it), the owner verified it shows no ghosting (2026-12-01), and the F4 textured-sky
    rotation limitation remains a documented follow-up. If a
    distinct version stamp is wanted, commit the stack changes in the build tree and rebuild
    (see the `GODOT_VERSION_HASH_OVERRIDE`/`version_hash` note at the end).
13. **WebGPU-native upscaler (pmndrs/upscaler) — milestone 1 (spatial) DONE and
    shipped (mode 6); milestone 2b (temporal) IMPLEMENTED 2026-12-01, PENDING
    OWNER REVIEW, opt-in mode 7.** The recovered + extended temporal path now has
    the four required 2b pieces (reactive mask from the pre-tonemap alpha,
    shading-change detector, camera-cut reset, deterministic jitter/velocity
    validation with guide debug views and a ground-truth A/B harness), runs on
    real TPS content with 0 validation errors and no fps regression, and shows no
    ghosting in automated same-frame A/Bs — but **the owner's subjective browser
    review is the shipping gate** and TPS particle/explosion content was not
    exercised. An independent review then found and fixed three real defects
    (F1 inverted x-jitter -> half-pixel horizontal misalignment; F2 shading-change
    prime not re-armed while the detector was off; F3 first-frame spurious camera
    cut from uninitialised `prev_cam_*`), all verified by A/B before/after. **Known
    limitation: textured-sky ghosting under continuous camera rotation (F4) is still
    present** (3-5x worse than spatial/bilinear, sky-region error 8.42/255) and needs
    a sky motion-vector/reprojection path or rotation-driven history damping.
    Measured on the owner's 165 Hz display (TPS, render scale 0.375): at a 1600x1000
    window both mode 7 and spatial mode 6 hold 165 Hz (mode 7 pays a one-time
    170-330 ms first-use compile hitch), while at a 2560x1440 window temporal costs
    ~+2.0-2.4 ms/frame (117 fps / 8.51 ms vs spatial 155-163 fps / 6.1-6.5 ms). So
    temporal is a **quality mode whose cost is display-size dependent**, free against
    the cap at ~1080p-class output and below 165 Hz at 1440p-class output. Remaining
    before shipping: owner review (live review build),
    particle/transparency content on real scenes, the F4 sky path, and the
    fixed-camera quality A/B. See the "pmndrs/upscaler milestone 2b (temporal) —
    implemented 2026-12-01" section.
14. **Web occlusion culling is enabled but shows no TPS win (2026-11-28).**
    Patch `0003` compiles the raycast/Embree module into web builds, so
    `use_occlusion_culling` is honoured and the build-time warning is gone
    (verified). On the TPS test camera the measured yield is **zero** (0 culls,
    draws unchanged; the occluder never fully covers an instance AABB) — a
    scene with genuinely occluded geometry still needs a benchmark, and the
    Embree memory cost (+1.18 MB wasm and runtime memory, upstream's reason for
    disabling it) should be watched on large scenes. See the web-platform
    section.
15. **Web `threads=yes` — FIXED and browser-verified (2026-11-28), opt-in.**
    Threaded templates boot and play the TPS level on both the beta and rc1
    stacks (59-60 fps VSync, 0 GPU/shader/worker errors; uncapped 131.3 fps on
    rc1 threaded, 137.3 vs 124 fps single-threaded on the beta stack). Fixes:
    upstream pthread flags restored in `platform/web/detect.py` (`-pthread` +
    `PTHREAD_POOL_SIZE=Module['emscriptenPoolSize']||8` + `MAXIMUM_MEMORY=2048MB`;
    the legacy `-sUSE_PTHREADS`/pool=0 scheme caused the startup wedge) and
    `can_create_resources_async()` returns false under `WEBGPU_ENABLED` so
    threaded resource creation goes through the render server command queue on
    the render/main thread. It stays opt-in because it needs COOP/COEP hosting
    for `crossOriginIsolated`; the shipped preset keeps
    `variant/thread_support=false`. Do not advertise threads as universally
    available, and note threaded gains only matter above 60 Hz or in CPU-heavy
    scenes. See the web-platform section.
16. **4.8-rc1 rebase follow-ups (2026-11-28).** The base is an upstream master
    rc-state commit that upstream has **not tagged** (`7c97c29779`, "Bump
    version to 4.8-rc"; no `4.8-rc1` git tag upstream — "4.8-rc1" is our name).
    When upstream cuts a real tag, re-pin `patches/upstream.lock` and regenerate
    the stack. The GitHub repo **default branch** was switched from `4.8-beta5`
    to `4.8-rc1` on 2026-11-28 (`gh api -X PATCH repos/2maac/fast-godot -f
    default_branch=4.8-rc1`; remote `HEAD` now resolves to the `4.8-rc1` tip).
    The `4.8-rc1` branch is pushed (rebase stack commit `76d82e9993`; tip
    `ac4e214f066` after the 18:31 fix commit); **all tags were deleted on
    2026-11-28**, so the bootstrap fetches the branch archive
    (`refs/heads/4.8-rc1`). Fresh bootstrap was verified end-to-end on an
    isolated HOME with `GRIT_ENGINE_PROBE=1` (`/tmp/grit_engine_probe4.log`):
    *"Grit: prepared engine source from Godot 7c97c297793c + 4.8-rc1 patches"*
    followed by *"engine probe ok"*. **Re-verified 2026-11-28 ~13:37 after the
    tag deletion, from the branch archive** (`/tmp/grit_engine_probe5.log`,
    HOME `/tmp/grit-probe-tagfree`): the same two lines, and the prepared
    tree's provisioner contains the `refs/heads/4.8-rc1` URL. `BUILD.txt`
    was refreshed for the tag-free rebuild at 13:25:32. The new `tint_cli` host shims are minimal by
    design — if
    `spirv_preprocess.cpp` starts using more of `String`/`OS`, extend the shims
    rather than pulling in the full engine headers.
17. **Safari: Forward+ works (2026-11-29), owner-verified with the threaded +
    baked site build.** Requires the 44-texture clustered gate (patch `0005`)
    and the per-stage storage-limit requests in `engine.js` (patch `0003`); the
    TPS demo defaults were changed to bilinear scaling, no AA and LightmapGI
    (external test project). Threading and baking are what the owner verified;
    threads need COOP/COEP hosting. Historic: before these fixes Safari fell
    back to Mobile (`less than 48 textures per stage`), and relaxing the gate
    alone produced thousands of `setPipeline: invalid RenderPipeline` errors
    because Safari validates per-stage storage limits (9 > 8). The renderer
    gate is now data-driven: the 44-texture literal was replaced by
    `RenderForwardClustered::get_device_requirements()` + per-resource
    comparison against `RD::limit_get(...)`, with a baked per-project
    requirements manifest supplying the sampled-texture value (TPS: 26) and
    logging the other maxima; both Safari 27.2 and Chromium 158 were verified
    on the manifest build. Remaining: enforce the recorded per-stage
    sampler/storage requirements once requirements can be scoped to the
    shaders actually used, and refresh the staged web-template zips.
18. ~~**Forward Mobile WebGPU pipeline-compile cost after the bake fix (2026-11-29)**~~
    — **RESOLVED 2026-11-29** by baked WGSL `@id(N) override` declarations plus
    disabling the mobile ubershader fallback on web (both in patch `0004`); see
    "Forward Mobile WebGPU: baked `override` constants + no ubershaders" above.
    A/B on the TPS mobile build: spec modules 1006 / 46.2 s → 0, Tint
    580 / 27.9 s → 1 / 77 ms, gameplay start +103 s → +38 s with the ubershader
    gate in place (ubershaders on costs another ≈32 s: +70 s), 0 errors,
    59-60 fps.
    Pipeline prewarm during load was not needed (render pipeline creation drops
    to ≈11 ms once it no longer re-translates); it remains a possible
    optimisation for the browser's own per-specialization compiles.
    **Staged artifacts refreshed 2026-11-29 ~17:36-17:40** (was the open half of
    item 17): the staged editor and the `~/Applications` install are rebuilt from
    the current stack with the override bake (`396a74d9…`, boots
    `4.8.rc.custom_build.7c97c2977`), the staged web-template zips are the
    current toolchain builds (`69167fca…` threaded / `72fa64f2…` nothreads), and
    `BUILD.txt` is refreshed. A TPS Forward Mobile export from the rebuilt
    editor verifies `baked=208 overrides=497-500 spec_modules=0 tint=1/86-101 ms`
    (see "Shader compiles at export" above). The remaining browser-side pipeline
    compiles at load/first use cannot be moved to export — WebGPU has no
    pipeline-cache serialization — so prewarm/async creation remains the open
    optimisation. Engine-level follow-up: request pointer
    lock from the canvas `mousedown` DOM listener (library_godot_input.js) when
    the display server's wanted mode is CAPTURED, instead of relying on deferred
    input processing, so every threaded web project gets the same fix.

## Practical notes

- **Web pointer lock (2026-11-29)**: on the threaded web build, capture requested from GDScript can land outside the user gesture and be rejected. The TPS demo now installs a DOM-level helper (`window.__tpsMouseCapture`) that calls `canvas.requestPointerLock()` from the real `mousedown`/`keydown` event; set `want=true` while gameplay wants the lock and `false` in menus. Test with **headed** Chrome/Safari — headless Chrome does not support pointer lock at all, and `--enable-unsafe-webgpu` is unsupported on Chrome 158 (drop it).
- **Hitch diagnostics (2026-11-29)**: `[PERF] fps` reports `frame_max`/`avg`/
  `hitch>20ms`/`hitch>40ms`; set `rendering/webgpu/hitch_log_ms=40` in the
  project and `debug/settings/frame_profile=true` to get `[HITCH]` attribution
  lines and the per-phase `[FRAME]` breakdown (web has no CLI flags, so project
  settings are the switch — diagnostic builds only, the settings default off).
- **Shader-bake specialization overrides (2026-11-29)**: the WebGPU shader
  baker now bakes WGSL with `@id(N) override` declarations (the driver passes
  the pipeline's specialization as WebGPU pipeline constants) and marks the
  container specialization-complete; containers it cannot bake that way stay
  frozen and keep the legacy per-specialization re-translation. Set
  `WGPU_NO_OVERRIDE_BAKE=1` in the exporting editor's environment to force the
  frozen bake (A/B or bisection). `[PERF] create ... overrides=N` shows how many
  pipelines used the override path in a build; a non-zero `spec_modules` count
  means some shaders are unbaked/frozen.
- **HTML5 Fast shader-baking renderer rule (2026-11-29)**: the shader baker
  compiles the *editor's* active renderer, so export with `--rendering-method`
  matching `rendering/renderer/rendering_method.web` (Forward Mobile web ->
  `mobile`, Forward+ web -> `forward_plus`). The web exporter now errors out on
  a mismatch instead of shipping a mis-baked PCK, and the driver warns when a
  PCK has no baked WGSL for the active renderer. A correctly-baked Forward
  Mobile TPS build is what `/Users/orangetek/site` serves now.
- **Safari support (2026-11-29)**: Forward+ requires the 44-texture gate
  (patch `0005`) and the per-stage storage limits in `engine.js` (patch
  `0003`); the live site build is threads=yes + shader_baker with the TPS demo
  defaults set to bilinear scaling, no AA and LightmapGI. Threaded exports need
  COOP/COEP hosting; the demo's saved `user://settings.ini` overrides those
  defaults in existing browser profiles.
- Never run two exports concurrently (they used to stampede the machine; now
  serialized by the tint-cli lock, but still).
- Building/staging inside Dropbox triggers FileProvider/Spotlight churn; keep
  build trees outside Dropbox (`/tmp` or `~`), stage the final app only.
- Historically `patches/*` tag pushes were force-pushed (branch renamed
  from `4.7.2`/`4.8-beta5`); `.gitignore` on those branches must exclude `out/`
  or a 100 MB app binary gets committed and GitHub rejects the push.
- **The repository is tag-free since 2026-11-28**: every tag was deleted
  locally and on `origin` (`4.8-rc1`, the Godot reference tags and
  `up-4.7.2`). Refs are the two branches only — `4.8-rc1` (current) and
  `4.7.2` (history); verify with `git ls-remote origin`.
- **Editor builds made before 2026-11-28 ~13:25 embed the deleted tag URL**
  (`…/refs/tags/4.8-rc1.tar.gz`), so their first-use toolchain bootstrap now
  fails. Reinstall from the tag-free build (editor sha256 `9499ffae…`,
  `4.8.rc.custom_build.7c97c2977`, rebuilt 13:24:38) or patch the provisioner
  to the branch URL; existing toolchains on a machine keep working.
- The `4.8-beta5-source` release/asset was **removed 2026-11-26**. New builds
  bootstrap from Godot's repo + the current patch **branch** (`4.8-rc1`);
  editors built before the removal can no longer provision a fresh toolchain,
  so keep their existing toolchains or reinstall from a current build.
- **Keep the `4.8-rc1` branch pointing at the stack you ship**: fresh
  toolchain installs download it. The rebase stack commit is `76d82e9993`;
  docs commits and the 2026-11-28 18:31 fix commit (`ac4e214f066`) sit above
  it (patch `0001`'s provisioner fetches `refs/heads/4.8-rc1`). The old
  **`4.8-beta5` branch and tag were removed 2026-11-28**
  (last tag value `a7a5aefbe2`, the threads fix; earlier moves that day:
  `529407b9fc` → `91a0a3e8e4` → `cb0aa639c7` → revert stack). Never
  force-push the `4.8-rc1` branch silently — its tip is the patch-stack
  pointer for fresh installs now that no tag exists. After any push, re-check
  `git ls-remote origin refs/heads/4.8-rc1`. Note `4.8-rc1` is our **branch**
  name — upstream has no such git tag, so the reference resolves only on this
  repo. First-use provisioning also needs system `git` on the machine.
- Layout (2026-11-26): the patch stack became a **self-contained portable
  bundle in `patches/`** (patch files + `layers/` + `upstream.lock`, no version
  subfolder), and this handoff + the migration history moved into `docs/` (the
  handoff is `docs/WEBGPU_HANDOFF.md` now). The bootstrap and the editor are
  coupled: editor builds before the layout change look for `patches/4.8-beta5/`
  (and `upstream.lock` at the archive root) and cannot bootstrap from the current
  tag; rebuild the editor whenever the bundle layout changes (current matching
  build: `4.8.rc.custom_build.7c97c2977`).
- **Adding files to a layer**: a new source file only lands in `patches/` if its
  path is listed in the matching `patches/layers/*.files`. `tools/make-patches.sh`
  marks every untracked layer-listed file intent-to-add before diffing
  (`git add -N -f`), so new files are emitted as full additions and the `-f`
  also covers names matched by `.gitignore` (`*.gen.*` etc.). The intent-to-add
  entries live only in the source tree's index, not in the working tree. The
  spatial work used this for the three `effects/pmndrs_upscaler*` files (plus
  `renderer_scene_render_rd.h` and six scaling-mode paths in `0005`, 150 → 156).
- **Layer completeness (important)**: the per-layer round-trip check only
  re-diffs the paths *listed* in `layers/*.files`, so it **cannot detect an
  omitted file**. Three SDFGI files (`environment/gi.h`,
  `shaders/environment/gi.glsl`, `shaders/environment/sdfgi_integrate.glsl`) had
  been missing from every layer list; they were added in the M2 regeneration and
  are **kept after the revert** (that is why the `0005` layer list grew from 156
  to 159 paths and `0005` from 5,936,829 B; the threads fix took it to 160
  paths / 5,941,474 B, and the rc1 rebase regenerated it at 160 paths /
  5,941,786 B). The rc1 rebase also added the two `tint_cli` host shims to
  `0004` (32 → 34 paths). Current totals: **1,790 layer paths** and
  **1,790/1,790** worktree-changed paths covered.
  When regenerating, cross-check every `git -C /tmp/godot48-rc1 status` path
  against the union of all layer lists in addition to running the round-trip.
- **Round-trip check after regenerating**: apply the full `patches/` bundle to a
  pristine checkout of the pinned commit and re-diff each layer with its
  `layers/*.files` list; the 2026-11-28 ~12:31 rc1 round trip is byte-identical
  for all 8 layers (`0003` 46,094 B, `0004` 893,686 B, `0005` 5,941,786 B at
  that point — current sizes are in the Environment snapshot, after the 18:31
  fix regeneration; 1,790 layer paths).
- **Host `tint_convert_cli` shims (rc1, 2026-11-28)**: a **fresh** worktree
  could not build the build-time `tint_convert_cli` host tool because
  `drivers/webgpu/spirv_preprocess.cpp` includes `core/os/os.h` /
  `core/string/ustring.h` and `spirv_preprocess.h` uses `String`, while the
  standalone shim tree (`drivers/webgpu/tint_cli/`) only had
  `core/templates/{vector,hash_map,hash_set}.h`. Old trees only worked because
  `bin/tint_convert_cli` was prebuilt. Patch `0004` now adds minimal
  `tint_cli/core/os/os.h` + `tint_cli/core/string/ustring.h` shims and the
  `tint_cli/core/templates/vector.h` shim includes the ustring shim. If a
  fresh `scons platform=web` fails in `tint_convert_cli` with missing
  `os.h`/`ustring.h`, the layer list or the shims were not applied.
- **4.8-rc1 naming**: upstream has no git tag `4.8-rc1` (its tags stop at
  `4.7.2-stable`); `patches/upstream.lock` pins `godot_commit 7c97c29779`
  ("Bump version to 4.8-rc", `version.py` status `rc`) and calls it
  `master (4.8.0-rc1)`. `4.8-rc1` is our **branch** name (our repo is
  tag-free); when upstream cuts a real tag, re-pin and regenerate.

Verified 2026-11-26: copying **only** `patches/` + `tools/apply.sh` and applying
them to a fresh Godot `67421f36e5` checkout reproduced all 16,064 worktree files
with zero mismatches, and the moved tag archive contains
`patches/{*.patch,layers/,upstream.lock}` with no root-level lock or layers.
- Ref naming (2026-11-26): the remote branch was renamed from `patches/4.8-beta5`
  to plain `4.8-beta5` (same name as the tag and the local branch; the patch
  files live at the repo root). Use full refs when the ambiguity matters.
  `4.8-beta5` was the repository **default branch** from 2026-11-26 (when it
  replaced `4.7.2`) until 2026-11-28, when it was switched to `4.8-rc1`; its
  **branch and tag were both deleted on 2026-11-28** (locally and on
  `origin`), so `4.8-beta5` is no longer a ref at all and the beta5 stack is
  reachable only as history through `4.8-rc1`. **On the same day every other
  tag was deleted too** (`4.8-rc1` and the local Godot reference tags), so the
  repo now has **two branches and no tags**: `4.8-rc1` (current) and `4.7.2`
  (history). The remote `HEAD` resolves to the `4.8-rc1` branch tip.
- One SDK (Emscripten 6.0.12) serves everything; do not pin a second version.
- The **current** macOS editor build tree is **`/tmp/godot48-rc1`** — the pristine
  stack tree rebuilt 2026-12-01 from the `patches/` bundle (detached at
  `7c97c297793`, 1,802 changed paths, 1,807 layer paths, 0 uncovered). Re-apply the
  bundle to a fresh checkout of `7c97c29779` (`tools/apply.sh`) if `/tmp` is wiped.
  The old `/tmp/godot48` (4.8-beta5) tree is gone with the prune.
- Ring diagnostics: `rendering/webgpu/debug_frames` prints `passFlush=` and
  `ringOF=` per frame; `passFlush` is normal on heavy frames, `ringOF` must stay
  0 (it now means a single pass exceeded the whole ring).
- `GODOT_VERSION_HASH_OVERRIDE` is set by `tools/grit_build.py` from the editor
  version hash so baked shader cache keys match the runtime template.
- After committing in `/tmp/godot48-rc1` (or the old `/tmp/godot48`), explicitly force `core/version_hash.gen.cpp`
  to regenerate (delete it and its object, rebuild, check `--version` shows the
  new HEAD). On 2026-11-26 a rebuild after committing kept the previous hash
  (`834c3d4fc`) until forced; a stale hash changes ShaderRD cache keys, so
  editor-baked shader caches would miss at runtime.
- **pmndrs temporal REMOVED (2026-12-02)**: the temporal upscaler (mode 7 /
  milestone 2b) was removed entirely at the owner's request — effect, WGSL/SPIR-V
  modules, enums, project settings, viewport/renderer seam and the TPS demo
  Settings entry. Only pmndrs Spatial (mode 6) remains; do not re-introduce the
  temporal mode without a fresh contract and owner sign-off. The TPS demo was
  re-exported spatial-only, so its settings screen has only the "pmndrs Spatial"
  button (stale saved `scale_filter=7` values are sanitized to the default).
- **Web occlusion culling (2026-11-28)**: it is now **compiled in** (patch
  `0003` overrides `platform/web/detect.py` to `module_raycast_enabled: True`),
  so web builds honour `rendering/occlusion_culling/use_occlusion_culling` and
  no longer print the build-time warning. This is a deliberate deviation from
  upstream (GH-70621): +1.18 MB wasm and Embree's memory. **To revert**, drop the
  override in `detect.py` (upstream's stub + warning return). **No TPS win was
  measured** (see the web-platform section); benchmark a scene that actually has
  occluded instances before relying on it.
- **Threads are fixed but opt-in (2026-11-28)**: `threads=yes` templates boot
  and play (60 fps VSync, 0 errors; 137.3 vs 124 fps uncapped). To test one,
  set the preset `variant/thread_support=true`, export, and serve it with
  COOP `same-origin` + COEP `require-corp` headers so `crossOriginIsolated ===
  true` (a plain static server will not work). The shipped preset stays
  `variant/thread_support=false`. If a threaded build wedges again, check the
  `detect.py` pthread flags (`-pthread` +
  `-sPTHREAD_POOL_SIZE="Module['emscriptenPoolSize']||8"` +
  `-sMAXIMUM_MEMORY=2048MB`) and `can_create_resources_async()` (must be false
  under `WEBGPU_ENABLED`), and remember the stale-staging gotcha below.
- **Grit template-staging gotcha**: switching a Grit profile tree between
  `threads=no` and `threads=yes` can leave stale shared web staging
  (`bin/.web_zip` and non-suffixed template files), so a later **nothreads**
  export can silently package the threaded wasm. After switching variants,
  remove the profile tree's `bin/` web artifacts (or rebuild after deleting
  them) — `/tmp/web_cleanup.log` is the cleanup rebuild that fixed it.
- **BUILD.txt**: `out/editor-staging/Fast_Godot_4.8_BUILD.txt` is not part of
  `patches/`; it is the build record. It is **refreshed for the 2026-12-01 W1
  rebuild** (46,552 B; header "state at 2026-12-01 12:31 from this stack": editor
  `4.8.rc.custom_build.7c97c2977`, raw sha256 `672f9488…`, staged `d001ec22…`, zip
  `8149bf33…`, both template zips, site wasm/pck hashes; the 2026-11-30 sections
  follow as history).
- **Shared build lock**: `/tmp/fast-godot-build.lock` serialises editor/template
  builds and Grit exports. macOS has no `flock(1)`; use the shim
  `/tmp/fg-verify/bin/flock`: `( /tmp/fg-verify/bin/flock -w 7200 9; <commands> ) \`
  `9>/tmp/fast-godot-build.lock`. Never `rsync` the shared
  `~/fast_godot_toolchain/engine/source` outside the lock, and re-sync the pristine
  stack inside the lock immediately before building/exporting.
- **Browser checks:** the throwaway Playwright harness used for the Forward+
  verification lives outside the repo (`/tmp/node-test/`, Chrome for Testing at
  `/tmp/chrome-test/chrome-mac-arm64/`). It serves the site on a fresh port,
  captures console output, clicks PLAY, and counts `GPUValidationError` lines.
  The pmndrs A/B uses `/tmp/node-test/pmndrs_spatial_test.js`
  (`PORT=… OUT=/tmp/pmndrs2 node …`; logs/screenshots `<OUT>_console.log`,
  `<OUT>_menu.png`, `<OUT>_game1.png`, `<OUT>_game2.png`), and the
  first-class-mode button run uses `/tmp/node-test/tps_pmndrs_button.js`
  (SETTINGS → "pmndrs Spatial" → Apply → PLAY; screenshots
  `<OUT>_settings.png`, `<OUT>_menu_after_apply.png`, `<OUT>_game1.png`).
  Kill old `python3 -m http.server` instances before testing: a stale server on a
  reused port will happily serve an old wasm build and produce confusing results.
- **Site reload:** the Godot Web Server site folder is updated in place on every
  export, but browsers cache `index.wasm`/`index.pck`; always hard-reload
  (Cmd+Shift+R) or use a fresh profile before judging a new export.
- Demo graphics settings (MSAA/TAA/FSR mode, etc.) are saved into the browser's
  `user://` config by the TPS settings screen and persist across reloads — reset
  them from the demo menu when comparing runs. The scaling filter is part of
  that saved config: the demo's Settings → Resolution Scale Filter row now has
  the **"pmndrs Spatial"** button (WebGPU only) and **Apply** switches the mode
  live, so A/B runs can toggle it in the browser without a re-export; the TPS
  `scale_filter` is stored as the `Viewport.Scaling3DMode` value. The TPS demo
  now also **sanitizes a stale saved filter**: after the temporal revert a
  saved value `>= SCALING_3D_MODE_MAX` (e.g. the removed temporal mode 7) is
  reset to FSR 1 in `settings.gd`, and the menu's unknown-value fallback selects
  FSR 1 instead of FSR 2. The current site build is the threads=yes +
  shader_baker Forward Mobile export re-exported 2026-11-29 13:27 with the
  bake-renderer fix; the 2026-11-28 09:55:13 nothreads build and the mis-baked
  10:48 mobile build are history (see the export test site row).
