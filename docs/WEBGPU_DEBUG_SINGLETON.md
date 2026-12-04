# The `WebGPU` GDScript singleton

The WebGPU driver ships a GDScript-facing engine singleton named **`WebGPU`** (patch layer
`0004-webgpu-driver`). It exists only in HTML5 Fast builds that use the WebGPU rendering driver
(`WEBGPU_ENABLED`); there is no native equivalent.

```gdscript
var wgpu = Engine.get_singleton("WebGPU")
if wgpu != null:
    wgpu.log("level loading")            # browser console: "[WebGPU] level loading"
```

Because it is a regular engine singleton it is also reachable as `Engine.get_singleton("WebGPU")`
and on web builds as the global `WebGPU` identifier. Guard scripts with
`Engine.has_singleton("WebGPU")` so the same project still runs on native builds/editors.

## 1. Browser-console debugging

| method | behaviour |
|---|---|
| `log(message)` | `console.log("[WebGPU] " + message)` |
| `warn(message)` | `console.warn(...)` |
| `error(message)` | `console.error(...)` |
| `time(label)` / `time_end(label)` | `console.time/timeEnd` around the label, useful for load-screen phases |

All of these are safe no-ops (or `print_line` fallbacks) when the driver is absent. Note that plain
GDScript `print()` already reaches the browser console through Godot's print handler; the singleton
adds severity levels and JS timers.

## 2. Device and statistics introspection

```gdscript
is_available()                   -> true when the WebGPU device/driver is active
get_device_info()                -> { vendor, architecture, device, description, backend_type,
                                     adapter_type, limits:{...}, async_pipeline_compilation,
                                     frame_index, frames_drawn, cross_origin_isolated,
                                     hardware_concurrency, driver }
get_stats()                      -> { shaders_requested, shaders_created, specialized_modules,
                                     render_pipelines, compute_pipelines, override_pipelines,
                                     shader_ms, tint_ms, specialization_ms, render_pipeline_ms,
                                     compute_pipeline_ms, wgsl_precompiled_hits, wgsl_cache_hits,
                                     wgsl_cache_misses, wgsl_disk_hits, wgsl_baked_hits,
                                     async_pipelines_pending, async_pipeline_override,
                                     async_pipeline_compilation, pending_viewports }
```

Counters are cumulative for the session and come straight from the driver's creation stats, so they
can be used to measure a load screen's shader/pipeline work (`get_stats()` before/after) without
rebuilding with a profiler.

### Async pipeline control

```gdscript
get_async_pipelines_enabled()          # project setting unless overridden
set_async_pipelines_enabled(false)     # runtime override for A/B testing
clear_async_pipelines_override()       # follow rendering/webgpu/async_pipeline_compilation again
flush_async_pipelines()                # deliver finished createRenderPipelineAsync results now
```

`flush_async_pipelines()` calls the same completion poll the renderer runs at the start of every
frame, which is handy right before hiding a loading screen.

## 3. Warm-up triggers

The renderer compiles shader pipelines lazily. The singleton can move that work to a loading screen:

### `compile_shader_variants(shader: Shader)`

Compiles **every enabled variant** of a shader from source to SPIR-V on the CPU by calling
`ShaderRD::version_get_shader()` for each variant. GPU pipelines are still created lazily by the
renderer, so this removes the Godot-shader-language/SPIR-V half of the cost but not
`createShaderModule`/`createRenderPipeline`.

### `prewarm_ubershader_pipelines() -> int`

Runs the renderer's safe precompile pass over every surface cache it knows about
(`RenderForwardClustered::prewarm_ubershader_pipelines()`), i.e. the same ubershader variant set the
renderer compiles when meshes enter the tree. It is idempotent (already-compiled pipelines are
skipped) and returns the number of surface caches visited. Call it after the renderer has drawn at
least one frame — the pipeline keys (framebuffer formats, feature bits) are only initialized then;
otherwise it warns and returns `0`.

### `prewarm_view(camera: Camera3D, resolution := Vector2i(256, 256))`

