> **HISTORICAL SNAPSHOT — superseded by [`../README.md`](../README.md) (2026-12-03).**
> This was the current-state document until 2026-12-03. It is kept for provenance
> only: dated "current" rows and verification numbers here may be stale, and
> current state now lives in the root `README.md`.

# Fast Godot WebGPU handoff — 4.8-rc1 port

> **2026-12-03 (engine MABA dynamic-resolution port removed — the demo owns dynamic resolution in GDScript):**
> the engine-side dynamic-resolution feature (a port of the upstream MABA Upscaler 3 controller) is
> **gone from the stack**. Removed: the `Viewport.dynamic_resolution_*` properties/methods,
> `RenderingServer.viewport_{set,get}_dynamic_resolution_*`, the five
> `rendering/scaling_3d/dynamic_resolution/*` project settings, the `RendererViewport` `_dr_*`
> rung/controller (with its GPU-time input), all their class-reference text, and the MABA effect's
> dependency on the DR debug setting. Kept: the **MABA 3 temporal upscaler** (mode 6, native +
> WebGPU) and the **display refresh-rate detection** (`DisplayServer.screen_get_refresh_rate()` —
> the native display query and the web display server's measured requestAnimationFrame probe are
> untouched), which the demo now builds on. Dynamic resolution is demo-side: the TPS project
> implements the adaptive controller in GDScript (`main/main.gd::_process()`), writing only the
> normal `Viewport.scaling_3d_scale` (the scale the MABA rescaler consumes), with Settings rows
> (`video/adaptive_resolution*`) and `[AR]`/bench `dscale=` observability — patch
> [`docs/tps_adaptive_resolution.patch`](tps_adaptive_resolution.patch). Bundle: `0005`
> **6,133,012 -> 6,081,264 B** (−51,748 B), `0003` 59,400 -> 59,412 B (its refresh-probe
> comment no longer names the removed governor) and the other six patches byte-identical; `0005`
> still 172 layer paths; the 1,818-path layer union is unchanged; round-trips byte-identically
> from a pristine `7c97c29779` checkout (re-run 2026-12-03 14:22). **The staged editor (14:24), both web-template zips (14:26/14:28) and the published site (14:30)
> were rebuilt from this stack**; ClassDB on the staged editor exposes no `dynamic_resolution`
> members, and the re-exported site was browser-checked (GDScript controller, measured 60 Hz
> target, 0 GPU/SPIR-V/script errors).

> **2026-12-03 (accurate web refresh-rate measurement — supersedes the 2026-12-02 probe below):**
> `DisplayServer.screen_get_refresh_rate()` on the web no longer overestimates. The old startup probe
> took 24 `requestAnimationFrame` deltas and used the fastest cadence (`median of the lowest quartile`)
> whenever the samples spread, corroborated with a ±10 % check — on the 165 Hz display it published
> **167–178 Hz** (5.6–6.0 ms) instead of 165, so the dynamic-resolution VSync target was too tight by up
> to 8 % and the demo's own `print(DisplayServer.screen_get_refresh_rate())` showed the wrong number.
> `platform/web/js/engine/engine.js` now measures **one-second windows**: a window's output is the
> number of refresh intervals it spans divided by the time it actually took (its median delta is the
> base interval; coalesced frames are divided by their nearest whole multiple, so a busy main thread
> cannot bias the rate), timestamp jitter cancels over the full second, and the published period is the
> **highest window output** observed over up to six windows / 8 s — missed frames can only make a
> window slower. No table of known refresh rates is involved. Verified in the owner's Brave on the
> 165 Hz display: the shell publishes `__fastGodotDisplayRefreshMs = 6.060606… ms`,
> `DisplayServer.screen_get_refresh_rate()` returns **165.0**, and the dynamic-resolution target reads
> `6.06ms(165 Hz vsync)` (was `5.71ms(175 Hz…)` / `5.99ms(167 Hz…)`), with 0 GPU-validation/SPIR-V
> errors. Bundle: `0003` 58,216 -> **59,400 B**, `0005` 6,132,796 -> **6,132,883 B** (a stale `renderer_viewport.h` comment folded
> in), later **6,133,012 B** after the docs-only class-reference fix; both templates plus the published site were rebuilt/
> re-exported from the new shell (2026-12-03 12:53/12:55 and 12:57) and all 8 patches round-trip
> byte-identically from a pristine `7c97c29779` checkout.

> **2026-12-03 (dynamic resolution re-aligned to the upstream MABA reference):** the engine governor
> is now faithful to the upstream wrapper as well as to `MabaUpdateDynamic()`: the ladder is
> **0.35..1.00** (rung -15..51, `MabaRungPercent()`), Dynamic starts at the **Balanced rung 10
> (0.59)** clamped into the configured range (`MabaSetMode()`), the target **defaults to the
> display's measured VSync interval** (`0`/`1`; the web display server reports the rAF cadence
> measured at startup, 60 Hz fallback when the platform cannot report a refresh rate), with an
> explicit **FPS budget** opt-in (`target_fps > 1`; `MabaSetTargetFps()`), and changing the target or
> the range keeps the rung and resets the controller counters exactly like the reference
> (`MabaSetScaleRange()`). The earlier engine-specific wrapper is gone — startup calibration/floor
> probe, `Engine.max_fps` as a target, the 0.30 ladder floor and the start-at-ceiling seed — but the
> default target is again the display's VSync, now measured/queried per platform rather than assumed.
> The GPU-only timing input is kept (native timestamp queries, or the WebGPU driver's queue submit ->
> completion wall clock), so **WebGPU and native run the same controller and produce the same
> trace** relative to their own displays: both start at rung 10 / scale 0.59; native (165 Hz, target
> `6.06ms(165Hz vsync)`) climbs 10→26→42→51 with GPU time 3-5 ms and holds 165 fps, and WebGPU
> (60 Hz, target `16.67ms(60Hz vsync)`) climbs 10→9→8→24→40→51 (the early down-steps are shader
> compile hitches) with measured GPU time 8-9 ms, holding 60 fps with 0 GPU-validation errors; both
> end at 1.00 in 16-rung headroom probes. The class-reference XMLs for this surface were rewritten to
> the same contract, and the TPS demo now uses it (Dynamic Min Scale presets 0.35/0.50/0.70/1.00,
> VSync target label, no forced Native preset). A cleanup pass removed the iteration leftovers (dead
> `_dr_set_rung`/`dr_last_debug_usec`, stale comments, and the WebGPU GPU-time measurement now folds
> into the existing fence callback instead of a per-frame sample allocation). Bundle: `0005`
> 6,147,478 → **6,132,796 B**; 1,814 changed files / 1,818-path union / 0 uncovered; all 8 patches
> round-trip byte-identically. **This supersedes the dynamic-resolution blocks below** — they
> describe the earlier wrapper.

