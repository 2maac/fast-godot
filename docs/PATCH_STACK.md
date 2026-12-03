> **HISTORICAL SNAPSHOT — superseded by [`../README.md`](../README.md) (2026-12-03).**
> This was the current-state document until 2026-12-03. It is kept for provenance
> only: dated "current" rows and verification numbers here may be stale, and
> current state now lives in the root `README.md`.

# Patch stack

> Current stack: Godot 4.8-rc1 (`7c97c29779`) + the 8 layers below, with the
> 2026-12-02 SDFGI/VoxelGI parity, positional-shadow, pmndrs-removal and MABA-3
> work, the 2026-12-03 WebGPU GPU-time / accurate refresh-rate work, and the
> 2026-12-03 removal of the engine MABA dynamic-resolution port (dynamic
> resolution is now demo-side GDScript; the refresh-rate detection is kept).
> Dated history referenced in the notes below (per-fix investigations, pmndrs
> upscaler milestones, Forward Mobile removal, artifact stamps) lives in
> `archive/HISTORY.md`; the current-state handoff is `WEBGPU_HANDOFF.md`.

This repository stores our Godot changes **as patches**. There is exactly one
active stack:

| stack | base |
|---|---|
| **`4.8-rc1`** branch (created/pushed with the 2026-11-28 rebase; the rebase stack commit is **`76d82e9993`**; the **last engine/stack commit is `b1987bbeaf9`** (2026-12-03 13:02, accurate web refresh-rate measurement), with the 2026-12-03 dynamic-resolution / GPU-time / refresh-rate commits and the 2026-12-02 SDFGI/VoxelGI parity, positional-shadow, pmndrs-removal, MABA-3 and dynamic-resolution commits above the 2026-12-01 realtime-shadow commit `f0b6b64eb38`, which is above the 2026-11-30 Forward+ steady-state perf commit `4782fd20133`, the 2026-11-29 WebGPU hitch-diagnostics commit `edcc56dd97b`, the Forward Mobile override-bake commit `5c404c92e5e`, the bake-renderer guard, the requirement-gate and Safari-support commits and the 2026-11-28 18:31 fix commit `ac4e214f066`; docs commits (including the 2026-12-03 stale-doc fix) sit above the stack, which is committed on the branch and carried byte-identically by the regenerated bundle — `0003` 59,412 B, `0004` 954,328 B, `0005` 6,081,264 B, `0006` 15,147,616 B, `0007` 3,543,676 B, 1,812 changed files covered by the 1,818-path layer union, with 6 layer paths unmodified; the 2026-12-03 engine dynamic-resolution removal changed no layer paths). The repo is **tag-free** since 2026-11-28 — every tag was deleted — and the only branch is `4.8-rc1` (the history-only `4.7.2` was deleted 2026-12-03). The old `4.8-beta5` branch/tag are gone (last tag `a7a5aefbe2`, the threads fix; branch tip `5da498f468f`; their commits are ancestors of `4.8-rc1`); the repo default branch was switched to `4.8-rc1` on 2026-11-28 | godot `master` at **`7c97c29779`** (`4.8-rc` state: `version.py` status `rc`; 86 commits after `67421f36e5`; upstream has **no** `4.8-rc1` git tag — that is our name), pinned in `../patches/upstream.lock` |

The 4.7.2 stack was dropped on 2026-11-26 (branch deleted locally and from
GitHub). Its full-source `4.7.2` branch was deleted from `origin` on
2026-12-03, which leaves `4.8-rc1` as the only branch; commit `d8cb1fd77c` is
no longer reachable from any remote ref.

## 2026-12-03: engine MABA dynamic-resolution port removed (demo-side GDScript controller)

The engine-side dynamic resolution — a port of the upstream MABA Upscaler 3 controller — was
removed from the stack. Removed: `Viewport.dynamic_resolution_{enabled,target_fps,min_scale,max_scale}`
and `get_dynamic_resolution_scale()`, the `RenderingServer.viewport_{set,get}_dynamic_resolution_*`
API, the five `rendering/scaling_3d/dynamic_resolution/*` project settings, the
`RendererViewport` `_dr_*` ladder/EMA controller and its GPU-time input, the matching
`doc/classes/{Viewport,RenderingServer,ProjectSettings}.xml` entries, and `MABAEffect`'s
dependency on the DR debug setting (its history diagnostics now run on `--verbose`). Kept: the
MABA 3 temporal upscaler (mode 6, native + WebGPU) and the display refresh-rate detection
(`DisplayServer.screen_get_refresh_rate()`, including the web display server's measured rAF
probe). Dynamic resolution is now demo-side: the TPS project's `main/main.gd::_process()` runs
the adaptive rung controller in GDScript and writes only the normal `Viewport.scaling_3d_scale`
(the scale the MABA rescaler consumes), with `video/adaptive_resolution*` settings — patch
[`docs/tps_adaptive_resolution.patch`](tps_adaptive_resolution.patch). Bundle: `0005`
6,133,012 -> **6,081,264 B** (−51,748 B); `0003` 59,400 -> 59,412 B, other six patches byte-identical, 172 layer paths,
the 1,818-path layer union is unchanged; round-trip re-verified 2026-12-03 14:22. The staged editor, both web templates and the published site were rebuilt from this stack
(14:21-14:30; hashes in `WEBGPU_HANDOFF.md`).

## Apply / regenerate

```sh
tools/apply.sh <godot-source-dir>          # apply every patches/*.patch, in order
tools/make-patches.sh <godot-checkout>     # regenerate patches/*.patch
```

`patches/` is a **self-contained portable bundle**: the ordered `.patch` files,
the `layers/*.files` path lists that drive regeneration and `upstream.lock` (the
Godot pin) all live in it. Copy `patches/` plus `tools/apply.sh` to another
machine and you can reproduce the stack without the rest of this repo. There is
no `install.sh` in this repo: the Fast_Godot_Toolchain bundle is created by the provisioner that
lives in the patch stack (`tools/toolchain/download_toolchain.sh` +
`tools/toolchain/make_bundle_zip.py`), run from a patched source tree.

## 2026-11-30: Forward Mobile removed — Web export is WebGPU/Forward+ only

The web backend runs **Forward+ on WebGPU only**. Forward Mobile is no longer
part of the HTML5 code, and there is no WebGL 2 web export: Project Settings >
Rendering > Renderer > Rendering Method > Web has the single labelled option
**`webgpu(forward_plus)`** (stored value `forward_plus`, also the default). The
editor and native exports keep their renderers unchanged. The change is spread
over four layers:

- `0001` (`modules/grit`): Grit's HTML5 Fast export pre-check accepts only
  `forward_plus`.
- `0003` (`web`): `platform/web/detect.py` defaults `forward_mobile_renderer` to
  `False` and rejects a `webgpu=yes` build that enables it; the base web export
  platform accepts only `forward_plus` in both the UI validation and the
  scripted export path, always requests the `webgpu` driver, and its
  shader-bake guard/message are Forward+ only; the Fast platform and the
  `platform/web/js/engine/engine.js` comment were updated accordingly.
- `0004` (`webgpu` driver): the Forward Mobile shader-precompile registry entries
  (`scene_forward_mobile.glsl`, `tonemap_mobile.glsl`), the
  draw-batching/first-instance driver traits and the
  `rendering/webgpu/disable_batching` setting were removed; mobile-only comments
  were reworded; `drivers/webgpu/README.md` documents Forward+ as the only
  renderer.
- `0005` (engine): `main.cpp` hints `rendering_method.web` as the single labelled
  option `webgpu(forward_plus):forward_plus` with default `forward_plus` and
  rejects a rendering method the build did not compile; the renderer-selection
  fallback instantiates Forward+ when no other RD renderer is built (and only
  warns about the Mobile fallback in native builds that have it); the mobile
  renderer includes in `renderer_compositor_rd.cpp`/`material_storage.cpp` are
  `MOBILE_RD_ENABLED` guarded so the mobile scene-shader data is not linked into
  the web wasm; the web-driven Forward Mobile optimizations
  (`render_forward_mobile.*`, `scene_forward_mobile*.glsl`, the mobile tonemap
  subpass workaround) were reverted to upstream so native Forward Mobile
  behavior is unchanged.
- `0007` (tools/fixtures): `tools/grit_build.py` builds every web template with
  `webgpu=yes opengl3=no` and `forward_mobile_renderer=no`;
  `tools/export_webgpu_grit.sh`, `test_project/` and the webgpu benchmark
  fixtures target Forward+.

**Legacy values and the labelled-enum fix (2026-11-30).** A briefly shipped
build offered a second web option (`webgl(gl_compatibility)`), and Godot's
string-enum inspector did not parse the `Label:value` hint syntax, so selecting
a labelled option stored the whole entry text (`webgl(gl_compatibility):gl_compatibility`).
Two things keep such projects working without re-picking:
`editor/inspector/editor_properties.cpp` now parses `Label:value` for string
enums (shows the label, stores the value), and
`ProjectSettings::normalize_web_rendering_method()` maps legacy web values
(`gl_compatibility`, `mobile`, and the labelled enum text) to the only
supported method, `forward_plus`, at project load and in every web-export/grit
read path; the project file is rewritten with the canonical value on the next
save.

**Fast export button fix (2026-11-30).** Every Fast platform (`macOS Fast`,
`Linux Fast`, `Windows Fast`, `HTML5 Fast`) builds its template from the export
itself, so "template not built yet" must count as configured. The platforms did
that by dropping each `No export template found` line from the platform's
configuration error, but that error is two lines — the sentence and the template
path — and only the sentence was dropped. The path survived as the error: on a
fresh project the Export dialog showed the path in red (for `macOS Fast`:
`<project>/exports/macos_fast.zip`) and left **Export Project** disabled, even
though nothing else was wrong. The strip now drops the path line with the
sentence on all four platforms, so `can_export` is true on a fresh preset and the
dialog only shows the genuine warnings (notarization disabled / ad-hoc signing).
Verified with a build of this stack on the TPS demo's project settings and
`macOS Fast` preset: before the fix `can_export` was false with the template path
as the whole error, after it `can_export` is true; the editor builds and boots,
and the bundle re-applied to pristine `7c97c29779` (`/tmp/applytest-fp`)
re-diffs byte-identically to all 8 patches.