Specialized Forward+ pipelines depend on live render state (pass mode, environment fog, light
clusters, per-element flags), so they cannot be derived from a material alone. This method creates a
temporary **off-screen viewport** attached to that camera's world and scenario, renders the camera's
view **once** at a small resolution (`VIEWPORT_UPDATE_ONCE`), and frees the viewport on the first
`frame_post_draw` after that render. All specialized pipelines the visible scene needs are compiled
during that one draw, without showing the frame. The viewport is freed automatically; awaiting one
or two processed frames afterwards is enough:

```gdscript
var wgpu = Engine.get_singleton("WebGPU")
if wgpu != null and camera != null:
    var before: int = wgpu.get_stats()["render_pipelines"]
    wgpu.prewarm_view(camera, Vector2i(128, 96))
    await get_tree().process_frame
    await get_tree().process_frame
    var after: int = wgpu.get_stats()["render_pipelines"]
    print("warm-up compiled %d specialized pipelines" % (after - before))
```

`get_pending_viewports()` reports how many warm-up viewports are still waiting for their draw/free.
The TPS demo's loading screen keeps its own reveal-based warm-up in
`menu/menu.gd::_prewarm_level()` (it does not call the singleton); the hooks above are the
engine-driven alternative, verified on that demo with a temporary self-test (§6). They pair well
with the async pipeline feature and its demo-side pattern
([`ASYNC_PIPELINE_COMPILATION.md`](ASYNC_PIPELINE_COMPILATION.md)).

## 4. Engine API added alongside

Two `RenderingServer` methods back the singleton and are callable directly too:

* `RenderingServer.shader_compile_all_variants(shader)` — same as `WebGPU.compile_shader_variants()`.
* `RenderingServer.prewarm_ubershader_pipelines() -> int` — same as the singleton method.

## 5. Implementation notes

* `drivers/webgpu/webgpu_singleton.{h,cpp}` — the `WebGPUSingleton` class. It is registered as an
  engine singleton by `platform/web/api/api.cpp::register_web_api()` (the same place
  `JavaScriptBridge` is registered) and removed in `unregister_web_api()`.
* `drivers/webgpu/rendering_device_driver_webgpu.{h,cpp}` — `get_debug_device_info()`,
  `get_debug_stats()`, the runtime async toggle (a driver override that takes precedence over the
  project setting) and the pending-async counter.
* `servers/rendering/*` and `servers/rendering/renderer_rd/*` — the
  `shader_compile_all_variants()` hook on `RendererMaterialStorage`/`MaterialStorage`, the
  `RendererSceneRender::prewarm_ubershader_pipelines()` virtual, and the
  `RenderForwardClustered` implementation that walks `geometry_surface_compilation_all_list`.
* OpenGL/GLES3 has no runtime shader compilation, so its material storage keeps the no-op default
  and `prewarm_ubershader_pipelines()` returns `0`.

## 6. Verification

Self-test ran on the TPS demo exported with this stack (`threads=yes`, encrypted V2 pack, async
pipelines on), headless Chrome 158 / WebGPU on macOS (Apple M5, Metal 3):

```
[SELFTEST] has_singleton=true available=true
[WebGPU] hello from gdscript        (console.log)
[WebGPU] warn from gdscript         (console.warn)
[WebGPU] error from gdscript        (console.error; intentional)
[SELFTEST] device vendor=apple arch=metal-3 backend=2 xo=true hw=10 max_tex=8192 driver=WebGPU
[SELFTEST] stats0 shaders=419 spec=856 pipelines=423 async_pending=5 precompiled_hits=57
[SELFTEST] async_enabled=true
[SELFTEST] prewarm_ubershader_pipelines surfaces=3163
[SELFTEST] compiled shader variants for res://enemies/red_robot/laser/LaserShader.gdshader
[SELFTEST] prewarm_view pending=1
[SELFTEST] prewarm_view done pending=0 pipelines 423 -> 460 delta=37
[SELFTEST] stats1 pipelines=460 async_pending=0
```

The level still loaded normally after the self-test (Play → level scene 18.0 s, level running 45.3 s,
20 warm-up steps), so the hooks do not disturb the render loop or the loading flow.
