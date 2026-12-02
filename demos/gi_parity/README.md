# Fast Godot GI parity scene (`demos/gi_parity`)

A deliberately tiny, deterministic Godot 4.8 project used to A/B the **SDFGI /
VoxelGI 3D-storage paths of the native Metal driver vs. the WebGPU driver**
(`drivers/webgpu/`).  The primary comparison is the engine-side `[GIPAR]` readback
dumps (added by the lead in `servers/rendering/renderer_rd/environment/gi.cpp`);
screenshots are only an eyeball check.

Everything is generated from primitives at startup (`BoxMesh` / `CylinderMesh` /
`SphereMesh` + `StandardMaterial3D`).  There are **no imported assets, no sky,
no fog, no SSAO/SSIL/SSR, no glow and no moving objects**, and the camera is
fixed, so both drivers render the exact same frame at every frame number.

## Files

| file | purpose |
| --- | --- |
| `project.godot` | forward_plus on both platforms, fixed 1280x720 window, `rendering/gi/parity_debug=true`, `rendering/gi/parity_light_frame=180`, `rendering/global_illumination/voxel_gi/quality=1` (HIGH: exercises the 45-degree cone trace path), no physics |
| `main.tscn` | one `Node3D` with `main.gd` (the whole scene is procedural) |
| `main.gd` | builds room/props/lights/camera/VoxelGI, selects the GI mode before frame 1, prints `[PARITY]` lines, screenshots, quits |
| `run_native.sh` | runs the Fast Godot app (`--rendering-method forward_plus --rendering-driver metal --resolution 1280x720`), tees to `logs/` |
| `export_presets.cfg` | single `"HTML5 Fast"` preset (Grit, threads, `export_path="exports/web/index.html"`) |
| `voxelgi_baked.res` | pre-baked `VoxelGIData` for the VoxelGI comparison (see below) |
| `.gitignore` | `.godot/`, `exports/`, `logs/` |

## Scene

* Enclosed 16 x 6 x 16 m room (0.2 m walls): grey floor/ceiling, red `-X` wall,
  blue `-Z` wall, green `+Z` wall, orange `+X` wall split around a 2.4 x 3.2 m
  doorway so the directional light reaches the interior.
* 3 interior boxes with very different albedo (white / near-black / saturated
  blue), one cylinder pedestal + sphere, one emissive ceiling panel
  (`emission_energy_multiplier = 4`).
* One shadow-casting `DirectionalLight3D` (sun, angled through the doorway) and
  two shadowless `OmniLight3D`s (warm + cool).  Omni shadows are off on purpose:
  they would add an unrelated shadow-format variable to the comparison.
* `WorldEnvironment`: filmic tonemap (`tonemap_white = 6`), no ambient light, no
  reflections, **SDFGI enabled** with `cascades=4`, `min_cell_size=0.25`,
  `energy=1`, `bounce_feedback=0.33`, `use_occlusion=true`,
  `read_sky_light=true`, `y_scale=100%`; `ssao/ssil/ssr/glow/fog/volumetric_fog`
  all disabled.
* One `VoxelGI` (16 x 6 x 16 m, subdiv 128) covering the room, **hidden**
  (= disabled) until the `voxelgi` mode runs `VoxelGI.bake()` in `_ready()`.
  `VoxelGI` has no `enabled` property in 4.8; hiding the node is the documented
  way to disable it.

`min_cell_size = 0.25` is deliberately only slightly larger than the 0.2 m walls
so the classic “short SDF distance → light leaks / over-brightening” failure mode
shows up, while the 16 m room still spans ~64 of cascade 0’s 128 voxels per axis
(`y_scale=100%`) so the `[GIPAR]` per-slice dumps have real signal.

## Modes

`gi=<mode>` is applied in `_ready()`, i.e. **before the first frame**:

| mode | meaning |
| --- | --- |
| `sdfgi` | `Environment.sdfgi_enabled = true` (the parity target) |
| `voxelgi` | SDFGI off; `VoxelGI.bake()` runs synchronously at startup (CPU bake, prints `bake BEGIN` / `bake END` with `duration_ms`), then the probe is made visible |
| `lightmap` | no GI at all; no `LightmapGI` data exists in this project — no-GI baseline that still keeps a `VoxelGI` node (hidden, no data) in the tree |
| `none` | no GI at all **and** the `VoxelGI` node is removed from the tree — pristine baseline |

