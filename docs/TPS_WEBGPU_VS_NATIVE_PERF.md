# TPS demo: native Metal vs WebGPU web export at 5K — where the ~30 fps go

Status: **measured on this machine 2026-12-01**, with the demo's settings set to
the requested defaults (fullscreen, vsync on, unlimited fps, 3D render scale
0.375 = 1920x1080 from 5120x2880, bilinear, TAA off, MSAA off, FXAA on, shadows
on, LightmapGI/low, SSAO off, SSIL off, bloom on, volumetric fog off) and depth
prepass off.

Build: `4.8.rc.custom_build.7c97c2977` (Fast Godot 4.8-rc1 stack). Native =
macOS/Metal Forward+ (`macOS Fast` Grit export, AOT-compiled GDScript). Web =
HTML5 Fast, WebGPU (Dawn/Metal) Forward+, threaded, Chromium 158. Display:
5K (5120x2880) at 165 Hz, macOS 27.2.1, Apple M5.

## TL;DR

With identical project settings the **native build runs the frame in ~7.3 ms
(137 fps)** and the **web build in ~9.8 ms (102 fps)** under the same fullscreen
5K output. The ~2.5 ms/frame gap is not a single engine hot spot; it is two
web-only properties of the WebGPU path:

1. **A fixed main-thread frame floor of ~6.1–6.4 ms** in the web build (wasm
   engine + WebGPU command submission + browser/Dawn work), versus ~4.6 ms for
   the whole native frame at a trivial 3D scene. Making the 3D render 20x
   cheaper (`scaling_3d_scale` 0.375 -> 0.1) only takes web from 9.8 ms to
   6.4 ms: the rest of the web frame is CPU submission.
2. **No CPU/GPU pipelining.** The engine is driven by one `requestAnimationFrame`
   per frame, presents implicitly at the end of that callback, and its
   `fence_wait` is force-signalled, so frame N's CPU recording cannot run ahead
   of frame N's GPU work. Native Metal keeps 2–3 frames in flight behind real
   fences, so its CPU cost hides under the GPU. On web the GPU scene cost
   (~3.3 ms at the requested settings) is added to the CPU floor instead of
   overlapping it.

So the web build is **CPU-submission bound at these settings**, not GPU bound;
the renderer itself (draws, descriptor sets, shaders) is the same code as
native.

## The manual "native ~100 / web ~70" numbers

Those two numbers are not bilinear-vs-bilinear. Reproduced on this machine with
the same 5K fullscreen output:

- **web with the PMNDRS spatial upscaler** (the mode the demo's old "Bilinear"
  button stored): **73.2 fps** headless / **73.4 fps** headful true fullscreen
  — the "around 70".
- **native with FSR1**: 107.8 fps; **native with MetalFX Temporal**: 58.7 fps
  fullscreen (147 fps in a 1920x1080 window); **native bilinear**: 142 fps. The
  native `user://settings.ini` on this machine had `scale_filter=4`
  (MetalFX Temporal) and `display_mode=0` (windowed), i.e. not bilinear.

So the earlier comparison was two *different* upscaler/display configurations
whose costs differ by more than the renderer gap. After resetting the defaults
(and fixing the Settings-screen bug) both builds really run bilinear, and the
web build gains ~30 fps in the same scene (73 -> 102-105).

## Measured

Method: an opt-in `Bench` autoload (`bench/autobench.gd`) auto-starts the level
and reports wall-clock frame intervals per phase (`[BENCH] SUMMARY ... fps, mean,
median, p95, max`). Web runs use a Chrome profile with `--kiosk` **true
fullscreen** (`innerWidth/Height` 2560x1440, DPR 2 => canvas 5120x2880,
`crossOriginIsolated=true`) and are served by the Godot Web Server (COOP/COEP).

### Requested settings (bilinear), fullscreen 5K, vsync on, unlimited fps

| build | fps | mean | median | p95 | max |
|---|---|---|---|---|---|
| native (Metal, exported app) | **136.6** | 7.32 ms | 7.34 | 8.16 | 8.52 |
| web (WebGPU, Chrome kiosk fullscreen) | **102.3 / 105.0** (two runs) | 9.77 / 9.52 ms | 9.99 / 9.80 | 10.95 / 10.80 | 12.24 / 11.45 |

