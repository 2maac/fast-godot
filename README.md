# Fast Godot — Godot 4.8-rc1 patch stack (Fast/Grit + WebGPU Forward+)

This repository holds **our changes to Godot as a patch stack**, not an engine
copy: ordered patches in `patches/`, applied to upstream Godot master at the
commit pinned in `patches/upstream.lock`. The shipped web backend is
**Forward+ on WebGPU only**; editor and native builds keep Godot's normal
renderers. The stack is **engine-side only** — game/demo-side changes are not
tracked here.

**This README is the single current-state document.** If this file and the
machine disagree, the machine wins: re-run the [verification](#verification)
commands and update the tables here. Superseded documentation (the old handoff,
dated build/port logs) is not kept in the tree; git history has it if needed.

## Current state (verified 2026-12-05)

| item | value |
|---|---|
| repo / branch | `4.8-rc1` — the only branch; the repo is tag-free (verified with `git ls-remote`: one head, no tags). Stack commit = `a9bd32efdc5` (own `[<stack commit>]` version identity; docs commits may sit on top) |
| Godot base | upstream master `7c97c29779` ("Bump version to 4.8-rc"; `version.py` status `rc`). Upstream has no `4.8-rc1` tag — that is our branch name |
| patch stack | 8 patches, `patches/0001…0099`; **1,819 changed files** in the pinned tree, covered by the **1,825-path** `patches/layers/*.files` union (6 listed paths currently unmodified, **0 uncovered**, 0 untracked files) |
| round-trip | **re-verified 2026-12-05 09:41 at `a9bd32efdc5`**: applying the committed bundle to a pristine `7c97c29779` checkout and re-diffing reproduces all 8 `.patch` files byte-identically (`/tmp/fg-verify/roundtrip.sh --from-scratch`); the applied tree is byte-identical to the build tree (excluding `.git`/`bin`/`out`/generated files) |
| build tree | `/tmp/godot48-rc1` — detached at the pin with the stack applied (re-create with `tools/apply.sh` if `/tmp` is wiped) |
| toolchain | `~/fast_godot_toolchain` (~11 GB): Emscripten 6.0.12, Python 3.12.16, SCons 4.11.1, MoltenVK 1.4.2; `engine/source` carries the current (DR-free) stack |
| editor | `4.8.rc.custom_build [a9bd32efdc5]` — rebuilt 2026-12-05 09:43 from the committed stack at that commit (cached relink), staged/installed into `out/editor-staging/Fast_Godot_4.8.app`, `out/editor-staging/Fast_Godot_4.8-macos.zip` and `~/Applications/Fast_Godot_4.8.app`; ad-hoc signed, codesign-strict verified on staged/installed/unzipped bundles; the raw, staged, zipped and installed binaries all report `[a9bd32efdc5]` (raw sha256 `33b6ce5d…`, staged/installed `83bdea3b…`, zip `d11dc42b…`) |
| PCK encryption | **V2 authenticated streaming** (implemented in this stack, native + web Fast templates): `GDE2` header + 16-byte `GDE2GMAC` signature, 64 KiB CFB chunks with one keyed GMAC tag per chunk, O(1) open, on-demand chunk decode with a one-chunk cache, reads ≥1 MiB decoded as parallel worker-pool windows (`GRIT_DECODE_THREADS=1..8`; synchronous on `threads=no` web), and on `threads=yes` web reads that happen inside a
  threaded loader task use the decoder's own dedicated decode threads instead of nesting
  worker-pool tasks into the browser pthread pool (measured on the TPS demo: Play→level
  3.87 s → 2.94 s warm), encrypted pack
  directory verified eagerly at load, `FileAccessPack` propagates short reads/`ERR_FILE_CORRUPT`. Verified 2026-12-03: `tests=yes` 13 cases / 492 assertions; encrypted 256 MiB-asset HTML5 Fast (`threads=no`) and macOS Fast exports boot (web in headless Chrome/WebGPU) with 9 `GDE2GMAC` bodies, 0 `res://` strings, 0 pack-key occurrences, O(1) open, whole-256-MiB reads at ~685 MiB/s native / ~111 MiB/s web, 0 console errors; bench 256 MiB 0.263-0.286 s at 8 tasks vs 1.363-1.382 s at `GRIT_DECODE_THREADS=1`. **V1/MD5 packs are refused — re-export templates and packs together.** Details: [`docs/WHITE_BOX_PCK_ENCRYPTION.md`](docs/WHITE_BOX_PCK_ENCRYPTION.md) |
| export templates | **per project, built per export** — this fork has no shared/stock template zips: every Fast export (HTML5 **and** native) compiles its own template into `<project>/exports/` (`web_fast.zip`, `macos_fast.zip`, …) and the platform looks only there. The V2 verification project's templates were last built by the 19:05 editor (19:06/19:08); the TPS demo's `exports/web_fast.zip` was last rebuilt 2026-12-05 00:37 by the `[6a72d5a49c0]` editor (14,820,848 B, sha256 `6004ceed…`; carries `6a72d5a` and the V2 pack format) and is now stale relative to `a9bd32efdc5`; the Grit web profile trees were cleared when the toolchain source was synced for the settings refactor, so the next TPS export rebuilds the template from the current stack — the published site itself is still the older export below |
| published site | **NOT re-exported with `[2b2630811a0]`** — `~/site` (Godot Web Server `root_dir`, served as `godotexamples.com`) is still the published web demo re-exported 2026-12-04 20:53 with the `[2d025146601]` editor, an **HTML5 Fast `threads=yes` + encrypted V2** export (per-project template; PWA disabled in the preset). The preset had briefly been changed to `encrypt_pck=false` at 19:25 while the load-hang fix was being investigated; encryption was restored (`encrypt_pck=true`/`encrypt_directory=true`) for this re-export. Headless Chrome 158/WebGPU check from a fresh profile: banner `Godot Engine v4.8.rc.custom_build [2d025146601] (base 7c97c2977)`, `WebGPU 1.0 - Forward+`, Play → level scene ready **21.4 s**, level running **49.4 s** (the `threads=yes` encrypted-pack load hang was fixed by `9bc6f656377`), 20 warm-up steps, **0 console errors**; that older build still registers the `WebGPU` singleton, which the stack has since removed; the published demo never called it. Threads need COOP/COEP, which the Godot Web Server sends. **Returning browsers that loaded an earlier PWA-enabled export must unregister that service worker once** (DevTools → Application → Service Workers, or clear site data for godotexamples.com); the current preset has PWA disabled and does not register one. Hashes: `index.wasm` 51,131,039 B sha256 `4eaefa47…`, `index.pck` 597,042,156 B sha256 `1ce3c2c4…`, `index.html` 5,890 B sha256 `b0ae426e…` |
| hashes / build record | `out/editor-staging/Fast_Godot_4.8_BUILD.txt` is the canonical record of the current artifacts' sizes/sha256 (**updated 2026-12-05 09:47**, the WebGPU-project-settings/singleton-removal record is at the top; it is build-machine state, not part of `patches/`); verify with `shasum -a 256` |

## What the stack provides (verified in the tree / artifacts)

- **Web = Forward+ on WebGPU only.** `platform/web/detect.py` defaults
  `forward_mobile_renderer=False` and rejects it; `main/main.cpp` exposes the
  single `rendering/renderer/rendering_method.web` option `webgpu(forward_plus)`.
  There is no WebGL 2 / mobile web export. A built HTML5 Fast template's wasm
  contains `RenderForwardClustered` and no `SceneForwardMobileShaderRD`.
- **HTML5 exports never bake shaders by default; the new opt-in WebGPU shader bake is a
  per-preset choice.** With `shader_baker/enabled=false` (the default) web shaders
  compile/translate at runtime on first load, as before. Enabling it makes the editor's
  shader baker pack WebGPU shader containers that carry the runtime WGSL, so a cold load
  skips Tint: on the TPS demo a fresh Chrome profile drops from 54.6 s to 13.9 s launch→level
  running (Play→running 42.0→7.7 s, Tint translations 631→9), at the cost of a roughly
  doubled PCK (597→998 MB); warm loads are unchanged. A web bake requires the exporting
  editor to build its renderer with the WebGPU feature set the bake needs — the editor
  detects the preset at startup automatically, toggling the option in the export dialog
  shows the standard **Save & Restart** restart banner (the renderer feature set is chosen
  at editor startup), and CLI exports pick it up in their fresh editor process. A bake
  also needs a clean export cache; details and numbers:
  [`docs/WEB_SHADER_BAKING.md`](docs/WEB_SHADER_BAKING.md).
- **WebGPU async render pipeline compilation (on by default).** Specialized Forward+
  pipelines are created with `wgpuDeviceCreateRenderPipelineAsync` (driver trait
  `API_TRAIT_ASYNC_PIPELINE_COMPILATION` + per-frame completion poll in
  `RenderingDevice::_begin_frame()`) instead of blocking the engine frame on the browser's
  WGSL→HLSL/DXIL + PSO compile; the draw loop keeps using the ubershader until the
  specialized pipeline arrives. On Windows this removes ~7.3 s of main-thread blocking in a
  TPS level load (Play→level running 200.7→159.2 s cold, 134.7→117.8 s warm session); macOS
  is unchanged in practice because Dawn/Metal already defers the compile. Per-project
  opt-out: `webgpu/async_pipeline_compilation=false`.
  Details: [`docs/ASYNC_PIPELINE_COMPILATION.md`](docs/ASYNC_PIPELINE_COMPILATION.md).
- **A "WebGPU" project-settings section (no GDScript API).** Browser-console diagnostics,
  the frame profiler, async-compilation control and warm-up are project settings only, so a
  shipped game prints nothing unless the project opts in: `webgpu/debug/console` (adapter/device
  info + driver/shader diagnostics), `webgpu/debug/frame_profile` (+ `..._slow_ms`, the engine's
  `[FRAME]` hitch breakdown), `webgpu/debug/frame_counters`/`hitch_log_ms`/`perf_1hz`/
  `stats_interval_ms`, `webgpu/async_pipeline_compilation`, and `webgpu/warmup/ubershader_pipelines`
  + `webgpu/warmup/shader_variants` (one-shot after the first drawn frame). The former `WebGPU`
  GDScript singleton and its `RenderingServer` warm-up methods are **removed completely**; the
  frame profiler is likewise settings-only (no `--frame-profile`/`GODOT_FRAME_PROFILE`/automatic
  report). Details: [`docs/WEBGPU_PROJECT_SETTINGS.md`](docs/WEBGPU_PROJECT_SETTINGS.md).
- **MABA 3 temporal upscaler** is a first-class scaling mode: `Viewport.SCALING_3D_MODE_MABA`
  = 6 (`SCALING_3D_MODE_MAX` = 7), native + WebGPU. Contract/constants/verification
  numbers: [`docs/MABA_UPSCALER.md`](docs/MABA_UPSCALER.md); A/B scene:
  [`demos/maba_parity/`](demos/maba_parity/README.md).
- **Engine dynamic resolution is not an engine API.** The port was removed
  2026-12-03 (git history has it): there is no `Viewport.dynamic_resolution_*` /
  `RenderingServer.viewport_*dynamic_resolution*` surface and no
  `rendering/scaling_3d/dynamic_resolution/*` project settings. Dynamic resolution is
  project-side and only needs the normal `Viewport.scaling_3d_scale`, which the MABA 3
  mode consumes. The accurate display refresh-rate detection is kept
  (`DisplayServer.screen_get_refresh_rate()`; on web it is measured from the rAF
  cadence in one-second windows by `platform/web/js/engine/engine.js`).
- **SDFGI and VoxelGI run on WebGPU with full parity**: SDF production is
  bit-identical to native, occlusion included, and VoxelGI works single- and
  multi-instance including the 45°/high-quality cone trace. The one remaining GI
  limitation is runtime `VoxelGI.bake()` on web (needs synchronous mesh readback —
  ship pre-baked `VoxelGIData`). Contract and harness: [`docs/GI_PARITY.md`](docs/GI_PARITY.md).
- **Realtime shadows on WebGPU**: multi-light positional shadow atlas + forced
  dual-paraboloid omni path fixed (2026-12-02); the earlier shadow-atlas scissor
  fix and the LightmapGI comparison-sampler fix are in the stack too.
- **Upscalers**: bilinear, nearest, FSR 1.0, FSR 2.2, MABA 3 (mode 6) on native
  and WebGPU; MetalFX only on native Metal.
- **Web platform extras**: occlusion culling compiled in (Embree/`raycast` module
  enabled in `detect.py`, no build-time warning); `threads=yes` templates fixed
  and verified (opt-in — they need COOP/COEP hosting for `crossOriginIsolated`);
  Safari Forward+ fixes (per-stage storage limits in `engine.js`, 44-texture
  cluster gate); the runtime SPIR-V→WGSL path and its precompiled ubershader table contain
  **no unreachable code** (a vendored-Tint writer patch skips the redundant zero-value
  `return`; the table regenerates whenever the Tint patches change, and the persistent
  WGSL cache is keyed by the stack build so a returning browser never reuses
  translations from an older writer); the TPS demo recovers browser-dropped
  fullscreen and pointer lock on the next click (`docs/WEB_IMMERSIVE.md`); the TPS
  demo loads its 40.5 MB `VoxelGIData` only in VoxelGI mode
  (`docs/TPS_LAZY_VOXELGI.md`); the
  driver's `[PERF]` telemetry and the engine's `[FRAME]` hitch report are
  project-settings-only (`webgpu/debug/perf_1hz` and `webgpu/debug/frame_profile`;
  there is no automatic reporting or command-line/env trigger) so a shipped game's
  console stays clean unless the project opts in; PWA-enabled HTML5 exports work (Grit's per-project
  template packs `godot.service.worker.js`, so the stock PWA path can emit
  `index.service.worker.js` + `index.manifest.json`); threaded templates get a
  per-project wasm memory ceiling (auto-sized from the exported pack, 2048–3072 MiB,
  overridable via `GRIT_WEB_MAX_MEMORY` or `grit/export/web_max_memory_mb`) and the
  pthread pool defaults to `clamp(navigator.hardwareConcurrency, 2, 8)`; white-box PCK
  encryption with the **V2 authenticated streaming
  format** for HTML5 **and** native Fast templates (fresh pack key and template
  per export, which also keeps repeated exports in one editor session working;
  per-64 KiB-chunk GMAC tags, on-demand chunk decode, parallel decode windows
  (on `threads=yes` web exports the reads that happen inside loader tasks use the
  decoder's own dedicated decode threads instead of nested worker-pool tasks — TPS demo
  Play→level 3.87 s → 2.94 s warm), pack index verified at load;
  [details](docs/WHITE_BOX_PCK_ENCRYPTION.md)); **the
  V2 format is a break from the old MD5 form — templates and packs from older
  builds must be re-exported**; **the HTML5 exporter
  refuses a project whose GDScript references CFFI** (the web templates have no
  CFFI module, so such a project could not run): the export dialog lists the
  offending scripts, and both the export dialog and `--export-release` stop before
  any template build or file is written.
- **GDScript API additions**: the MABA scaling-mode enum value and the **CFFI**
  native-FFI module (`CFFI` engine singleton + 13 related classes, 14 classes in total;
  editor/native builds only — web templates are built with `module_cffi_enabled=no`
  and contain no CFFI symbols, and the HTML5 exporter refuses a project whose
  GDScript references them).
  Full list: [`docs/GDSCRIPT_API_ADDITIONS.md`](docs/GDSCRIPT_API_ADDITIONS.md).

**Not in the stack** (removed; see git history): the
pmndrs spatial/temporal upscalers (2026-12-02), the engine dynamic-resolution
port (2026-12-03), the Forward Mobile / WebGL 2 web path (2026-11-30), the
`WebGPU` GDScript singleton and its `RenderingServer` warm-up methods
(2026-12-05, replaced by the WebGPU project settings), and the 4.7.2 stack
(dropped 2026-11-26). Web shader baking was removed as a default on
2026-12-01 (pack size) and is back as the opt-in export option described above.

## Patch layers (`patches/`)

| patch | paths | what it contains |
|---|---:|---|
| `0001-modules-grit` | 39 | Fast/Grit AOT GDScript→C++ compiler, editor plugin and toolchain provisioner (branch-archive bootstrap) |
| `0002-modules-cffi` | 53 | CFFI native-FFI module (macOS/Linux/Windows; not built into web templates) |
| `0003-web-html5-fast-export` | 19 | HTML5 Fast export platform and web hooks: Forward+ only, no web shader baking, occlusion culling (Embree), threads fix, Safari limits, measured refresh-rate probe |
| `0004-webgpu-driver` | 34 | WebGPU driver (komm64/4.7 rebased to 4.8): push-constant ring, readback/upload conversions, SDFGI/VoxelGI resource paths, comparison samplers, per-binding sampler types, submission batching, GPU frame-time measurement, shader/Tint bake pipeline |
| `0005-engine-renderer-patches` | 173 | engine/renderer/editor patches: Forward+ seams, MABA 3 temporal upscaler, SDFGI/VoxelGI parity, shadow-atlas fixes, FSR 1/2 + TAA/MSAA WebGPU paths, white-box PCK encryption with the V2 authenticated streaming decode + GMAC tags, driver traits |
| `0006-thirdparty-vendored` | 1221 | vendored Tint + SPIRV-Tools and the MABA Upscaler 3 license/NOTICE |
| `0007-tools-fixtures-docs` | 252 | `tools/` (grit_build.py, toolchain provisioning), test project, SPIR-V fixtures, docs |
| `0099-misc` | 34 | remaining touched files, the `[<stack commit>]` version identity, Fast Godot icons/splash, native export plugin cleanups |

The eight layers total the 1,825 listed paths above (1,819 of them changed); the
bundle is applied in this order and regenerated from the build tree with
`tools/make-patches.sh`.

## Build and export

Apply the stack to a fresh Godot checkout:

```sh
git clone https://github.com/godotengine/godot ../godot
git -C ../godot checkout $(sed -n 's/^godot_commit *= *"\(.*\)"/\1/p' patches/upstream.lock)
./tools/apply.sh ../godot          # applies patches/*.patch in order
```

Regenerate the stack from a patched tree (new/changed files must be listed in
`patches/layers/*.files`; binary patches use `git diff --binary`):

```sh
./tools/make-patches.sh /tmp/godot48-rc1
```

Editor (macOS — `tools/build-editor.sh` in the stack tree runs `grit_build.py editor`
and stages the app). The exact scons flags it uses:

```sh
scons platform=macos target=editor -j10 production=yes lto=none vulkan=yes \
  vulkan_sdk_path=$HOME/fast_godot_toolchain/moltenvk \
  ccflags=-fmodules-cache-path=$PWD/out/clangmods
```

Keep those flags when rebuilding by hand: a different set (adding `arch=arm64`,
`tests=`, `angle=`, dropping `lto=none`...) changes the build signature and forces
a full engine rebuild.

Web template builds — the flags `tools/grit_build.py` passes for an HTML5 Fast
export, which compiles the template per project (`threads=no` unless the preset
opts in, toolchain Python + Emscripten 6.0.12):

```sh
platform=web target=template_release webgpu=yes opengl3=no optimize=speed \
  module_cffi_enabled=no forward_mobile_renderer=no
```

There are no shared/stock export templates in this fork: every export — HTML5 and
native alike — compiles a per-project template and the Fast platforms resolve only
`<project>/exports/`. None of the web shader-bake options/flags exist any more.

HTML5 export (the editor builds the template from the export itself):

```sh
GRIT_JOBS=6 out/editor-staging/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  --path /path/to/project \
  --export-release "HTML5 Fast" /path/to/site/index.html
```

Build/export discipline:

- Build trees live **outside Dropbox** (`/tmp`); stage only the final app in
  `out/editor-staging/`. `out/` is gitignored.
- Serialise heavy work on the shared build lock (macOS has no `flock(1)`; shim
  at `/tmp/fg-verify/bin/flock`):
  `( /tmp/fg-verify/bin/flock -w 7200 9; <build-or-export> ) 9>/tmp/fast-godot-build.lock`.
- Grit web builds compile from `~/fast_godot_toolchain/engine/source`, so rsync
  the pristine stack there inside the lock before an export, and **delete the
  Grit profile tree** when the engine changed (`out/grit-profiles/<hash>-web-wasm32-*`
  is keyed by profile/engine id, not source). Remember the Grit threads-vs-nothreads
  staging gotcha when switching a profile between variants.
- Never run two exports concurrently.

## Versioning

Builds carry **our own revision as a bare hash, `[<stack commit>]`**: the stack
patches upstream engine code, so the upstream commit hash only names the base the
stack is applied to. The identity is the short hash of the **Fast Godot commit
that last changed `patches/`** — the "stack commit" — e.g. `[2d025146601]`. A
trailing `+` means the patch bundle in the working tree was uncommitted at build
time (`[2d025146601+]`); rebuild after committing to drop it. A build tests, then
the committed bundle is rebuilt and staged, so the shipped editor always names a
commit.

`tools/grit_build.py` computes the hash (`fg_version_hash()`, from the engine
tree's patch repo), the engine bakes it into `GODOT_VERSION_FG_HASH`
(`core/version_hash.gen.cpp`, read through `core/fast_godot_version.h`), and the
tag is shown in:

- the editor version button (Project Manager and About):
  `v4.8.rc.custom_build [<stack commit>]`, with the upstream base hash and commit
  date in the tooltip ("Fast Godot [<hash>], based on upstream Godot ...");
- the editor output log header and the copied system info
  (`Godot v4.8.rc [<hash>] (<base hash>)`);
- `--version`: `4.8.rc.custom_build [<stack commit>]`;
- the startup banner: `Godot Engine v4.8.rc.custom_build [<stack commit>] (base
  <hash>, <commit date> UTC) - https://godotengine.org` — the upstream base is
  labelled as such, so its date is never mistaken for the build date;
- an exported HTML5 Fast template reports the same tag: the editor writes its
  stack hash next to the project's generated sources, the Grit build exports it as
  `FG_VERSION_HASH`, and the template's wasm carries `GODOT_VERSION_FG_HASH`
  (verified 2026-12-04: the TPS demo's rebuilt `exports/web_fast.zip` embeds
  `2d025146601` and the published site's banner reports `[2d025146601]`).

Builds made **without** the patch repo (e.g. a toolchain bootstrap from the branch
archive) have no hash to name and show the plain upstream version string. The
upstream base stays pinned in `patches/upstream.lock`.

## Verification

```sh
# artifact identity (compare with out/editor-staging/Fast_Godot_4.8_BUILD.txt)
shasum -a 256 out/editor-staging/Fast_Godot_4.8.app/Contents/MacOS/Godot \
  out/editor-staging/Fast_Godot_4.8-macos.zip ~/site/index.wasm ~/site/index.pck

# editor build identity and the API that must/must not be there
~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot --version   # 4.8.rc.custom_build [2d025146601]
strings -a ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot | grep -c dynamic_resolution  # 0
strings -a ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot | grep -c SCALING_3D_MODE_MABA # >0
strings -a ~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot | grep -c "7c97c2977"          # >0 (base hash baked in)

# bundle round-trip (needs /tmp/fg-verify harness; harness lives outside the repo)
/tmp/fg-verify/roundtrip.sh --from-scratch      # expects "all patches byte-identical"

# CFFI pre-flight: an HTML5 export of a project whose GDScript references CFFI
# must fail before anything is written (exit code 1, lists the offending scripts)
~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot --headless \
  --path /path/to/cffi-project --export-release "HTML5 Fast" /tmp/cffi-out/index.html
# expect: "CFFI is not available in HTML5 exports" + "CFFI is used in: res://...gd:<line>",
# exit code 1, and no index.html/.pck in /tmp/cffi-out.

# browser check: serve with COOP/COEP on a fresh port, drive headless Chrome
python3 /tmp/fg-verify/serve_coop.py ~/site 8325 &
NODE=${NODE:-/Users/orangetek/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node}
$NODE /tmp/fg-verify/cdp.mjs \
  --url 'http://127.0.0.1:8325/index.html' \
  --tag web-check --timeout 300 --quiet-console
# expect: Godot Engine v4.8.rc.custom_build [2d025146601] (base 7c97c2977, ...), "WebGPU 1.0 - Forward+",
# 60 fps, 0 GPUValidationError / "SPIR-V to WGSL failed" / script errors.
```

```sh
# tests-enabled build (a different build signature: full rebuild, so use a scratch
# worktree, not the release build tree) and the encryption/preset suites
git worktree add --detach /tmp/godot48-tests 7c97c29779 && ./tools/apply.sh /tmp/godot48-tests
STAGE_EDITOR=0 bash /tmp/godot48-tests/tools/build-editor.sh -Engine /tmp/godot48-tests tests=yes
/tmp/godot48-tests/bin/godot.macos.editor.arm64 --headless --test \
  --test-case="*FileAccessEncrypted*,*GHASH*,*EditorExportPreset*"
# expect: 13 test cases / 492 assertions passed, 0 failed (FileAccessEncrypted
# 8/154, GHASH 4/330, EditorExportPreset 1/8; the negative-path ERROR lines — failed
# authentication, refused block, wrong signature, truncated file — are expected).
# The earlier V1 suite was 15 cases / 479 assertions; the V2 suite is smaller because
# the MD5-format cases were replaced by the chunk/tag cases.
```

The V2 export checks were run 2026-12-03 for both an HTML5 Fast (`threads=no`) and a
macOS Fast preset with encryption on: 0 plaintext `res://` strings and 0 pack-key
occurrences in the shipped files, 9 `GDE2GMAC` bodies in the 268,581,404 B pck, and
clean boots of both exports with an O(1) encrypted-file open and a 256 MiB encrypted
asset read back correctly (native ≈685 MiB/s on the worker pool; web ≈111 MiB/s
synchronously, 0 console errors). The recipe and recorded numbers are in
[`docs/WHITE_BOX_PCK_ENCRYPTION.md` §9](docs/WHITE_BOX_PCK_ENCRYPTION.md#9-tests-and-verification).

Native captures for the parity harnesses: `demos/gi_parity/run_native.sh`,
`demos/maba_parity/run_native.sh`, `demos/shadow_parity` (see their READMEs).

## Rules that keep the stack sane

- Do not modify upstream `ResourceLoader::_run_load_task()`.
- Keep patch order; never renumber. A new/changed source file only enters the
  bundle if it is listed in the matching `patches/layers/*.files`, and the layer
  union must cover every changed file (0 uncovered). After any regeneration,
  re-run the round-trip check.
- Keep the `4.8-rc1` branch pointing at the stack you ship: fresh editor installs
  fetch the branch archive as their toolchain bootstrap. Never force-push it
  silently; the repo is tag-free by design.
- After a rebuild/re-export, refresh `out/editor-staging/Fast_Godot_4.8_BUILD.txt`
  (build record) and update the [Current state](#current-state-verified-2026-12-04)
  table here if the state changed. Do not copy sizes/hashes into other docs —
  point at the build record.
- Web shader baking is opt-in and reads the preset at editor startup: after toggling
  `shader_baker/enabled`, use the export dialog's **Save & Restart** banner (CLI exports
  are fresh processes and need nothing). A bake also needs a clean
  `<project>/.godot/exported` + `.godot/shader_cache`; `--headless` and a native Shader
  Baker in the same emulated editor are refused. See
  [`docs/WEB_SHADER_BAKING.md`](docs/WEB_SHADER_BAKING.md).
- The published site is exported straight to `~/site`; browsers cache
  `index.wasm`/`index.pck`, so hard-reload or use a fresh profile before judging
  a new export. Graphics settings persist in the browser's `user://` config.
- WebGPU diagnostics/warm-up are project settings under **WebGPU** (see
  [`docs/WEBGPU_PROJECT_SETTINGS.md`](docs/WEBGPU_PROJECT_SETTINGS.md)): all off by
  default; `webgpu/debug/console`, `webgpu/debug/frame_profile`, `webgpu/debug/frame_counters`,
  `webgpu/debug/hitch_log_ms`, `webgpu/debug/perf_1hz`, `webgpu/debug/stats_interval_ms`,
  plus `webgpu/async_pipeline_compilation` and `webgpu/warmup/*`. Only
  `rendering/gi/parity_debug` remains outside that section; `rendering/webgpu/disable_batching`
  was removed with the batching traits in 2026-11-30.
- The patch bundle is the source of truth. `out/`, the staged app and the site
  are build output; the reference docs' dated verification numbers are history,
  not current state.

## Directory map

| path | what |
|---|---|
| `patches/` | the self-contained portable stack: `*.patch` + `layers/*.files` + `upstream.lock` |
| `tools/apply.sh`, `tools/make-patches.sh` | apply / regenerate the bundle |
| `demos/` | deterministic A/B scenes: `gi_parity/`, `maba_parity/`, `shadow_parity/` |
| `docs/` | engine reference docs (`MABA_UPSCALER`, `GI_PARITY`, `WEBGPU_GI_PIPELINE_AUDIT`, `GDSCRIPT_API_ADDITIONS`, `WHITE_BOX_PCK_ENCRYPTION`, `WEBGPU_PROJECT_SETTINGS`, `WEB_SHADER_BAKING`, `TPS_LAZY_VOXELGI`) |
| `out/editor-staging/` | staged editor, its zip and `Fast_Godot_4.8_BUILD.txt` (gitignored build output) |

## Reference docs

- [`docs/MABA_UPSCALER.md`](docs/MABA_UPSCALER.md) — MABA 3 temporal upscaler contract, constants, limits, verification.
- [`docs/GI_PARITY.md`](docs/GI_PARITY.md) — SDFGI/VoxelGI parity contract, `[GIPAR]` internal-buffer A/B harness, validation rules; [`docs/WEBGPU_GI_PIPELINE_AUDIT.md`](docs/WEBGPU_GI_PIPELINE_AUDIT.md) — the pipeline audit that drove it.
- [`docs/GDSCRIPT_API_ADDITIONS.md`](docs/GDSCRIPT_API_ADDITIONS.md) — every GDScript-visible API the stack adds.
- [`docs/WEBGPU_PROJECT_SETTINGS.md`](docs/WEBGPU_PROJECT_SETTINGS.md) — the "WebGPU" project-settings section: all diagnostic/console output, the frame profiler, async-compilation control and the settings-only warm-up (and where each removed `WebGPU` singleton method went).
- [`docs/WEB_SHADER_BAKING.md`](docs/WEB_SHADER_BAKING.md) — the opt-in WebGPU shader bake: why, automatic renderer feature-set detection and the Save & Restart flow, measured cold/warm numbers, size trade-off.
- [`docs/TPS_LAZY_VOXELGI.md`](docs/TPS_LAZY_VOXELGI.md) — demo-side lazy `giprobe_data.res` patch (loads the 40.5 MB VoxelGI bake only in VoxelGI mode).
- [`docs/WHITE_BOX_PCK_ENCRYPTION.md`](docs/WHITE_BOX_PCK_ENCRYPTION.md) — white-box PCK encryption for Fast exports: per-export pack key, table-network generator, V2 authenticated streaming decode (per-chunk GMAC, parallel windows, native + web), build/export wiring, key lifecycle, tests.

Superseded docs (the pre-consolidation handoff, dated build/port logs, perf research for removed features) were removed from the tree; use `git log -- docs/` to recover them.
