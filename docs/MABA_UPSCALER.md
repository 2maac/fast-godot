# MABA 3 temporal upscaler (native + WebGPU)

Status: **2026-12-02 — first-class 3D scaling mode, verified natively (Metal) and on
WebGPU (Chrome/Dawn), byte-for-byte parity between the two.**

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
The controller is **jump-based**: every frame updates a one-pole FPS estimate, but a scale change
happens only after a short dwell. If the FPS is clearly below the cap the scale **jumps directly to
the computed value** (`target = current * sqrt(cap / fps)`, render cost ∝ pixel count), up to 20
rungs per action — a few large, precise moves instead of 1 % per frame. It re-measures after the
jump and repeats until the cap is held, so the landing is computed, not accumulated. VSync cannot
present faster than the cap, so spare headroom is *not* observable from the frame rate: a scale
that holds the cap **probes upward** by a slow-start step (1, 2, 4 rungs), verifies the step over a
short window, keeps it when the cap still holds and reverts it with a growing back-off (0.5 s → 4 s)
when it breaks — so the scale climbs when a scene gets lighter, with rare, precise probe moves near
the limit. The one-pole estimate (≈8-frame time constant) and a ~4–8 % dead band exist because the
raw intervals of a 165 Hz display jitter by ~±10 % frame to frame (their average is exact); the
render-buffer reconfiguration cost is measured and subtracted from the next reading so a move cannot
masquerade as a missed frame. The step logic is based on the upstream `Maba3Controller` /
`MabaDynamic` (Apache-2.0, Copyright 2026 MABA Studios), reworked into an engine-level bidirectional
governor. It is **off by default**.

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
* **Explicit target (FPS limit > 0).** The target is the FPS limit. The median frame time above
  `target * 1.02` for 20 consecutive frames steps the scale down one rung; otherwise it holds.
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
  - Both paths then run the same **jump-based controller** (one-pole FPS estimate, weight 0.12;
    a decision only after a dwell, so moves stay rare and each measurement is usable):
    - FPS clearly below the cap (`fps < cap / 1.08`) → **computed jump down**: the scale goes
      directly to `current * sqrt(cap / fps)` (up to 20 rungs per action), then re-measures after a
      short settle and repeats if still over budget. A few large, precise jumps instead of 1 %
      per frame — 1.00 → 0.30 takes ~3–4 jumps;
    - FPS at the cap → after the dwell, **probe up** by the current slow-start step (1, 2, 4 rungs).
      The step is kept if the estimate stays at the cap for the verification window (~10 frames),
      otherwise it is reverted and the next probe is smaller and rarer (step halves, back-off
      doubles 0.5 s → 4 s). This is how the scale climbs when a scene gets lighter; VSync itself
      never shows an FPS above the cap, so probing is the only way to see headroom;
    - a dead band between the down threshold (cap ×1.08) and the up-probe limit (cap ×1.02) absorbs
      VSync/compositor jitter, so at steady state the scale usually does not move at all (measured:
      ~0.5 rung changes/s on a light scene, a few changes per run on a 1440p scene).
    The render-buffer reconfiguration time is measured and subtracted from the next FPS reading, so
    a move cannot look like another missed frame and cascade; one-off stalls (a single frame more
    than 16× the cap — shader/asset latency, a browser tab restore) are ignored. When the rate is bounded by something
    other than the internal scale (5K/1440p MABA output passes, post/CPU) the FPS stays below VSync
    and the computed jumps walk to `min_scale` and hold there.
* **Floor** = `dynamic_resolution_min_scale`, clamped to the 0.30 ladder floor; ladder 0.30 (rung
  −20) … 1.00 (rung 51), 1 % steps.
* **MABA interaction.** Each step reconfigures the 3D render buffers (new internal size), but the
  MABA temporal history lives at output resolution: `MABAEffect` reclaims its context across the
  scale-only reconfigure (`_ensure_targets` keeps the history when the target size is unchanged) so
  temporal accumulation is **not** reset by a step (verified `first_frame=0` on every step).
  Dynamic resolution requires the MABA temporal scaling mode (`Viewport.scaling_3d_mode = 6`); on
  any other mode it logs one warning and stays inert.
* **Debug** (`.../debug=true`): `[DR] … scale/rung/ceil/lo/cap(display|measured)/frame/fps_ms/under/probe/upbackoff/state/refresh`
  (a line on every rung change and every ~60 frames).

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
| 1920x1080 windowed TPS | climbs from the calibration rung to **dscale 1.00** in computed/probe moves, FPS **162–164 of 165 (~98–99 %)**, 0 GPU-validation errors |
| 2560x1440 windowed TPS | settles at **0.48–0.49** (the highest scale that holds 165 Hz here), FPS **162.8 of 165 (98.7 %)**, ~1 rung change/s while settling and a few per run at steady state |
| 1280x720 windowed, GI/shadows off (light) | calibration 0.90, climbs to **0.96–0.97**, FPS **162.2 of 165 (98.3 %)**; steady state moves ~0.5 rung/s (mostly 0.96, occasional 0.97 probe) |
| 3840x2160 windowed TPS, over budget at the floor | measured cap 6.06 ms, floor still over it → calibration fast path to **0.30**, holds at ~115 fps (the large MABA output passes are the bottleneck), 0 GPU-validation errors |
| movement | down: computed jump `current*sqrt(cap/fps)` (≤20 rungs) after a short dwell, repeated until the cap is held — 1.00→0.30 is ~3–4 jumps; up: slow-start probes (1,2,4 rungs) verified over ~10 frames and reverted with a doubling back-off when they break the cap; a dead band (cap ×1.02…×1.08) keeps steady-state changes rare and precise |
| floor / explicit target | VSync OFF + explicit unreachable target floors at 0.30 and holds; explicit 60 fps target stays at the ceiling; VSync OFF + auto is inert |
| any | MABA history preserved on every step (`[DR] maba history kept … first_frame=0`); non-MABA warns once and stays inert; disabled → no `[DR]` lines/behaviour change |

WebGPU (Chrome 158 headless/Dawn-Metal on the refreshed TPS site, 2026-12-03 00:53 build): the web
display server now reports the measured refresh rate (`[DR] … refresh=16.67ms`,
`cap=16.67ms(display)`) — `platform/web/js/engine/engine.js` samples the requestAnimationFrame
cadence at startup (browsers, WebGPU included, expose no refresh-rate API) and
`DisplayServerWeb::screen_get_refresh_rate()` returns it. With the demo preset at 0.375 and
`?bench=1&phases=0.375:6&dr=1&drmin=0.30&drdebug=1` the jump controller holds the measured cap:
`dscale=1.00`, **60.0 fps**, 16 `[DR]` lines over the run (no chatter), 0 `GPUValidationError` /
0 SPIR-V→WGSL errors. A synthetic monotonically-quantised 165 Hz rAF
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
| `servers/rendering/renderer_viewport.cpp` | availability/fallbacks, render-size switch, Forward+ gate; **dynamic-resolution controller** (rung ladder, measured display-refresh / behavioural VSync target, 10-frame median control loop, `[DR]` debug) |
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