Gap: **+2.45 ms/frame (+34 %)**, i.e. ~35 fps at this absolute speed.

### 3D render-scale ablations (same 5K output; uncapped where noted)

| 3D scale (render res) | native, vsync on | native, vsync off | web, headless uncapped |
|---|---|---|---|
| 0.1 (512x288) | 6.06 ms (165 fps, refresh-capped) | **4.57 ms** (219 fps) | **6.14 ms** (163 fps) |
| 0.375 (1920x1080) | 7.24 ms (138 fps) | 7.14 ms (140 fps) | 9.51 ms mean (105 fps) |
| 0.5 (2560x1440) | 9.03 ms (111 fps) | 8.96 ms (112 fps) | 12.25 ms (82 fps) |
| 1.0 (5120x2880) | 19.4 ms (52 fps) | 19.75 ms (51 fps) | 27.9 ms (36 fps) |

Reading:

- Native at 0.1 is refresh-capped; with vsync off it bottoms out at **4.57 ms**
  (CPU + the 5K-resolution output passes + present). At 0.375 it is GPU bound at
  ~7.2 ms and the CPU cost is invisible.
- Web never goes below **6.1–6.4 ms** even when the 3D scene renders 512x288,
  and at 0.375 it is **9.5–9.8 ms**. The 3D-scene increment on top of the floor
  is ~3.3 ms; native's equivalent scene increment is hidden by pipelining.
- Headless (uncapped) web frames at 0.375 are bimodal: **median 6.03 ms, p95
  22.6 ms, 10 % of frames >20 ms** — i.e. the fast path is the CPU floor and the
  GPU work shows up as periodic back-pressure stalls, not a uniform slowdown.
  In a real (composited) browser those stalls and the non-overlap become the
  ~10 ms displayed cadence. 0.5 -> 25 % of frames >20 ms; 1.0 -> 28 %.

### Scale-filter variants (native and web at 0.375, 5K fullscreen)

| scale filter | native fps | native frame | web fps | web frame | web p95 / >20 ms |
|---|---|---|---|---|---|
| Bilinear (0) — the requested default | 142.0 | 7.04 ms | **106.3*** | **9.40 ms*** | 21.2 ms / 7.8 % |
| FSR1 (1) | 107.8 | 9.28 ms | 76.3 | 13.11 ms | 35.4 ms / 25 % |
| FSR2 (2) | 49.1 | 20.38 ms | 17.3 | 57.88 ms | 206.5 ms / 29 % |
| MetalFX Temporal (4) | 58.7 | 17.02 ms | n/a | n/a | n/a |
| PMNDRS spatial (6) | n/a (falls back to FSR1) | — | **73.2** | **13.66 ms** | 43.7 ms / 26 % |

\* web bilinear is from the same one-run phase sweep (headless, uncapped).
Headful **true fullscreen** (kiosk, canvas 5120x2880) on the same build: bilinear
**105.0 fps / 9.52 ms** (p95 10.8, max 11.5) vs **PMNDRS 73.4 fps / 13.62 ms**
(p95 15.05) in one alternated run.

Two things stand out:

- **The web build's "70 fps" is exactly the PMNDRS-spatial path**: 73.2 fps with
  `[PMNDRS] spatial upscaler running (EASU+RCAS) 1920x1080 -> 5120x2880, 640x360
  groups` in the console. The demo's Settings screen used to store that mode when
  the user clicked **Bilinear** (see below), so a "bilinear" web run could
  silently have been running it. Since 2026-12-01 the demo exposes
  `SCALING_3D_MODE_PMNDRS_SPATIAL` (6) as an explicit **"pmndrs Spatial"**
  button on the WebGPU driver, so the mode can be selected deliberately and a
  saved 6 is kept instead of being sanitized away.
- **Upscaler modes are far more expensive on web than on native**: bilinear ->
  PMNDRS costs +4.3 ms/frame (9.40 -> 13.66) on web but FSR1 only costs +2.2 ms
  (7.04 -> 9.28) on native. On WebGPU the spatial-upscale path needs an extra
  full-target-resolution intermediate and copy because the viewport render target
  is not created with `TEXTURE_USAGE_STORAGE_BIT`
  (`servers/rendering/renderer_rd/storage_rd/texture_storage.cpp:5557-5570`
  `#ifndef WEBGPU_ENABLED`, `servers/rendering/renderer_rd/renderer_scene_render_rd.cpp:901-915`),
  and the 5K upscale pass cannot overlap the CPU submission. For the web export
  **bilinear is the only cheap choice**; FSR2 at 5K output is pathological on
  web (p95 206 ms).