> **2026-12-02 (MABA 3 dynamic resolution):** the upstream MABA Upscaler 3 dynamic-resolution
> controller (Apache-2.0, Copyright 2026 MABA Studios) is now an **engine-level Viewport feature** —
> a **bidirectional performance governor**: `rendering/scaling_3d/dynamic_resolution/
> {enabled,target_fps,min_scale,max_scale,debug}` project settings, `Viewport.dynamic_resolution_*`
> properties, `RenderingServer.viewport_set_dynamic_resolution_*` setters and the readback
> `viewport_get_dynamic_resolution_scale()` / `Viewport.get_dynamic_resolution_scale()`. An explicit
> FPS limit is used as the target (downscale when missed, hold when met) and needs no monitor data.
> With FPS limit 0 the target is the **VSync interval**: it is taken from the display refresh rate
> when the platform reports it (validated against a floor probe — a presented interval can never be
> faster than VSync — and re-queried every 30 frames), and only platforms without a refresh API (the
> web display server) fall back to a **behavioural calibration** — floor probe = **mean of 60**
> presented intervals, then a bounded binary search with median probes for the starting rung. It then
> runs the **upstream MABA dynamic controller** (`MabaUpdateDynamic` from the Apache-2.0
> reference `src/maba_upscaler.h`): EMA-smoothed frame time, **one 1 % rung down per 20 over-budget
> frames**, and **step-up probes** that take as many rungs as the measured headroom predicts (max
> 16) with an exponential back-off when they fail. The engine feeds it the **GPU-only frame time**
> when the platform's timestamp queries work (so VSync cannot hide headroom) and falls back to the
> presented interval otherwise. So the scale **drops while the presented rate is below VSync and
> climbs back for image quality while VSync is held** — the upstream behaviour, not our earlier
> per-frame/jump experiments. Because the cap is the real refresh period,
> a scene whose bottleneck is outside the internal scale (5K/1440p MABA output passes, post/CPU) now
> walks to `min_scale` and holds there instead of stopping above it — the 2026-12-02 follow-up
> below; fps can still legitimately stay below VSync at the floor when the bottleneck is not the
> internal scale. Ceiling = `max_scale` (1.0 / native) and the start is always 1.0;
> the Resolution Scale preset is ignored while dynamic resolution is enabled (the TPS Settings screen
> greys it out and the demo re-applies its saved preset when disabled); floor = `min_scale` (TPS
> ships 0.30). MABA temporal history is preserved across scale steps (context reclaim,
> `first_frame=0`). MABA-mode only, off by default, one warning + inert on other modes. TPS demo:
> **Dynamic Resolution** and **Dynamic Min Scale (0.30/0.50/0.70/1.00)** Settings rows, five defaults
> in `project.godot`, the on-screen debug overlay shows the live adapted scale, bench stats carry
> `dscale=…`, and the browser build is exported and verified (below). Patch bundle regenerated and
> round-trip verified in this cycle (sizes/hashes in the environment snapshot below).

> **2026-12-02 (dynamic-resolution target fix):** the auto target used to be the floor-probe mean,
> which is the VSync interval only when the floor scale actually holds VSync — at a 5K/1440p output
> the MABA resolve/present passes alone can exceed the budget, so the probe read the **bottleneck
> interval** and the governor held a rung above `min_scale` while the presented rate was below
> VSync. It now targets the **measured display refresh period** (re-queried every 30 frames,
> validated against the floor probe, re-calibrates on a >5 % change) and keeps the behavioural
> fallback only for platforms without a refresh API (the web display server). Verified on the TPS
> demo (M5, 165 Hz, `--bench-dr=1 --bench-drmin=0.30`): 5120x2880 fullscreen → **holds 0.30** at
> ~77 fps (0 GPU-validation errors); 2560x1440 windowed → **holds 0.30** at ~151 fps (pre-fix ~0.39
> at ~157 fps); 1920x1080 → search rung 0.64, up-probes to ~0.65; light scene → 0.78 → ~0.82. See
> `MABA_UPSCALER.md`; artifact hashes are refreshed in the snapshot below.

> **2026-12-02 (web refresh-rate probe):** the web build now targets the measured display refresh
> rate too. Browsers expose no refresh-rate API and **WebGPU has no presentation-timing surface**
> either (verified on Chrome 158: `GPUAdapter` = features/limits/info/requestDevice, `GPUDevice` has
> no timing members, `GPUCanvasContext` only configure/getCurrentTexture/getConfiguration/unconfigure;
> `screen.refreshRate`/`screen.hz` are undefined, the Frame Timing API is absent, the
> `system.display` extension API is not available to pages). So `platform/web/js/engine/engine.js`
> measures the `requestAnimationFrame` cadence at startup (24 samples while the wasm loads; median
> for a tight cadence, median of the lowest quartile when frames coalesce; the samples must be near
> integer multiples of the period or nothing is published) — *this heuristic was replaced on
> 2026-12-03 by the one-second-window maximum-output probe (see the top of this file)* — and
> `DisplayServerWeb::screen_get_refresh_rate()` returns it in whole Hz (0 until known, which keeps
> the behavioural fallback). The web cap is now measured: `[DR] … cap=16.67ms(display)
> refresh=16.67ms` on a 60 Hz rAF and `cap=6.06ms(display) refresh=6.06ms` under a synthetic
> 165 Hz cadence, so the over-budget "holds above min_scale" case is fixed on web too. `0003` is
> now **58,216 B** at that point (**59,400 B** after the 2026-12-03 accuracy fix) with **19** layer paths (the `library_godot_display.js` accessor added); see
> `PATCH_STACK.md` and `MABA_UPSCALER.md`.

> **2026-12-03 (upstream dynamic-resolution controller port):** the reworked controllers were
> replaced by a **direct port of the upstream MABA Upscaler 3 dynamic controller**
> (`MabaUpdateDynamic()` in `src/maba_upscaler.h`, Apache-2.0). Input is upstream's recommended
> **GPU-only frame time** — dynamic resolution enables the viewport render-time measurement
> (`RENDER_TIMESTAMP` `vp_begin`/`vp_end`) so VSync-capped presented intervals cannot hide GPU
> headroom; without timestamp queries (WebGPU disables them) the presented interval is used, i.e.
> upstream's `MabaBeginFrame()` mode. EMA weight 0.1; **20 over-budget frames → one 1 % rung down**;
> after 180 good frames a **step-up probe** climbs 1 rung, or as many as
> `avg*(pct_high/pct_now)² ≤ 0.90·budget` predicts (max 16), and a failed probe reverts the whole
> step and doubles the wait (cap 3600 good frames); 300 good frames prove a step and halve it back.
> Auto target stays the measured VSync interval (behavioural fallback), an explicit
> `dynamic_resolution_target_fps` now runs the same bidirectional controller (no longer
> downscale-only), and the engine still starts at the configured ceiling. Verified on the TPS demo
> (M5, 165 Hz): 1280x720 light → 1.00 @ 165.0 fps; 1920x1080 → 0.71 seeded, climbs to 0.78 in 10 s
> (GPU ~5.9 ms vs 6.06 ms budget) @ 165.0 fps; 2560x1440 → 0.30 fast path @ 152.6 fps
> (output-bound); 0 GPU-validation errors. Web (headless Chrome 158, 60 Hz) holds the cap with 0
> GPU/SPIR-V errors. `0005` is now **6,147,478 B** (later: **6,149,584 B** after the GPU-time work
> below); artifact hashes refreshed in the snapshot below.

> **2026-12-03 (dynamic resolution on the web: real GPU time, native-like response):** the WebGPU
> driver now measures the GPU frame time itself, so the dynamic-resolution controller gets the
> GPU-only input that native provides through timestamp queries and steps up multiple rungs with
> the same headroom prediction. Normal Chrome pages advertise the `timestamp-query` feature but
> expose **no timestamp write method** (`GPUCommandEncoder.writeTimestamp` is absent, and
> pass-level writes need `chromium-experimental-timestamp-query-inside-passes`; verified on
> Chrome 158/Dawn-Metal — with `--enable-unsafe-webgpu` the standard method appears and works),
> which is why the driver previously reported no GPU time and the governor fell back to the
> presented interval (1 % up-probes only, ~5 s per rung). The driver now times each frame's single
> `wgpuQueueSubmit` → `wgpuQueueOnSubmittedWorkDone` round trip in wall clock
> (`RenderingDeviceDriverWebGPU::last_frame_gpu_time_usec`; ~0.5-1 ms idle, tracks real GPU load:
> 1.0 ms idle → 6.8 ms under a heavy dispatch inside a 60 Hz rAF loop), exposes it through
> `RenderingDeviceDriver::get_last_frame_gpu_time_usec()` /
> `RenderingDevice::get_last_frame_gpu_time_usec()`, and `RendererViewport::_dr_update()` uses it as
> the controller's GPU-time input whenever timestamp queries report nothing (other drivers keep
> returning 0, so native behaviour and the presented-interval fallback are unchanged there).
>
> Verified on a scratch TPS Forward+ export of this stack (Chrome 158 headless, WebGPU/Dawn-Metal,
> 1280x720, 60 Hz): `[DR] … gpu=7.7-10.1ms` against `target=16.67ms(display)`, and after a forced
> down-phase the controller climbed **0.63 → 0.79 → 0.95 → 1.00 in ~20 s** in multi-rung probes
> (16 rungs at a time — the upstream prediction on the measured GPU time) instead of the old
> 1 %-per-~5 s presented-interval crawl; 0 GPU-validation errors. At 3840x2160 the frame is
> output-bound (GPU ~17-22 ms at every internal scale): it steps down and holds the 0.30 floor,
> with up-probes reverting at the margin (back-off 360) — the native output-bound behaviour.
> Bundle: `0004` 952,086 → **956,234 B**, `0005` 6,147,478 → **6,149,584 B**; 1,814 changed files /
> 1,818-path union / 0 uncovered, all 8 patches round-trip byte-identically from a pristine
> `7c97c29779` checkout. The published site was refreshed with this build at 10:38 (`index.wasm`
> 50,898,673 B sha256 `dadac28f…`; `index.pck` unchanged, `1edffb0c…`); the staged editor and both
> web-template zips are still the pre-change builds — those artifacts' refresh is pending.

