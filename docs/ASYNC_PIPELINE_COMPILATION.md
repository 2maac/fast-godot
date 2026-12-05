# Asynchronous WebGPU render pipeline compilation

Status: **on by default** in every Web build of this stack. A project can opt out with the
project setting `webgpu/async_pipeline_compilation = false` (kept for A/B testing and
as an emergency escape hatch). Native backends are unaffected: the driver trait is WebGPU-only,
so `supports_async_pipeline_compilation()` is false elsewhere and every pipeline stays on the
synchronous path.

## Why

On the Web build the engine has no background-thread pipeline compilation: the browser's
`GPUDevice` is owned by the page's main thread, so a `createRenderPipeline()` call blocks the
engine frame while the browser's GPU process translates WGSL to the backend language and compiles
the pipeline. On Windows that is Dawn's D3D12 path (Tint WGSL→HLSL + DXC → DXIL + the driver's
PSO compile), and a heavy Forward+ scene pays it once per specialized material pipeline — seconds
to tens of seconds per level load, frozen on the loading/first-level frame.

`GPUDevice.createRenderPipelineAsync()` exists precisely for this: the pipeline object is
returned later by a Promise, and the compiler runs in the browser's GPU process while the page
keeps rendering.

## What the stack does

1. New driver trait `API_TRAIT_ASYNC_PIPELINE_COMPILATION` plus
   `RenderingDeviceDriver::render_pipeline_create_async()` and
   `poll_async_pipeline_creations()`.
2. `RenderingDevice::render_pipeline_create_async()` shares the full synchronous validation and
   `RenderPipeline` bookkeeping with `render_pipeline_create()`, but hands the driver a heap
   context and returns an empty RID. `RenderingDevice::_begin_frame()` calls
   `poll_async_pipeline_creations()` once per frame (after the frame-fence stall); finished driver
   pipelines become RIDs and are delivered to the per-pipeline callback.
3. The WebGPU driver builds the same `WGPURenderPipelineDescriptor` as the synchronous path and
   calls `wgpuDeviceCreateRenderPipelineAsync(..., WGPUCallbackMode_AllowSpontaneous)`. The
   completion callback fires from the JS microtask queue between engine frames and only queues
   `{job, pipeline}`; it performs no GPU work. `poll_async_pipeline_creations()` drains that queue
   and wraps the finished `WGPURenderPipeline` (specialized shader modules, stencil reference,
   depth-write flag). Strip topologies need a second Uint16 pipeline, so they stay synchronous but
   still report through the same completion queue.
4. The Forward+ scene shader requests **specialized** (non-ubershader) pipelines through the async
   path. The draw loop keeps using the ubershader variant until the specialized pipeline arrives
   (the existing `PipelineHashMapRD` compiled-queue mechanism, the same one native background
   compilation uses). Ubershader variants stay synchronous: the loader waits for them and they are
   the fallback every draw needs immediately.

## Measured effect (TPS demo, forward_plus/WebGPU, threads=no, unbaked shaders)

Headless Chrome 158 on macOS (M5) and headless Edge 158 on Windows 11 (RTX 5060 Ti); cold = fresh
browser profile, warm = second load in the same session. "Total" = Play pressed → level running.

| | macOS sync | macOS async | Windows sync | Windows async |
|---|---:|---:|---:|---:|
| sync `createRenderPipeline` total, cold | 0.01 s | 0.004 s | **7.25 s** | **0.006 s** |
| level compile/render phase, cold | 22.9 s | 20.7 s | 93.6 s | **71.0 s** |
| Play→level running, cold | 43.6 s | 41.5 s | 200.7 s | **159.2 s** |
| Play→level running, warm session | 10.0 s | 10.9 s | 134.7 s | **117.8 s** |

Those A/B runs used a `threads=no` export (the then-published build). The current published TPS
site is an HTML5 Fast `threads=yes` + encrypted V2 export: the async path is active there too
(2026-12-04 headless Chrome/WebGPU check: 229 sync `createRenderPipeline` calls / 3.3 ms, Play->level
21.4 s, level running 49.4 s). Measuring this needs no game-side API any more: the periodic
`[WebGPU] stats {…}` line from `webgpu/debug/stats_interval_ms` includes
`async_pipelines_pending` and the async-pipeline counters. The setting is read at driver
creation, so changing it needs an editor restart/re-export; see
[`WEBGPU_PROJECT_SETTINGS.md`](WEBGPU_PROJECT_SETTINGS.md).

Rendering output is identical with and without the async path (A/B screenshots), and no run logged
`asynchronous render pipeline creation failed`. On macOS the win is small because Dawn/Metal already
defers pipeline creation; the change matters on backends where pipeline creation blocks. It does
not remove the other Web costs: shader-module creation (SPIR-V→WGSL in wasm and the browser's
WGSL→HLSL compile), ubershader precompiles waited on by the loader, and the level asset load stay
synchronous — see the web threads/encrypted-pack and lazy-VoxelGI work for those.

## Demo-side integration pattern (game-side, not tracked in this repo)

The engine-side async path hides pipeline compile time behind the ubershader fallback, but the
loading screen still has to keep painting. The TPS demo's `menu.gd` implements a concrete pattern:
after the level scene has loaded it instantiates it once behind the loading UI, hides its drawables
(plus the player/robots spawned by `level._ready()`), adds it to the tree with gameplay processing
disabled, then reveals the drawables in batches with one frame between batches, and finally hands
the already-warmed node to the main scene instead of instantiating it again. Each batch compiles
the shaders/pipelines it newly needs while the loading UI is visible, and the browser paints
between batches so the progress bar advances. Measurements and the standalone demo patch live in
`out/async-pipeline-warmup/` on the build machine (gitignored).

## Files

`drivers/webgpu/rendering_device_driver_webgpu.{h,cpp}` (async implementation, completion queue,
reads `webgpu/async_pipeline_compilation`), `servers/rendering/rendering_device_driver.{h,cpp}` (trait + virtuals),
`servers/rendering/rendering_device.{h,cpp}` (async API, per-frame poll, pending bookkeeping),
`servers/rendering/renderer_rd/pipeline_hash_map_rd.h` (failed-async caching),
`servers/rendering/renderer_rd/forward_clustered/scene_shader_forward_clustered.cpp` (async request
for specialized pipelines).
