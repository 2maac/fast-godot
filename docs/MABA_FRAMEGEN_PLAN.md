# MABA 3 Frame Generation — design & feasibility notes (NOT implemented)

Status: **2026-12-02 — deliberately not ported.** This file records what the upstream
implementation does, its pitfalls, and a measurement-first plan for a future,
engine-level version. Nothing here is part of the shipped patch stack. The temporal
upscaler that *is* shipped is documented in [`MABA_UPSCALER.md`](MABA_UPSCALER.md).

Source studied: MABA Upscaler 3, commit `2e4b7c4`
(<https://github.com/MABA-Studios321/MABA-Upscaler-3>, Apache-2.0, Copyright 2026 MABA
Studios): `src/maba_framegen.{h,frag.glsl}`, `src/maba_fg_warp.hlsl`, the Godot addon
(`integrations/godot/addons/maba_upscaler3/`: `maba3_upscaler.gd`,
`shaders/maba3_present.gdshader`) and the Android test app (`test/android/`, the
per-pixel-motion-vector variant).

## What the upstream implementation does

* **Forward extrapolation, no added latency.** A generated frame is warped from the
  *newest real* frame by `1/(N+1)` (2×: 1/2; 3×: 1/3, 2/3) of a real-frame interval —
  it predicts the future instead of interpolating with the next frame.
* **Godot/Unity/Unreal plugins: camera-only reprojection.** On a "generated" iteration
  the node sets `viewport.disable_3d = true` (the 3D scene is not rendered at all; input,
  game logic and UI still run), and the present shader re-projects the last finished
  output-resolution `shown` image to this iteration's camera pose: for each pixel a
  4-iteration fixed-point search along its ray in the *last real* depth buffer finds the
  surface the old frame saw there (`last_vp`/`last_inv_vp` vs `new_vp`/`new_inv_vp`),
  then the usual tonemap + clamped sharpen are applied to the warped colour. UI is a
  separate canvas layer and is never warped.
* **Android reference: per-pixel motion vectors.** The scene shader writes a second MRT
  target with real velocity (`cur_uv - prev_uv`, unjittered, UV units). The warp
  (`maba_framegen.frag.glsl`) then: reads velocity, probes 8 offsets at ±6/±10 texels
  scaled by `max(renderH/480, 1)`; if the velocity spread is < 1.25 texel it uses the
  smooth path `s = clamp(uv - h·v_c)` with one refinement `s = clamp(uv - h·vel(s))`;
  otherwise it takes 5 taps along `v_max` at `0…2·h`, accepts a tap only if
  `|vel(s) - v|·size·h < 1` texel (nearest accepted surface wins); on disocclusion it
  takes the farthest of 5 depth taps along `v_max` and falls back to the previous real
  frame if the background depth matches within 10 %, else extends the background pixel's
  colour. There is **no velocity dilation at object edges** in the reference (the
  integration notes explicitly suggest adding it).
* **Governor.** A 4-phase hysteresis machine (RUN_ON / PROBE_OFF / RUN_OFF / PROBE_ON)
  measures the interval between real frames with FG on vs off (4 settle + 14 measured
  frames, re-probe every 20 s) and keeps FG on only when
  `min(panelHz, 2000/interval)` ≥ 1.05 × the off rate and the panel is not already
  saturated. The Godot addon has a GDScript equivalent (12 s measure period, 20 s pause,
  14-iteration probes).

Measured by upstream: generated frame 29.2 dB against a true render of the same pose vs
22.9 dB for repeating the previous frame (Godot/RTX, 2×, camera moving every iteration);
Unreal 31.6 vs 28.7 dB; the frame rate gain of 2× FG is about 1.5×, not 2×.

## Pitfalls

**Inherent to the method**

1. Self-moving objects/animations update at the render rate, half the displayed rate at
   2× — the documented core limitation. The camera warp cannot know an object's motion.
2. Forward extrapolation overshoots on acceleration/deceleration/rotation changes →
   edge stretch/smear ("rubber-banding").
3. Disocclusions have no data; the ray-coasting/background-extension fills hole regions
   with stretched texture, halos behind fast foreground motion.
4. Depth-only reprojection cannot separate object motion from parallax; thin geometry
   and transparent/particle pixels have no trustworthy depth → holes, flicker, halos.
5. Generated frames still cost GPU time (output-resolution warp + resolve/sharpen), so
   2× yields ~1.5×, 3× less per generated frame.
6. It warps a temporally resolved, already-sharpened image; re-sharpening after the warp
   and reusing the upscaler's history can double sharpening/aliasing and undo temporal
   accumulation.