`lightmap` and `none` are both GI-off baselines; the difference is whether GI
nodes exist in the tree at all.  Both are expected to produce no `[GIPAR]` lines.

## Options

Read from `OS.get_cmdline_user_args()` (native, after `--`) and from
`window.location.search` (web, through the `JavaScriptBridge` singleton), as
generic `key=value` pairs:

| key | default | notes |
| --- | --- | --- |
| `gi` | `sdfgi` | `sdfgi` \| `voxelgi` \| `lightmap` \| `none` |
| `frames` | `240` | frame count at which the run stops/screenshots/quits |
| `quit` | `1` native, `0` web | web runs stay alive so the harness can screenshot/poll |
| `tag` | `native` / `web` | used in the screenshot filename and log lines |
| `size` | `1280x720` | native window size override (web: canvas controls it) |
| `shot` | `1` native, `0` web | save `user://parity_<gi>_<tag>.png` of the last rendered frame |
| `sdfgi_cascades` | `4` | SDFGI variable isolation |
| `sdfgi_min_cell_size` | `0.25` | " |
| `sdfgi_energy` | `1.0` | " |
| `sdfgi_bounce_feedback` | `0.33` | " |
| `sdfgi_use_occlusion` | `1` | " |
| `sdfgi_read_sky_light` | `1` | " |
| `sdfgi_normal_bias` | `1.1` | " |
| `sdfgi_probe_bias` | `1.1` | " |
| `sdfgi_y_scale` | `2` | 0 = 50 %, 1 = 75 %, 2 = 100 % |
| `lights` | `all` | `all` \| `sun` \| `omni` \| `emissive`: which lights are added (isolates direct-light contributions) |
| `voxelgi_data` | `res://voxelgi_baked.res` | `VoxelGIData` resource loaded instead of baking |
| `voxelgi_data2` | `res://voxelgi_baked2.res` | second probe's baked resource (used by `voxelgi_probes=2`) |
| `voxelgi_probes` | `1` | `1` or `2`: adds a second, independently baked VoxelGI instance (7×5×7 m, subdiv 64) to exercise multi-instance rendering |
| `force_bake` | `0` | ignore the resource and bake natively |
| `save_bake` | `0` | write the bake result to `voxelgi_data` (`err=0` on success) |

Example:

```bash
./run_native.sh sdfgi frames=240 sdfgi_bounce_feedback=0 sdfgi_min_cell_size=0.5
```

### VoxelGI on WebGPU uses the pre-baked resource

`VoxelGI.bake()` is a CPU-side runtime path: it calls `Mesh.surface_get_arrays()`
for every mesh inside the probe, which on this renderer ends in
`MeshStorage::mesh_get_surface()` -> `RD::buffer_get_data()` of the vertex/index
buffers. On WebGPU that readback is asynchronous, so the first call returns empty
data and the bake aborts (or crashes). Baked VoxelGI data is normally produced in
the editor and shipped as a `VoxelGIData` resource, which is exactly what the web
comparison uses:

```bash
# once, natively (bake + save into the project):
./run_native.sh voxelgi frames=2 force_bake=1 save_bake=1
# later, both platforms load voxelgi_baked.res and only run the GPU-side
# fill/mipmap/cone-trace path:
./run_native.sh voxelgi frames=120
npx --yes serve-coop exports/web ...   # or tools/webgpu_harness
```

The baked resource also makes the native vs web comparison exact: both drivers
load the same bytes instead of baking independently.  `voxelgi_baked2.res` is the
second probe's bake used by `voxelgi_probes=2` (multi-instance test); regenerate both
with `frames=2 force_bake=1 save_bake=1 voxelgi_probes=2`.

## Output contract (`[PARITY]` lines)

```
[PARITY] init driver=metal method=forward_plus adapter=Apple M5 (Apple9) vendor=Apple
[PARITY] voxelgi bake BEGIN t_ms=... size=(16.0, 6.0, 16.0) subdiv=1
[PARITY] voxelgi bake END   t_ms=... duration_ms=40 ok=true bounds=[...] octree_size=(128.0, 64.0, 128.0)
[PARITY] ready gi=sdfgi frames=240 quit=1 tag=native viewport=1280x720 meshes=14 lights=3 scene_digest=<md5> voxelgi_baked=false bake_ms=-1
[PARITY] sdfgi cascades=4 min_cell_size=0.250 energy=1.000 bounce_feedback=0.330 occlusion=1 read_sky_light=1 normal_bias=1.100 probe_bias=1.100 y_scale=2
[PARITY] frame=1   gi=sdfgi driver=metal adapter=Apple M5 (Apple9)
[PARITY] frame=60  gi=sdfgi driver=metal adapter=Apple M5 (Apple9)   # every 60 frames
[PARITY] shot file=.../parity_sdfgi_native.png err=0 size=1280x720
[PARITY] final frame=240 gi=sdfgi driver=metal adapter=Apple M5 (Apple9)
[PARITY] quit frame=240 gi=sdfgi
```