> **2026-12-02 (MABA 3 temporal upscaler):** a new first-class 3D scaling mode
> **`MABA 3 (Temporal - Fast)` = 6** was added (append-only after `NEAREST`;
> `SCALING_3D_MODE_MAX` = 7): the MABA Upscaler 3 temporal super-resolution resolve
> (Apache-2.0, Copyright 2026 MABA Studios) is ported into the RD renderer as
> `RendererRD::MABAEffect` + `shaders/effects/maba_tsr_{resolve,present}.glsl`, running in
> the same pre-tonemap slot as FSR 2 and using the engine's temporal jitter and
> **real per-pixel motion vectors** (the existing `MotionVectorsStore` fills camera-derived
> motion for static pixels before the motion pass; previously it was MetalFX-temporal
> only). Works on native Vulkan/Metal and the WebGPU backend; **no WebGPU driver change
> was needed**. Native and WebGPU output is 74.8 dB PSNR apart at scale 0.59 (0.000 % of
> pixels > 2/255) with 0 GPU-validation/SPIR-V→WGSL errors and 59-60 fps. Frame Generation
> was deliberately **not** ported (camera-only reprojection + present-loop pacing).
> Contract, constants, limits and the full A/B numbers: [`docs/MABA_UPSCALER.md`](MABA_UPSCALER.md);
> deterministic scene: `demos/maba_parity/`. The patch bundle was regenerated and
> round-trip verified from a pristine `7c97c29779` checkout (`0005` 6,147,478 B / 172 layer
> paths, `0006` 15,147,616 B / 1,220 layer paths; 1,814 changed files / 1,818 layer paths,
> 0 uncovered).
> The regenerated bundle is **committed and pushed** on the `4.8-rc1` branch (engine-stack
> commit `a99f1cc3871`, 2026-12-02; docs commits sit above it), so fresh toolchain installs
> fetch the MABA-3 stack from the branch archive.

> **2026-12-02: BOTH pmndrs upscalers have been REMOVED (temporal mode 7, then
> spatial mode 6).** At the owner's request the pmndrs upscaler port is gone from
> the stack: the `PmndrsTemporal` and `PmndrsSpatial` effects, all their WGSL and
> SPIR-V modules, the `PMNDRS_TEMPORAL` (7) and `PMNDRS_SPATIAL` (6) enum values,
> the `rendering/pmndrs_temporal/*` settings, the FSR2-slot and spatial-upscaler
> seams, the `tools/pmndrs_wgsl_to_spirv` generator, and the TPS demo's "pmndrs
> Temporal"/"pmndrs Spatial" Settings buttons. Scaling modes 0-5 remained (bilinear,
> nearest, FSR 1, FSR 2, MetalFX) and `SCALING_3D_MODE_MAX` was 6; **later on 2026-12-02
> the MABA 3 temporal upscaler was added as mode 6** (see the block above). Every section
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


## Current state (2026-12-03)

- **Engine:** Godot 4.8-rc1 (`7c97c2977`) plus the patch stack in `../patches/`
  (what each layer does: `PATCH_STACK.md`). No pmndrs upscaler code remains (both
  pmndrs Spatial mode 6 and pmndrs Temporal mode 7 were removed 2026-12-02).
- **Web:** Forward+ on WebGPU only, HTML5 Fast export; the published TPS site is
  the unbaked `threads=yes` export with LightmapGI/VoxelGI/SDFGI selectable in
  the demo.
- **Carried fixes:** the MABA 3 temporal upscaler (mode 6, native + WebGPU), positional
  shadows (multi-light spot/omni + OmniLight3D),
  shadow-atlas scissor, LightmapGI shadow comparison sampler, MSAA/depth sampler
  bindings + TAA velocity format, Safari Forward+, forced depth prepass for
  SDFGI/VoxelGI, the SDFGI/VoxelGI parity work (`GI_PARITY.md`) and the web refresh-rate probe.
  The engine dynamic-resolution API/controller was removed on 2026-12-03; the TPS demo owns
  dynamic resolution in GDScript now (see the entry at the top of this file).
- **Upscalers:** bilinear, nearest, FSR 1, FSR 2, the MABA 3 temporal upscaler (mode 6,
  native + WebGPU; see `MABA_UPSCALER.md`) and MetalFX (native-Metal only).
  `SCALING_3D_MODE_MAX` is 7.
- **Docs layout:** this file is the current state; dated build/port history is in
  `archive/HISTORY.md`; superseded perf/port research is in `archive/`.
  Current artifact hashes are in the Environment snapshot rows below.


## 2026-12-02: pmndrs Spatial upscaler (mode 6) removed

After the temporal mode, the remaining pmndrs upscaler (spatial EASU + RCAS,
mode 6) was removed as well, so the stack contains no pmndrs code at all.

**Removed:**

- `servers/rendering/renderer_rd/effects/pmndrs_upscaler.{cpp,h}`,
  `pmndrs_upscaler_wgsl.h` and the generated `pmndrs_upscaler_spirv.h`
  (`RendererRD::PmndrsSpatial`).
- `Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` /
  `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_SPATIAL` (mode 6). The enum was
  contiguous in 0..5 again: `SCALING_3D_MODE_MAX` = 6 (was 7) **at that point**;
  `doc/classes/*.xml` and the `scaling_3d_mode` property-hint strings no longer list
  pmndrs modes. (The MABA 3 temporal upscaler was added as mode 6 later the same day,
  so the current value is 7 — see the current-state block at the top of this file.)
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
  GPU-validation/shader-translation errors; pmndrs Spatial (mode 6) still ran at
  that point, 0 errors (it was removed later the same day, see above; the final
  Settings screen lists only Bilinear / FSR1 / FSR2); no `pmndrs_temporal`
  symbols remained in either web template wasm or the site wasm, and the site
  PCK had no "pmndrs Temporal" string. GI and the positional-shadow fix are unaffected.

## 2026-12-02: WebGPU positional shadow fix — every spot/omni light casts shadows again (and OmniLight3D at all)

**Symptoms.** On the WebGPU web build the level only ever showed realtime shadows
from *one* positional light: the TPS menu (a handful of lights) had the
character/menu shadows, but in the level (26 lights) the player had no shadow;
`OmniLight3D` lights never produced a visible shadow at all, while directional
and spot lights looked correct in isolation. Independently of the GI method
(LightmapGI, SDFGI, VoxelGI) and of the (then pmndrs) upscaler.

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

## Where to start (docs map)

