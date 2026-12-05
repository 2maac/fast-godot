# The "WebGPU" project-settings section

All WebGPU diagnostics, console output, async-compilation control and warm-up are **project
settings**. There is no GDScript API for them: the engine's frame profiler and the driver's
debug/console output only ever run when a project opts in here, so a shipped game's browser
console carries nothing but real errors/warnings.

The settings live under the top-level `webgpu/` prefix, which the Project Settings dialog
shows as the **WebGPU** section. They are registered by
`drivers/webgpu/webgpu_project_settings.{h,cpp}` from `Main::setup()` (editor builds and HTML5
Fast builds compile that file — an editor needs the section to edit the project, the web
template to read it), so they exist before the renderer and the driver are created.

## Settings

| setting | default | what it does |
|---|---|---|
| `webgpu/debug/console` | `false` | WebGPU diagnostic console output: the adapter/device/limits line at startup, per-shader translation/cache diagnostics, resource-format/validation instrumentation and the heavy JS pipeline/shader-module diagnostic patches. Off = silent. |
| `webgpu/debug/frame_profile` | `false` | The engine's built-in hitch/frame profiler: prints one `[FRAME n] <ms> \| phys … viewports … end_frame …` line per frame slower than `webgpu/debug/frame_profile_slow_ms`, with the per-phase breakdown and WebGPU object-churn counters. |
| `webgpu/debug/frame_profile_slow_ms` | `40` | Slow-frame threshold for the line above (ms). |
| `webgpu/debug/frame_counters` | `false` | `[DBGFRAME]` line per frame with ring-buffer/pass/flush counters (used to be `rendering/webgpu/debug_frames`). |
| `webgpu/debug/hitch_log_ms` | `0` | `[HITCH]` line for frames at/over this many ms (0 = off; used to be `rendering/webgpu/hitch_log_ms`). |
| `webgpu/debug/perf_1hz` | `false` | The 1 Hz `[PERF]`/`[PERF] create:` summary lines (frame stats plus cumulative shader/pipeline/Tint costs). |
| `webgpu/debug/stats_interval_ms` | `0` | When > 0, prints a `[WebGPU] stats {…}` dump (shader/pipeline counts and timings, WGSL cache hits/misses, pending async pipelines) at this interval. |
| `webgpu/async_pipeline_compilation` | `true` | Asynchronous render-pipeline compilation (see [`ASYNC_PIPELINE_COMPILATION.md`](ASYNC_PIPELINE_COMPILATION.md)). Used to be `rendering/webgpu/async_pipeline_compilation`. |
| `webgpu/warmup/ubershader_pipelines` | `false` | One-shot warm-up after the first drawn frame: precompile the renderer's ubershader pipeline set for the surfaces the renderer knows about. |
| `webgpu/warmup/shader_variants` | `false` | One-shot warm-up after the first drawn frame: compile all enabled variants of the renderer's embedded shaders from source to SPIR-V. |

All debug/console settings are **off by default**; a shipped project that never touches them
prints nothing WebGPU-specific. Enabling them only affects the web build (the settings file is
compiled into editor builds for the Project Settings UI and into HTML5 Fast templates; native
templates do not register or read them).

## What was removed (and where it went)

The earlier stack exposed a `WebGPU` GDScript singleton (16 methods) plus two backing
`RenderingServer` warm-up methods. Both are gone completely — no `WebGPU` singleton, no
`RenderingServer.shader_compile_all_variants()/prewarm_ubershader_pipelines()` bindings. The
capabilities moved to settings:

| removed API | replacement |
|---|---|
| `WebGPU.log/warn/error/time/time_end` | Regular GDScript `print()`, `push_warning()`, `push_error()`; anything the engine itself logs is controlled by `webgpu/debug/console`. |
| `WebGPU.get_device_info()` | `webgpu/debug/console=true` prints the adapter/device/limits line once at device creation. |
| `WebGPU.get_stats()` | `webgpu/debug/stats_interval_ms=<ms>` prints the same counters periodically. |
| `get_async_pipelines_enabled/set_async_pipelines_enabled/clear_async_pipelines_override` | `webgpu/async_pipeline_compilation` project setting only (read at driver creation; no runtime override). |
| `WebGPU.compile_shader_variants(shader)` | `webgpu/warmup/shader_variants=true` (all enabled variants of the embedded shaders, run automatically after the first frame). |
| `WebGPU.prewarm_ubershader_pipelines()` | `webgpu/warmup/ubershader_pipelines=true` (same ubershader set, run automatically after the first frame). |
| `WebGPU.prewarm_view(camera, resolution)` | Removed. It was a self-test helper that rendered a camera once into a throwaway viewport; the demo's own loading-screen warm-up (instancing the level behind the loading UI and revealing it in batches) does the same for the real view. |
| `WebGPU.get_pending_viewports()` | Removed with `prewarm_view()`. |
| `WebGPU.flush_async_pipelines()` | Removed; the renderer polls finished async pipelines every frame anyway (`RenderingDevice::_begin_frame()`). |
| `RenderingServer.shader_compile_all_variants(RID)` | Internal renderer path used by `webgpu/warmup/shader_variants`; no GDScript binding. |
| `RenderingServer.prewarm_ubershader_pipelines()` | Internal renderer path used by `webgpu/warmup/ubershader_pipelines`; no GDScript binding. |

The engine's frame profiler got the same treatment: `--frame-profile`, the
`GODOT_FRAME_PROFILE` environment variable, the `debug/settings/frame_profile` project setting
and the automatic "> 2 s frame always prints" behaviour are all gone. Only
`webgpu/debug/frame_profile` (+ `..._slow_ms`) enables it, for editor and web builds alike.

## Measuring a load without the removed APIs

```
# Export the project once with the settings you need, then:
webgpu/debug/frame_profile=true
webgpu/debug/frame_profile_slow_ms=40
webgpu/debug/perf_1hz=true
webgpu/debug/stats_interval_ms=1000
```

The `[FRAME]`/`[PERF]`/`[WebGPU] stats` lines give the same phase/counter information the
`WebGPU` singleton used to return; no game-side code is required. The frame profiler counters
are bumped by the WebGPU driver, so they are meaningful in HTML5 Fast builds only.

## Files

`drivers/webgpu/webgpu_project_settings.{h,cpp}` (registration + typed getters),
`main/main.cpp` (`initialize_webgpu_project_settings()` in `Main::setup()`, frame-profile
enable/report and the one-shot warm-up hook in `Main::iteration()`),
`core/debugger/frame_profile.h` (marks/counters), `servers/rendering/rendering_server_default.cpp`
(`webgpu_warmup()`), `drivers/webgpu/rendering_device_driver_webgpu.{h,cpp}` (gates every
diagnostic line).
