# WebGPU handoff — historical sections (archive)

This file holds the dated build/port history that used to live in `../WEBGPU_HANDOFF.md`.

It is **history, not current state**. The current-state handoff is `../WEBGPU_HANDOFF.md`;
the current patch stack is described in `../PATCH_STACK.md`.

---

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