`scene_digest` is an md5 over every mesh transform/size/material and every
light/camera parameter, so native and web logs can prove they ran the same
scene.  The engine-side dump lines are `[GIPAR] ...` (see the lead's changes).

## Run natively (Metal)

```bash
cd demos/gi_parity
./run_native.sh sdfgi            # 240 frames, auto-quits, logs/native_sdfgi_<ts>.log
./run_native.sh voxelgi          # VoxelGI.bake() at startup
./run_native.sh lightmap
./run_native.sh none
./run_native.sh sdfgi quit=0     # keep the window open for manual inspection
```

The script uses the installed app directly (it is **not** headless — it needs a
display) and writes `logs/native_<mode>_<timestamp>.log`.  Override the binary
with `GODOT=/tmp/godot48-rc1/bin/godot.macos.editor.arm64` (the patched tree
build that contains the `[GIPAR]` hook).

Screenshots (eyeball only) land in
`~/Library/Application Support/Godot/app_userdata/Fast Godot GI Parity/`:

```
parity_sdfgi_native.png  parity_voxelgi_native.png
parity_lightmap_native.png  parity_none_native.png
```

## Web export + run (lead)

Web export needs the Grit toolchain and the shared build lock; the lead does
this, not the scene validation.  Sketch:

```bash
EDITOR=/tmp/godot48-rc1/bin/godot.macos.editor.arm64
PROJ="$PWD/demos/gi_parity"
PATH=/tmp/fg-verify/bin:$PATH
( flock -w 7200 9; \
  "$EDITOR" --headless --path "$PROJ" --export-release "HTML5 Fast" exports/web/index.html \
) 9>/tmp/fast-godot-build.lock
```

Serve the export with COOP/COEP headers on a fresh port (never `~/site`):

```bash
python3 /tmp/fg-verify/serve_coop.py "$PROJ/exports/web" 8317
```

Drive headless Chrome (WebGPU) with `/tmp/fg-verify/cdp.mjs` and wait for the
`[GIPAR]` / `[PARITY]` console lines.  `quit` defaults to `0` on web so the page
keeps running after the scripted frame count:

```bash
NODE=/Users/orangetek/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node
$NODE /tmp/fg-verify/cdp.mjs \
  --url 'http://127.0.0.1:8317/index.html?gi=sdfgi&frames=240&quit=0&tag=web' \
  --tag gi-parity-sdfgi-web --timeout 300 \
  --wait-region '\[PARITY\] final' --wait-region '\[GIPAR\]' --settle 5 --quiet-console
```

For voxelgi on web, use `?gi=voxelgi&frames=240&quit=0&tag=web`; the bake prints
the same `[PARITY] voxelgi bake BEGIN/END` lines to the browser console.

## Determinism notes

* Fixed 1280x720 viewport (`project.godot` + `--resolution` in `run_native.sh`);
  on web cdp.mjs `--width 1280 --height 720` gives the same canvas size.
* Static geometry, static camera, fixed light parameters; no physics, no
  animation, nothing depends on wall-clock time.
* `frames` counts processed frames, which is what SDFGI’s per-frame cascade
  updates depend on (not delta time).  Default 240 frames leaves SDFGI fully
  converged for the `parity_light_frame=180` dump on both platforms.
* SDFGI parameters are identical on both platforms (`project.godot` values, or
  `sdfgi_*` overrides for isolating one variable at a time).

## Validation evidence (2026-12-01, Apple M5, macOS)

Scene digest of the committed layout: `380b5e205cf9de8993b6457e6b6b1e9c`
(14 MeshInstance3D, 3 lights).  240 frames, 1280x720, native Metal
(`Metal 4.0 - Forward+ - Using Device #0: Apple - Apple M5 (Apple9)`), all four
modes exit cleanly with the `[PARITY] final` + `[PARITY] quit` lines in
`logs/`:

```
[PARITY] ready gi=sdfgi frames=240 quit=1 tag=native viewport=1280x720 meshes=14 lights=3 scene_digest=380b5e205cf9de8993b6457e6b6b1e9c ...
[PARITY] frame=240 gi=sdfgi driver=metal adapter=Apple M5 (Apple9)
[PARITY] shot file=.../parity_sdfgi_native.png err=0 size=1280x720
[PARITY] final frame=240 gi=sdfgi driver=metal adapter=Apple M5 (Apple9)
[PARITY] quit frame=240 gi=sdfgi
```

VoxelGI runtime bake (same scene, 240 frames):

```
[PARITY] voxelgi bake BEGIN t_ms=261 size=(16.0, 6.0, 16.0) subdiv=1
[PARITY] voxelgi bake END   t_ms=301 duration_ms=40 ok=true bounds=[P: (-8.0, -3.0, -8.0), S: (16.0, 6.0, 16.0)] octree_size=(128.0, 64.0, 128.0)
[PARITY] ready gi=voxelgi frames=240 quit=1 ... voxelgi_baked=true bake_ms=40
```

Run with the lead's `[GIPAR]`-instrumented native build
(`GODOT=/tmp/godot48-rc1/bin/godot.macos.editor.arm64 ./run_native.sh sdfgi`),
the scene produces the expected dump (16 lines; see
`logs/native_sdfgi_20261201-230800.log`):

```
[GIPAR] params tag=first_update driver=metal cascade_size=128 cascades=4 uses_occlusion=true light_float=false atomic32=true y_mult=1.0
[GIPAR] tag=first_update frame=2 tex=render_albedo ... mean=122.71 nz=0.0091 solid=0.0091 slices=0.0,0.0,0.0,0.0,199.869,...,234.355,0.0,0.0,0.0
[GIPAR] tag=first_update frame=2 tex=sdf_c0  ... mean=35.587 nz=0.9909 slices=47.619,42.177,...,42.829
[GIPAR] tag=first_update frame=2 tex=occlusion0_c0 ... mean=239.762 ...
[GIPAR] params tag=light driver=metal cascade_size=128 light_float=false
[GIPAR] tag=light frame=180 tex=light_c0 ... meanlum=2.15288 lumslices=0.0,0.0,0.0,0.0,5.445,...,3.457,0.0,0.0,0.0
[GIPAR] done tag=light frame=180 entries=3
```

Notes for the lead:

* With `min_cell_size=0.25`, cascade 0 is 32 m wide, so the 16 m room fills the
  middle ~half of each axis: `solid=0.0091`, 9 of 16 per-axis slices non-empty,
  all jump-flood slices used.  If a denser first-update dump is wanted, run
  `./run_native.sh sdfgi sdfgi_min_cell_size=0.125` with the camera at the room
  centre (a 16 m cascade then covers the room edge-to-edge).
* Raw-hash determinism caveats seen in the native dumps (5 identical repeated
  runs, same scene digest):
  * Every `first_update` buffer is byte-identical across runs **except**
    `render_albedo` (3 variants seen: `3b2ce8ad…` x3, `8b8add00…`, `77941a0d…`).
    `render_albedo` is written with a plain `imageStore` in
    `scene_forward_clustered.glsl` (last writer wins for surfaces that share a
    voxel, e.g. floor/wall seams) while instance draw order comes from threaded
    culling, so that one hash is not guaranteed stable.  `sdf_c0`
    (`00f6e9fd…`), `occlusion0_c0` (`38705c3f…`), `jfa_*`, `render_geom_facing`
    and `render_emission` were identical in all runs.
  * The converged `light_c0` hash is not run-to-run stable either
    (`91f3457b…`, `835655d0…`, `bc63ba6e…`, `5a9af474…`, `695dcded…`; meanlum
    `2.15288` in 3/5 runs, `2.23194` / `2.34938` in the other two — the dump
    polls deferred readbacks a variable number of frames after the requested
    frame while SDFGI keeps updating the R32_UINT atomic light volume).
    Compare the light volumes by per-slice means / tolerance, or snapshot them
    with a synchronous copy, rather than by raw hash.
  * Practical consequence for the A/B: the `first_update` SDF-volume diff
    (`sdf_c0` et al.) is the reliable native-vs-WebGPU signal; treat
    `render_albedo` and `light_c0` hash mismatches carefully.
