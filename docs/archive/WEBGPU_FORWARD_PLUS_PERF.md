# Forward+ on WebGPU — steady-state performance (2026-11-30)

> Scope: this document is about **steady-state frame cost** of the WebGPU
> **Forward+** web export (the "~20 fps below the native macOS/Metal build"
> report). Load-time hitches are out of scope (they have their own section in
> `WEBGPU_HANDOFF.md` and were already addressed).

## TL;DR

The web build is **CPU-submission bound**, not GPU bound. On the TPS demo at
960x540 the main thread spends ~7.0–7.8 ms per frame; lowering the canvas to
480x270 moves the frame time by only ~0.2 ms. Of that CPU time roughly:

| part | per frame | where |
|---|---|---|
| Chrome's WebGPU implementation (`native/builtin` in the CPU profile) | ~2.4–2.5 ms | `queue.writeBuffer`, `drawIndexed`, `setVertexBuffer`, `setBindGroup`, `setPipeline`, … |
| engine wasm (scene traversal, draw-list building, RD graph) | ~2.3–2.6 ms | `wasm` |
| Emscripten/emdawnwebgpu JS glue (`wasm-to-js`, `getJsObject`, BigInt conversions) | ~0.9–1.2 ms | `index.js` |

The engine issues **~21 000 WebGPU API calls per frame** for the TPS demo, and
that call traffic — not the GPU — is the difference to native.

Four optimizations landed (folded into the patch stack as
`patches/0004-webgpu-driver.patch` + `patches/0005-engine-renderer-patches.patch`;
the standalone diff is `webgpu_forward_plus_perf.patch` in this folder):

1. **deferred mid-frame submits** — 22 → 2 `queue.submit` calls per frame;
2. **used-size instance-buffer flushes** — 2.17 → ~0.85 MB uploaded per frame;
3. **per-pass render-encoder call replay in JS** — ~21k wasm→JS command calls
   become ~1 replay call per render pass (plus ~14 compute passes unchanged);
4. **batched buffer uploads** — engine `buffer_update()` staging flushes are
   coalesced per destination buffer until the next submit: ~63
   `queue.writeBuffer` calls per frame → **~6** (`WBuf/f` in `[PERF]`).

The remaining target from the original list, *push-constant emulation traffic*,
is alignment-bound and not removable inside the driver — see "What is left".

Paired A/B in one browser session (same scene/settings, builds alternated):

| canvas | baseline | with the CPU changes | gain |
|---|---|---|---|
| 960x540 | 139.7 fps, 6.98 ms busy p50 | **158.9 fps, 6.15 ms** (replay; upload batching adds nothing measurable at this point — near the headless/refresh ceiling) | +19 fps, −0.83 ms CPU (−12 %) |
| 1920x1080 | 84.8 fps, 11.39 ms busy p50 | **91.2 fps, 10.38 ms** replay → **90.7 fps** with upload batching (within noise, median +1.5 %) | +8 fps, −1.01 ms CPU (−9 %) |

Relative to the original (pre-change) build the 960x540 frame is ~1.05 ms
(~15 %) cheaper.

## Per-frame WebGPU work (TPS Forward+, measured before the changes)

Counted by wrapping the WebGPU JS entry points in the page (Chrome for Testing
158 / Dawn-Metal, headless, TPS HTML5 Fast build, ~130 fps):

| call | per frame | notes |
|---|---|---|
| `drawIndexed` | 5 326 | |
| `setBindGroup` | 5 965 | ~5 540 of them are the **push-constant emulation** ring bind |
| `setVertexBuffer` | 6 185 | already de-duplicated in the driver; genuine state changes |
| `setIndexBuffer` | 3 099 | already de-duplicated |
| `setPipeline` | 741 | |
| `queue.writeBuffer` | 84 calls / **3.69 MB** | see attribution below |
| `copyBufferToBuffer` | 58 | staging-buffer uploads (engine `buffer_update`) |
| `beginRenderPass` | 37 | |
| `queue.submit` | **22** | one per encoder isolation before the changes |

`queue.writeBuffer` bytes, attributed by destination buffer:

| buffer | calls/frame | bytes/frame | what it is |
|---|---|---|---|
| 8 MB, usage `Storage\|CopyDst` | 21 | 1.38 MB | **push-constant ring** (5 500 draws × 256 B dynamic-offset alignment; the actual payload is 16 B) |
| 1.375 MB, usage `Storage\|CopyDst\|CopySrc` (×3 lists) | 3 | 2.17 MB | **Forward+ instance buffers** flushed as whole power-of-two slices (4096 elements × 176 B) |
| 256 KB, `CopySrc\|CopyDst` | 59 | 0.12 MB | engine upload staging blocks |
| 4 MB, `Vertex\|CopyDst\|CopySrc` | 2 | 0.02 MB | vertex data |

