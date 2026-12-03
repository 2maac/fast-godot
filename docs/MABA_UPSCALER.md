# MABA 3 temporal upscaler (native + WebGPU)

Status: **2026-12-03 — first-class 3D scaling mode (added 2026-12-02), verified
natively (Metal) and on WebGPU (Chrome/Dawn); the two outputs are numerically
identical, not bit-exact (74.8 dB PSNR at scale 0.59, 0.000 % of pixels differing
by more than 2/255; 74.4 dB at scale 1.0). The dynamic-resolution governor is a
direct port of the upstream MABA controller (2026-12-03). On WebGPU the governor now runs on a
measured GPU frame time (queue submit -> completion wall clock), so its up-probes jump several rungs
per probe exactly like native.**

A temporal super-resolution upscaler ported from
[MABA Upscaler 3](https://github.com/MABA-Studios321/MABA-Upscaler-3)
(Apache-2.0, Copyright 2026 MABA Studios). It is **part of the engine**, not an addon: it
is a `Viewport.scaling_3d_mode` value that runs in the same pre-tonemap slot as FSR 2 and
uses the engine's jitter, motion-vector and render-buffer plumbing.

| mode | value | notes |
|---|---:|---|
| Bilinear | 0 | |
| FSR 1.0 | 1 | |
| FSR 2.2 | 2 | |
| MetalFX Spatial / Temporal | 3 / 4 | native Metal only |
| Nearest | 5 | |
| **MABA 3 (Temporal - Fast)** | **6** | new, append-only (old saved values keep their meaning) |
| `SCALING_3D_MODE_MAX` | 7 | |

Select it like any other upscaler: project setting
`rendering/scaling_3d/mode = 6` plus `rendering/scaling_3d/scale` (0.5 / 0.59 / 0.67 /
0.77 are the reference presets; 1.0 is "native AA" temporal anti-aliasing), or per
viewport with `Viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_MABA`.

## What was ported, and what was not

Ported (the whole "temporal super-resolution" path):

* the **resolve pass**: per output pixel, a 2×2 gather of the jittered internal texels with
  a narrow and a wide distance kernel, local YCoCg mean/σ min/max clamp, history
  reprojection, disocclusion rejection and a weighted running average;
* the **present pass**: colour decompression plus the clamped 5-tap sharpen;
* the **jitter contract**: Halton(2,3) sub-texel jitter, content moved by +jitter, reset
  rules. Godot already generates this jitter for temporal scaling modes
  (`RendererSceneCull::render_camera`, `8 * (target/render)^2` phases) and applies it to
  the scene projection, so the engine's jitter is reused as-is.

Not ported, on purpose:

* **Frame Generation** (2x/3x). The reference implementation reprojects *camera motion
  only* (objects that move by themselves step at the rendered rate), and a correct
  version needs a present-loop that inserts generated frames plus per-pixel motion
  vectors. It is a separate feature; the temporal upscaler was requested first.
* the **spatial EASU/RCAS upscaler**. EASU is FSR 1.0-derived and this engine already ships
  real FSR 1.
* the upstream addon's *GDScript UI plumbing* for the dynamic-resolution controller (the
  controller itself **is** ported as an engine feature — see
  [Dynamic resolution](#dynamic-resolution-auto) below).
* the **Colour-adjust/glow/DoF/auto-exposure workarounds**. The addon had to reimplement
  tonemapping because it displays its own texture; an engine mode runs before the normal
  tonemapper, so glow, DoF, colour adjustments and auto-exposure keep working unchanged.

## How it runs in Godot

Same shape as the FSR 2 path (`RenderForwardClustered`):

1. The scene renders at `internal_size = target_size * scaling_3d_scale` with the engine
   jitter (mode classified as `VIEWPORT_SCALING_3D_TYPE_TEMPORAL`). TAA is disabled
   automatically for temporal modes.
2. Motion vectors: the dedicated motion pass renders moving objects; `MotionVectorsStore`
   fills the rest of the velocity buffer with camera motion derived from depth (the same
   helper MetalFX temporal uses), so the resolve sees a valid `prev_uv - cur_uv` velocity
   for every pixel — **not** the addon's camera-only reprojection.
3. `MABAEffect::process()` runs at target resolution in the pre-tonemap slot
   (`render_forward_clustered.cpp`, `SCALE_MABA` branch):
   * **resolve pass** (`maba_tsr_resolve.glsl`), three render targets:
     history RGBA16F (rgb = colour compressed as `c/(1+luma)`, a = accumulated weight/12),
     shown RGBA16F, and previous-frame linear depth R16F;
   * **present pass** (`maba_tsr_present.glsl`): decompress the shown image, apply the 5-tap
     clamped sharpen and write it into the engine's `upscaled_texture` (RGBA16F).
4. Normal tonemapping/post-processing continues on the upscaled texture (glow, DoF,
   auto-exposure, colour adjustments, FXAA/SMAA all apply at output resolution).

The history lives at output resolution and survives render-scale changes (dynamic
resolution); it is dropped when the render buffers are re-created (viewport resize, mode
change) and on the camera-cut heuristic below.

### Fixed reference constants

Nothing is exposed as a project setting except the mode, the scale factor and the
existing `rendering/scaling_3d/fsr_sharpness`:

| parameter | value | where |
|---|---:|---|
| narrow kernel `R` | 3.0 | shader (the Godot-tuned reference value) |
| wide kernel `RW` | 0.5 | shader |
| weight cap `WMAX` | 12 | shader |
| history/wide mix `PRIOR` | 0.5 | shader |
| motion distrust `MOTION_K` | 8.0 | shader |
| depth test gating | 0.15 render texels | shader |
| taps | 2×2 (4 reads) | shader |
| depth tolerance | 0.01 (relative) | `MABA_DEPTH_TOLERANCE` |
| clip gamma | 1.25 | `MABA_CLIP_GAMMA` |
| present sharpness | `clamp(fsr_sharpness * 0.3, 0, 0.4)` | `render_forward_clustered.cpp` |

With the default `rendering/scaling_3d/fsr_sharpness = 0.2` the sharpen is **0.06**, the
reference project's measured default (their UI 0.5 × 0.12). Raising sharpness to 1.0 gives
0.3, the top of the useful range.

### Dynamic resolution (auto)

The engine implements the upstream MABA **dynamic-resolution governor** as a first-class
`Viewport` feature: the MABA internal render scale adapts in **1 % steps** on the 0.30..1.00 ladder to
the target frame time — it steps **down** while the presented rate misses the target and **up-probes**
while the target is held, keeping the best image quality that still meets it. The target is the VSync
interval: it is taken from the display refresh rate when the platform reports it (exact, and the only
way to tell "over budget" apart from "holding VSync" when the presented interval is stable), with a
behavioural floor probe as the fallback on platforms that cannot report it (the web display server).
The controller is a **direct port of the upstream MABA dynamic controller**: `MabaUpdateDynamic()`
from [`src/maba_upscaler.h`](https://github.com/MABA-Studios321/MABA-Upscaler-3/blob/2e4b7c4/src/maba_upscaler.h)
(Apache-2.0, Copyright 2026 MABA Studios), line-for-line apart from the rung/percent helpers. The
smoothed frame time is an EMA (weight 0.1); **20 over-budget frames step the scale down one 1 %
rung**, while after a run of good frames a **step-up probe climbs as many rungs as the measured
headroom predicts** (frame time at a higher rung estimated as `avg * (pct_high / pct_now)²` — an
upper bound, fixed costs do not grow — taking the highest rung that fits in **90 % of the budget**,
at most **16 rungs**). A probe that breaks the budget reverts to the rung it started from in one
step and **doubles the waiting interval** (180 → 3600 good frames); after 300 good frames the
probe is proven and the interval halves back down to 180. The timing input is the upstream's
**recommended GPU-only frame time**: the engine enables the viewport render-time measurement
(`RENDER_TIMESTAMP` `vp_begin`/`vp_end`) so a VSync-capped presented interval cannot hide GPU
headroom. On WebGPU, where normal pages get no timestamp write method (see "GPU-time source on the
web" below), the driver reports a wall-clock GPU frame time (submit -> queue completion) and the
governor uses it as the GPU-only input, so it sees real headroom and jumps several rungs per probe
like native; only if no driver timing is available at all does it fall back to the presented interval
(upstream's `MabaBeginFrame()` mode). The target is the VSync
interval (display refresh rate when reported, behavioural floor probe otherwise) or, when
`dynamic_resolution_target_fps` is set, `1000 / fps`. It is **off by default**.

**Settings / API**

| surface | value |
|---|---|
| `rendering/scaling_3d/dynamic_resolution/enabled` | bool, default `false` |
| `rendering/scaling_3d/dynamic_resolution/target_fps` | int, default `0`; `0` = auto = target the display refresh / VSync cap (measured directly where the platform reports it, calibrated behaviourally otherwise) and hold it bidirectionally (an active `Engine.max_fps` is used as the target when set), `>0` = explicit target FPS |
| `rendering/scaling_3d/dynamic_resolution/min_scale` | float, default `0.35`; the floor, reachable down to the ladder floor **0.30** (values below 0.30 clamp) |
| `rendering/scaling_3d/dynamic_resolution/max_scale` | float, default `1.0` — the **ceiling**; the governor always starts here (1.00 = native) and moves the scale between this and `min_scale` |
| `rendering/scaling_3d/dynamic_resolution/debug` | bool, prints `[DR]` lines |
| `Viewport.dynamic_resolution_enabled` / `_target_fps` / `_min_scale` / `_max_scale` | per-viewport properties (initialised from the project settings) |
| `RenderingServer.viewport_set_dynamic_resolution_enabled()` / `..._target_fps()` / `..._scale_range()` | runtime API |
| `RenderingServer.viewport_get_dynamic_resolution_scale()` / `Viewport.get_dynamic_resolution_scale()` | read the **current adapted** render scale (the `scaling_3d_scale` property keeps the user's anchor value) |

**Behaviour** (bidirectional, VSync-targeted)

* **Ceiling = `dynamic_resolution_max_scale` (default 1.00 / native) and the start is always the
  ceiling.** Enabling dynamic resolution immediately puts the viewport at 1.00 and the governor only
  moves the internal scale between `min_scale` and the ceiling. The user's Resolution Scale preset
  (`Viewport.scaling_3d_scale`) is **ignored while dynamic resolution is enabled** (the demo greys out
  the Resolution Scale buttons and shows Native as the effective starting point); the preset applies
  again once it is disabled.
* **Explicit target (FPS limit > 0).** The target is `1000 / fps` and the governor runs the same
  bidirectional controller as the auto target: the EMA-smoothed frame time above `target * 1.02`
  for 20 consecutive frames steps the scale down one rung, and a step-up probe after 180 good
  frames climbs back while the target is held.
* **Auto (FPS limit 0, VSync enabled).** The target is the VSync interval:
  - **Measured refresh target** (macOS/Windows/Linux): the display refresh rate is queried every
    30 frames and its period is the cap directly. It is validated against the floor probe (the
    presented interval can never be faster than VSync, so a report that contradicts the floor
    measurement is ignored), and a change of more than ~5 % (window moved to another screen/refresh
    mode) re-calibrates. This is what makes the over-budget case work: when even the floor scale is
    over budget (e.g. a 5K output whose MABA resolve/present passes alone exceed the budget), the
    floor-probe mean is the **bottleneck interval**, not the VSync interval, and using it would stop
    the downscale above `min_scale` while the presented rate is still below VSync. With the measured
    target the loop keeps stepping down to `min_scale` and holds there.
  - **Web (rAF cadence probe).** The web display server has no refresh-rate API (WebGPU has no
    presentation-timing surface either), so the shell measures the requestAnimationFrame cadence at
    startup — 24 samples while the wasm loads; median for a tight cadence, median of the lowest
    quartile when frames coalesce; the samples must sit near integer multiples of the period or
    nothing is published — and `screen_get_refresh_rate()` returns it. When the probe has no value
    (hidden tab, uncapped/non-quantised cadence) the **behavioural fallback** applies: floor probe =
    **mean of 60** presented intervals (the true average presented rate — the VSync interval only
    when the floor scale actually holds VSync), then a bounded binary search with median probes for
    the highest rung that holds it.
  - Both paths then run the **upstream controller** (`MabaUpdateDynamic`, constants below):
    - **Down:** the frame time is smoothed with an EMA (weight 0.1; a frame time of 0 or >1000 ms is
      ignored as a pause/loading hitch); when the smoothed time is above `target * 1.02` for **20
      consecutive frames**, the scale steps down **one 1 % rung** (or, if a step-up probe is still on
      trial, back to the rung the probe started from in one step) and the smoothed time is reset to
      the target;
    - **Up:** after **180 good frames** (no over-budget frame) a step-up probe runs. It always takes
      at least one rung and takes more only when the predicted time still fits in **90 % of the
      budget**, using `predicted = avg * (pct_high / pct_now)²` and at most **16 rungs**. A probe
      that goes over budget reverts the whole step and doubles the next waiting interval (up to
      **3600** good frames); **300** good frames after a step up prove it and halve the interval
      back towards 180. This is the upstream's anti-oscillation design: fast multi-rung recovery,
      conservative 1 % steps down and exponentially rarer probes near the limit.
    The engine feeds this controller the **GPU-only frame time** (upstream `MabaBeginFrameGpu`) via
    the viewport render-time measurement (`RENDER_TIMESTAMP` `vp_begin`/`vp_end`), because a
    VSync-capped presented interval cannot show GPU headroom. Where GPU timestamp queries are
    unusable (WebGPU: normal pages expose the feature but no timestamp write method), the driver's
    measured wall-clock GPU frame time is used instead (see "GPU-time source on the web"), so the
    same multi-rung prediction works there; only a platform with neither falls back to the presented
    interval (upstream's `MabaBeginFrame()` mode). When the rate is bounded by something other than the
    internal scale (5K/1440p MABA output passes, post/CPU) the GPU time stays over budget and the
    1 %-per-step-down loop walks to `min_scale` and holds there.
* **Floor** = `dynamic_resolution_min_scale`, clamped to the 0.30 ladder floor; ladder 0.30 (rung
  −20) … 1.00 (rung 51), 1 % steps.
* **MABA interaction.** Each step reconfigures the 3D render buffers (new internal size), but the
  MABA temporal history lives at output resolution: `MABAEffect` reclaims its context across the
  scale-only reconfigure (`_ensure_targets` keeps the history when the target size is unchanged) so
  temporal accumulation is **not** reset by a step (verified `first_frame=0` on every step).
  Dynamic resolution requires the MABA temporal scaling mode (`Viewport.scaling_3d_mode = 6`); on
  any other mode it logs one warning and stays inert.
* **Debug** (`.../debug=true`): `[DR] … scale/rung/ceil/lo/target(display|behavioural|fps)/frame/gpu/avg/over/good/upwait/probe/state`
  (a line on every rung change and every ~60 frames).

**GPU-time source on the web.** Normal Chrome pages advertise the `timestamp-query` feature but
expose **no timestamp write method** (`GPUCommandEncoder.writeTimestamp` is absent; pass-level writes
need `chromium-experimental-timestamp-query-inside-passes`; with `--enable-unsafe-webgpu` the standard
method appears and works — verified on Chrome 158/Dawn-Metal). The WebGPU driver therefore measures
the frame's GPU wall-clock time itself: the frame's single `wgpuQueueSubmit` is timed until
`wgpuQueueOnSubmittedWorkDone` resolves (`RenderingDeviceDriverWebGPU::last_frame_gpu_time_usec`),
exposed through `RenderingDeviceDriver::get_last_frame_gpu_time_usec()` /
`RenderingDevice::get_last_frame_gpu_time_usec()`. The estimate is ~0.5-1 ms idle and tracks real GPU
load (1.0 ms idle → 6.8 ms under a heavy dispatch inside a 60 Hz rAF loop); it includes callback
scheduling overhead, which makes it slightly conservative. `RendererViewport::_dr_update()` uses it
whenever timestamp queries report nothing; every other driver returns 0, so native (timestamp) and the
presented-interval fallback are unchanged. Measured on a TPS Forward+ export at 1280x720:
`gpu=7.7-10.1 ms` against the `16.67ms(display)` target, and after a forced down-phase the governor
climbed **0.63 → 0.79 → 0.95 → 1.00 in ~20 s** in 16-rung steps (the upstream headroom prediction on
the measured GPU time) — the native multi-rung response, instead of the previous 1 %-per-~5 s crawl.
At 3840x2160 the frame is output-bound (~17-22 ms of GPU time at every internal scale), so the
governor floors at 0.30 and holds it with up-probes reverting at the margin — the same as native on
an output-bound scene.

**TPS demo.** Settings screen rows:

* **Dynamic Resolution: Disabled / Enabled** — persisted as `video/dynamic_resolution`; enabling it
  selects the MABA 3 filter automatically and disables/greys the Resolution Scale presets (the
  governor always starts at 1.0); the status label shows
  `Active (target <N fps | VSync cap>, scale X.XX, min Y.YY)` or
  `Inactive: requires the MABA 3 filter`. Disabling it restores the previously saved Resolution Scale
  preset on Apply.
* **Dynamic Min Scale: 0.30 / 0.50 / 0.70 / 1.00** — persisted as
  `video/dynamic_resolution_min_scale` (the TPS project ships **0.30**).

**Current scale / on-screen stats.** The current adapted scale is exposed at runtime as
`Viewport.get_dynamic_resolution_scale()` (and `RenderingServer.viewport_get_dynamic_resolution_scale()`;
the demo helper is `Settings.dynamic_resolution_current_scale(window)`). The TPS level's on-screen
debug overlay (`toggle_debug` action) now prints it with the other stats:

```
FPS: 142.0
VSync: Enabled
Render Scale: 0.99
Dynamic Res: VSync cap (min 0.30)
Memory: ...
Online: ...
```

and the bench stats carry it too (`[BENCH] t=… fps=… dscale=0.99`, `[BENCH] SUMMARY … dscale=…`).
Screenshot of the overlay with the new lines:
[`tps_dynamic_resolution_overlay.png`](tps_dynamic_resolution_overlay.png).

Patch: [`tps_dynamic_resolution.patch`](tps_dynamic_resolution.patch); screenshot:
[`tps_dynamic_resolution.png`](tps_dynamic_resolution.png). The demo's `project.godot` ships the
five `scaling_3d/dynamic_resolution/*` defaults (`enabled=false`, `target_fps=0`, `min_scale=0.3`,
`max_scale=1.0`, `debug=true`), and the bench autoload accepts
`--bench-dr=1 --bench-drtarget=<fps> --bench-drmin=<floor> --bench-drdebug=1` (web:
`?bench=1&phases=1.0:6&dr=1&drtarget=…`).

**Measured** (native Metal, M5, VSync 165 Hz, MABA parity scene + TPS demo; `--bench-dr=1 --bench-drmin=0.30`):

| scenario | result |
|---|---|
| 1920x1080 windowed TPS | calibration seeds rung 0.71; the controller then climbs ~1 rung per proven probe (GPU time ~5.9 ms vs the 6.06 ms budget leaves little multi-rung headroom): **0.78 after 10 s**, FPS **165.0** (VSync held), 0 GPU-validation errors |
| 1280x720 windowed, GI/shadows off (light) | calibration 0.99, holds **1.00**, FPS **165.0** |
| 2560x1440 windowed TPS | calibration fast path to **0.30** (floor is still over budget), holds there at 152.6 fps — the 1440p MABA output passes are the bottleneck |
| movement | down: **1 % rung per 20 over-budget frames**; up: one rung (or as many as `avg*(pct_high/pct_now)² ≤ 0.90·budget` predicts, ≤16) after 180 good frames, reverted as a whole and with a doubled back-off (up to 3600 good frames) when a probe fails |
| floor / explicit target | VSync OFF + explicit unreachable target floors at 0.30 and holds; explicit 60 fps target stays at the ceiling; VSync OFF + auto is inert |
| any | MABA history preserved on every step (`[DR] maba history kept … first_frame=0`); non-MABA warns once and stays inert; disabled → no `[DR]` lines/behaviour change |

WebGPU (Chrome 158 headless/Dawn-Metal on the refreshed TPS site, 2026-12-03 09:35 build): the web
display server now reports the measured refresh rate (`[DR] … refresh=16.67ms`,
`cap=16.67ms(display)`) — `platform/web/js/engine/engine.js` samples the requestAnimationFrame
cadence at startup (browsers, WebGPU included, expose no refresh-rate API) and
`DisplayServerWeb::screen_get_refresh_rate()` returns it. With the demo preset at 0.375 and
`?bench=1&phases=0.375:6&dr=1&drmin=0.30&drdebug=1` the upstream controller holds the measured cap:
`dscale=1.00`, **60.0 fps**, 15 `[DR]` lines over the run, 0 `GPUValidationError` /
0 SPIR-V→WGSL errors. (That run predates the GPU-time source below and reported `gpu=0.00ms`; the
same run now reports a measured GPU time of ~8-10 ms at 720p.) A synthetic monotonically-quantised 165 Hz rAF
cadence gives `refresh=6.06ms` / `cap=6.06ms(display)` (the governor then correctly treats the real
60 Hz frame rate as over budget and holds the floor); the estimator is covered by a 14-case unit
test (60/120/144/165 Hz clean, coalesced/missed-frame cadences, load stalls, hidden tab, a
non-VSync/jittery cadence that is rejected). When the probe has no value the behavioural floor-probe
fallback above is used. An explicit unreachable target (240 fps with an uncapped rAF) still steps
down cleanly to the 0.30 floor (`state=fps`). The web build's on-screen debug overlay shows the live
`Render Scale` / `Dynamic Res` lines and the bench stats include `dscale=…`.

### History reset

There is no engine API for resetting temporal history (FSR 2 has the same problem: its
`reset_accumulation` is hardcoded false). `MABAEffect` resets on:

* the first frame after the context is created (mode change, resize, render-buffer
  reconfiguration);
* a camera discontinuity: translation > 20 m, rotation > 60°, vertical-FOV change > 30 %,
  or an orthographic/perspective switch between frames.

Orthographic cameras are supported (the depth linearisation switches mode); the reference
addon only jittered perspective cameras.

## Files

| file | what |
|---|---|
| `servers/rendering/renderer_rd/effects/maba.{h,cpp}` | effect, per-render-buffer context, history textures, resolve/present pipelines, reset logic |
| `servers/rendering/renderer_rd/shaders/effects/maba_tsr_resolve.glsl` | resolve pass (3 MRT) |
| `servers/rendering/renderer_rd/shaders/effects/maba_tsr_present.glsl` | decompress + clamped 5-tap sharpen |
| `servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.{h,cpp}` | `SCALE_MABA` seam, lazy effect/motion-store creation, `ensure_maba()` context lifecycle |
| `servers/rendering/renderer_rd/renderer_scene_render_rd.cpp` | `use_upscaled_texture` includes MABA |
| `servers/rendering/renderer_viewport.cpp` | availability/fallbacks, render-size switch, Forward+ gate; **dynamic-resolution controller** (rung ladder, measured display-refresh / behavioural VSync target, upstream MABA controller: EMA frame time, 20-frame down step, 180-frame up-probe, `[DR]` debug) |
| `drivers/webgpu/rendering_device_driver_webgpu.{h,cpp}` | wall-clock GPU frame time: submit → `wgpuQueueOnSubmittedWorkDone` measurement (normal web pages have no usable timestamp writes) |
| `servers/rendering/rendering_device{,_driver}.{h,cpp}` | `get_last_frame_gpu_time_usec()` pass-through so the viewport can consume the driver's measured GPU time |
| `platform/web/js/engine/engine.js`, `platform/web/js/libs/library_godot_display.js`, `platform/web/display_server_web.cpp` | web refresh-rate probe: startup rAF-cadence measurement + `DisplayServerWeb::screen_get_refresh_rate()` |
| `scene/main/viewport.{h,cpp}`, `servers/rendering/rendering_server{,_default}.{h,cpp}` | `dynamic_resolution_*` Viewport properties + RenderingServer setters/project settings |
| `servers/rendering/renderer_rd/effects/maba.{h,cpp}` | context reclaim across scale-only render-buffer reconfiguration (history preserved) |

| `servers/rendering/rendering_server_enums.h`, `scene/main/viewport.{h,cpp}`, `servers/rendering/rendering_server.cpp` | enum value 6, temporal classification, property/project-setting hints |
| `doc/classes/{Viewport,RenderingServer,ProjectSettings}.xml` | API docs |
| `thirdparty/maba_upscaler/{LICENSE,NOTICE,README.md}` | Apache-2.0 license + notice |
| `demos/maba_parity/` | deterministic A/B scene + scripts (in the fast-godot repo, not the patch stack) |

The WebGPU driver needed **no changes**: the effect is plain fragment passes with three
render targets, sampler2D reads and a 48-byte push constant — all already translated by
the existing SPIR-V→WGSL path.

## Verification (2026-12-02, Apple M5, Chrome 158/Dawn-Metal)

Deterministic scene `demos/maba_parity` (1280×720, procedural high-frequency checker/grid
chart, static and fixed per-frame camera-orbit phases). Ground truth is a native 2×
supersampled render (2560×1440, 2×2 box-downsampled). This chart is deliberately
pathological (near-Nyquist detail at grazing angles), so absolute PSNR is low and only the
relative deltas are meaningful.

### Image quality (scale 0.59 vs 2× SSAA ground truth)

| run | static PSNR | motion PSNR |
|---|---:|---:|
| bilinear | 21.63 dB | 21.74 dB |
| FSR 1.0 | 21.81 dB | 22.00 dB |
| FSR 2.2 (native Metal) | 26.79 dB | 23.10 dB |
| **MABA 3 (native Metal)** | **23.99 dB** | **22.74 dB** |
| MABA 3 at scale 1.0 (native AA) | 26.87 dB | — |
| native-resolution render (no upscaler) | 25.19 dB | — |

WebGPU (Chrome/Dawn) gives the same numbers: MABA 23.99 dB static, 22.74 dB motion (FSR 2
on WebGPU: 23.68 / 22.79 dB; FSR 1: 21.82 / —; bilinear 21.63 / 21.74 dB). On this chart
MABA beats bilinear and FSR 1 by ~2.2 dB static / ~1.0-1.7 dB in motion, and is roughly
level with the WebGPU FSR 2 path; native FSR 2 remains stronger in the static case.
MABA's native-vs-WebGPU output is essentially identical:

| mode | native vs WebGPU PSNR | pixels differing > 2/255 |
|---|---:|---:|
| bilinear | 79.5 dB | 0.000 % |
| FSR 1.0 | 43.7 dB | 5.4 % |
| FSR 2.2 | 27.3 dB | 27.0 % |
| **MABA 3** | **74.8 dB** (0.59) / **74.4 dB** (1.0) | **0.000 %** |

Temporal stability on this chart (consecutive static frames): MABA 27.8 dB vs FSR 2 42 dB
(native) — the reference algorithm deliberately mixes a 4 % current wide-kernel estimate
into every shown pixel, so thin high-contrast edges shimmer slightly more than FSR 2's
fully accumulated history. On normal content the reference measured ~46 dB.

### Real level (TPS demo)

The TPS demo (its own bench autoload, 1920×1080 viewport, 0.375 render scale, 1280×720
window, shadows on, vsync off, Apple M5) measures MABA 3 through the engine setting
directly:

| scale filter | fps (uncapped) | mean frame |
|---|---:|---:|
| bilinear (filter 0) | 134.5 | 7.44 ms |
| **MABA 3 (filter 6)** | **114.8** | **8.71 ms** |

So the two added output-resolution passes cost ~1.3 ms/frame on the real level at this
scale — well inside the 16.6 ms VSync budget, and it is selectable from the demo's
**Settings → Resolution Scale Filter → "MABA 3 (Temporal)"** entry
(`docs/tps_maba3_settings.patch`). Run it natively with
`-- --bench --bench-phases=0.375:6` or on the site with `?bench=1&phases=0.375:6`.

### Runtime

* Native Metal: full scene, 60 fps-class, 0 errors/warnings from the effect.
* WebGPU (headless Chrome 158 / Dawn-Metal, threads=no export): **0
  `GPUValidationError`, 0 SPIR-V→WGSL/Tint errors**, `[MABA] done` in every run, 59-60 fps
  at 1280×720 in both phases (the effect adds two full-screen passes at output
  resolution).
* FSR 1, FSR 2 and bilinear remain selectable and render unchanged (same runs).

### Reproduce

```sh
# native (needs a display)
cd demos/maba_parity
./run_native.sh mode=6 scale=0.59 phase=static settle=120 tag=maba059
./run_native.sh mode=0 scale=1.0  phase=static settle=120 tag=ref   # 1x reference
./run_native.sh mode=0 scale=1.0  phase=static settle=120 tag=ssaa res=2560x1440  # SSAA reference

# web: export the demo with the Fast Godot editor, then
python3 /tmp/fg-verify/serve_coop.py demos/maba_parity/exports/web 8398
NODE=/Users/orangetek/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node
$NODE /tmp/fg-verify/cdp.mjs \
  --url 'http://127.0.0.1:8398/index.html?mode=6&scale=0.59&phase=static&settle=120&shots=2&tag=web_maba059&upload=http://127.0.0.1:8424/' \
  --tag web_maba059 --timeout 300 --wait-region '\[MABA\] done' --quiet-console
```

See `demos/maba_parity/README.md` for the scene options and the metrics recipe.

## Limits / known behaviour

* **Multiview/XR is not supported** by the resolve (one history per view is not
  implemented); selecting the mode on a multi-view viewport falls back to no 3D upscaling
  with a one-shot warning.
* **No explicit history-reset API** (same as FSR 2); the heuristics above cover camera
  cuts/teleports, but a game that reuses one camera for a hard cut should toggle the mode
  or the scaling mode off/on for one frame to force a reset.
* **MSAA is allowed** (the engine resolves colour/depth/velocity before the upscaler) but
  costs memory and does not improve the temporal result.
* **WebGPU**: works through the existing SPIR-V→WGSL translation (fragment stages only,
  three render targets, RGBA16F + R16F attachments, 48-byte push constants). HTML5 builds
  translate the two shaders at first use like every other engine shader.
* **Frame Generation is not ported** (see above). A correct per-pixel version could be
  built later on the same velocity buffer, but it needs render-loop scheduling
  (`Viewport`/rendering-server level) and is out of scope of this mode; the upstream
  method, its pitfalls and a measurement-first plan are in
  [`MABA_FRAMEGEN_PLAN.md`](MABA_FRAMEGEN_PLAN.md).

## Licensing / attribution

The temporal resolve port is covered by **Apache License 2.0**, Copyright 2026 MABA
Studios (owner: Muhammad Affan Bin Adnan); the license text and NOTICE are vendored in
`thirdparty/maba_upscaler/`, and the source files carry the attribution. The temporal path
contains no FSR 2 code (the YCoCg variance-clamp idea is credited as inspiration only).
The spatial EASU/FSR 1.0-derived path of the upstream project is **not** included, so the
AMD MIT notice in the upstream NOTICE only documents that upstream's spatial path — this
engine mode does not ship it.