| doc | status |
|---|---|
| `README.md` | repo mechanics (patch stack, tools, rules) |
| **this file** | current state (stack rebased to **Godot 4.8-rc1**): toolchain, build/export, Forward+ (incl. MSAA/TAA/SDFGI), the **WebGPU positional shadow fix (2026-12-02: spot/omni/multi-light shadows and OmniLight3D shadows)**, the WebGPU shadow-atlas scissor fix (2026-12-01), the LightmapGI shadow-comparison-sampler fix + template-packaging fix (2026-11-28 18:31), **Safari Forward+ support (2026-11-29)** (templates since rebuilt with the current stack), **web/mobile shader-bake renderer mismatch + export guard (2026-11-29)**, web occlusion culling, HTML5 threads (fixed, opt-in), browser verification, MSAA/ring fixes, encryption, open work. **Both pmndrs upscalers (mode 6 spatial, mode 7 temporal) were removed 2026-12-02** (removal summaries at the top of this file; the port history is in `archive/HISTORY.md`) |
| `PATCH_STACK.md` (same folder) | what every patch layer contains; apply/regenerate commands |
| `GI_PARITY.md` (same folder) | SDFGI/VoxelGI parity contract, internal-buffer A/B harness, validation rules |
| `MABA_UPSCALER.md` (same folder) | MABA 3 temporal upscaler (scaling mode 6): engine contract, constants, limits, native/WebGPU verification numbers, repro recipe |
| `MABA_FRAMEGEN_PLAN.md` (same folder) | MABA 3 Frame Generation: upstream method, pitfalls, measurement-first plan — **not implemented** |
| `../demos/maba_parity/` | deterministic native-vs-WebGPU upscaler A/B scene (MABA / FSR 1 / FSR 2 / bilinear vs a 2× SSAA reference) |
| `WEBGPU_GI_PIPELINE_AUDIT.md` (same folder) | SDFGI/VoxelGI pipeline audit notes (built-in buffers, resource usage) |
| `GDSCRIPT_API_ADDITIONS.md` (same folder) | every GDScript-visible API the stack adds (MABA enum, the CFFI module classes/methods; the engine dynamic-resolution API was removed 2026-12-03) |
| `archive/README.md` + `archive/HISTORY.md` | archived: dated build/port history (the old handoff log), plus the superseded perf research, raw-WGSL port notes and 4.7 driver-migration history |
| `tps_*.patch`, `*.png` (same folder) | TPS demo-side patches (GI enable, settings/shadow toggle, pointer lock, pmndrs removals, **MABA 3 Settings entry** — `tps_maba3_settings.patch`, and **Dynamic Resolution Settings row + bench hooks** — `tps_adaptive_resolution.patch`) and reference screenshots |

## What this repository is

The repo is a **patch stack**, not a Godot fork checkout:

- ~~`patches/4.7.2`~~ — the old 4.7.2 stack, **dropped and deleted 2026-11-26**
  from GitHub (as was `integrate/komm64-webgpu`). The project is consolidated on
  the 4.8 stack. The full-source `4.7.2` branch was deleted from `origin` on
  **2026-12-03** (`d8cb1fd77c`, a Godot 4.7.2 tree, is no longer reachable from
  any remote ref; no local branch existed — only the tracking ref, now pruned).
  The stale
  local branches `fresh`, `main`, `webgpu-4.8` and `port48` were deleted on
  2026-11-28; only `4.8-rc1` remains locally (the old `/tmp/godot48` beta
   worktree was pruned with `/tmp` on 2026-12-01).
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
| branch `4.8-rc1` = `origin/4.8-rc1` | rebase stack commit `76d82e9993`; **last engine/stack commit `b1987bbeaf9`** (2026-12-03 13:02, "web: measure the display refresh rate accurately"; docs commits sit above it; the 2026-12-03 dynamic-resolution commits `c443827b484`/`760ea32a27f`, the WebGPU GPU-time commit `f1f679e080f` and the 2026-12-02 parity / positional-shadow / pmndrs-removal / MABA commits are above the rebase; the 2026-12-01 realtime-shadow commit `f0b6b64eb38`, the 2026-11-30 Forward+ steady-state perf commit `4782fd20133`, the 2026-11-29 hitch-diagnostics commit `edcc56dd97b`, the Forward Mobile override-bake commit `5c404c92e5e`, the requirement-gate and Safari-support commits and the 2026-11-28 18:31 fix commit `ac4e214f066` are below it) | **current stack branch** and the **only stack ref** — the repo is tag-free since 2026-11-28, so fresh toolchain installs fetch the stack archive from this branch (`refs/heads/4.8-rc1`; patch `0001`'s provisioner names it). Base: upstream master `7c97c29779` (4.8-rc1 rc state). Also the repo default branch (switched 2026-11-28) |
| ~~branch + tag `4.8-beta5`~~ — **both removed 2026-11-28** | was branch `5da498f468f`, tag `a7a5aefbe2` | previous stack refs (branch + lightweight tag sharing one name), deleted locally and on `origin` on 2026-11-28 because the beta5 stack is fully superseded by `4.8-rc1`. All stack, bootstrap and doc references now point at **`4.8-rc1`**. Their commits are **ancestors of `4.8-rc1`**, so nothing was lost: the threads fix `a7a5aefbe2` (last tag value) plus docs (`ed3dbf540e9`, `5da498f468f`). Earlier history: temporal revert, `cb0aa639c7` (superseded), `91a0a3e8e4` spatial mode 6, `d8b3d583ae` raw-WGSL + pmndrs spatial. Was the repo default branch until 2026-11-28 |
| ~~`origin/4.7.2`~~ — **deleted 2026-12-03** | `d8cb1fd77c` | full-source **Godot 4.7.2** tree, history only, not maintained; deleting the branch left `4.8-rc1` as the only remote ref |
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

## Environment snapshot (verified on this machine; artifact rows refreshed 2026-12-03 14:21-14:30 for the DR-free stack — editor built 14:21/staged 14:24, templates rebuilt 14:26/14:28, published site re-exported 14:30)

| item | actual value |
|---|---|
| patch stack repo | branch **`4.8-rc1`** = `origin/4.8-rc1` — created/pushed with the 4.8-rc1 rebase (rebase stack commit `76d82e9993`; the demo/docs commits sit above the engine stack, and the 2026-12-02 parity / positional-shadow / MABA work and the 2026-12-03 dynamic-resolution + accurate-refresh-rate work are committed on the branch (engine tip `b1987bbeaf9`; docs commits above it) and carried by the regenerated bundle). The repo is **tag-free** since 2026-11-28 (all tags deleted), so fresh toolchain installs fetch the stack archive from the **`4.8-rc1` branch** (`…/refs/heads/4.8-rc1.tar.gz`; patch `0001`'s provisioner names it). The old **`4.8-beta5` branch and tag were both removed 2026-11-28** (last tag `a7a5aefbe2`; branch tip `5da498f468f`; their commits are ancestors of `4.8-rc1`); the repo default branch is `4.8-rc1` (switched 2026-11-28). Base/`upstream.lock`: upstream master **`7c97c29779`** (4.8-rc1 rc state; upstream has no git tag `4.8-rc1` — that is our name). Patch sizes (2026-12-03 final, after the engine MABA dynamic-resolution port removal; MABA 3 upscaler + web refresh-rate detection kept): `0001` **506,374 B**, `0002` 203,698 B, `0003` **59,412 B**, `0004` **954,328 B**, `0005` **6,081,264 B**, `0006` 15,147,616 B, `0007` **3,543,676 B**, `0099` **78,585 B**; **1,812 changed files** are covered by **1,818 layer paths** (`0001` 39, `0002` 53, `0003` 19, `0004` 34, `0005` **172**, `0006` 1,220, `0007` 251, `0099` 30), with 6 layer paths unmodified in the applied tree and 0 uncovered. The final bundle round-trips byte-identically from a pristine `7c97c29779` checkout (all 8 patches) |
| engine base | Godot `master` @ **`7c97c29779`** ("Bump version to 4.8-rc"; `version.py` major 4 / minor 8 / patch 0 / status `"rc"`), pinned in `patches/upstream.lock` — **86 commits ahead** of the previous 4.8.0-beta pin `67421f36e5`. Upstream tags stop at `4.7.2-stable`: there is no `4.8-rc1` git tag upstream, so "4.8-rc1" is our name for this master rc-state commit |
| object model | this repo is a **partial clone** of `godotengine/godot` with `blob:none` promisor packs, so Godot-history blobs are fetched from upstream on demand. The old local `port48` branch (deleted 2026-11-28; the `/tmp/godot48` beta worktree was pruned 2026-12-01) carried 87,467 commits not on `origin`, so full-source refs were pushed as standalone snapshot branches instead (the deleted `origin/4.7.2` was one) |
| build worktree | **`/tmp/godot48-rc1`** — the pristine stack build tree holding the final shipping stack: built 2026-12-01 from the `patches/` bundle, then extended with the 2026-12-02 SDFGI/VoxelGI parity, positional-shadow, pmndrs-removal and MABA work the 2026-12-03 GPU-time/refresh-rate work and the engine dynamic-resolution port removal — detached at upstream `7c97c297793`; whole stack applied as working-tree changes: **1,812 changed files**, covered by the **1,818**-path `patches/layers/*.files` union (6 layer paths unmodified) with **0 uncovered**; no untracked files. It built the 2026-12-03 14:21-14:30 artifacts of the DR-free stack; re-create with a fresh `7c97c29779` checkout + `tools/apply.sh` if `/tmp` is wiped. `modules/modules_enabled.gen.h` is a generated file that the editor, template and export builds rewrite; a rebuild must be checked for the expected module set (a stale header made an interim 2026-12-03 11:45 editor build silently drop `module_cffi`; the 12:05 rebuild forced the header/`register_module_types.gen.cpp` to regenerate and ClassDB was verified: `CFFI` singleton + 14 classes) |
| patch round-trip (2026-12-03) | the bundle (GI parity + positional shadows, pmndrs spatial+temporal removed, MABA 3 temporal upscaler + the WebGPU dynamic-resolution GPU-time measurement + the upstream-faithful dynamic-resolution re-alignment) was round-trip verified with `/tmp/fg-verify/roundtrip.sh --from-scratch` **again at 14:22 after the engine dynamic-resolution port removal**: (patches/0005 also lost the class-reference text with the feature) applying all 8 layers to a pristine `7c97c29779` checkout and re-diffing each layer reproduces every `patches/*.patch` **byte-identically** (`0003` 59,412 B, `0004` 954,328 B, `0005` 6,081,264 B). Earlier dated re-verifications (rc1 rebase, Safari fix, requirement gate, bake-renderer guard, Forward Mobile removal, perf stack, milestone-2b) are historical and live in `archive/HISTORY.md` |
| layer completeness (2026-12-02) | all **1,814** changed files in `/tmp/godot48-rc1` are covered by the **1,818**-path union of `patches/layers/*.files` (`0001` 39, `0002` 53, `0003` 19, `0004` 34, `0005` **172**, `0006` 1,220, `0007` 251, `0099` 30) with 0 uncovered |
| other worktrees | **the 2026-11-26/28 build/verification trees were pruned with `/tmp` on 2026-12-01** (`/tmp/godot48` history, `/tmp/ref472`, `/tmp/applytest*`, `/tmp/node-test`, `/tmp/chrome-test`). `/tmp` now holds: **`/tmp/godot48-rc1`** (pristine stack build tree), **`/tmp/godot48-review`** / **`/tmp/godot48-review-fixed`**, **`/tmp/godot48-shadow`** and **`/tmp/godot48-temporal`** (engine-fix/review worktrees), **`/tmp/fg-verify/`** (verification harness: `cdp.mjs` Chrome DevTools driver, `serve_coop.py` COOP/COEP static server, `w1-refresh.sh` rebuild script, `roundtrip.sh`, logs and screenshots under `/tmp/fg-verify/out`, `bin/flock` lock shim), and dated rollback/review copies from the 2026-12-02/03 cycles (`/tmp/site-*`, `/tmp/tps-*`) |
| toolchain bootstrap | downloads `godotengine/godot` @ `7c97c29779` (~76 MB) + the `fast-godot` **`4.8-rc1` branch** archive (~8 MB) and applies the stack with the system **git**; `GRIT_ENGINE_PROBE=1` runs just this step headlessly. Patch `0001`'s provisioner `PATCH_STACK_REF` / `PATCH_STACK_ARCHIVE_URL` now name `4.8-rc1` (was `4.8-beta5`) |
| toolchain (single SDK) | `~/fast_godot_toolchain`, **~12 GB** on disk (`du -sk`, 2026-12-03 = 12,461,268 KB — 7.5 GB SCons cache + 2.1 GB engine source; earlier records said 19 GB): Emscripten 6.0.12, Python 3.12.16 (+ zstandard 0.25.0), SCons 4.11.1, MoltenVK 1.4.2, `engine/source` = 4.8-rc1 + the current (final) stack (**re-synced from `/tmp/godot48-rc1` inside the build lock before every build/export**; last re-synced for the 2026-12-03 14:21-14:30 DR-free rebuild — the tree carries the DR-free stack, verified by the absence of the `dynamic_resolution` members; the 12:56 sync served the earlier accurate-refresh-rate site export). It is the single source Grit builds editor and web templates from, so concurrent agents each rsync their variant in inside the lock and a build only reflects the stack synced in that window. Also `scons-cache`, `engine/source/out/grit-profiles/*` (seeded per profile on export) and `tint-cli-cache`. **Host dependency of the final stack:** Grit per-project web builds need `glslangValidator` on PATH (`/opt/homebrew/bin/glslangValidator`; `GLSLANG=` honoured) for the new `drivers/webgpu/wgsl_precompile.py` step. **Grit profile trees** (`engine/source/out/grit-profiles/<hash>-web-wasm32-release`) are keyed by the build profile + `engine_id`, **not** by engine source, so a reused tree can serve a stale template: delete the profile directory before an export whose engine changed (that is what the 12:08 site re-export did; the previous tree still held the intermediate-wrapper wasm). Heavy work serialises on `/tmp/fast-godot-build.lock` (macOS has no `flock(1)`; shim `/tmp/fg-verify/bin/flock`) |
| staged editor | `out/editor-staging/Fast_Godot_4.8.app` = **`4.8.rc.custom_build.7c97c2977`**, **rebuilt 2026-12-03 14:21 and staged 14:24** from the DR-free stack in `/tmp/godot48-rc1` with the module config forced (an interim 11:45 binary had lost `CFFI`; see the build-worktree row) (`Contents/MacOS/Godot` 111,224,112 B, sha256 `6dc2e2df…`; staged zip `Fast_Godot_4.8-macos.zip` 58,396,486 B, sha256 `5b0b3be7…`; ad-hoc signed). The raw build is `/tmp/godot48-rc1/bin/godot.macos.editor.arm64` 111,874,408 B sha256 `818df1c0…` |
| installed editor | `~/Applications/Fast_Godot_4.8.app` is **updated to the same 2026-12-03 14:24 staged build** (sha256 `6dc2e2df…`); ClassDB on it exposes no `dynamic_resolution` members, the MABA mode 6 is present and the CFFI module (`CFFI` singleton + 14 classes verified in ClassDB) |
| web template | **Rebuilt 2026-12-03 14:26/14:28 from the DR-free stack with the accurate refresh-rate probe** (`/tmp/godot48-rc1`, `platform=web target=template_release webgpu=yes opengl3=no optimize=speed module_cffi_enabled=no forward_mobile_renderer=no`, Emscripten 6.0.12): `godot.web.template_release.wasm32.nothreads.zip` **13,986,044 B** sha256 `194865bd…` (inner `godot.wasm` 49,989,356 B sha256 `885a6975…`); `godot.web.template_release.wasm32.zip` **13,963,841 B** sha256 `b221da06…` (inner `godot.wasm` 49,494,268 B sha256 `6de26c36…`). The shell JS (`godot.js`, exported as `index.js`) carries the one-second-window refresh probe; the inner wasm were rebuilt but are otherwise unchanged |
| export test site | `/Users/orangetek/site` (the Web Server app's `root_dir`, served publicly as `godotexamples.com`) — **2026-12-03 14:30 build (DR-free stack: MABA 3 temporal upscaler + accurate web refresh-rate probe, the TPS demo's GDScript adaptive-resolution controller; GI parity, positional shadows, no pmndrs upscalers)** is the **threads=yes, UNBAKED TPS HTML5 Fast Forward+** export of `~/Downloads/tps-demo-4.5-90f2e38` with the faithful demo updates: `index.html` 5,890 B (sha256 `1b5cd6c3…`, `const GODOT_THREADS_ENABLED = true;`), `index.wasm` **50,928,687 B** sha256 **`37d469a9…`**, `index.pck` **596,869,280 B** sha256 **`6cd1c530…`**. Browser check (headless Chrome, WebGPU/Dawn-Metal, COOP/COEP, 60 Hz rAF): `?bench=1&phases=0.375:6&dr=1&drmin=0.35` — the demo's GDScript controller targets the measured rAF cadence (`[AR] … target=16.67ms(60 Hz vsync)`), adapts the scale (0.59 → 0.57 → 0.60 over 8 s) and holds 60 fps with **0 GPU-validation / 0 SPIR-V→WGSL / 0 script errors**. The web display server still reports the measured cadence through `DisplayServer.screen_get_refresh_rate()` (the refresh probe was kept; the earlier headed-Brave 165 Hz check used the since-removed engine controller). `~/site/maba_parity/` also holds the deterministic upscaler A/B demo export. `/tmp/site-pre-final` holds the pre-probe-fix site wasm/pck/html for rollback |
| build record | `out/editor-staging/Fast_Godot_4.8_BUILD.txt` is **refreshed for the 2026-12-03 14:21-14:30 rebuild** (header "state at 2026-12-03 14:30: DR-free stack", editor/template/site hashes, the engine-DR-removal + ClassDB verification and the GDScript-controller web check; the CFFI-module and Grit-profile notes from the earlier 12:05-12:08 cycle are kept below it). Not part of `patches/` |
| source release | **removed 2026-11-26** (was tag `4.8-beta5-source` = `35e42f7d` + `fast-godot-4.8-beta5-src.zip`). New builds bootstrap from Godot's repo + the current patch **branch** (`4.8-rc1`; all tags are gone since 2026-11-28); editors built before the removal can no longer provision a fresh toolchain |

**Artifact note (2026-12-03 14:30):** the current bundle is `0005` = 6,081,264 B (`0003` = 59,412 B; the accurate refresh-rate probe is unchanged) and it round-trips byte-identically (re-run 2026-12-03 14:22 after the engine dynamic-resolution port removal). Editor: built 14:21, staged/installed 14:24 from the DR-free stack with the generated module config forced; ClassDB on the staged app exposes no `dynamic_resolution` members, MABA mode 6 is present and the `CFFI` module is present. Templates: rebuilt 14:26/14:28. Site: re-exported 14:30 from a freshly seeded Grit profile; browser check (headless Chrome/WebGPU, 60 Hz rAF) shows the GDScript adaptive controller targeting the measured cadence (`[AR] … target=16.67ms(60 Hz vsync)`), the scale adapting 0.59→0.57→0.60 in 8 s, 60 fps and 0 GPU/SPIR-V/script errors. `BUILD.txt` is refreshed for the 14:30 build.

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
   buffers in one stage were rejected. **2026-12-02 web refresh probe, made accurate 2026-12-03:** `engine.js` measures the rAF cadence in one-second windows (maximum window output, coalesced frames corrected to whole intervals), `library_godot_display.js` (added to the layer list) exposes it, and `display_server_web.cpp` returns it from `screen_get_refresh_rate()`; `0003` is now **59,400 B** with a **19**-path layer list.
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
   declaration). **Raw-WGSL compute path** (generic driver support; formerly
   used by the removed pmndrs upscalers): container
   `set_code_from_wgsl_compute()` fills reflection + per-stage WGSL and
   mechanically rewrites authored `@binding(N)` → `@binding(2*N)` (the driver's
   SPIR-V binding-doubling convention), plus a reflection↔WGSL pair check;
   `_shader_build()` recognises the raw stage marker (WGSL present, SPIR-V
   empty) and skips the Tint-output WGSL rewrites for it. **4.8-rc1 rebase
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
   per-resource requirement comparison uses. `0004` is now **954,328 B**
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
   WebGPU storage compatibility. **Raw-WGSL RD API** (generic; used only by the
   removed pmndrs upscalers in the 2026-12-01 build): `WGSLUniform`/
   `WGSLShaderData`, `RenderingDevice::shader_create_from_wgsl()`, shared private
   `_shader_register()`, non-pure
   `RenderingDeviceDriver::shader_create_from_wgsl()` default-failing hook,
   `SUPPORTS_RAW_WGSL_COMPUTE` feature. **HTML5 threads fix (2026-11-28):**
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
   `0005` is now **5,957,901 B** and its layer list is **162** paths. **MABA 3 temporal
   upscaler (2026-12-02):** `effects/maba.{h,cpp}` + `shaders/effects/maba_tsr_{resolve,
   present}.glsl` (new scaling mode 6, native + WebGPU) — that took the `0005` layer list to
   **169** paths / **6,074,479 B**; the 2026-12-02 dynamic-resolution governor added three
   more paths (172 paths), and the 2026-12-03 engine dynamic-resolution removal left the path
   count unchanged, so `0005` is now **172** paths / **6,081,264 B**.
6. `0006-thirdparty-vendored` — Tint + SPIRV-Tools + the MABA Upscaler 3
   license/notice under `thirdparty/maba_upscaler/` (1,220 layer paths).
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
working-tree changes (**1,812 changed files covered by the 1,818-path layer union**, 0 uncovered;
the rebase used `git apply --3way` with one resolved shader conflict, see the
rc1 section). The old `/tmp/godot48` beta worktree was pruned with `/tmp` on 2026-12-01 and is not used by rc1 builds. The
patch stack is the source of truth: regenerate from `/tmp/godot48-rc1`, or
apply the repo's `patches/*.patch` files to a fresh checkout of `7c97c29779`
if `/tmp` is wiped. Ancestors of the beta worktree (historical): bundle-lock
bootstrap `582d619026`, patches/ layout `cdc0907bf6`, ring hardening
`9267990dcd`, source bootstrap `130ed7f48d`, MSAA mitigation `a495fc3e93`,
pack-key port `834c3d4fc2`.

Staged build (gitignored): `out/editor-staging/`
- `Fast_Godot_4.8.app` (**`4.8.rc.custom_build.7c97c2977`**, Fast Godot icon,
  ad-hoc signed; **rebuilt 2026-12-03 14:21 and staged 14:24 from the DR-free stack**
  (module config forced to regenerate), `Contents/MacOS/Godot` 111,224,112 B,
  sha256 `6dc2e2df…`; raw `bin/` 111,874,408 B sha256 `818df1c0…`) and
  `Fast_Godot_4.8-macos.zip` (58,396,486 B, sha256 `5b0b3be7…`)
- `godot.web.template_release.wasm32.nothreads.zip` (default build; rebuilt
  2026-12-03 14:26, **13,986,044 B**, zip sha256 `194865bd…`; its
  `godot.wasm` 49,989,356 B sha256 `885a6975…`; Forward+ only, threads=no)
- `godot.web.template_release.wasm32.zip` (**opt-in threaded build**;
  rebuilt 2026-12-03 14:28, 13,963,841 B, zip sha256 `b221da06…`; its
  `godot.wasm` 49,494,268 B sha256 `6de26c36…`)
- `Fast_Godot_4.8_BUILD.txt` — **refreshed for the 2026-12-03 14:21-14:30
  rebuild** (98,137 B): header "state at 2026-12-03 14:30: engine MABA
  dynamic-resolution port removed (DR-free stack)", editor/template/site
  hashes, the rebuild recipe and the verification summary; the 12:57 record
  follows as history
The launchable install `~/Applications/Fast_Godot_4.8.app` is **updated to the
same 2026-12-03 14:24 build** (sha256 `6dc2e2df…`).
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
  --export-release "HTML5 Fast" "<site>/index.html"
```
Exports go straight to the Godot Web Server site root:
`~/site` (the Web Server app's configured `root_dir`, served as `godotexamples.com`).
Results (recorded 2026-11-27, while HTML5 exports still baked shaders):
test_project cold export 5m22s, warm 12s (SCons object cache + host tint-cli
cache). Exports no longer bake shaders
(the option was removed 2026-12-01), so a web build
translates/compiles its shaders at runtime on first load — which is also why
the TPS PCK dropped from ~1.0 GB baked to ~597 MB. The current published site
(`~/site`) is the **threads=yes, unbaked TPS Forward+** export re-exported
2026-12-03 14:30: `index.wasm` 50,928,687 B sha256 `37d469a9…`, `index.pck`
596,869,280 B sha256 `6cd1c530…`, `index.html` 5,890 B sha256 `1b5cd6c3…`
(headless Chrome/WebGPU check on the DR-free stack: the demo's GDScript adaptive
controller targets the measured 60 Hz cadence and holds 60 fps with 0
GPU/SPIR-V/script errors; see the Environment snapshot row). Earlier
exports remain as history: the
beta threads-fix build (2026-11-28 09:55:13, wasm `a3772909…`), the
occlusion-only build (02:15:57, wasm `e50a901b…`), the reverted spatial-only
build (00:54:36, wasm `98ac9e82…`), the M2 temporal build (00:28:52, wasm
`3fab49b3…`), the spatial-mode build (2026-11-27 21:53:27, wasm `3b25ba0b…`)
and the 20:47 bool-setting A/B (`/tmp/site-pmndrs`, `/tmp/site-fsr1`).

### Browser verification recipe (Forward+)

1. Export the TPS project (project setting `rendering_method.web="forward_plus"`;
   no `--rendering-method` flag is needed since HTML5 exports never bake) into
   `~/site`.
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
6. To exercise the 3D upscalers, use the TPS **Settings** screen:
   **Resolution Scale Filter → AMD FSR 1.0 / AMD FSR 2.2 → Apply**, then PLAY
   (the resolution scale must be below Native). Expect 60 fps with 0 validation
   errors and no upscaler-specific warnings in the console; a saved filter that
   the engine no longer offers (e.g. a mode removed in a later 2026-12-02 build)
   is reset to the configured default by the demo's sanitizer.


7. Confirm the pmndrs removal: the demo Settings screen has only
   Bilinear / AMD FSR 1.0 / AMD FSR 2.2 in Resolution Scale Filter, and neither
   the served wasm nor the PCK contains `pmndrs`, `[PMNDRS]` or
   `temporal upscaler` strings (`strings -a index.wasm | grep -ci pmndrs` → 0).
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
`rendering/webgpu/disable_batching` disabled the batch/firstInstance traits and
was used to rule the batching path out (the setting and those traits were removed
2026-11-30).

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

The pmndrs spatial scaling mode (mode 6) that briefly shared this slot was
removed on 2026-12-02; mode 1 is real AMD FSR 1. See `PATCH_STACK.md` for the
removal and the two 2026-12-02 sections at the top of this file.

**2026-11-28 note:** during the temporal milestone-2 work FSR 2 was reported as
disabled / falling back to FSR 1 on the WebGPU build (its B10G11R11 storage
requirement), so it was not usable as a temporal A/B reference. The FSR 2 text
above is the dated 2026-11-27 record; re-check FSR 2 status if a future retry
wants it as a reference.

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

Remaining Forward+ limitations as of 2026-11-27 (several are since closed — SDFGI
occlusion and the packed-light-path difference were fixed by the 2026-12-02
GI-parity work, and HTML5 no longer bakes shaders since 2026-12-01; see the
2026-12-02 blocks at the top and `GI_PARITY.md`):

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
`archive/TPS_WEBGPU_VS_NATIVE_PERF.md`) is no longer a visual no-op: shadows-on now
shows shadows, so the ~1.35-1.6 ms shadow-atlas cost is a real quality/perf
trade-off. **Follow-up (2026-12-02):** this scissor fix only made a *single*
positional light's shadow visible; with several positional lights the whole
atlas was being cleared per pass (WebGPU has no render area) and OmniLight3D's
forced dual-paraboloid path never flagged its pipeline set. Both are fixed in
the "WebGPU positional shadow fix" section at the top of this file.

## TPS demo settings fixes — upscaler default and reversible shadow toggle (2026-12-01)

Demo-side fixes, applied to the demo project (the demo is not part of the patch
stack; the changes are kept for reference as
`docs/tps_settings_and_shadow_toggle.patch`, with the later pmndrs-removal
patches — `docs/tps_pmndrs_spatial_removed.patch`,
`docs/tps_pmndrs_temporal_removed.patch` — applied on top of it):

- **A stale saved scaling filter made Settings look like FSR 2 forever.** The
  demo loads `user://settings.ini` (IndexedDB on web) and only fills *missing*
  keys, so an old value saved by an earlier build survived every launch: a
  pmndrs spatial/temporal mode the old demo stored, an upscaler mode this engine
  build no longer offers, or a MetalFX mode on the WebGPU driver. The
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


## Safari support — Forward+ works (2026-11-28/29)

> 2026-11-29 state. HTML5 exports stopped baking shaders on 2026-12-01, so the
> current site is an unbaked threads=yes Forward+ build; Safari has not been
> re-verified on it. The two fixes below are independent of baking and are
> still required.

Safari on macOS 27.2 / Apple M5 (WebKit WebGPU) now runs the TPS demo on the
**Forward+ (clustered)** renderer, owner-verified with the then-current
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
   repo, and the archived table in `archive/WEBGPU_DRIVER_MIGRATION.md` compares the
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
   `archive/WEBGPU_FORWARD_PLUS_PERF.md`; the diff is
   `archive/webgpu_forward_plus_perf.patch`, now folded into the patch stack
   (`patches/0004-webgpu-driver.patch` + `patches/0005-engine-renderer-patches.patch`)
   and applied to `/tmp/godot48-rc1` and the toolchain engine source.
5. The **4.7.2 stack is dropped** (2026-11-26): one toolchain, one engine line.
   No fixes are mirrored there; `patches/4.7.2` is frozen for history only (the
   full-source `origin/4.7.2` branch, `d8cb1fd77c`, was deleted from `origin` on
   2026-12-03; the stale local `fresh` branch that pointed there was deleted
   2026-11-28).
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
    editor. Remaining differences at that point: SDFGI occlusion was disabled and
    the editor's packed light path was not bit-identical to the RGBA16F path —
    both were closed by the 2026-12-02 GI-parity rounds (occlusion is now ported
    and verified; see `GI_PARITY.md`). `Forward+ bake is ~1524 stages (~3-6 min)` is
    history for HTML5: since 2026-12-01 web exports do not bake shaders at all
    (the figure only applies to native Fast presets that keep the Shader Baker).
11. **MSAA/depth sampler bindings + TAA (2026-11-27, later) — FIXED.** A
    real-Chrome run with MSAA enabled failed bind-group creation on
    `ResolveShaderRD` (`Filtering sampler ... NonFiltering`); combined
    sampler+texture layouts stored only the texture half, so the driver now
    records `WGShader::sampler_binding_types` and enforces it at creation and in
    cross-shader rebinds. TAA's RG16F previous-velocity buffer (no WebGPU storage
    format) was changed to RGBA16F. Both re-verified with 0 validation errors.