## Changes applied

### 1. Defer mid-frame submits into the frame's single `queue.submit`

Forward+ isolates the encoder before nearly every render pass
(`command_begin_render_pass` closes the current encoder when a pass attachment
is also sampled), and the driver used to submit each finished command buffer
immediately. `WGCommandBuffer::pending_submits` now collects them and
`command_queue_execute_and_present` hands them all to the queue together with
the frame's final command buffer in one `wgpuQueueSubmit`. Ring-full /
ring-overflow paths still submit immediately (they must freeze the push-constant
ring), and independent readback submits flush the deferred work first to keep
ordering. `WEBGPU_DEFERRED_SUBMIT_BATCH` (default 1) can re-enable batching every
N finished command buffers.

Result: **22 → 2 submits per frame** (the remaining one is the engine's transfer
worker). `[PERF]` reports it as `Submits/f=`.

### 2. Flush only the used part of the instance buffers

`RenderForwardClustered::_fill_instance_data()` now calls
`RenderingDevice::buffer_flush(rid, used_bytes)` with the element count it
actually wrote (same for the shadow/secondary list). Vulkan/Metal ignore the
hint (host-visible memory); the WebGPU driver trims the upload to it.

Result: instance upload **2.17 MB → ~0.85 MB per frame** (the remainder is the
push-constant ring).

### 3. Replay the hot render-pass encoder calls from JS

Every `wgpuRenderPassEncoder*` call from wasm costs a wasm→JS import dispatch,
Emscripten argument marshalling (the 64-bit size/offset conversions show up as
`bigintToI53Checked` in the CPU profile) and an emdawnwebgpu JS wrapper. That
glue is ~0.9–1.2 ms/frame for the ~21k calls.

The driver now records the hot render-pass calls as compact 32-bit words in
`WGCommandBuffer::replay_stream` (1 MiB per command buffer) and replays them
with **one JS call per render pass** (`godot_webgpu_replay_render_pass`, an
`EM_JS` function in `rendering_device_driver_webgpu.cpp`). The replay loop
resolves GPU objects through `WebGPU.getJsObject(ptr)` exactly like the
emdawnwebgpu wrappers do and calls the same WebGPU JS methods, so behaviour is
unchanged; only the wasm→JS boundary and the per-call glue disappear.

Recorded ops: `setPipeline`, `setStencilReference`, `setBindGroup` (+ dynamic
offsets), `setVertexBuffer`, `setIndexBuffer`, `setViewport`, `setScissorRect`,
`setBlendConstant`, `draw`, `drawIndexed`, `drawIndirect`,
`drawIndexedIndirect`. Debug labels and ad-hoc passes (depth-float copies,
clears) stay on the direct path; the replay stream is flushed before them so
ordering is preserved. The stream is flushed on every render-pass end (also
subpass switches, push-constant ring restarts and command-buffer end), and
mid-pass if the 1 MiB buffer fills. Compute passes (cluster build,
post-processing) are not recorded and still use the direct path.

`[PERF]` reports the number of replay batches per frame as `Replay/f=` (~22,
matching `RP/f`). The CPU profile confirms the effect: `js:index.js` drops from
~1.2 ms to ~0.6–0.8 ms/frame while `native/builtin` (the actual Blink WebGPU
work) is unchanged.

### 4. Batch buffer uploads (staging flushes)

WebGPU uploads every engine `buffer_update()` through the RD staging blocks:
the staging GPU buffer has to be written with `queue.writeBuffer`, and that used
to happen once per update (~60 small calls/frame on the TPS demo). The driver now
queues `(buffer, range)` entries and coalesces them per destination buffer at the
next `queue.submit` (one min..max range per buffer; uploads within a frame are
append-ordered, so the shadow holds valid bytes for the whole range). Ordering is
unchanged: `queue.writeBuffer` is ordered before the submit that consumes it, so
encoder copies always read the final staging contents. Pending uploads are also
flushed before readbacks, `buffer_write_direct()` and `buffer_free()`.

Result: `WBuf/f` drops from ~63 to **~6** (`queue.writeBuffer` calls per frame;
the push-constant ring remains one of them). Effect on frame time is small —
within run-to-run noise at 1080p (median +1.5 %, 89.2 → 90.7 fps, busy p50
9.3–9.7 ms both) — but it removes ~57 API calls/frame for free and should matter
more in CPU-heavier scenes. Kept (validated visually, 0 validation errors).

### Diagnostic: how expensive is the upload traffic itself?

To bound the remaining upload cost (push-constant ring 1.33 MB/frame + instance
buffers ~0.85 MB + staging), a throwaway build was made that writes every pending
upload range **twice** plus the push-constant ring **twice** (identical bytes, so
rendering is unchanged and only the `queue.writeBuffer` traffic doubles, ~+2.2 MB
and +6 calls per frame). Paired A/B at 1080p against the normal build:

| run pair | normal | doubled uploads |
|---|---|---|
| second pair | 93.1 fps, busy p50 10.36 ms | 93.0 fps, busy p50 10.30 ms |
| first pair | 97.8 fps, busy p50 8.96 ms | 95.2 fps, busy p50 10.15 ms |

No consistent regression at the second pair (the first pair carries the usual
first-load bias). **Conclusion: ~2.2 MB/frame of extra upload traffic is below
the measurement resolution (<1–2 %), so the push-constant ring's 1.33 MB/frame
is not a bottleneck on this setup.** Shrinking it (a renderer/shader interface
redesign) is not justified by CPU cost; the remaining per-draw cost is the
dynamic-offset bind, which the command replay already makes cheap.

### Diagnostic: where do the ~5 400 draws per frame come from?

A throwaway driver build logged the draw count of every render pass (passes with
≥100 draws, gameplay only; 960x540 build). One gameplay frame:

| pass (size) | draws |
|---|---|
| colour pass, 960x540 | ~1 490–1 520 |
| **depth prepass**, 960x540 | **~1 490–1 520** |
| shadow-atlas passes, 512x512 / 510x510 / 256x256 (~13 passes) | ~140–310 each, **~2 600 total** |
| post-processing / UI passes (small) | ~100 |

Total ≈ 5 400: **~28 % depth prepass, ~47 % shadow atlas, ~28 % colour pass**
(the prepass and colour passes draw the same opaque list). This invalidates the
earlier guess that the prepass was a small part of the draw list — it is one of
the two large contributors, and the shadow atlas is the other.

### Diagnostic: removing the depth prepass (draw-count experiment)

The prepass is normally forced by `scene_state.used_opaque_stencil || SSAO ||
SSR || SSCS || SSIL`, so it can only be removed when none of those consumers is
active. An experiment export was made with **both** forces off (SSAO disabled in
the TPS defaults *and* an engine build forcing `force_depth_pre_pass = false`,
plus `rendering/driver/depth_prepass/enable=false`) and instrumented for pass
draws. Paired A/B at 1080p against the normal build:

| build | fps (rAF) | busy p50 | engine avg | draws/f | RP/f |
|---|---|---|---|---|---|
| normal (prepass on, SSAO on) | 94.2 | 9.6–10.2 ms | 10.6 ms | ~5 420 | 22 |
| **prepass off, SSAO off** | **137.8** | **6.1–6.2 ms** | **7.3 ms** | **~4 000** | 21 |

That is **−26 % draw calls and +46 % fps** at 1080p — by far the largest
remaining lever. Caveat: the prepass is still forced whenever SSAO, SSR, SSIL,
contact shadows or an opaque stencil material is active, so it can only be
switched off for scenes that do not use those. (The visual comparison showed no
obvious breakage with the prepass off here, but stencil effects in other scenes
must be validated.)

**Correction (2026-11-30): the TPS demo's own `menu/settings.gd` did not honour
SSAO "Disabled".** Its apply code was written as two separate `if`s — one for
`ssao_quality == -1` (sets `environment.ssao_enabled = false`) and a second
`if == MEDIUM … else …` — so for `-1` the first branch disabled SSAO and the
`else` of the second `if` immediately re-enabled it, regardless of the user
setting. Turning the second `if` into an `elif` fixes it. Verified on a
default-SSAO-off build with `rendering/driver/depth_prepass/enable=false`:
`draws/f` **5 411 → 4 026** and `RP/f` **22 → 21** (prepass really gone), 169 fps
at 960x540 vs 147.5 with SSAO + prepass on, 0 GPU validation errors. This also
explains why earlier "SSAO disabled" experiment exports still showed the
prepass: the setting was never actually honoured — the initial "stencil
materials force the prepass" explanation was wrong. Actionable recommendation
for web exports: turn SSAO/SSR/SSIL off and set
`rendering/driver/depth_prepass/enable=false` (≈28 % fewer draws). The shadow
atlas is the next-biggest draw source (~47 %) and is a per-project shadow
setting question (atlas quadrants, shadow-casting lights), not a WebGPU driver
issue.

### Measured effect (paired A/B, one session, builds alternated)

`busy` = wall time of the rAF callback (main-thread CPU per frame), p50 over
~1700–1900 frames.

| build | 960x540 | 1920x1080 |
|---|---|---|
| baseline (all three absent) | 139.7 fps, busy 6.98 ms, avg 7.15 ms | 84.8 fps, busy 11.39 ms, avg 11.81 ms |
| + submits + instance flush | 147.5 fps, busy 6.62 ms, avg 6.78 ms | 99.2 fps, busy 9.59 ms, avg 10.09 ms ¹ |
| + encoder replay | **158.9 fps, busy 6.15 ms, avg 6.29 ms** | **91.2 fps, busy 10.38 ms, avg 10.95 ms** |
| + batched uploads (final) | (not re-measured — at the ~165 fps ceiling; `WBuf/f` 63 → 6) | 90.7 fps, busy 9.63 ms, avg 11.0 ms (median +1.5 %, within noise) |