This table is what explains the *absolute* numbers seen in earlier manual runs:
the demo's Settings screen used to store **PMNDRS spatial (6)** when the user
clicked **Bilinear**, and the native default in older exports was **MetalFX
Temporal**. The upscaler alone moves native 5K-fullscreen from 142 fps to 59 fps
(and 1920x1080-windowed MetalFX to 147 fps), so two runs that look like "the
same settings" can differ by a lot more than the renderer itself.

## Why (code-level)

Facts from the Fast Godot 4.8-rc1 tree (`engine/source`, line numbers there):

**Web frame loop**
- One engine frame per browser `requestAnimationFrame`; the callback does not
  re-schedule itself, the browser does (`platform/web/web_main.cpp:81,182`;
  Emscripten `library_eventloop.js`). There is no second in-flight frame.
- VSync cannot be changed: `DisplayServerWeb::window_get_vsync_mode()` always
  returns `VSYNC_ENABLED` (`platform/web/display_server_web.cpp:1541`) and the
  WebGPU swapchain is always `WGPUPresentMode_Fifo`
  (`drivers/webgpu/rendering_device_driver_webgpu.cpp:3957`).
- Every frame does a JS call for canvas size (`check_size_force_redraw` ->
  `godot_js_display_size_update`), then the whole engine+renderer runs on the
  main thread.
- The final blit to the swapchain is a full 5120x2880 pass
  (`renderer_compositor_rd.cpp:44`, `blit.glsl`) with debanding dither; tonemap
  and FXAA run at target size too in bilinear mode
  (`renderer_scene_render_rd.cpp:806-833`), so the 5K output passes are in both
  builds.
- Submit/present (`rendering_device_driver_webgpu.cpp:3624-3703`): push-constant
  ring write, coalesced buffer writes, **one** `wgpuQueueSubmit`, then
  `wgpuSurfacePresent` is compiled out on Emscripten and the surface texture is
  released so the browser can composite at the end of the rAF task.
- `fence_wait` (`:3553-3578`) calls `wgpuInstanceProcessEvents` and then
  **force-signals** the fence if the callback has not fired — the engine never
  waits for the GPU, so the RenderingDevice's "2 frames in flight" throttle is
  inert and the CPU/GPU overlap native relies on does not happen.

**Native frame loop**
- `Main::iteration()` runs from a CFRunLoop observer; Metal keeps
  `setMaximumDrawableCount(3)` and waits on a real `MTLSharedEvent` fence
  (`drivers/metal/rendering_device_driver_metal3.cpp:129-131`,
  `servers/rendering/rendering_device.cpp:9114-9117`), i.e. the CPU records
  frame N while the GPU executes N-1..N-2.
- Present is a queue operation (`presentDrawable`), not an implicit task-end
  copy (`rendering_context_driver_metal.cpp:258-262`).

**Per-frame web submission traffic** (measured via the driver's `[PERF]` line on
the TPS demo, steady state): ~3,900 draws/f, ~3,900 push-constant writes/f,
21–22 render passes/f, **2 submits/f**, 22 render-pass command replays/f, 6
`writeBuffer`s/f, ~14 depth copies/f. The instrumentation confirms nothing is
being compiled in steady state (`[PERF] create:` counters frozen before
measuring).

**Practical consequence.** At the requested settings the native build is GPU
bound (~7.2 ms) and the web build is CPU bound (~6.2 ms floor + ~3.3 ms GPU that
cannot hide), which is the entire gap. Reducing web draw count / submission
traffic (biggest lever: draw count — depth prepass already off, SSAO/SSIL/fog
already off, shadow atlas is the next biggest chunk) or restoring CPU/GPU
overlap/async present would close it. Renderer settings cannot: the scene render
itself is already close to free at 1080p on this GPU.

## Improving the web main-thread floor (measured levers)

The floor is draw-submission work on the main thread, so it scales with the
number of submitted draws/state changes, not with pixels. Steady-state web
per-frame counters on this demo:

| config | draws/f | render passes/f | notes |
|---|---|---|---|
| shadows on (default) | ~3,500–4,000 | 21–22 | ~13 shadow-atlas passes + camera passes |
| shadows off | ~1,430–1,460 | 9 | camera passes only |

So the shadow atlas is ~2,400 draws and ~12 passes: about 60 % of all draw
submissions on this level.

Within-session A/B (same build, same 5K canvas, headless uncapped):

| config | 3D scale | fps | mean | median |
|---|---|---|---|---|
| shadows on | 0.375 | 106.3 | 9.41 ms | 6.62 ms |
| shadows off | 0.375 | 127.9 | 7.82 ms | 3.88 ms |
| shadows on | 0.1 (floor) | 176.1 | 5.68 ms | 5.63 ms |
| shadows off | 0.1 (floor) | 231.2 | **4.33 ms** | 3.81 ms |

Native for comparison (same 0.375, 5K): 7.11 ms with shadows, 6.26 ms without
(-0.85 ms, GPU-bound) — the web pays ~1.6 ms for the same shadow passes because
it submits ~2,400 extra draws on the CPU.

**Exchange rate: ~0.55 µs per submitted draw** (2,400 draws ≈ 1.35 ms of floor;
2,400 draws ≈ 1.6 ms at the user settings). That covers wasm-side replay-record
recording, the replay/draw JS call, the push-constant dynamic-offset bind and the
Dawn call. Every 1,000 draws removed is worth roughly 0.5 ms (≈ +6–8 fps at the
requested settings).

Visual side (screenshots from the shadow-on vs shadow-off phases of the same
web session): disabling realtime shadows changes **2.4 % of pixels** (>8/255),
and the change is concentrated on the dynamic player robot; the lightmapped
environment is almost unchanged (0.86 % on native). So on this lightmapped
level most of the realtime shadow cost buys shadows only on dynamic objects.

Ranked levers (measured or estimated):

1. **Cut shadow-casting draws — the one measured big win.** Disable shadows on
   the 14 shadow-casting level lights (keep 1–2 near the play area), or turn
   "Shadow Mapping" off entirely for the web preset: **-1.4 to -1.6 ms/frame**;
   headless 0.375 106 -> 128 fps, and in a real **kiosk-fullscreen** browser
   (same session, same build, 5120x2880 canvas, vsync) 102.4 -> 118.0 fps
   (+16 %, 9.76 -> 8.47 ms, median 9.91 -> 8.51 ms). Native for comparison
   140.6 -> 159.7 fps. The demo's
   Settings screen already exposes the on/off toggle, so this is testable in
   seconds. The visual cost on this demo: toggling shadows changes 2.4 % of
   pixels (>8/255), almost all on the dynamic player robot; the lightmapped
   environment is unaffected. If shadows must stay on: mark static lightmapped meshes that never
   receive dynamic shadows as `cast_shadow = off`, and reduce the number of
   shadow-casting lights; the shadow atlas is the next biggest chunk.
2. **Reduce base-pass draws (merge/instance static geometry).** The camera
   passes are ~1,430 draws; every 1,000 draws ≈ 0.5 ms. MultiMesh for repeated
   props, merged static meshes sharing a material, LOD/visibility ranges.
   (Occlusion culling is already on.)
3. **Reduce per-draw driver overhead (engine patch work, needs measurement).**
   Push constants are emulated with one `setBindGroup` + dynamic offset + ring
   slot per draw (PC/f ≈ draws/f). Carrying the per-draw constants in an
   instanced vertex stream (or a storage-buffer indexed by `instance_index`)
   would remove one bind call per draw; previous work only closed the *upload
   bandwidth* question, not this per-call cost. WebGPU has no multi-draw, so
   `drawIndirect` does not reduce draw count by itself.
4. **Engine wasm CPU**: profile the floor (Chrome CPU profile on a
   `phases=0.1` run) before optimising scene-traversal/draw-list building; Grit
   AOT and `optimize=Speed` are already on.
5. **Not effective for the floor**: lowering `scaling_3d_scale` (proved: 0.1 vs
   0.375 floor differs only by the GPU part), resolution changes, vsync/max_fps
   settings.
6. **Structural ceiling**: the web frame cannot overlap CPU submission with GPU
   execution (single rAF, implicit present, faked fence — see above), so the only
   way to raise web fps is to make the CPU or GPU pass cheaper; there is no
   project setting that restores native-style pipelining.