**MABA addon-specific**

7. The shipped engine integrations are the *camera-only* variant (the weakest one) —
   the reference and Android per-pixel path are stronger.
8. Per-iteration `disable_3d` is a project-script hack: engine scheduling, compositor
   effects, post-processing and engine temporal effects (TAA / our MABA-or-FSR2 slot)
   are not aware of the skipped render; the addon compensates with `max_frame_gap` hacks
   and by saving/restoring the camera+jitter state.
9. The governor changes pacing/quality every ~20 s and oscillates under variable load
   (shader-compile hitches, GC); on a display that is already saturated it pauses — by
   design, but users see "FG popping" or "FG did nothing".
10. Pre-alpha verification: Godot 4.7/Windows/Vulkan/Forward+ on one GPU, Unity never run
    in the editor, Unreal only template-map lit tests, Android app separate; no
    WebGPU/OpenGL/mobile-in-engine verification.

**Web/WebGPU + Fast Godot specific**

11. One browser frame per `requestAnimationFrame`; you cannot present more frames than
    the display refreshes. FG only helps when **3D rendering is slower than the display
    rate** (e.g. 3D at 30 fps, 60 Hz display: render 3D every other iteration and warp
    the others). If the 3D pass already hits the display rate, FG has no value and the
    governor would pause it.
12. Godot's loop is VSync-bound; a generated frame must be *scheduled* by the engine, not
    by a project script. On high-refresh displays this means running the engine loop at
    display rate with the 3D render every N-th iteration.
13. Our MABA resolve runs at the render rate with jitter and `MotionVectorsStore`-derived
    motion. A correct FG needs the *unjittered* resolved image + depth + per-pixel MVs
    saved from the last real frame, the resolve skipped on generated iterations, and a
    reset/disocclusion policy that does not fight the upscaler's own history.
14. XR is out of scope (per-eye reprojection, latency-critical, motion-sickness risk).

## What a correct engine version would look like

Per-iteration render scheduling in the engine (not an addon), 2× only, display-rate loop
with 3D every other iteration, warp **after** the temporal resolve at display resolution,
**real per-pixel motion vectors with edge dilation** (base it on the Android path, not
the camera-only plugins), UI never warped, disocclusion from the previous real frame,
governor optional and per-platform. Files likely touched: the scene/rendering server loop
(`servers/rendering/renderer_viewport.cpp`, `scene/main/viewport.cpp`), the RD renderer
seam (`renderer_scene_render_rd.*`, `render_forward_clustered.*`), a new FG effect +
shaders, Web platform present/share hooks, and the TPS/demo verification harness.

## Plan with a go/no-go gate

**Phase 0 — measure first (cheap, no engine work).** FG is worthless when 3D already
meets the refresh rate. Measure the target scenarios for 3D render time at display rate:

* the TPS demo (`?bench=1&phases=…`) at the presets users actually run (0.375 / 0.59 /
  native), muted VSync (`vsync=0`) and at 60/120 Hz VSync, on the actual target devices
  (low-end GPUs / integrated / phones), not just the M5 dev machine;
* headroom: `1/3D-GPU-time` vs `panelHz`. If 3D render time is below the refresh
  interval on the target hardware, stop — FG buys nothing.

**Gate 0:** at least one target scenario must be 3D-bound below the display rate with a
cheap present/warp budget left over. Only then continue.

**Phase 1 — engine scaffolding.** Display-rate loop + per-iteration 3D skip, saved
last-real resolved image/depth/MVs, reset rules, pacing; verify pacing/jitter with a
static camera and no warp (should be a visual no-op). Gate: no pacing regressions, no
double-resolve, no new latency on input.

**Phase 2 — warp.** Port the Android per-pixel MV warp at display resolution, with edge
dilation and the disocclusion/previous-frame fallback; UI untouched. Gate: A/B against
"repeat last frame" and against "render at full rate" on a moving-camera scene, with
numbers (PSNR vs true pose, judder/frame-pacing, no ghosting regressions).

**Phase 3 — policy + verification.** Governor only if needed; native + WebGPU (60 and
120 Hz displays); TPS browser check; document the supported configurations. Gate: the
feature is only enabled where Gate 0 held; everything else stays off.

## Why it is not part of the 2026-12-02 stack

The temporal upscaler was the requested feature and is shipped; Frame Generation is a
separate engine-loop project with a precondition (Gate 0) that may not hold for the
primary 60 Hz web target, and the upstream implementation available today is the
camera-only variant. If the Phase 0 measurements show a real 3D-bound target, this plan
is the starting point.