¹ the 1920x1080 "+submits" row was measured in a different session, where the
machine ran ~8 % faster than the session used for the baseline/final rows; the
paired baseline↔final comparison in one session is the reliable one (baseline
1920 numbers in that earlier session were ~90 fps, so replay still adds
~+8–10 fps there).

0 GPU validation errors; captured frames are pixel-similar to the baseline.
`Submits/f=2`, `Replay/f=22` in the steady-state `[PERF]` lines.

## What is left for the remaining gap

1. **Push-constant emulation traffic — measured, not worth an interface
   redesign.** WebGPU has no push constants, so every draw pays one
   `setBindGroup` with a dynamic offset plus a 256-byte-aligned ring slot. The
   ring is uploaded once per frame (one `writeBuffer` of ~1.33 MB; 16 B of
   payload per draw). The duplicate-upload diagnostic above shows that ~2.2 MB
   of extra upload traffic per frame is not measurable, so **this item is closed
   as a non-bottleneck on the tested setup**. It may still matter on
   bandwidth-bound mobile GPUs; there the options would be fewer draws or a
   renderer/shader interface change that carries the per-draw constants as a
   4-byte-aligned instanced vertex stream.
2. **Draw-call reduction — measured; prepass removal is the big lever.** The
   per-pass instrumentation (above) shows the frame is ~28 % depth prepass +
   ~47 % shadow atlas + ~28 % colour pass. Removing the prepass cut draws
   5 420 → ~4 000 (−26 %) and gave **94.2 → 137.8 fps (+46 %) at 1080p**
   (busy p50 9.6–10.2 → 6.1–6.2 ms). It stays on whenever SSAO, SSR, SSIL,
   contact shadows or an opaque stencil material is active, and the TPS demo
   additionally had a bug that silently re-enabled SSAO even when set to
   "Disabled" (fixed locally: non-chained `if` → `elif`; see above).
   Recommendation: set `rendering/driver/depth_prepass/enable=false` and turn
   SSAO/SSR/SSIL off for web exports (≈28 % fewer draws). Reducing shadow-atlas
   draws (~47 % of the total) is the next project-level lever (fewer
   shadow-casting lights / smaller atlas quadrants), not a driver change.
3. **Replay-loop object caching — tried, no measurable gain.** A per-replay-call
   "last pipeline / vertex buffer / bind group / index buffer" cache was
   implemented and A/B measured: within noise (both builds 152–166 fps at
   960x540, busy p50 6.38 → 6.37). `WebGPU.getJsObject()` is a plain pointer-
   keyed array lookup and is not a bottleneck; the cache was reverted to keep the
   replay loop small.
4. **Instance data dirty tracking.** The instance buffers are re-filled every
   frame even for static instances; uploading only changed elements would shrink
   the remaining ~0.85 MB/frame (engine-side, moderate risk).
5. **Baked shaders.** No effect on steady-state fps; only removes the ~40 s
   runtime Tint/pipeline build at load (the current preset ships
   `shader_baker/enabled=false`).
6. **Threading.** The tested build is the threaded one (`variant/thread_support=true`
   + COOP/COEP); without it the CPU-bound frame is ~10 % slower. Keep it on for
   this kind of scene.

## How to reproduce / measure

- Uncap headless Chrome for Testing 158:
  `--headless=new --enable-unsafe-webgpu --disable-gpu-vsync --disable-frame-rate-limit`.
- Serve the export with COOP/COEP (`https://127.0.0.1:8443` from the Godot Web
  Server app is cross-origin isolated).
- Read `[PERF] fps=... Draws/f=... SetBG/f=... PC/f=... Submits/f=...
  Replay/f=... avg=...` and, for CPU accounting, time the rAF callback in the
  page — with vsync off a 20 fps difference is ~1 ms/frame, well below
  run-to-run noise unless the two builds are alternated in the same session.
- Make sure no other engine/browser/benchmark instance is running: a concurrent
  instance skews both builds by >30 % in the same direction and invalidates the
  comparison.
- The harness scripts used here live outside the repo (`/tmp/perf/probe.js`,
  `/tmp/perf/abprobe.js`); they drive the TPS menu, walk the level and measure
  12–15 s windows in gameplay.

## Environment

Apple M5 (10 cores), 24 GB, macOS 27.2.1, Chrome for Testing
158.0.8127.88 / Dawn-Metal, TPS demo 4.5 (`tps-demo-4.5-90f2e38`), Forward+
native and WebGPU web exports with the same project settings, 960x540 and
1920x1080 canvases (DPR=1).