12. **pmndrs upscalers removed (2026-12-02).** The provisional pmndrs spatial
    (mode 6) and temporal (mode 7) upscalers were removed from the stack at the
    owner's request: engine effects, enum values, renderer seams, the WGSL
    tooling, the demo Settings buttons and the port docs are gone. The remaining
    `Scaling3DMode` values were bilinear/nearest (0/5), FSR 1 (1), FSR 2 (2) and
    native MetalFX; the MABA 3 temporal upscaler was then added as mode 6, so
    `SCALING_3D_MODE_MAX` is **7** (`MABA_UPSCALER.md`). Current artifact hashes
    are in the Environment snapshot rows above; the removal details are in the
    two 2026-12-02 sections at the top of this file and in `PATCH_STACK.md`.
13. **Web occlusion culling is enabled but shows no TPS win (2026-11-28).**
    Patch `0003` compiles the raycast/Embree module into web builds, so
    `use_occlusion_culling` is honoured and the build-time warning is gone
    (verified). On the TPS test camera the measured yield is **zero** (0 culls,
    draws unchanged; the occluder never fully covers an instance AABB) — a
    scene with genuinely occluded geometry still needs a benchmark, and the
    Embree memory cost (+1.18 MB wasm and runtime memory, upstream's reason for
    disabling it) should be watched on large scenes. See the web-platform
    section.