## FIXED (2026-12-01): realtime shadows were not visible on the WebGPU export

The user reported that the animated robot in the **menu scene** has no shadow on
the web export. Confirmed with clean captures: fresh Chrome profile (so the demo
defaults apply, `shadow_mapping=true`), kiosk **true fullscreen** (canvas
5120x2880), same build: native macOS/Metal had a clear cast shadow, the HTML5
Fast / WebGPU build (Chrome 158, Dawn/Metal) had none.

Evidence that it was not a setting or a skipped pass (`[PERF]` counters, same
session): the web menu renders one extra pass and 8 caster draws with shadows
enabled (32 draws / 9 passes vs 24 / 8), i.e. the shadow pass **was** submitted.

### Root cause: the WebGPU driver collapsed the scissor of every atlas sub-rect

WebGPU has no "render area": `setScissorRect` is validated against the render
pass **attachment** dimensions, not against the region the draw list was started
with. `RenderingDeviceDriverWebGPU::command_render_set_scissor()` clamped the
scissor to `MIN(render_area_width, framebuffer_width)`, where
`render_area_width` is the RD region size (`rendering_device_driver_webgpu.cpp`
`command_begin_render_pass`: `render_area_width = p_rect.size.x`). A shadow pass
renders into a **cell** of a much larger shadow-atlas texture: the menu's spot
light cell is `rect=(1024,0 512x512)` in a 2048x2048 positional atlas, and a
directional-shadow cascade 1-3 cell is `(2048,0…)`/`(0,2048…)` in the 4096x4096
directional atlas. With the old clamp (`clamp_w = min(512, 2048) = 512`) the
scissor origin `x=1024` was `>= clamp_w`, so the driver emitted
`setScissorRect(0,0,0,0)` and the whole pass rasterized **nothing** — while the
draws, render passes and (zero) validation errors were unchanged. The atlas
therefore kept its clear value (0.0 = far in Godot's reverse-Z convention),
`COMPARE_OP_GREATER` returned "lit" everywhere, and no cast shadow appeared.

This also explains the partial shadowing seen in the level: the directional
atlas cascade 0 is at `(0,0)`, so directional shadows near the camera worked
(the hierarchy `DirectionalLight3D` shadow matched native almost pixel-for-
pixel), while all positional (spot/omni) shadows and directional cascades 1-3
were silently dropped. `Viewport.debug_draw = DEBUG_DRAW_SHADOW_ATLAS` also
couldn't show the damage: it copies the depth atlas with a color-copy shader.

Characterization with the menu scene (`bench/autobench.gd` runtime variants,
frozen idle animation so only cast shadows change):

| variant (only light under test) | native Metal | web pre-fix | web post-fix |
|---|---|---|---|
| menu SpotLight3D | cast shadow | **none** (on/off = 0 px, bit-identical) | cast shadow |
| + DirectionalLight3D | cast shadow | cast shadow (matches native 124,586 vs 124,607 px) | cast shadow |
| + OmniLight3D | cast shadow | **none** (on/off = 0 px, bit-identical) | cast shadow |

### Fix (patch `0004`)

`command_render_set_scissor()` now clamps to the actual attachment texture
dimensions only (attachment texture size, or `framebuffer->width/height` for
swap-chain framebuffers, which wrap the surface without a `WGTexture`), with the
RD render area kept only as a last-resort fallback when no framebuffer is known.
Zeroing the rect when it starts outside the attachment is kept (a zero scissor
is legal and means "draw nothing"). `0004` is **936,748 B** (+470 B).

Verification on the same 5120x2880 fullscreen captures: the fixed web menu now
darkens **975,145 px (6.61 % of the frame) when shadows are toggled**, against
native's 996,907 px (6.8 %) — the same shadow; and fixed web vs native differ
only in **5,331 px (0.04 %, all on the robot's edges)**, versus a pre-fix gap of
33 % of the frame. The omni variant's shadow appears as well. TPS level run on
the fixed build: 0 WebGPU validation errors, 0 shader errors, phase fps
(0.375, 5K canvas) **~104 fps shadows on / ~128 fps shadows off**, identical to
the pre-fix submission cost — the fix does not add CPU submission work, it makes
the already-submitted shadow passes actually rasterize.

**Perf note:** the earlier "turn Shadow Mapping off for +16 fps" workaround is
no longer a visual no-op — shadows-on now shows shadows. The shadow atlas is
~2,400 draws / ~12 passes and ~1.35-1.6 ms of the web CPU floor (see above);
that remains the biggest lever for the web preset if the product trade-off
allows it, but it must now be treated as a real visual-quality decision.

## Caveats for comparing manual runs

1. **Saved settings win over defaults.** The demo stores `user://settings.ini`
   (IndexedDB on web); an old saved `scale_filter` (MetalFX/FSR/PMNDRS) or
   `volumetric_fog=true` changes the numbers by 2–4x. (Since 2026-12-01 the
   demo sanitizes a saved `scale_filter` it cannot represent on the current
   driver — removed temporal mode, PMNDRS mode 6, MetalFX on WebGPU — back to
   the Bilinear default and saves it, so a stale value no longer silently
   selects another upscaler.) The native user config on
   this machine had `scale_filter=4` (MetalFX Temporal) and `display_mode=0`
   (windowed), so earlier manual numbers were not the bilinear/fullscreen case.
2. **Unbaked shaders on web.** The HTML5 Fast preset ships
   `shader_baker/enabled=false`, so the Forward+ WebGPU build translates and
   compiles ~1,500 shader stages and ~400 pipelines at runtime (tens of seconds
   after the level appears; `[PERF] create:` shows `tint=470/13.7s`,
   `render_pipelines=408/22s`). "FPS a few seconds after it settles" is still
   inside that window and will read low. The measurements above only start after
   the creation counters are frozen (150 s warm-up). Native Metal likewise
   compiles pipelines at first level load, but only once per machine (macOS
   shader cache).
3. **Web vsync is fixed FIFO**; the project's vsync setting is ignored, and
   headless runs with `--disable-gpu-vsync --disable-frame-rate-limit` measure
   throughput, not presentation.

## Reproduce

```
# web build (served by the Godot Web Server at https://127.0.0.1:8443)
GRIT_JOBS=6 Fast_Godot_4.8.app/Contents/MacOS/Godot --path <tps-demo> \
  --rendering-method forward_plus --rendering-driver metal \
  --export-release "HTML5 Fast" "$HOME/site/bench/index.html"

# fullscreen browser measurement (kiosk = true fullscreen, 5120x2880 canvas)
node /tmp/perf/probe_bench.js \
  "https://127.0.0.1:8443/bench/index.html?bench=1&tag=web&warmup=150&settle=2&duration=8&phases=0.1,0.375,0.5" \
  /tmp/perf/web 2560 1440 2 headful 660

# native (exported app) or editor binary
"<app>/Contents/MacOS/Godot Third-Person Shooter Demo" -- \
  --bench --bench-tag=native --bench-warmup=8 --bench-duration=8 \
  --bench-phases=0.1,0.375,0.5,1.0
```

## Artifacts used

- New build of the demo with these defaults: `~/Downloads/tps-demo-4.5-90f2e38`
  (bench autoload `bench/autobench.gd`, fixed `menu/settings.gd` /
  `menu/menu.gd`, updated `project.godot`; the stale native `user://settings.ini`
  was backed up to `/tmp/tps_settings_native_backup.ini` and removed).
- Web export with the new defaults (served by the Godot Web Server):
  `~/site/bench/index.html` -> <https://127.0.0.1:8443/bench/index.html>.
  The site root still has the previous export.
- Native Grit export: `~/test-bench/index.app`.
- Probe/analysis scripts: `/tmp/perf/probe_bench.js`, `/tmp/perf/cdp_peek.js`,
  `/tmp/perf/analyze_trace.py`; raw logs `/tmp/perf/web_5k_*.out`,
  `/tmp/bench_native_*.log`, export logs `/tmp/export_*_bench*.log`.

Bench options: `--bench-scale`, `--bench-phases=<scale>[:<filter>],...` (filter = Viewport.Scaling3DMode),
`--bench-windowed=WxH`, `--bench-vsync`, `--bench-maxfps`, `--bench-warmup`,
`--bench-settle`, `--bench-duration`, `--bench-tag`, `--bench-quit`
(web: the same as query parameters, e.g. `?bench=1&phases=0.375:0,0.375:6`).