**Export progress dialog ownership fix (2026-11-30).** Upstream 4.8's
`ProgressDialog` reports progress to the OS taskbar/Dock. On macOS that Dock
progress is app global — the display server accepts only `MAIN_WINDOW_ID` and
prints `Condition "p_window != DisplayServerEnums::MAIN_WINDOW_ID" is true` for
any other window. The Fast export starts a long, modal `EditorProgress` template
build from the export window, so `ProgressDialog` was reparented into that
exclusive dialog (a subwindow) and every build-progress step printed that ERROR
until the export finished. The 4.7.2 branch never showed it: the fork's export
and build code is identical there, but the taskbar hook arrived later with
upstream commit `e6814ac0c58` ("Use OS taskbar progress when `ProgressDialog` is
shown"), which 4.7.2 predates. `ProjectExportDialog` now withdraws itself
(`ScopedExportDialogSuspend`) around every blocking operation it starts — Export
Project, Export All, the template builds when a platform is added, and the
toolchain download — so those progress dialogs belong to the main window. A probe
build on this stack showed 7 such errors with the window visible and 0 with it
suspended; `0005` is **5,937,951 B**, regenerated and round-trip verified.

**Debug symbol exporting removed (2026-11-30).** The native exporters
(`platform/macos/export/export_plugin.*` and `editor/export/editor_export_platform_pc.*`,
which Linux/Windows Fast inherit) gained a `debug/export_debug_symbols` option
upstream and could copy a template's `.dSYM`/`.debugsymbols` next to the exported
binary. A Fast template is compiled by the export itself and never ships such a
bundle, so the option could only produce the "no debug export template .dSYM nor
.debugsymbols.zip found" warning (or a silent no-op); the HTML5 Fast export never
had the option. It is removed completely from these exports now: the preset
option, its validation warnings, the export-time symbol copy, the macOS
`_unzip_debugsymbols`/`_copy_debugsymbols(_recursively)`/`check_export_template_debugsymbols`
helpers, the PC `_unzip_debugsymbols`/`_copy_debugsymbols`/`check_export_template_debugsymbols`
helpers, the Windows/Linux `fixup_debug_symbol_link` `.gnu_debuglink` patchers,
the base `get_official_debugsymbols_file_name()` helper and the three platform
doc-class members are gone. Leftover `debug/export_debug_symbols` keys in an old
`export_presets.cfg` are ignored and dropped the next time presets are saved.
Probe on the rebuilt editor: neither Fast preset has the option any more and
`can_export` is true for both (macOS shows only the notarization/ad-hoc
warnings); `0005` **5,945,360 B**, `0099` **68,394 B** (the removed files joined
its layer list, now 30 paths), regenerated and round-trip verified.

**Custom template fields removed (2026-11-30).** The native and HTML5 export
windows still offered `custom_template/debug` / `custom_template/release`, paths
to a user-supplied template archive. A Fast preset never needs one: its template
is built by the export into `<project>/exports/` and resolved through the
platform's `find_export_template()` override. The fields are gone from the export
window and the exporters no longer read them: the macOS and web option entries
and their advanced-options visibility rules, the custom-template overrides in the
macOS/PC/web validation and `.app`/template resolution, the Windows/Linux custom
template architecture checks and sidecar copies, and the Grit plugin's preset
`custom_template` juggling (including the old save/restore machinery in
`_export_begin`/`_export_end`; a failed fallback build now removes the stale
project template so the exporter refuses to pack against it). The
`custom_template/*` members are also gone from the macOS/web/Windows/Linux
`doc_classes` XMLs. Stale keys in an old `export_presets.cfg` are ignored (probe:
presets have no such property, `can_export` true, and a non-empty stale value
does not divert the template). `0001` **506,374 B**, `0003` **52,689 B** (the web
doc-class XML joined its layer list, 18 paths), `0005` **5,945,438 B**, `0099`
**78,585 B**; regenerated and round-trip verified.

New patch sizes after the regeneration: `0001` **506,374**, `0003`
**55,365**, `0004` **918,180**, `0005` **5,945,438**, `0007`
**3,543,703**, `0099` **78,585**. The round-trip verification
was repeated: the regenerated bundle applies to a pristine `7c97c29779`
checkout (`/tmp/applytest-fp`) and re-diffing every layer reproduces all 8
patches byte-identically. The editor builds and boots
(`4.8.rc.custom_build.7c97c2977`, installed to
`~/Applications/Fast_Godot_4.8.app`); Project Settings reports the single
`webgpu(forward_plus):forward_plus` hint; the Forward+ web template builds
cleanly (`threads=no` and `threads=yes`); the wasm contains no
`Forward Mobile` / `SceneForwardMobileShaderRD` / `disable_batching` strings;
and an HTML5 Fast export emits `renderingDriver: "webgpu"` (Forward+ present, no
GLES3, 0 Forward-Mobile strings). A project carrying a legacy
`webgl(gl_compatibility):gl_compatibility` value exports the WebGPU build after
normalization.

**Forward+ steady-state perf (2026-11-30).** The web/WebGPU Forward+ renderer
spent most of its frame time on CPU-side submission (~21k WebGPU API calls and
22 `queue.submit` calls per frame for the TPS demo). Four changes landed in
`0004`/`0005`: (1) the mid-frame encoder-isolation submits are collected and
submitted once per frame (22 → 2 submits); (2) the hot render-pass calls
(`setVertexBuffer`/`setBindGroup`/`drawIndexed`/…) are recorded as a compact
32-bit stream and replayed by one `EM_JS` function per render pass instead of
one wasm→JS call per command (~21k → ~22 replay calls/frame); (3) Forward+
instance-buffer flushes upload only the used element range (2.17 MB → ~0.85 MB
per frame); (4) engine `buffer_update()` staging uploads are coalesced per
destination buffer until submit (~63 → ~6 `queue.writeBuffer` calls/frame).
Measured on the TPS demo (paired A/B, 960x540): 139.7 → 158.9 fps and ~1.0 ms
less main-thread CPU per frame; results and the remaining levers (draw-count
reduction, shadow-atlas draws, push-constant ring cost) are in
`archive/WEBGPU_FORWARD_PLUS_PERF.md`. Patch sizes after the regeneration:
`0001` **506,374**, `0003` **55,365**, `0004` **936,278**, `0005`
**5,948,448**, `0007` **3,558,999**, `0099` **78,585**. **2026-12-01**:
`0004` regenerated for the WebGPU shadow-atlas scissor fix (clamp
`setScissorRect` to the attachment, not the RD render-area size) → **936,748**
B; the other seven patches are byte-identical. The round-trip
verification was repeated on a fresh worktree of the pinned commit
(`/tmp/verify-perf-stack`): the bundle applies cleanly and re-diffing each layer
with its `patches/layers/*.files` list reproduces all 8 patches
byte-identically (1,802 tracked changed paths, unchanged). The Forward+ web
template and a live HTML5 Fast export were rebuilt and verified after the
change (boots, 0 GPU validation errors, `Submits/f=2 Replay/f=22 WBuf/f=6`).

**Milestone-2b integration — final round trip (2026-12-01).** The recovered, reviewed
mode-7 delta was folded into the rc1 worktree and the bundle regenerated: `0004`
**942,722 B**, `0005` **6,462,634 B** (169 layer paths), `0007` **3,558,999 B**; 1,812
changed paths, all covered by the **1,817**-path layer union (later cycles added the
native SPIR-V path + generator and the no-bake web export; see the entries above).
The regenerated bundle applies to a pristine `7c97c29779` checkout and re-diffing every
layer with its `patches/layers/*.files` list reproduces all 8 patches byte-identically (0
uncovered paths). The editor, both web templates, the published Forward+ site and the
`/tmp/site-review7` mode-7 review build were rebuilt from this stack (browser check: 0 GPU
validation / 0 shader errors); **re-verified again 2026-12-01 ~18:50 for the SDFGI
depth-prepass fix** (`0005` 6,462,634 B, the other seven patches byte-identical): the bundle
re-applies to the pristine checkout, every layer re-diffs byte-identically for all 8 patches,
1,812 tracked changed paths / 1,817 layer paths / 0 uncovered, and the browser re-check of
SDFGI reports the forced-prepas draw count (~5 500 draws/f) with 0 validation errors; Grit
per-project web exports of this stack additionally need
`glslangValidator` on PATH (the merged `drivers/webgpu/wgsl_precompile.py` step). See
`WEBGPU_HANDOFF.md`.

Regenerating binary layers: the committed patches contain 23 `GIT binary patch`
hunks (8 in `0005`, 15 in `0007`); `make-patches.sh` passes `--binary` to both
`git diff` calls (fixed 2026-11-26), so regeneration keeps them. The script also
accepts linked worktrees (live ones: `/tmp/godot48-rc1`, whose `.git` is a file;
the old `/tmp/godot48` beta tree is history) and runs on macOS's bash 3.2.

**New files must be listed in a layer.** `make-patches.sh` marks every untracked
file from the layer lists intent-to-add before diffing (`git add -N -f`), so a
new file is emitted as a full addition instead of being silently skipped; `-f`
also covers names matched by `.gitignore` (`*.gen.*` etc.). The intent-to-add
entries live only in the source tree's index, not in the working tree. The
pmndrs milestone-1 regeneration used this for the three new
`servers/rendering/renderer_rd/effects/pmndrs_upscaler*` files (the `0005`
layer list grew by 4 paths, including `renderer_scene_render_rd.h`). Existing
files must be added to a layer list explicitly too: the first-class pmndrs
scaling-mode change added six existing paths to `0005`
(`scene/main/viewport.{h,cpp}`,
`servers/rendering/rendering_server_enums.h`,
`servers/rendering/storage/render_scene_buffers.cpp`,
`doc/classes/{Viewport,RenderingServer}.xml`), growing the layer to 156 paths.
The 2026-11-28 rc1 rebase added two new host-shim files to `0004` via this path
(`drivers/webgpu/tint_cli/core/os/os.h`,
`drivers/webgpu/tint_cli/core/string/ustring.h`; `0004` layer 32 → 34 paths).

**Layer completeness (important).** The per-layer round-trip check only re-diffs
the paths *listed* in `layers/*.files`, so it **cannot detect an omitted file**.
Three SDFGI files had been modified in the worktree but were missing from every
layer list (`servers/rendering/renderer_rd/environment/gi.h`,
`…/shaders/environment/gi.glsl`,
`…/shaders/environment/sdfgi_integrate.glsl`), so the previously tagged stack
could not reproduce the SDFGI build even though its round-trip looked clean.
The regeneration added them to `0005` and they are **kept after the temporal
revert** (layer list 156 → 159 paths, `0005` 5,936,829 → 5,940,065 B). The
threads fix then added `servers/rendering/renderer_rd/renderer_compositor_rd.h`
to `0005` (→ **160** paths, `0005` **5,941,474 B**). After the 2026-11-28 rc1
rebase the totals are **1,790 layer paths** (`0004` **34**, `0005` 160) and
**1,790/1,790** layer-tracked worktree-changed paths covered (5 untracked,
editor-regenerated `test_project/.godot` cache files are not layer-listed and
never enter the patches). Regeneration must cross-check
`git -C /tmp/godot48-rc1 status` paths against the union of all layer lists in
addition to the round-trip.

**M2 temporal attempt — reverted.** The pmndrs temporal milestone 2
(`cb0aa639c7`) briefly added mode 7, the `PmndrsTemporal` effect, its WGSL and
M2 raw-WGSL driver extensions to this stack. It was **fully reverted on
2026-11-28** after the owner's browser test showed severe ghosting: the
temporal patches/files are gone, no `PMNDRS_TEMPORAL`/`PmndrsTemporal`/
`pmndrs_temporal` symbol remains in the patches, `0004` is back to 891,250 B and
`SCALING_3D_MODE_MAX` is 7 again. The two research docs were kept as archived
contracts (`PMNDRS_TEMPORAL_PORT.md`, `GODOT_TEMPORAL_UPSCALER_INTEGRATION.md` —
IMPLEMENTED THEN REVERTED, NOT SHIPPED; they are now the recovery contract for 2b).

**M2 temporal — follow-up 2026-12-01: re-implemented as milestone 2b.** The revert commit
`d5638f1b614` sits directly above the milestone-2 commit `cb0aa639c71` and both bundles diff
against the same beta base `67421f36e5`, so the M2 delta was recovered mechanically instead of
rewritten: split both bundles into per-file sections, reconstruct their states from pristine
`67421f36e5` blobs, diff spatial → M2 (~700 lines) and re-apply that delta to the rc1
worktree (every hunk applied, largest offset 78 lines in `render_forward_clustered.cpp`). On top
of the recovered code: a reactive mask (alpha-derived, `clamp(scene_color.a, 0, 1)` after debug
view 8 exposed a saturation bug), a re-vendored `shading_change.wgsl` detector with its prime
flag, a camera-cut reset, and the F1 (jitter variant B / x-jitter sign), F2 (shading-change
prime re-armed while the detector is off) and F3 (first-frame spurious camera-cut) review fixes.
Known limitation **F4** (textured-sky ghosting under continuous camera rotation) remains; the mode
is opt-in (mode 7) and no shipped preset selects it. `0004`/`0005` sizes and the final
round-trip entry are recorded elsewhere in this file.

**Web occlusion culling enabled (2026-11-28).** `0003` now overrides upstream
`platform/web/detect.py` (`module_raycast_enabled: False` → `True`, with an
explanatory comment): upstream disables the `raycast`/Embree module for web
because "Embree is heavy and requires too much memory" (GH-70621, upstream
commit `8c40edf8c0`), so web templates shipped the stub and printed
"Occlusion culling is disabled at build-time". With the override the CPU
Embree culler is compiled in (vendored in-tree under `thirdparty/embree`, 337
tracked files), TPS's `use_occlusion_culling=true` + baked occluders are
honoured, and the warning disappears. Cost: web template wasm 50,471,223 →
51,648,024 B (+1.18 MB, +2.3%) plus Embree's memory; remove the override to
restore upstream's memory-optimized default. Verified 2026-11-28 02:17: 0
"disabled at build-time" lines in a 40 s TPS run, 0 GPU validation errors, 0
shader errors, 59-60 fps, real `RaycastOcclusionCull`/Embree strings in the
wasm. Measured TPS cull yield is zero (the test camera never fully occludes an
instance AABB; instrumentation removed) — see `WEBGPU_HANDOFF.md`
web-platform section. `threads=yes` is now **fixed and verified** (see below;
opt-in because it needs COOP/COEP hosting); the default preset stays
`variant/thread_support=false`.

Verified 2026-11-27 ~21:55 for the first-class pmndrs spatial scaling mode: the
regenerated stack (milestone 1 `d8b3d583ae` + spatial mode `91a0a3e8e4`) applied
cleanly to a fresh checkout of the pinned commit and re-diffed byte-identically
for all 8 layers (`0005` = 5,936,829 B; `/tmp/applytest`, 1,784 staged paths).
Patch deltas from that era: milestone 1 was `0004` `+247/−21`, `0005`
`+1288/−32`; the spatial mode added `0005` `+174/−41` and six paths.

**Verified 2026-11-28 ~00:52 for the temporal revert:** applying the full
regenerated **spatial-only** stack to a pristine `67421f36e5` checkout
(`/tmp/applytest`, all 1,787 layer paths staged) and re-diffing every layer with
its `layers/*.files` list reproduces **all 8 `patches/*.patch` files
byte-identically** (independently re-checked). Sizes: `0001` 508,662 B, `0002`
203,592, `0003` 45,856, `0004` **891,250** (back to the pre-M2 size), `0005`
**5,940,065** (spatial-only + the three SDFGI completeness files), `0006`
15,131,334, `0007` 3,541,178, `0099` 29,700; layer list 159 paths. The revert
was committed and pushed as the revert stack commit with a docs refresh above
it, and tag `4.8-beta5` was force-moved from `cb0aa639c7` to it so fresh
toolchain installs of that era bootstrapped the spatial-only driver/template
(the beta5 tag was later removed 2026-11-28; all tags are gone and `4.8-rc1` is the current branch).
(History: that
revert stack's `0003` was 45,856 B; the web occlusion-culling change below grew
it to 46,870 B.)

**Verified 2026-11-28 ~02:16 for the web occlusion-culling update:** only
`patches/0003` changed (`+22/−5` in `platform/web/detect.py`, 46,870 B).
Applying the full stack to a pristine `67421f36e5` checkout (`/tmp/applytest`,
all 1,787 layer paths staged) and re-diffing every layer with its
`layers/*.files` list reproduces **all 8 `patches/*.patch` files
byte-identically** (independently re-checked). The editor is unchanged
(`detect.py` is web-build config only). That change became stack commit
`96a71a19bf`.

**Verified 2026-11-28 ~09:58 for the fixed HTML5 threads support:** only
`patches/0003` and `patches/0005` changed. `0003` is **46,060 B** (`detect.py`:
restores upstream's `-pthread` + `PTHREAD_POOL_SIZE=Module['emscriptenPoolSize']||8`
+ `MAXIMUM_MEMORY=2048MB` instead of the legacy `-sUSE_PTHREADS`/pool=0 scheme;
+12/−22 vs the occlusion-only commit). `0005` is **5,941,474 B** (+26:
`renderer_compositor_rd.h` `can_create_resources_async()` now returns false
under `WEBGPU_ENABLED`, so threaded resource creation is queued on the
render/main thread instead of calling emdawnwebgpu from a pthread). The `0005`
layer list gained `servers/rendering/renderer_rd/renderer_compositor_rd.h`
(159 → 160 paths, 1,788 total layer paths). Applying the full stack to a
pristine `67421f36e5` checkout (`/tmp/applytest`, all 1,788 layer paths staged)
and re-diffing every layer reproduces **all 8 `patches/*.patch` files
byte-identically** (independently re-checked), and coverage is **57/57**. The
evidence build: threaded TPS export boots, loads and plays at 60 fps VSync with
0 GPU/shader/worker errors (uncapped 137.3 vs 124 fps single-threaded). Stack
commit **`a7a5aefbe2`**; a docs commit follows, the branch is pushed and tag
`4.8-beta5` force-moved from `96a71a19bf` to `a7a5aefbe2` (tag since removed
2026-11-28).

**Rebased to Godot 4.8-rc1 (2026-11-28).** The stack now applies to upstream
`godotengine/godot` master **`7c97c29779`** ("Bump version to 4.8-rc";
`version.py` major 4 / minor 8 / patch 0 / status `rc`), **86 commits ahead** of
the previous 4.8.0-beta pin `67421f36e5`. Upstream has **no git tag `4.8-rc1`**
(its tags stop at `4.7.2-stable`), so `4.8-rc1` is our branch name for this
master rc-state commit; `patches/upstream.lock` records
`godot_tag = "master (4.8.0-rc1)"` + `godot_commit = 7c97c29779…`. The old stack
was applied to a fresh worktree at `7c97c29779` with **`git apply --3way`**: all
files applied cleanly except **one conflict** in
`servers/rendering/renderer_rd/shaders/forward_mobile/scene_forward_mobile.glsl`
— rc1 made `prev_data.inv_view_precision` / `data.inv_view_precision`
precision-aware vec4 accesses and our patch's context expected the old form.
Resolution: keep our `batch_instance_index` rename and take rc1's new `.xyz` on
those two accesses.

**Latent fresh-build bug fixed (host tool, patch `0004`).**
`drivers/webgpu/spirv_preprocess.cpp` includes `core/os/os.h` and
`core/string/ustring.h`, and `spirv_preprocess.h` uses `String`, but the
standalone shim tree the `tint_convert_cli` build uses
(`drivers/webgpu/tint_cli/`) only had `core/templates/{vector,hash_map,hash_set}.h`.
Old trees only worked because `bin/tint_convert_cli` was prebuilt; a fresh
worktree could not build the build-time host tool. Fix: added minimal
`drivers/webgpu/tint_cli/core/os/os.h` + `core/string/ustring.h` shims (a small
`String` over `std::string` + `itos`) and made the shim
`core/templates/vector.h` include `core/string/ustring.h`. Both shims are in
the `0004` layer list (32 → 34 paths); `0004` grew 891,250 → **893,686 B**
(the later 2026-11-28 18:31 comparison-sampler fix took it to **894,675 B**;
the 2026-11-29 requirement gate added the per-shader-stage sampler/storage/
uniform `limit_get()` cases and took it to **895,086 B**).

**Provisioner/bootstrap ref (patch `0001`).** `modules/grit/editor/grit_provisioner.cpp`
uses `PATCH_STACK_REF = "4.8-rc1"` and
`PATCH_STACK_ARCHIVE_URL = …/archive/refs/heads/4.8-rc1.tar.gz` — the **branch**
archive, not a tag (it pointed at `…/refs/tags/4.8-rc1…` until 2026-11-28, and
at `4.8-beta5` before that), so fresh toolchain boots fetch the current
`4.8-rc1` branch tip. The repository is **tag-free since 2026-11-28**: the
`4.8-rc1` and `4.8-beta5` tags were deleted, and the old `4.8-beta5` branch
went with them (their commits are ancestors of `4.8-rc1`). The repo default
branch was switched from `4.8-beta5` to `4.8-rc1` on 2026-11-28. This change is
+141 B in `0001` (508,734 → **508,875 B**).

**Verified 2026-11-28 ~13:24 for the tag-free bootstrap switch:** applying the
regenerated bundle to a pristine `7c97c29779` checkout (`/tmp/applytest-rc1`,
all 1,790 layer paths) and re-diffing every layer reproduces **all 8
`patches/*.patch` byte-identically** (`0001` **508,875 B**; the other seven
sizes unchanged). The editor was rebuilt from the same tree at 13:24:38
(`4.8.rc.custom_build.7c97c2977`, sha `9499ffae…`) so its embedded provisioner
fetches the branch archive; the staged zip was rewritten (58,382,609 B) and
the app reinstalled. The web templates are unchanged (the provisioner is
editor-only code).

**Verified 2026-11-28 ~12:31 for the 4.8-rc1 rebase:** the regenerated stack
(`0001` 508,734 B, `0002` 203,698, `0003` 46,094, `0004` **893,686**, `0005`
**5,941,786**, `0006` 15,133,768, `0007` 3,541,650, `0099` 29,738 B at the
rebase; the 18:31 fix commit took `0004` → **894,675** and `0007` →
**3,542,292**; 1,790 layer paths) applied to a pristine `7c97c29779` checkout
(`/tmp/applytest-rc1`, all 1,790 layer paths staged) and re-diffed per layer
reproduces **all 8 `patches/*.patch` files byte-identically** (independently
re-checked), with **1,790/1,790** changed worktree paths covered. Editor
`4.8.rc.custom_build.7c97c2977` (sha `19682014…` at that point; later rebuilt
for the tag-free bootstrap, sha `9499ffae…`); nothreads template zip
`c61caa74…` (wasm `f28e7f77…`, site 12:36:00); threaded template zip
`f80d59e6…` (TPS export wasm 51,133,278 B). Runtime: default rc1 TPS Forward+
WebGPU 59-60 fps VSync, pmndrs spatial active, no occlusion warning, 0 GPU
validation/shader errors; threaded rc1 likewise (0 GPU/shader/worker errors),
uncapped threaded 131.3 fps.

**Verified 2026-11-29 for the Safari fix:** the regenerated stack (`0003`
**46,620 B**, `0005` **5,942,821 B**; the other six patches unchanged; 1,790
layer paths) applied to a pristine `7c97c29779` checkout
(`/tmp/applytest-safari`, all 1,790 layer paths applied) and re-diffed per layer
reproduces **all 8 `patches/*.patch` files byte-identically**. `0003` adds the
per-stage storage-limit requests in `platform/web/js/engine/engine.js`; `0005`
lowers the clustered gate in `renderer_compositor_rd.cpp` from 48 to 44.
Runtime: Safari 27.2 (Apple M5) selects Forward+ and renders the TPS level in
the owner-verified threads=yes + shader_baker build; an instrumented non-baked
run measured 44-45 fps at 1600x1050 with 0 WebGPU validation errors. Chrome is
unaffected (additive limit requests; Dawn reports 48 textures/stage).

**Verified 2026-11-29 for the requirement gate:** the stack (`0004` **895,086
B**, `0005` **5,957,901 B**; 1,792 layer paths — `0005` gained the two
`servers/rendering/rendering_shader_container.*` files) applied to a pristine
`7c97c29779` checkout (`/tmp/applytest-manifest`, 1,792 paths) and re-diffed per
layer reproduces all 8 patches byte-identically. The compositor now compares
`RenderForwardClustered::get_device_requirements()` per resource against
`RD::limit_get(...)` (no texture literal), and the shader baker writes a
`requirements.cfg` manifest with the max per-stage counts over all baked
variants (TPS: textures=26, samplers=16, storage_buffers=11,
storage_textures=8, uniform_buffers=5). The manifest's sampled-texture
requirement is enforced; the other maxima are recorded only (Chromium exposes
10 storage buffers/stage versus the baked worst-case 11). Both Safari 27.2 and
Chromium 158 select Forward+ on the published manifest build with 0 validation
errors.

**Verified 2026-11-29 for the Forward Mobile specialization overrides +
ubershader gating:** the stack (`0004` **915,851 B**, `0005` **5,957,901 B**,
`0007` **3,543,479 B**; 1,792 layer paths, unchanged) applied to a pristine `7c97c29779` checkout
(`/tmp/applytest-manifest`, reset from the requirement-gate verification) and
re-diffing every layer reproduces all 8 patches **byte-identically**;
1,792/1,792 changed worktree paths are layer-covered (no new files). `0004`
gained the WGSL `@id(N) override` bake: a preserve-SpecId mode for
`spirv_preprocess::prepare_for_tint()`, `has_spec_constants()` +
`scan_override_risks()` (Tint's `EmitSpecConstants` support matrix),
`RenderingShaderContainerWebGPU` bakes all stages with the SpecIds preserved and
sets the new `HEADER_FLAG_WGSL_SPECIALIZATION_COMPLETE` header bit (frozen
per-container fallback when any stage cannot be baked that way, plus the
`WGPU_NO_OVERRIDE_BAKE` bake-time escape hatch), and the driver uses that flag to
pass specialization constants through WebGPU pipeline constants instead of
re-translating patched SPIR-V (new `overrides=N` field in `[PERF] create`). It
also gates the Forward Mobile ubershader fallback off on web
(`RenderingDeviceDriverWebGPU::get_driver_workarounds()` sets
`disable_ubershaders`; browser pipeline creation is synchronous, so the
ubershader is a duplicate compile), and adds `tint_convert_cli --overrides` for
offline/A-B conversion. Measured on the TPS Forward Mobile export (details and
the A/B table in `WEBGPU_HANDOFF.md`): spec modules 1006 / 46.2 s → 0, Tint
580 / 27.9 s → 1 / 77 ms, render pipelines 521 / 63.9 s → 523 / 11 ms (and 727 with the ubershader gate
off: the gate removes 204 render pipelines and 69 loaded shader variants),
gameplay start +103 s → +38 s with the ubershader gate in place (enabling
ubershaders costs another ≈32 s: +70 s), 0 GPU validation / 0 shader errors,
59-60 fps; the override bake grows the TPS mobile PCK by +69 KB.

**Verified 2026-11-29 for the WebGPU hitch diagnostics:** the stack (`0004`
**921,344 B**, `0005` **5,958,274 B**, `0007` 3,543,479 B; 1,792 layer paths,
unchanged) applied to a pristine `7c97c29779` checkout and re-diffed
byte-identically for all 8 layers; 1,792/1,792 changed worktree paths are
layer-covered. The round added opt-in hitch instrumentation: the WebGPU driver
reports wall-clock per-second frame statistics (`frame_max`, `avg`,
`hitch>20ms/s`, `hitch>40ms/s`) and `[HITCH]` lines with per-frame churn
attribution (`pso`/`specmod`/`mod`/`bg`/`passes`/`draws`/`tint`/`ringOF`/
`passFlush`), enables the existing `[FRAME]` phase breakdown from a project
setting on web (`debug/settings/frame_profile`), wires the FrameProf counters
into the driver (they were never bumped), and adds the
`rendering/webgpu/hitch_log_ms` threshold setting. See `WEBGPU_HANDOFF.md`
("WebGPU hitch diagnostics") for the measured Forward Mobile vs Forward+ A/B.

Layout change 2026-11-26: the stack moved from `patches/4.8-beta5/` to the
self-contained `patches/` bundle (patch files + `layers/` + `upstream.lock`,
no version subfolder). The editor's toolchain bootstrap reads `patches/*.patch`
and `patches/upstream.lock` from the stack archive; editor builds that predate
the layout change look for `patches/4.8-beta5/` and cannot bootstrap from the
current tag, so the editor and the layout are updated together.

## `4.8-rc1` patches

| patch | files | contents |
|---|---:|---|
| `0001-modules-grit` | 39 | Fast/Grit AOT export compiler, runtime and editor plugins (adapted to 4.8 GDScript internals: `GDType` member maps, const `MethodBind` codegen, parser `resolved_type`/`type_constraint`). **4.8-rc1 rebase (2026-11-28)**: the provisioner uses `PATCH_STACK_REF = "4.8-rc1"` and the branch archive URL `…/archive/refs/heads/4.8-rc1.tar.gz` (the repo is tag-free; it was a tag URL until 2026-11-28), so fresh toolchain boots fetch the rc1 branch |
| `0002-modules-cffi` | 53 | CFFI module |
| `0003-web-html5-fast-export` | 19 | "HTML5 Fast" export platform + web platform hooks (detect.py, js/engine, display server, export options). **Web occlusion culling enabled (2026-11-28)**: overrides upstream's `detect.py` `module_raycast_enabled: False` to `True` so the `raycast`/Embree CPU culler is compiled into web builds and `rendering/occlusion_culling/use_occlusion_culling` is honoured (upstream disables it for memory reasons, GH-70621 / commit `8c40edf8c0`; cost ≈+1.18 MB wasm + Embree memory; remove the override to return to the upstream stub + build-time warning). **HTML5 threads fix (2026-11-28)**: `env["threads"]` restored to upstream's config (`-pthread` in CCFLAGS/LINKFLAGS, `-sPTHREAD_POOL_SIZE=\"Module['emscriptenPoolSize']\|\|8\"`, `-sMAXIMUM_MEMORY=2048MB`; the legacy `-sUSE_PTHREADS`/`-sPTHREAD_POOL_SIZE=0` scheme had wedged threaded startup). **2026-11-29 Safari fix**: `platform/web/js/engine/engine.js` also requests `maxStorageBuffersIn{Vertex,Fragment}Stage` / `maxStorageTexturesIn{Vertex,Fragment}Stage` alongside the legacy aggregate limits; Safari validates the per-stage values (defaults 8/4) even though the adapter's aggregate limit is 44, so Forward+ pipeline layouts with 9 storage buffers per stage are invalid without them; `0003` is **55,365 B** (the final 2026-12-03 bundle ships **59,400 B**); **2026-11-30**: the web platform builds Forward+ only (`forward_mobile_renderer=False` default, `webgpu=yes` builds with it enabled are rejected), the base Web export and the Fast export accept only `forward_plus` (the single `webgpu` choice) and reject anything else, and the HTML shell/engine comments no longer mention the native renderers; this row also carries the 2026-11-30 Fast-platform strip fix (a missing-template error's path line is dropped, so a fresh preset's Export button is enabled) and the removal of the custom-template fields from the web export (options, visibility rule, validation and template resolution; see the custom template fields removed section above). **2026-12-03 refresh-rate accuracy fix:** the rAF refresh probe now measures one-second windows and publishes the highest window output (coalesced frames corrected to whole intervals; no fixed-rate table involved) — see the accuracy section below; `0003` is **59,400 B** |
| `0004-webgpu-driver` | 34 | komm64/4.7 WebGPU driver (MIT) rebased onto 4.8: `buffer_flush(used_size)`, `buffer_map_ready`, `buffer_create_with_data`, readback/upload conversion, layered copy/initialize, per-stage SPIR-V version; push-constant ring (8 MB), sRGB view siblings, per-frame debug counters and the `rendering/webgpu/*` diagnostic settings. Forward+ additions: compute-pass usage-scope splitting (per-subresource writable+read conflicts), Tint-risk pre-scan/`OpBitcast` rewrite in `spirv_preprocess`, storage-texture format table (`rgb10a2unorm/uint`, integer 8-bit, B10G11R11→RGBA16F promotion + `rg11b10ufloat` WGSL rewrite), WGSL component-driven sample types, physical-format texture views, dimension/sample-type-correct fallback views, `depth32float-stencil8` feature gating, fragment-stage `read_write` storage buffers, unused-colour-target handling, non-negative LOD clamps; per-binding required sampler type map (combined sampler+texture layouts) so NonFiltering MSAA/depth samplers are always satisfied, in both bind-group creation and cross-shader rebinds; **real comparison samplers** (`enable_compare`) are tracked and bound as-is instead of the `Less` dummy (2026-11-28 fix: the substitution inverted Godot's reverse-Z shadow comparison, leaving dynamic objects unlit in lightmapped Forward+ scenes). **Raw-WGSL compute path** (generic driver support; the pmndrs upscalers that used it were removed 2026-12-02): `set_code_from_wgsl_compute()` container factory (fills reflection + per-stage WGSL, mechanically rewrites authored `@binding(N)` → `@binding(2*N)`, checks reflection↔WGSL pairs), and `_shader_build()` recognises the raw-stage marker (WGSL present, SPIR-V empty) and skips the Tint-output WGSL rewrites for it. **4.8-rc1 host-build fix (2026-11-28)**: added standalone shims `drivers/webgpu/tint_cli/core/os/os.h` + `drivers/webgpu/tint_cli/core/string/ustring.h` (the shim `core/templates/vector.h` now includes the ustring shim) so a **fresh** worktree can build the build-time `tint_convert_cli` host tool (`spirv_preprocess.cpp`/`.h` need `os.h`, `ustring.h` and `String`); `0004` grew 891,250 → 893,686 B, and the 2026-11-28 comparison-sampler fix took it to **894,675 B**; the 2026-11-29 requirement gate took it to **895,086 B**. **Forward Mobile specialization overrides + no ubershaders (2026-11-29)**: preserve-SpecId mode for `prepare_for_tint()`, `has_spec_constants()`/`scan_override_risks()`, specialization-complete WGSL bake with the `HEADER_FLAG_WGSL_SPECIALIZATION_COMPLETE` container bit + frozen per-container fallback (`WGPU_NO_OVERRIDE_BAKE` bake-time escape hatch), driver pipeline-constant path driven by that flag (`overrides=N` in `[PERF] create`), browser ubershader fallback disabled via `RenderingDeviceDriverWebGPU::get_driver_workarounds()`, and `tint_convert_cli --overrides`, plus the 2026-11-29 hitch diagnostics (`[PERF]` frame stats, `[HITCH]` attribution, FrameProf counter bumps, `rendering/webgpu/hitch_log_ms`); `0004` is **936,278 B** (2026-11-30: Forward Mobile shader-precompile entries, draw-batching traits and the `disable_batching` toggle removed; the specialization-override bake and ubershader gate remain because Forward+ uses them). **Forward+ steady-state perf (2026-11-30)**: mid-frame submits deferred into one `wgpuQueueSubmit` per frame (`WEBGPU_DEFERRED_SUBMIT_BATCH`, `Submits/f`), the hot render-pass encoder calls recorded as a compact command stream and replayed by one `EM_JS` call per pass (`Replay/f`), and engine buffer uploads coalesced per destination buffer until the next submit (`WBuf/f`, ~63 → ~6 `queue.writeBuffer` calls/frame); see `archive/WEBGPU_FORWARD_PLUS_PERF.md`. **HTML5 exports never bake (2026-12-01)**: the `shader_baker/enabled` export option, the `shader_baker` export feature, the web platform's shader-baker driver hook, the bake-renderer mismatch guard and the WebGPU driver's "no baked WGSL" warning were removed; HTML5 builds compile shaders at runtime instead (TPS PCK 1,046,489,792 B baked -> 596,857,200 B unbaked, first load pays ~18 s of Tint/specialization). Native Fast presets keep their Shader Baker option. **Native SPIR-V path (2026-12-01)**: the pmndrs spatial/temporal compute shaders now also ship as precompiled SPIR-V (`servers/rendering/renderer_rd/effects/pmndrs_upscaler_spirv.h`, 10 modules, 311,680 B) generated from the canonical WGSL by `tools/pmndrs_wgsl_to_spirv/` (Rust + naga 27); the effects use the raw-WGSL path on WebGPU and `RD::shader_create_from_spirv()` on native drivers, so scaling modes 6/7 are first-class everywhere (removed the WebGPU-only gates in `renderer_scene_render_rd.cpp`, `render_forward_clustered.cpp`, `renderer_viewport.cpp` and both effect constructors). The post-process slot now also substitutes a storage-capable RGBA16F intermediate when a native render target is storage-capable but not RGBA16F (mode 6 was skipping on native). `0005` layer list is 169 paths. **Output-size guard (2026-12-01)**: `renderer_viewport.cpp` falls back from mode 7 to the spatial upscaler (mode 6) above `rendering/pmndrs_temporal/max_upscale_pixels` (default 9,000,000 output px), with a one-time warning; a one-time warning also fires above ~2x per-axis upscale because temporal reconstruction ghosts more there. Measured at 5K fullscreen: spatial 76.5 fps / 13.06 ms vs temporal 45.5 fps / 21.97 ms (1.7x frame time). **Shadow-atlas scissor fix (2026-12-01)**: `command_render_set_scissor()` clamped the scissor to `MIN(render_area_width, attachment_width)`; since `render_area_width` is the RD region *size* (not origin) while a shadow pass scissor is an absolute atlas rect, every positional-shadow cell and directional cascade at x/y > 0 emitted `setScissorRect(0,0,0,0)` and rasterized nothing (spot/omni shadows and directional cascades 1-3 were invisible on web while cascade 0 worked). The scissor is now clamped to the actual attachment texture dimensions only (swap-chain framebuffers use their canvas-size width/height), with the render area as a fallback. **pmndrs milestone 2b (2026-12-01)**: the two raw-WGSL driver extensions removed with the M2 revert are back — sampled-texture sample-type inference for `textureLoad`-only `f32` bindings (the temporal passes read depth/velocity textures without a sampler) and depth-only aspect views for combined depth-stencil formats; `0004` is **944,137 B** |
| `0005-engine-renderer-patches` | 172 | **Current contents (2026-12-03): `0005` = 6,081,264 B, 172 layer paths; the pmndrs effects/modes were removed 2026-12-02, the engine dynamic-resolution port was removed 2026-12-03 (see the dated entry above), and MABA 3 temporal is scaling mode 6.** Dated ledger: engine/renderer/editor patches the driver needs: shader container format override, driver traits, GDScript native-call hooks, export window, WGSL shader baker plugin, frame profiler, **white-box PCK encryption** (`core_builders.py` table network, `FileAccessEncrypted::open_and_parse_keystream`, pack loader keystream branches), icons/splash. Forward+: HTML5 Fast accepts `forward_plus`; cluster builder renders with plain atomics and a real colour attachment (`USE_ATTACHMENT` variant) when side-effect-only passes are unsupported; scene shader identity subgroup macros + `NO_IMAGE_ATOMICS`; FSR1/FSR2 fp16 variant gating; FSR2 WebGPU paths (B10G11R11→RGBA16F via the driver, no image atomics, no-subgroup SPD, rgba16f output); FSR1 upscales through a storage-capable intermediate; SDFGI enabled on WebGPU (RGBA16F light/probe storage+sample textures, dummy occlusion binding with occlusion disabled (the 2026-12-02 GI-parity work replaced that dummy binding with the real occlusion storage-buffer path and made VoxelGI multi-instance match native — see `GI_PARITY.md`), integer voxel-GI default + GI binding pin, colour-framebuffer SDF pipeline with an explicit pass); volumetric-fog dead binding removed; TAA previous-velocity buffer uses RGBA16F on WebGPU (RG16F has no storage format). **pmndrs milestone 1**: raw-WGSL RenderingDevice API (`WGSLUniform`/`WGSLShaderData`, `RenderingDevice::shader_create_from_wgsl()`, shared private `_shader_register()`, default-failing non-pure `RenderingDeviceDriver::shader_create_from_wgsl()`, `SUPPORTS_RAW_WGSL_COMPUTE` feature), the `RendererRD::PmndrsSpatial` spatial upscaler (EASU+RCAS WGSL vendored from pmndrs/upscaler v0.6.0 commit `f6e52098…`, new `effects/pmndrs_upscaler*` files) and the **first-class pmndrs scaling mode** (`Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` / `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_SPATIAL` = 6, appended after `SCALING_3D_MODE_NEAREST` so old values are unchanged, `*_MAX` = 7; `rendering/scaling_3d/mode` hint `pmndrs (Spatial - Fast):6`; enum docs in `doc/classes/{Viewport,RenderingServer}.xml`; Forward+-only guard + spatial fallback semantics in `renderer_viewport.cpp`; mode-6 → PmndrsSpatial selection with FSR1 fallback in `renderer_scene_render_rd.cpp`; the old `rendering/scaling_3d/pmndrs_spatial` bool was removed. **HTML5 threads fix (2026-11-28)**: `renderer_compositor_rd.h` `can_create_resources_async()` returns false under `WEBGPU_ENABLED`, so texture/buffer creation during threaded scene loading is queued to the render/main thread instead of running emdawnwebgpu on a pthread (which failed with "Cannot read properties of undefined (reading 'createTexture')"). Layer list is 160 paths: the 156 above + the three SDFGI completeness files `environment/gi.h`, `shaders/environment/gi.glsl`, `shaders/environment/sdfgi_integrate.glsl` + `renderer_compositor_rd.h` for the threads fix; the M2 temporal entries were removed by the revert). **2026-11-29 Safari fix**: `renderer_compositor_rd.cpp` lowers the clustered texture gate from 48 to 44 sampled textures per stage so Apple WebGPU (Safari) selects Forward+. **2026-11-30**: web/WebGPU is Forward+ only — no Mobile fallback is instantiated when no other RD renderer is compiled, mobile renderer includes are `MOBILE_RD_ENABLED`-guarded (no mobile shader data in the wasm), and the web-driven Forward Mobile renderer optimizations were reverted to upstream. **2026-11-29 requirement gate**: `RendererSceneRenderRD::DeviceRequirements` + `RenderForwardClustered::get_device_requirements()` replace the hardcoded texture count with a per-resource comparison against `RD::limit_get()`; the shader baker writes the per-project `requirements.cfg` manifest into `res://.godot/shader_cache/` and the clustered renderer enforces its sampled-texture requirement (other maxima recorded). Layer list is **168** paths (`servers/rendering/rendering_shader_container.{h,cpp}` added, then `core/config/project_settings.{h,cpp}` and `editor/inspector/editor_properties.cpp` for the labelled web-renderer enum fix, then the three milestone-2b `pmndrs_temporal*` files); **pmndrs milestone 2b (2026-12-01)**: the recovered `RendererRD::PmndrsTemporal` effect (`servers/rendering/renderer_rd/effects/pmndrs_temporal.{h,cpp}` plus the five vendored WGSL modules in `pmndrs_temporal_wgsl.h`) and its mode-7 seam — the FSR 2 slot call in `render_forward_clustered.cpp`, `Viewport.SCALING_3D_MODE_PMNDRS_TEMPORAL` / `RenderingServer.VIEWPORT_SCALING_3D_MODE_PMNDRS_TEMPORAL` appended after mode 6 with `SCALING_3D_MODE_MAX` = 8, the camera-cut reset, the reactive-alpha pass, the shading-change pass with its prime flag, the debug views and the per-item `rendering/pmndrs_temporal/*` project settings; `0005` is **5,945,438 B** (the 2026-11-30 Forward Mobile removal reverted the web-driven Forward Mobile renderer changes and dropped the mobile batching traits; the 2026-11-29 hitch diagnostics added the project-setting hook in `main/main.cpp`); the 2026-11-30 change also carries the Linux/Windows Fast strip fix (a missing-template error's path line is dropped; see the Fast export button fix above), the export window withdraws itself around blocking operations so the new upstream Dock-progress hook in `ProgressDialog` gets the main window instead of the export subwindow (see the export progress dialog ownership fix above), the native exports' debug-symbol exporting code is gone (see the debug symbol exporting removed section above), and the PC platform no longer resolves or validates a preset custom template (see the custom template fields removed section above). **Forward+ steady-state perf (2026-11-30)**: `RenderForwardClustered::_fill_instance_data()` and the secondary (shadow) list now pass their used byte range to `RenderingDevice::buffer_flush()`, so WebGPU uploads only the written elements instead of the whole power-of-two frame slice (2.17 MB → ~0.85 MB per frame on the TPS demo; host-visible Vulkan/Metal ignore the hint); `0005` is **6,462,634 B** (2026-12-01: milestone-2b recovery plus the F1/F2/F3 review fixes, then the **native-only MetalFX Spatial fix** — the RGBA16F storage intermediate added for FSR 1/pmndrs spatial is bypassed for MetalFX under `#ifdef METAL_ENABLED`, restoring the upstream direct-to-render-target path; no WebGPU/web code changes, verified by rebuilding the web template with and without the fix: identical engine wasm; then the **SDFGI depth-prepass fix** — `RenderForwardClustered::_render_scene()` forces the depth prepass when `using_sdfgi \|\| using_voxelgi` because Forward+ renders SDFGI/VoxelGI pending regions inside the depth-prepass block, so a project with `rendering/driver/depth_prepass/enable=false` (the TPS demo's web-perf tuning) can no longer silently starve GI; official 4.8-rc1 has the same latent behaviour, native Metal SDFGI code is otherwise identical to upstream, and WebGPU was re-verified with the forced prepass at 0 validation errors) |
| `0006-thirdparty-vendored` | 1220 | vendored Tint + SPIRV-Tools for the export-time SPIR-V→WGSL bake |
| `0007-tools-fixtures-docs` | 251 | tools/ (grit_build.py, toolchain provisioning), test_project/, docs, webgpu notes/tests, SPIR-V fixtures. **2026-11-28 packaging fix**: `grit_build.py` keeps the plain (threaded) and `.nothreads.` template spellings apart and selects the one the export asked for (a `threads=no` export could silently package a stale threaded/other-project template); `0007` is **3,543,676 B** after the 2026-11-30 + 2026-12-02 changes (`grit_build.py` web template is WebGPU-only with `forward_mobile_renderer=no`, the HTML5 Fast export script and test project target Forward+, webgpu fixtures updated; the 2026-11-29 override-bake round added the status banner to `webgpu/notes/precompile_specialized_to_wgsl.md`) |
| `0099-misc` | 30 | remaining touched files. Besides the misc distribution files and the Fast Godot icons, this row carries the `macOS Fast` export platform (`platform/macos/export/export_plugin_fast.*`: project-local `exports/macos_fast.zip` template, project-local `find_export_template`/`exists_export_template`, and the "missing template is configured" validation whose strip now also drops the template path line so the Export button stays enabled on a fresh project) and the debug-symbol-exporting removal from the native exporters: `platform/{macos,windows,linuxbsd}/export/export_plugin.*` minus the `.dSYM`/`.debugsymbols` copy and `.gnu_debuglink` patching code, `editor/export/editor_export_platform.cpp`/`_pc.h` minus the official-symbols filename helper, and the three platform `doc_classes/*.xml` members; it also carries the custom-template removal from the macOS/Windows/Linux exporters and those doc classes (see the custom template fields removed section above); `0099` is **78,585 B** |

Binary assets are included (`git diff --binary`): Fast Godot app icon
(`GodotLG.icns`/`Resource.icns`), editor splash/app_icon, `misc/logo` PNGs,
Windows `.ico`, docs images and the SPIR-V shader-corpus fixtures.

## Build requirements

- **Emscripten 6.0.12** for web (4.8 requires >= 6.0.1; this is the single SDK
  pinned by `tools/toolchain/download_toolchain.sh`).
- Python 3.12 (+ `zstandard` for SCons 4.x), SCons 4.11.1 — all provisioned by
  the same toolchain script.
- macOS editor: `vulkan_sdk_path` pointing at the toolchain's MoltenVK.
- First-use toolchain bootstrap: downloads Godot's source at
  `patches/upstream.lock`'s commit plus the `4.8-rc1` **branch** archive and applies
  it with the system `git apply`; needs git on the machine
  (`GRIT_ENGINE_PROBE=1` tests just that step).

Verified: editor builds/boots; web template builds
(`platform=web target=template_release threads=no webgpu=yes opengl3=no`);
encrypted and plain HTML5 Fast exports both boot with 0 errors. Forward+
(2026-11-27): TPS demo exported through HTML5 Fast renders the full level with
0 WebGPU validation errors, 0 SPIR-V→WGSL failures and 60 fps in
Chrome/Dawn. pmndrs milestone 1 (2026-11-27; removed 2026-12-02): the raw-WGSL compute path and the
pmndrs spatial upscaler (EASU+RCAS) are browser-verified on the TPS Forward+
export — the first-class `pmndrs Spatial` scaling mode
(`Viewport.SCALING_3D_MODE_PMNDRS_SPATIAL` = 6) logs `[PMNDRS] spatial upscaler
running (EASU+RCAS) 640x360 -> 960x540, 120x68 groups` with 0 validation/shader
errors at 59-60 fps, selected live through the TPS settings-screen button
(verified 2026-11-27 21:54); the same build with the default FSR1 selection
shows no `running` line and runs FSR1 unchanged with 0 errors. The 2026-11-28
temporal revert rebuilt the editor/template/site from the reverted tree and
re-exported the TPS demo spatial-only (111 s export → wasm 50,471,223 B sha
`98ac9e82…`); the served wasm contains the spatial `[PMNDRS] spatial upscaler
running` string and **no** temporal-upscaler/`pmndrs_temporal` strings, and the
TPS settings screen has only the "pmndrs Spatial" button (a stale saved
`scale_filter >= SCALING_3D_MODE_MAX` is sanitized back to FSR 1).
Web platform (2026-11-28): occlusion culling is compiled into the web template
(commit `96a71a19bf`) — the final TPS runs have 0 "Occlusion culling is
disabled at build-time" lines, 0 GPU validation errors, 0 shader errors, 59-60
fps and real `RaycastOcclusionCull`/Embree strings in the wasm — but the
measured TPS cull yield is zero. HTML5 `threads=yes` is **fixed and
browser-verified** (commit `a7a5aefbe2`): the threaded TPS export boots, loads
and plays at 60 fps VSync with 0 GPU/shader/worker errors (uncapped 137.3 vs
124 fps single-threaded), via upstream pthread flags restored in `detect.py`
plus `can_create_resources_async()=false` under `WEBGPU_ENABLED`. It stays
**opt-in** (needs COOP/COEP hosting for `crossOriginIsolated`), so the shipped
preset keeps `variant/thread_support=false`. Details in `WEBGPU_HANDOFF.md`.

4.8-rc1 rebase (2026-11-28): the stack applies to upstream master `7c97c29779`
(4.8-rc state; no upstream tag — our name), editor `4.8.rc.custom_build.7c97c2977`.
The rc1 editor/templates were built and the TPS demo re-exported: default rc1
nothreads export 59-60 fps VSync with pmndrs spatial active, no occlusion
warning, 0 GPU/shader errors; threaded rc1 export likewise (0 GPU/shader/worker
errors) and 131.3 fps uncapped. The one shader conflict
(`scene_forward_mobile.glsl`) was resolved by keeping `batch_instance_index`
and taking rc1's `.xyz` precision-aware accesses; the `0004` host shims fix a
latent fresh `tint_convert_cli` build failure. Round-trip on a pristine
`7c97c29779` reproduces all 8 patches byte-identically. See
`WEBGPU_HANDOFF.md`.

**Late fixes (2026-11-28 18:31, commit `ac4e214f066`).** `0004` fixes the
shadow comparison sampler: samplers created with `enable_compare` are bound
as-is instead of being replaced by the `Less` dummy, whose substitution had
inverted Godot's reverse-Z shadow comparison and left dynamic objects unlit in
lightmapped Forward+ scenes. `0007` fixes template packaging (threaded vs
`.nothreads.` spellings no longer collapse in `grit_build.py`). Sizes after the
regeneration: `0004` **894,675 B**, `0007` **3,542,292 B**, 1,790 layer paths.
The site was later re-exported with the fix and the Safari fixes (threads=yes +
shader_baker, 2026-11-28 23:54); the staged web-template zips are still the
12:36 artifacts (rebuild pending; see `WEBGPU_HANDOFF.md`).

**Safari support (2026-11-29).** `0005` lowers the clustered renderer's
per-stage sampled-texture gate from 48 to 44 (Apple WebGPU/Safari reports 44;
Chrome/Dawn reports 48), and `0003` makes `engine.js` request the 2025+ per-stage
storage limits (`maxStorageBuffersIn{Vertex,Fragment}Stage`,
`maxStorageTexturesIn{Vertex,Fragment}Stage`) in addition to the legacy
aggregate names — Safari validates those defaults (8/4), so Forward+ pipeline
layouts with 9 storage buffers per stage were rejected as invalid. Validated
configuration: Forward+ web method, threads=yes + shader_baker, TPS demo
defaults bilinear scaling / no AA / LightmapGI; owner-verified in Safari on the
published site build. Chrome is unaffected. Threaded builds require COOP/COEP
hosting; baking grows the TPS pck to 987,140,736 B. See `WEBGPU_HANDOFF.md`.

## Known gaps

- Push-constant ring: the 8 MB ring and the between-passes flush
  (`_ring_pass_boundary()`, 2026-11-26) keep a mid-frame flush from breaking an
  in-pass MSAA resolve; the remaining residual is a single pass needing more than
  the whole ring, which hits the old warned fallback (`RingOF`). See
  `WEBGPU_HANDOFF.md`.
- WebGPU GI: SDFGI and VoxelGI are both fully ported and verified (occlusion
  included; the only remaining GI limitation is runtime `VoxelGI.bake()`, which
  needs synchronous mesh readback — ship pre-baked `VoxelGIData`), see
  `GI_PARITY.md`. Volumetric fog tints the SDFGI scene differently from the
  native renderer, so the TPS demo defaults it off on WebGPU. FSR 1/FSR 2, the
  MABA 3 temporal upscaler (mode 6) is browser-verified; dynamic resolution is demo-side
  (TPS GDScript controller) since the engine port was removed 2026-12-03. See `WEBGPU_HANDOFF.md`.
- **pmndrs spatial was removed entirely on 2026-12-02** (effect + WGSL/SPIR-V,
  mode-6 enum/seam, the WGSL→SPIR-V generator, the demo Settings entry and the
  port doc). Standard upscalers (bilinear, nearest, FSR 1, FSR 2, MetalFX) are
  unchanged.
- **pmndrs temporal was removed entirely on 2026-12-02** (effect, WGSL/SPIR-V
  modules, mode-7 enum/seam, `rendering/pmndrs_temporal/*` settings and the TPS
  demo Settings entry; `SCALING_3D_MODE_MAX` is 7 again). The earlier milestone-2
  revert and milestone-2b re-implementation remain in the git history only; the
  two temporal research docs are deleted. No pmndrs code remains — the spatial
  mode 6 effect was removed in the same step (section above).
- Web occlusion culling is **enabled** (patch `0003`) at a cost of ≈1.18 MB
  extra wasm plus Embree's memory (upstream disabled it for memory reasons,
  GH-70621). It is verified working but the measured TPS cull yield is **zero**
  (the test camera never fully occludes an instance AABB) — benchmark a scene
  with genuinely occluded geometry before relying on it, and remove the
  `detect.py` override to go back to the upstream stub. See `WEBGPU_HANDOFF.md`.
- Web `threads=yes` is **fixed and browser-verified but opt-in** (2026-11-28):
  threaded templates boot, load and play (60 fps VSync, 0 errors; 137.3 vs 124
  fps uncapped at 960×540). They require COOP `same-origin` + COEP
  `require-corp` hosting (`crossOriginIsolated`) for SharedArrayBuffer, which a
  plain static host does not provide — so the shipped preset keeps
  `variant/thread_support=false`. Threaded gains only matter above 60 Hz or in
  CPU-heavy scenes. See `WEBGPU_HANDOFF.md`.
- **4.8-rc1 is an upstream master rc-state commit, not a tagged release.**
  Upstream has no `4.8-rc1` git tag (its tags stop at `4.7.2-stable`), so
  `4.8-rc1` here is our branch name for `7c97c29779` ("Bump version to
  4.8-rc"). Our own repo is **tag-free** since 2026-11-28 (the only branch is
  the current `4.8-rc1` — the history-only `4.7.2` branch was deleted
  2026-12-03; the bootstrap fetches the branch archive). When upstream cuts a real tag, re-pin
  `patches/upstream.lock` and regenerate. The repo default branch is
  `4.8-rc1` (switched 2026-11-28). `BUILD.txt` was refreshed for the tag-free
  rebuild (13:25:32) and again at 2026-11-29 ~17:40 after the staged editor was
  rebuilt with the Forward Mobile override bake (17:36). The bootstrap was
  **re-verified from the branch archive**
  on 2026-11-28 ~13:37 with `GRIT_ENGINE_PROBE=1` on an isolated HOME
  (`/tmp/grit_engine_probe5.log`): "prepared engine source from Godot
  7c97c297793c + 4.8-rc1 patches", then "engine probe ok"; the prepared tree's
  provisioner carries the `refs/heads/4.8-rc1` URL.
- **Editors built before 2026-11-28 ~13:25 embed the deleted `4.8-rc1` tag
  URL**, so their first-use toolchain bootstrap fails now; reinstall from the
  tag-free build (`9499ffae…`, editor built 13:24:38) or repoint the embedded
  provisioner at the branch URL. Existing toolchains keep working.
- **Safari support (2026-11-29; recorded while HTML5 exports still baked —
  not re-verified since baking was removed 2026-12-01)**: Forward+ on Safari
  requires the dynamic clustered requirement gate (`0005`), the per-stage
  storage-limit requests in `engine.js` (`0003`) and the WebGPU driver's
  per-stage `limit_get()` values (`0004`). The validated TPS configuration then
  was threads=yes + shader_baker with bilinear scaling, no AA and LightmapGI
  (owner-verified); threaded builds need COOP/COEP hosting and the baked pck was
  larger (987 MB). Safari 27.2 and Chromium 158 were both verified on the
  manifest build. The baked requirement
  manifest currently enforces only the sampled-texture count; the recorded
  per-stage sampler/storage maxima need per-used-shader scoping before they can
  be enforced (the baked worst case exceeds Chromium's 10 storage
  buffers/stage). See `WEBGPU_HANDOFF.md`.
- **MABA 3 temporal upscaler (mode 6, added 2026-12-02)** is first-class on native and
  WebGPU (see `docs/MABA_UPSCALER.md`), but: multiview/XR is unsupported (mode falls
  back to no upscaling on a multi-view viewport), there is no explicit
  history-reset API (camera-cut/teleport heuristics only, same situation as FSR 2), and
  Frame Generation was deliberately **not** ported (the addon's version reprojects
  camera motion only and needs present-loop pacing work).
- The stock editor-side CFB writer is reused for encrypted packs; the runtime
  only needs the keystream decoder (see the handoff).

## 2026-12-02: SDFGI/VoxelGI WebGPU parity — stack regenerated and round-trip verified

The multi-round GI parity work (`docs/GI_PARITY.md`, `demos/gi_parity/`) changed the
WebGPU driver and the RD renderer, so the bundle was regenerated from the
`/tmp/godot48-rc1` working tree:

- **`0004` (webgpu driver): 942,722 → 951,523 B.** 3D whole-volume readback fixes
  (depth-aware convert, R16Uint/R16Sint paths), 3D clears encoded as ordered
  zero-clear copies, `API_TRAIT_BUFFER_GET_DATA_VIA_DRIVER` for async buffer
  readback, uniform buffers get `CopySrc` (except CPU `MapRead` staging), and the
  fragment-stage `read_write` storage-buffer demotion is removed (buffer atomics
  are legal in fragment shaders; the SDFGI geometry-facing pass needs them).
- **`0005` (engine/renderer): 6,462,634 → 6,565,679 B.** SDFGI per-cascade
  sampled-texture bindings (WebGPU flattens descriptor arrays), storage-buffer
  atomic geometry-facing fallback, occlusion volumes in a storage buffer + rgba8
  packed occlusion volume on WebGPU, mode-aware GI uniform-set cache (descriptor
  layout must be identical across shader variants), VoxelGI instance texture gets
  `CAN_COPY_FROM`, plus the opt-in `[GIPAR]` parity instrumentation
  (`rendering/gi/parity_debug`). This also added the three previously-unlisted
  paths `servers/rendering/renderer_rd/forward_mobile/render_forward_mobile.{cpp,h}`
  and `servers/rendering/renderer_rd/shaders/environment/sdfgi_preprocess.glsl` to
  the `0005` layer list (the `_render_sdfgi` signature gained the facing buffer and
  the occlusion shader gained the WebGPU paths).
- `0001` 506,374, `0002` 203,698, `0003` 52,689, `0006` 15,133,768, `0007`
  3,558,999, `0099` 78,585 B (unchanged).

Round-trip verification (2026-12-02): the bundle applies cleanly to a pristine
`7c97c29779` worktree (`/tmp/verify-r6`) with `tools/apply.sh`; re-diffing every
layer with its `patches/layers/*.files` list reproduces all 8 patches
**byte-identically**; and the applied tree is byte-identical to the
`/tmp/godot48-rc1` build/verification tree (rsync `--checksum` dry run: 0
differences).

## 2026-12-02: MABA 3 dynamic resolution ported as an engine feature (monitor-agnostic governor)

> The poll/median control loop described in this section was replaced by the direct per-frame
> controller on 2026-12-03 (see the later section "direct per-frame dynamic-resolution controller").


The upstream MABA Upscaler 3 dynamic-resolution controller (`Maba3Controller` /
`MabaDynamic`, Apache-2.0, Copyright 2026 MABA Studios) is now part of the engine as an
**engine-level, monitor-agnostic bidirectional performance governor**: it adapts the MABA internal
render scale in **1 % rungs** on the 0.30..1.00 ladder — down while the presented rate misses the
target, up-probing while the target is held (best image quality that still meets it). It never
queries or estimates the display refresh rate. An explicit FPS limit is the target; with the FPS
limit at 0 it calibrates the VSync cap behaviourally (floor probe = mean of 60 presented intervals)
and runs a continuous control loop on the median of the last 10 presented intervals (below cap for 3
consecutive polls → −1 % rung; at cap for 6 → +1 % up-probe with revert + 0.5–4 s back-off). That
works the same on any monitor and on the browser's rAF pacing, and when the rate is bounded by
something other than the internal scale it walks to `min_scale` and holds. The scale is capped at
`max_scale` (1.0, the start) and floored at `min_scale`, down to the ladder floor **0.30**; the
Resolution Scale preset is ignored while dynamic resolution is enabled. Off by default; opt-in per
project or viewport.

Changes (all `0005`; the 3 layer paths added for this feature were already registered in the
previous turn):

- new ProjectSettings `rendering/scaling_3d/dynamic_resolution/{enabled,target_fps,min_scale,max_scale,debug}`;
- `Viewport.dynamic_resolution_enabled` / `_target_fps` / `_min_scale` / `_max_scale` properties,
  the matching `RenderingServer.viewport_set_dynamic_resolution_*` setters and the readback
  `RenderingServer.viewport_get_dynamic_resolution_scale()` / `Viewport.get_dynamic_resolution_scale()`
  (`rendering_server{,_default}.{h,cpp}`, `scene/main/viewport.{h,cpp}`, docs XML);
- the governor in `servers/rendering/renderer_viewport.{h,cpp}`: **ceiling =
  `dynamic_resolution_max_scale` (default 1.0) and the start is always the ceiling**; the
  Resolution Scale preset is ignored while it is enabled; explicit-target mode (steps down when the
  target is missed, holds otherwise); auto mode = behavioural VSync-cap calibration (mean floor
  probe + median binary-search probes) followed by a 10-frame median control loop (3-poll downstep,
  6-poll up-probe with revert/back-off); `[DR]` debug lines with
  `state/cap/ceil/lo/hi/poll/over/good/upbackoff`;
- `servers/rendering/renderer_rd/effects/maba.{h,cpp}` + `render_forward_clustered.{h,cpp}`:
  scale-only render-buffer reconfigurations reclaim the MABA context, so the output-resolution
  temporal history is preserved across dynamic-resolution steps (`first_frame=0`) instead of reset.

Bundle: `0005` sizes are in the environment snapshot in `WEBGPU_HANDOFF.md` (layer list unchanged at
172 paths), `0006` unchanged. The fast-godot repo ships the demo side
(`docs/tps_adaptive_resolution.patch`: TPS Settings Dynamic Resolution + Dynamic Min Scale rows with the
Resolution Scale presets disabled while dynamic resolution is on, the on-screen debug overlay showing
the current adapted render scale with the other stats, bench `dscale=` stats, bench hooks and project
defaults). Round-trip and native/WebGPU verification results are recorded in
`WEBGPU_HANDOFF.md` and `MABA_UPSCALER.md` for the 2026-12-02 artifact cycle.

## 2026-12-02: dynamic-resolution target = measured display refresh (over-budget fix)

Auto-mode dynamic resolution used the **floor-probe mean** as the VSync cap: it calibrated by
measuring 60 presented intervals at the `min_scale` floor and treated that mean as the target. That
is only the VSync interval when the floor scale actually holds VSync. When the frame is bounded by
something other than the internal scale — e.g. the MABA resolve/present passes at a 5K or 1440p
output — the floor mean is the **bottleneck interval**, so the loop settled below VSync while the
scale stayed above `min_scale` (measured on the TPS demo at 2560x1440: cap 6.44 ms instead of
6.06 ms, scale held ~0.39 at ~157 fps on a 165 Hz display instead of walking to the 0.30 floor; the
same mechanism could keep 5K above the floor).

Fix (all `0005`, `servers/rendering/renderer_viewport.{h,cpp}`):

- the auto target is the **display refresh period** (`DisplayServer::screen_get_refresh_rate()` for
  the viewport's screen), queried every 30 frames; the floor probe still runs and the report is
  validated against it (a presented interval can never be faster than VSync, so a report that
  contradicts the floor measurement is ignored and the behavioural mean is used — this also covers
  the web display server, which returns the failure constant);
- a change of more than ~5 % in the reported period re-calibrates, so moving the window to another
  screen/refresh mode re-learns;
- unchanged: 1 % ladder 0.30..1.00, ceiling start, mean floor probe + median binary-search probes to
  pick the starting rung, 10-frame median control poll (3 over polls → down; 6 at-cap polls →
  up-probe with revert/back-off). `[DR]` debug lines now print `cap=…(display|measured)` and
  `refresh=…`.

Verified (native Metal, M5, 165 Hz, TPS demo, `--bench-phases=0.375:6 --bench-dr=1
--bench-drmin=0.30`):

- **5120x2880 fullscreen:** cap 6.06 ms (display), floor-probe mean 13.0 ms — every median probe
  fails and the controller **holds `min_scale` 0.30** at ~77 fps (the 5K output passes are the
  bottleneck), 0 GPU-validation errors;
- **2560x1440 windowed:** cap 6.06 ms (display), floor mean 6.85 ms — the search converges to rung
  −20 and the loop **holds 0.30** at ~151 fps (pre-fix it held ~0.39 at ~157 fps);
- **1920x1080 windowed:** the search finds rung 15 (0.64), the loop up-probes to ~0.65 and holds the
  165 Hz cap (median poll 6.13 ms);
- **1280x720 windowed with GI/shadows off:** the search finds rung 29 (0.78), the loop climbs to
  ~0.81–0.82 and holds the cap.
- Web now measures the display refresh rate from the requestAnimationFrame cadence at startup (see
  the next section); the behavioural fallback remains for when that probe has no value.
  Bundle/artifact sizes and hashes are in the environment snapshot in `WEBGPU_HANDOFF.md`.

## 2026-12-02: web refresh-rate probe (rAF cadence -> screen_get_refresh_rate)

> **Superseded 2026-12-03.** The estimator described in this section (24 startup samples, fastest
> quartile, ±10 % corroboration) overestimated real refresh rates by 1–8 % (167–178 Hz on a 165 Hz
> display); it was replaced by the one-second-window maximum-output probe — see the next section.

The web build still used the behavioural floor-probe cap because browsers expose no display
refresh-rate API. Checked explicitly on Chrome 158: **WebGPU has no presentation-timing surface** —
`GPUAdapter` exposes only `features`/`limits`/`info`/`requestDevice`, `GPUDevice` has no timing
members, `GPUCanvasContext` only `configure`/`getCurrentTexture`/`getConfiguration`/`unconfigure`,
and none of them carry present/refresh information; `screen.refreshRate` and `screen.hz` are
undefined, the Frame Timing API is absent, and the `system.display` extension API is not available
to web pages. The only observable signal is the `requestAnimationFrame` cadence, so the HTML shell
now measures it at startup and feeds it to the engine.

- **`0003` (web):** `platform/web/js/engine/engine.js` gets a startup probe that samples 24 rAF
  timestamp deltas while the wasm is loading (before the engine renders), filters stalls, and
  publishes the refresh period on the page global. A tight cadence uses the median; a coalesced
  cadence uses the median of the lowest quartile (the fastest cadence is the refresh interval). The
  estimate is corroborated: the samples must sit near integer multiples of the period (VSync
  quantises rAF timestamps), otherwise nothing is published and the engine keeps the behavioural
  calibration. The value is published as `globalThis['__fastGodotDisplayRefreshMs']` so closure
  compilation cannot rename it.
  `platform/web/js/libs/library_godot_display.js` (added to the layer list, 18 -> 19 paths) gains
  `godot_js_display_refresh_rate_get()` returning the measured rate in whole Hz (0 until known), and
  `platform/web/display_server_web.cpp` `screen_get_refresh_rate()` returns it when non-zero
  (otherwise `SCREEN_REFRESH_RATE_FALLBACK`, so the engine keeps its behavioural calibration).
- The renderer needs no web-specific change: it already prefers a reported refresh rate and
  validates it against the floor probe (see `WEBGPU_HANDOFF.md`).
- **Verified:** a 14-case estimator unit test (60/120/144/165 Hz clean, coalesced/missed-frame
  cadences, load stalls, hidden tab, a jittery non-VSync cadence that must be rejected); headless
  Chrome 158 at a 60 Hz rAF: `[DR] … cap=16.67ms(display) refresh=16.67ms`, `dscale=1.00`, 0
  GPU-validation/SPIR-V errors; a synthetic monotonically-quantised 165 Hz rAF cadence (index.html
  shim) gives `refresh=6.06ms` / `cap=6.06ms(display)`.
- Bundle: `0003` 52,689 -> **58,216 B**, layer paths 18 -> 19; 1,814 changed files / 1,818-path
  union / 0 uncovered; all 8 patches round-trip byte-identically.

## 2026-12-03: accurate web refresh-rate measurement (1 s windows, maximum output)

`DisplayServer.screen_get_refresh_rate()` on the web returned an overestimated refresh rate: the
2026-12-02 probe took 24 rAF deltas and used the fastest cadence (median of the lowest quartile)
with a ±10 % corroboration, so a 165 Hz display was reported as 167–178 Hz (5.6–6.0 ms). That
tightened the dynamic-resolution VSync target by up to 8 % and made the demo's
`print(DisplayServer.screen_get_refresh_rate())` show the wrong value.

`platform/web/js/engine/engine.js` now measures in **one-second windows**: for each window the
output is `intervals * 1000 / span`, where the base interval is the window's median delta and every
delta is divided by its nearest whole multiple (a coalesced frame spans two or more intervals, so a
busy main thread cannot bias the rate). Timestamp jitter cancels over the full second and missed
frames can only make a window slower, so the published period (ms) is the **highest window output**
observed over up to six windows / 8 s; the shell then stops and leaves the value in
`globalThis['__fastGodotDisplayRefreshMs']`, which `library_godot_display.js` exposes as whole Hz
(`Math.round(1000/ms)`). No table of known refresh rates is involved — the value is a calculation
from the measured timings. The window restarts after a ≥250 ms gap (hidden/throttled tab) and
values outside 1–1000 Hz are discarded.

Verified in the owner's Brave on the 165 Hz display (2026-12-03): the shell publishes
`__fastGodotDisplayRefreshMs = 6.060606… ms`, `DisplayServer.screen_get_refresh_rate()` returns
**165.0**, and the dynamic-resolution target reads `6.06ms(165 Hz vsync)` (0 GPU-validation
errors). A regression test that drives the real probe code with scripted rAF timestamps (the real
captures plus 59.94/60/75/90/120/144/165/240 Hz cadences, timestamp jitter, coalesced frames,
120–300 ms main-thread stalls and a hidden tab) passes, including the reported failure mode
(fast+compensating startup deltas) which now yields 165.

Bundle: `0003` 58,216 -> **59,400 B**, `0005` 6,132,796 -> **6,132,883 B** (a stale `renderer_viewport.h` comment was
folded in), later **6,133,012 B** after the docs-only class-reference fix, then **6,081,264 B** after the
2026-12-03 engine dynamic-resolution removal; 1,814 changed files / 1,818-path union / 0 uncovered; all 8 patches round-trip byte-identically from a pristine `7c97c29779` checkout.

## 2026-12-03: dynamic-resolution controller replaced by a direct port of the upstream MABA design

> **Superseded in part.** The `MabaUpdateDynamic()` port in this section is current, but its
> engine-side wrapper (ceiling start, engine calibration/floor probe, explicit-FPS-only target) was
> replaced later the same day by the upstream-faithful wrapper (Balanced 0.59 start, 0.35..1.00
> ladder, display-VSync default target) — see "dynamic resolution re-aligned to the upstream MABA
> wrapper" below. The controller and GPU-only timing input described here are unchanged.

Our reworked controllers (poll/median loop, then per-frame 1 % steps, then computed jumps) are
replaced by a **direct port of the upstream MABA Upscaler 3 dynamic controller**
(`MabaUpdateDynamic()` in
[`src/maba_upscaler.h`](https://github.com/MABA-Studios321/MABA-Upscaler-3/blob/2e4b7c4/src/maba_upscaler.h),
Apache-2.0, Copyright 2026 MABA Studios; the same algorithm the addon's
`Maba3Controller` GDScript, Unity `MabaController` and Unreal `MabaController` ports implement). The
engine code is line-for-line apart from the rung/percent helper names.

- **Input**: upstream's recommended **GPU-only frame time** (`MabaBeginFrameGpu`). The engine
  enables the viewport render-time measurement (`RENDER_TIMESTAMP` `vp_begin`/`vp_end`) while
  dynamic resolution runs, so the controller sees GPU headroom even when VSync caps the presented
  interval. Without timestamp queries (the WebGPU driver disables them) the presented interval is
  used instead — upstream's `MabaBeginFrame()` mode. A frame time of 0 or >1000 ms is ignored.
- **Smoothing**: EMA weight 0.1 of the frame time.
- **Down**: 20 consecutive frames with `avg > target * 1.02` step the scale down **one 1 % rung**
  (if a step-up probe is on trial, back to the probe's starting rung in one step) and reset the
  smoothed time to the target.
- **Up**: after 180 good frames, probe up — always ≥1 rung, and more only when
  `avg * (pct_high / pct_now)²` still fits in **90 %** of the budget, at most **16 rungs**. A probe
  that goes over budget reverts the whole step and **doubles** the wait (cap **3600** good frames);
  **300** good frames prove a step up and halve the wait back towards 180. This is upstream's
  anti-oscillation design: fast multi-rung recovery when the GPU is far under budget, conservative
  1 % steps down, exponentially rarer probes near the limit.
- **Target**: the VSync interval (measured display refresh rate when reported, behavioural floor
  probe otherwise) in auto mode, or `1000 / dynamic_resolution_target_fps` when an explicit FPS
  target is set (that mode now runs the same bidirectional controller; it is no longer
  downscale-only). Calibration still seeds the starting rung from the ceiling measurement.
- The start is still the configured ceiling (`max_scale`, 1.0 by default), per the engine's
  contract; upstream's addon starts Dynamic at Balanced (0.59) because it has no refresh-target
  calibration.

**Verified** (native Metal, M5, 165 Hz, TPS demo, `--bench-dr=1 --bench-drmin=0.30`, GPU-timer
input active): 1280x720 light → holds **1.00**, **165.0 fps**; 1920x1080 → calibration seeds 0.71,
controller climbs to **0.78 after 10 s** (GPU time ~5.9 ms vs 6.06 ms budget → little multi-rung
headroom) at **165.0 fps**; 2560x1440 → calibration fast path to the **0.30** floor, holds at
152.6 fps (output-bound), 0 GPU-validation errors. Web (headless Chrome 158, 60 Hz cap) then used the
presented-interval fallback and held the cap with 0 GPU/SPIR-V errors. (The engine wrapper described
in this section — calibration/floor probe, display-refresh targeting, ceiling start — was later
replaced by the faithful upstream wrapper; see the re-alignment section below, and the GPU-time
section for the timing input.) Bundle: `0005` 6,149,063 -> **6,147,478 B**; all 8 patches round-trip
byte-identically.

## 2026-12-03: dynamic resolution re-aligned to the upstream MABA wrapper (supersedes the earlier wrapper)

The engine governor was re-aligned from our engine-specific wrapper to the upstream MABA Upscaler 3
reference (commit `2e4b7c4`): `MabaUpdateDynamic()` stays line-for-line, and the wrapper now follows
the reference's integrations (`MabaSetMode`/`MabaSetScaleRange`/`MabaSetTargetFps`):
the ladder is the upstream **0.35..1.00** ladder in 1 % rungs (`MabaRungPercent()`; floor rung -15,
not our -20/0.30), Dynamic starts at the upstream **Balanced rung 10 (scale 0.59)** clamped into
`[min_scale, max_scale]` (not at the ceiling), the target defaults to the display's **VSync
interval** (queried from the display server, re-queried periodically, 60 Hz fallback; the web display
server reports the rAF cadence measured at startup), an explicit FPS budget is opt-in
(`target_fps > 1`), and changing the target or range resets the controller counters exactly like the
reference (the rung is kept). Our startup calibration/floor-probe and the 1.0-ceiling start were removed. The
GPU-only timing input was kept (native timestamp queries; WebGPU driver queue-completion wall clock;
presented-interval fallback when neither exists), so native and WebGPU run the same controller with
the same decisions. The engine class-reference XML descriptions for the dynamic-resolution surface
were rewritten to this contract (they previously described the downscale-only wrapper).

Verified with the TPS demo (`--bench-dr=1 --bench-drmin=0.35`, default VSync target) on both
backends: native Metal (165 Hz) starts at rung 10/0.59 with target `6.06ms(165Hz vsync)` and GPU time
3-5 ms, then climbs 10→26 (+16) → 42 (+16) → 51 (+9) to 1.00 and holds 165 fps; WebGPU (Chrome
158/Dawn-Metal, 60 Hz) starts identically with target `16.67ms(60Hz vsync)` and climbs
10→9→8 (shader-compile hitches) → 24 (+16) → 40 (+16) → 51 (+11) to 1.00 at 60 fps, measured GPU
time 8-9 ms, 0 GPU-validation errors. The TPS demo was updated for the faithful contract (Dynamic Min
Scale presets 0.35/0.50/0.70/1.00, VSync target display, no forced native preset).

Bundle: `0005` 6,149,584 → **6,132,796 B**; 1,814 changed files / 1,818-path union / 0 uncovered;
all 8 patches round-trip byte-identically from a pristine `7c97c29779` checkout.

A cleanup pass removed the iteration leftovers: the now-unused `_dr_set_rung()` helper and
`dr_last_debug_usec` field are gone, the stale "starts at the ceiling / explicit 60 FPS budget"
comments were rewritten, and the WebGPU GPU-time measurement was folded into the existing fence
work-done callback (no per-frame sample allocation or second `onSubmittedWorkDone` registration).
The remaining driver warnings in the touched file were fixed too (two dangling `CharString` debug
names held via a local, and the dead `_dbg_clears` counter removed; `_spv_to_wgsl_cache_hits` is
`[[maybe_unused]]` because it only feeds a compile-time-disabled diagnostic).

## 2026-12-03: WebGPU dynamic resolution gets a real GPU-time source (native-like up-probes)

> **Historical numbers, current mechanism.** The verification figures in this section are from the
> pre-re-alignment build (0.30 ladder floor, `target=16.67ms(display)` label). The timing input it
> describes is current; the per-frame sample arming it originally used was later folded into the
> existing fence work-done callback (see the cleanup note above).

The controller's timing input is GPU-only frame time (upstream `MabaBeginFrameGpu`): a VSync-capped
presented interval cannot show headroom, so with the previous fallback the WebGPU governor probed
only one 1 % rung per ~5 s (`gpu=0.00ms`). GPU timestamp queries are unusable on normal web pages:
Chrome 158 advertises `timestamp-query` but has no `GPUCommandEncoder.writeTimestamp` (pass-level
writes need `chromium-experimental-timestamp-query-inside-passes`; the standard method only appears
with `--enable-unsafe-webgpu` — verified working there). The driver instead measures each frame's GPU
work wall-clock time: the frame's single `wgpuQueueSubmit` is timed from its submit timestamp until
`wgpuQueueOnSubmittedWorkDone` resolves, and the driver stores the difference in
`RenderingDeviceDriverWebGPU::_set_last_frame_gpu_time_usec()` from the existing fence work-done
callback (~0.5-1 ms idle and tracks load — 1.0 ms idle → 6.8 ms under a heavy dispatch in a 60 Hz rAF
loop; the cleanup pass removed the original per-frame sample arming), exposed through
`RenderingDeviceDriver::get_last_frame_gpu_time_usec()` /
`RenderingDevice::get_last_frame_gpu_time_usec()`, and consumed by `RendererViewport::_dr_update()`
only when timestamp queries report nothing (every other driver returns 0 → native behaviour unchanged;
a driver with neither timing source still uses the presented interval). Files: the WebGPU driver
(`0004`) + `rendering_device{,_driver}.{h,cpp}`, `renderer_viewport.cpp` (`0005`).

Verified on a scratch TPS Forward+ export of this stack (Chrome 158 headless, WebGPU/Dawn-Metal,
60 Hz): at 1280x720 `[DR] … gpu=7.7-10.1ms` against `target=16.67ms(display)`; after a forced
down-phase the governor climbed **0.63 → 0.79 → 0.95 → 1.00 in ~20 s** in multi-rung probes (16 rungs
at a time — the upstream headroom prediction, as on native) instead of the old 1 %-per-~5 s crawl,
with 0 GPU-validation errors. At 3840x2160 the frame is output-bound (~17-22 ms of GPU time at every
internal scale): it steps down and holds the 0.30 floor, with up-probes reverting at the margin
(back-off 360) — the native output-bound behaviour.

Bundle: `0004` 952,086 → **956,234 B**, `0005` 6,147,478 → **6,149,584 B**; 1,814 changed files /
1,818-path union / 0 uncovered; all 8 patches round-trip byte-identically from a pristine
`7c97c29779` checkout (`/tmp/fg-verify/roundtrip.sh --from-scratch`). The published site was refreshed
with this build at 10:38 (`index.wasm` 50,898,673 B sha256 `dadac28f…`; the PCK is unchanged); the
staged editor and web-template zips are still pre-change and their refresh is pending.

## 2026-12-02: MABA 3 temporal upscaler added as a first-class 3D scaling mode (mode 6)

The MABA Upscaler 3 temporal super-resolution resolve
(https://github.com/MABA-Studios321/MABA-Upscaler-3, Apache-2.0, Copyright 2026
MABA Studios) is now **part of the engine**, not an addon: a new
`VIEWPORT_SCALING_3D_MODE_MABA = 6` / `Viewport.SCALING_3D_MODE_MABA` appended after
`NEAREST` (so old saved project values keep their meaning; `SCALING_3D_MODE_MAX` = 7) and
classified as a **temporal** scaling mode, so it reuses the engine's temporal jitter,
motion-vector requirement and FSR2-style pre-tonemap upscale slot. It runs on native
Vulkan/Metal **and** the WebGPU backend (the WebGPU driver needed no changes: the effect
is fragment-only with three render targets and a 48-byte push constant, all handled by
the existing SPIR-V→WGSL path). Contract, constants, limits and verification numbers:
`docs/MABA_UPSCALER.md`; A/B scene: `demos/maba_parity/`.

- **`0005` (engine/renderer): 6,022,524 → 6,074,479 B** (layer list 164 → 169 paths).
  New `servers/rendering/renderer_rd/effects/maba.{h,cpp}` and
  `shaders/effects/maba_tsr_{resolve,present}.glsl`; `SCALE_MABA` seam +
  `ensure_maba()` context lifecycle in `render_forward_clustered.{h,cpp}` (the effect and
  the motion-vector store are created lazily, so projects that never select the mode pay
  no shader-compilation cost); `use_upscaled_texture` includes MABA; viewport
  availability/fallbacks, the render-size switch and the Forward+ gate; enum value +
  TEMPORAL classification + Viewport/project-setting hints; `doc/classes/{Viewport,
  RenderingServer,ProjectSettings}.xml`. Motion vectors: the existing
  `MotionVectorsStore` (previously MetalFX-temporal-only, now also used by MABA) fills
  camera-derived motion for static pixels before the motion pass renders moving objects,
  so the resolve uses real per-pixel `prev_uv - cur_uv` velocity, not the addon's
  camera-only reprojection.
- **`0006` (thirdparty): 15,133,768 → 15,147,616 B** (layer list 1,217 → 1,220 paths):
  `thirdparty/maba_upscaler/{LICENSE,NOTICE,README.md}` (Apache-2.0; the temporal resolve
  contains no FSR 2 code and the upstream EASU/FSR 1.0-derived spatial path is not
  included) and its `thirdparty/README.md` entry.
- `0001` 506,374, `0002` 203,698, `0003` 52,689, `0004` 952,086, `0007` 3,543,676,
  `0099` 78,585 B (unchanged). Round-trip verification: `tools/apply.sh` applies the
  regenerated bundle to a pristine `7c97c29779` checkout and re-diffing every layer
  reproduces all 8 patches **byte-identically** (`/tmp/fg-verify/roundtrip.sh
  --from-scratch`); 1,810 changed files are covered by the 1,814-path layer union (0
  uncovered, 4 layer paths unmodified).
- Verification (Apple M5): native Metal and Chrome 158/Dawn-Metal both run the mode with
  0 GPU-validation/SPIR-V→WGSL errors at 59-60 fps; the native and WebGPU images are
  **74.8 dB PSNR apart at scale 0.59** (0.000 % pixels > 2/255, versus 27.3 dB for FSR 2
  and 43.7 dB for FSR 1 on the same scene) and the quality vs a 2× supersampled reference
  is 23.99 dB static / 22.74 dB motion (bilinear 21.63 / 21.74, FSR 1 21.81 / 22.00,
  native FSR 2 26.79 / 23.10). FSR 1, FSR 2 and bilinear are unchanged. Full numbers and
  the repro recipe are in `docs/MABA_UPSCALER.md`.

## 2026-12-02: pmndrs Spatial upscaler (mode 6) removed

The remaining pmndrs upscaler (EASU + RCAS spatial, mode 6) was removed in a
follow-up step, so the stack has no pmndrs code: the `PmndrsSpatial` effect and
its WGSL/SPIR-V modules, the mode-6 enum value (`SCALING_3D_MODE_MAX` was 6 again
at this point: the MABA 3 temporal upscaler was added as mode 6 later the same
day, so the current value is 7), doc XMLs and property-hint strings updated, the
spatial-upscaler seam in
`renderer_scene_render_rd.{h,cpp}` / `renderer_viewport.cpp` /
`rendering_server_enums.h`, the `tools/pmndrs_wgsl_to_spirv` generator and the
TPS demo's "pmndrs Spatial" Settings entry are gone. Bilinear, nearest, FSR 1,
FSR 2 and MetalFX are unchanged; the raw-WGSL compute path stays as generic
WebGPU driver infrastructure.

- `0005`: **6,145,463 -> 6,022,524 B** (layer list 168 -> 164 paths).
- `0007`: **3,558,926 -> 3,543,676 B** (layer list 257 -> 251 paths).
- `0004` unchanged (952,086 B). Round-trip verification repeated: all 8 patches
  byte-identical from a pristine `7c97c29779` checkout. Editor, templates and the
  published site rebuilt and re-verified (60 fps, 0 errors, FSR 1 works, Settings
  has no pmndrs entries, no pmndrs symbols in the wasm).

## 2026-12-02: pmndrs temporal upscaler (mode 7) removed

At the owner's request the provisional pmndrs temporal upscaler was removed from
the stack. The bundle no longer contains the `PmndrsTemporal` effect, its five
vendored WGSL modules or the temporal SPIR-V blobs, the
`PMNDRS_TEMPORAL` enum value (mode 7; `SCALING_3D_MODE_MAX` is 7 again), the
`rendering/pmndrs_temporal/*` settings, or the FSR2-slot seam in
`render_forward_clustered.cpp` / `renderer_viewport.cpp` /
`renderer_scene_render_rd.cpp`. (pmndrs Spatial mode 6 was removed in a
follow-up step, see the next section; FSR/MetalFX modes are unchanged.)

- `0004` (webgpu driver): **952,254 -> 952,086 B** — the temporal-specific
  raw-WGSL sample-type / depth-view comments were the only WebGPU change; the
  driver mechanisms themselves stay (pmndrs Spatial uses the raw-WGSL path).
- `0005` (engine/renderer): **6,592,696 -> 6,145,463 B** — effect files deleted
  (3 paths removed from the layer list, which is now 168 paths), enum/seam and
  project settings removed, `pmndrs_upscaler_spirv.h` regenerated spatial-only
  (62,325 B).
- `0007` (tools/docs): **3,558,999 -> 3,558,926 B** — `tools/pmndrs_wgsl_to_spirv`
  no longer extracts the temporal WGSL header.
- Round-trip verification repeated (2026-12-02): all 8 patches byte-identical
  from a pristine `7c97c29779` checkout. Editor, both web templates and the
  published TPS site rebuilt; verified on the rebuilt site (60.0 fps, 0 errors,
  pmndrs Spatial mode 6 still runs, Settings has no temporal button, no
  `pmndrs_temporal` symbols left in the wasm). The demo-side removal is
  documented as `docs/tps_pmndrs_temporal_removed.patch` (the pmndrs-temporal
  review-button patch was deleted, as were the two temporal research docs).

## 2026-12-02: WebGPU positional shadow-atlas fix (multi-light spot/omni shadows)

WebGPU render passes have no render area, so a `loadOp = Clear` clears the whole
attachment. The positional shadow atlas renders one cell per light/pass and the
renderer cleared on every pass, wiping every earlier light's shadow cell (only
the last positional light survived; OmniLight3D unshadowed entirely), which the
per-light verification never caught because a one-light scene only has one pass.
The WebGPU driver also never reported the forced dual-paraboloid omni path as
"used", so no DP shadow pipeline was precompiled.

- `0004` (webgpu driver): **951,946 -> 952,254 B** — new driver trait
  `API_TRAIT_RENDER_PASS_REGION_CLEAR_UNSUPPORTED` (WebGPU returns 1).
- `0005` (engine/renderer): **6,589,441 -> 6,592,696 B** —
  `RenderingDevice::render_pass_region_clear_supported()`,
  `RenderForwardClustered::_render_shadows()` only requests a positional-pass
  clear on backends that support region clears (first pass still clears the
  whole atlas), and `LightStorage` marks/coerces the dual-paraboloid path when
  the driver forces DP so the DP shadow pipelines are compiled.
- Verification and hashes: see `WEBGPU_HANDOFF.md` 2026-12-02 "WebGPU positional
  shadow fix". Round-trip re-verified byte-identical; editor/templates/site
  rebuilt 2026-12-02 11:29-11:34 (`BUILD.txt` refreshed). Owner browser check of
  in-level shadows on the published site passed 2026-12-02.

## 2026-12-02 (round 7): VoxelGI multi-instance bindings

WebGPU lowers shader descriptor arrays to a single binding, so `texture3D
voxel_gi_textures[8]` (scene `scene_forward_gi_inc.glsl`, GI compute `gi.glsl`,
volumetric fog `volumetric_fog_process.glsl`) silently made every runtime-indexed
access read element 0. The bundle now carries a driver API trait
(`API_TRAIT_TEXTURE_BINDING_ARRAYS_UNSUPPORTED`, reported by the WebGPU driver only),
`RenderingDevice::texture_binding_arrays_supported()`, a
`VOXEL_GI_PER_INSTANCE_BINDINGS` shader variant with eight single bindings + switch
helpers, and the matching four uniform-set sites (scene set with/without instances,
GI `process_gi`, volumetric fog). The `0005` layer list also gained the previously
unlisted `servers/rendering/renderer_rd/shaders/scene_forward_gi_inc.glsl`.

Patch sizes: `0004` **951,946 B** (+423), `0005` **6,589,441 B** (+23,762, the
latest delta being the creation-relative `[GIPAR]` snapshot frames in `gi.cpp`);
other layers unchanged. Round-trip verification repeated (2026-12-02): `tools/apply.sh`
applies the bundle cleanly to a pristine `7c97c29779` worktree (`/tmp/verify-r7`),
re-diffing every layer reproduces all 8 patches **byte-identically**, and the applied
tree equals the `/tmp/godot48-rc1` build tree (rsync `--checksum` dry run: 0
differences).