14. **Web `threads=yes` — FIXED and browser-verified (2026-11-28), opt-in.**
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
15. **4.8-rc1 rebase follow-ups (2026-11-28).** The base is an upstream master
    rc-state commit that upstream has **not tagged** (`7c97c29779`, "Bump
    version to 4.8-rc"; no `4.8-rc1` git tag upstream — "4.8-rc1" is our name).
    When upstream cuts a real tag, re-pin `patches/upstream.lock` and regenerate
    the stack. The GitHub repo **default branch** was switched from `4.8-beta5`
    to `4.8-rc1` on 2026-11-28 (`gh api -X PATCH repos/2maac/fast-godot -f
    default_branch=4.8-rc1`; remote `HEAD` now resolves to the `4.8-rc1` tip).
    The `4.8-rc1` branch is pushed (rebase stack commit `76d82e9993`; engine tip
    `b1987bbeaf9`, 2026-12-03, docs commits above it); **all tags were deleted on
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
16. **Safari: Forward+ works (2026-11-29), owner-verified with the threaded +
    baked site build.** (Baking was removed from HTML5 exports on 2026-12-01,
    so the current unbaked build has not been re-verified in Safari; the two
    fixes below are still required.) Requires the 44-texture clustered gate (patch `0005`)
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
    shaders actually used (the staged web-template zips were refreshed
    2026-12-03).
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

- **MABA 3 temporal upscaler (2026-12-02)**: the live TPS demo project has a
  **Settings → Resolution Scale Filter → "MABA 3 (Temporal)"** entry (demo-side patch
  `docs/tps_maba3_settings.patch`), so the mode can be evaluated in the browser like
  FSR 1/2 (scale below Native, then Apply). Select it manually with project setting
  `rendering/scaling_3d/mode = 6` (label "MABA 3 (Temporal - Fast)") plus
  `rendering/scaling_3d/scale` (0.5 / 0.59 / 0.67 / 0.77; 1.0 = temporal AA), or per
  viewport with `Viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_MABA`. The present
  sharpness reuses `rendering/scaling_3d/fsr_sharpness` (`clamp(sharpness * 0.3, 0, 0.4)`,
  so the default 0.2 gives the reference's measured 0.06). History resets on render-buffer
  reconfiguration and on camera cuts (translation > 20 m, rotation > 60°, FOV change >
  30 %, ortho switch); multiview/XR falls back to no upscaling. Frame Generation is not
  ported (upstream method, pitfalls and a go/no-go plan: `MABA_FRAMEGEN_PLAN.md`).
  Details: `MABA_UPSCALER.md`; A/B scene: `demos/maba_parity/`.
  Dynamic resolution is no longer engine API: the TPS demo implements the adaptive controller in
  GDScript (`main/main.gd::_process()`, settings keys `video/adaptive_resolution*`, patch
  `docs/tps_adaptive_resolution.patch`); the engine port was removed 2026-12-03.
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
- **HTML5 Fast shader-baking renderer rule (2026-11-29; superseded 2026-12-01)**:
  while HTML5 exports still baked shaders, the baker compiled the *editor's*
  active renderer, so the export had to match `rendering_method.web` (mobile ->
  `mobile`, forward_plus -> `forward_plus`) and a mismatch was rejected. HTML5
  exports no longer bake at all, so no renderer match or `--rendering-method`
  flag is needed; the current `/Users/orangetek/site` build is the unbaked
  threads=yes Forward+ export.
- **Safari support (2026-11-29; not re-verified since HTML5 baking was removed)**:
  Forward+ requires the 44-texture gate (patch `0005`) and the per-stage storage
  limits in `engine.js` (patch `0003`); the 2026-11-29 owner verification used a
  threads=yes + shader_baker build with the TPS demo defaults set to bilinear
  scaling, no AA and LightmapGI. Threaded exports need COOP/COEP hosting; the
  demo's saved `user://settings.ini` overrides those defaults in existing
  browser profiles.
- Never run two exports concurrently (they used to stampede the machine; now
  serialized by the tint-cli lock, but still).
- Building/staging inside Dropbox triggers FileProvider/Spotlight churn; keep
  build trees outside Dropbox (`/tmp` or `~`), stage the final app only.
- Historically `patches/*` tag pushes were force-pushed (branch renamed
  from `4.7.2`/`4.8-beta5`); `.gitignore` on those branches must exclude `out/`
  or a 100 MB app binary gets committed and GitHub rejects the push.
- **The repository is tag-free since 2026-11-28**: every tag was deleted
  locally and on `origin` (`4.8-rc1`, the Godot reference tags and
  `up-4.7.2`). **Since 2026-12-03 the only branch is `4.8-rc1`** (the
  history-only `4.7.2` was deleted from `origin`); verify with
  `git ls-remote origin`.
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
  the last engine/stack commit is `b1987bbeaf9` (2026-12-03 13:02), with the
  docs commits above it (patch `0001`'s provisioner fetches
  `refs/heads/4.8-rc1`). The old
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
  `0004` (32 → 34 paths). Current totals: **1,818 layer paths** covering **1,812 changed
  files** (6 listed paths unmodified, 0 uncovered).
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
  repo was left with two branches and no tags: `4.8-rc1` (current) and `4.7.2`
  (history). **The `4.7.2` branch was then deleted from `origin` on
  2026-12-03**, leaving `4.8-rc1` as the only ref. The remote `HEAD` resolves
  to the `4.8-rc1` branch tip.
- One SDK (Emscripten 6.0.12) serves everything; do not pin a second version.
- The **current** macOS editor build tree is **`/tmp/godot48-rc1`** — the pristine
  stack tree rebuilt 2026-12-01 from the `patches/` bundle (detached at
  `7c97c297793`, 1,812 changed files / 1,818 layer paths, 0 uncovered). Re-apply the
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
- **Both pmndrs upscalers REMOVED (2026-12-02)**: the provisional pmndrs temporal
  upscaler (mode 7 / milestone 2b) and then the spatial one (mode 6) were removed
  entirely at the owner's request — effects, WGSL/SPIR-V modules, enums, project
  settings, viewport/renderer seams, the WGSL→SPIR-V generator and the TPS demo
  Settings entries. **No pmndrs code remains**; do not re-introduce either mode
  without a fresh contract and owner sign-off. The current TPS demo Settings
  screen offers Bilinear / AMD FSR 1.0 / AMD FSR 2.2 plus MABA 3 (Temporal), and
  its settings sanitizer resets a stale saved `scale_filter` (6/7) to the default.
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
  `patches/`; it is the build record. It is **refreshed for the 2026-12-03 14:21-14:30 DR-free-stack rebuild**
  (header "state at 2026-12-03 14:30: DR-free stack": editor raw sha256
  `818df1c0…`, staged `6dc2e2df…`, zip `5b0b3be7…`, both template zips, site
  wasm/pck hashes, the ClassDB/DR-removal verification and the GDScript
  controller web check; the earlier dated sections follow as history).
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
  The repo-side browser harness used for this work is `/tmp/fg-verify/cdp.mjs`
  (headless Chrome CDP; see `demos/shadow_parity/README.md` for the export-side
  matrix check). Kill old `python3 -m http.server` instances before testing: a stale server on a
  reused port will happily serve an old wasm build and produce confusing results.
- **Site reload:** the Godot Web Server site folder is updated in place on every
  export, but browsers cache `index.wasm`/`index.pck`; always hard-reload
  (Cmd+Shift+R) or use a fresh profile before judging a new export.
- Demo graphics settings (MSAA/TAA/FSR mode, etc.) are saved into the browser's
  `user://` config by the TPS settings screen and persist across reloads — reset
  them from the demo menu when comparing runs. The scaling filter is part of
  that saved config: the demo's Settings → Resolution Scale Filter row offers
  Bilinear / AMD FSR 1.0 / AMD FSR 2.2 and **Apply** switches the mode live, so
  A/B runs can toggle it in the browser without a re-export; the TPS
  `scale_filter` is stored as the `Viewport.Scaling3DMode` value. The TPS demo
  also **sanitizes a stale saved filter** (e.g. a removed upscaler mode or a
  value no longer in `supported_scale_filters()`) back to the configured default
  in `settings.gd`. The current site build is the **unbaked
  threads=yes Forward+** TPS export re-exported 2026-12-03 14:30 (hashes in the
  Environment snapshot row); the earlier 2026-11-28/29 baked/nothreads and
  mis-baked mobile builds are history.
