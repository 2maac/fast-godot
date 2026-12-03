# Shadow parity test scene (WebGPU vs native)

Minimal, all-procedural scene for checking that **realtime shadow mapping** works
the same on the HTML5/WebGPU build as natively. Built for the 2026-12-02 fix
(multi-light positional shadow atlas clears + forced dual-paraboloid omni
shadows, see `docs/WEBGPU_HANDOFF.md`), because the TPS demo level is too dark
to judge shadows by eye.

Contents: a floor, a capsule "character", and one light of each type —
directional (4-split sun), spot and omni — plus a second spot light to catch
backends that clear the whole shadow atlas on every positional pass. The
autoload script renders a whole matrix in **one page load** and uploads PNGs to
a tiny local HTTP server:

```
?tag=lt&gi=none,sdfgi,voxelgi&types=directional,spot,spot2,spots,omni&shadow=1,0
&settle=25&upload=http://127.0.0.1:8424/
```

Each capture is uploaded as `<tag>_<gi>_<light>_sh<0|1>.png`. Run the same
matrix natively (see below), then compare `sh1` vs `sh0` deltas: a light type
that renders no shadow shows a ~0 delta on that platform.

## Judging a run

There is **no numeric pass threshold and no comparison script** — this is a
delta/visual harness, not a parity metric tool. A run passes when, for every
light type, `sh1` shows a cast shadow that `sh0` does not (a ~0 delta means that
light type renders no shadow on that platform) and the WebGPU delta is the same
cast shadow as native's. The 2026-12-02 verification recorded the per-light
shadow-on/off deltas in `docs/WEBGPU_HANDOFF.md` (pre-fix omni was 0.00 on
WebGPU); for numeric native-vs-WebGPU image comparisons use the
`demos/gi_parity` harness instead.

## Run natively (ground truth)

```sh
<editor binary> --path demos/shadow_parity -- \
  --tag=nat --gi=none,sdfgi --types=directional,spot,spot2,spots,omni \
  --shadow=1,0 --settle=25 --upload=http://127.0.0.1:8424/
```

## Run on WebGPU

Export with the Fast Godot editor (preset `HTML5 Fast`), serve the output with
COOP/COEP headers (threads=no builds work from a plain `http.server` on
127.0.0.1), then run the same matrix through the URL above (`gi=none,sdfgi`;
`voxelgi` needs the bake below).

## VoxelGI column

The scene bakes its VoxelGI probe once natively (the web build cannot bake at
runtime — `VoxelGI.bake()` needs synchronous mesh readback):

```sh
<editor binary> --path demos/shadow_parity -- --bake=1
# writes res://voxelgi_baked.res (gitignored)
```

Without that file the `voxelgi` column renders with a data-less VoxelGI node;
the directional/spot/omni shadow checks do not need it.

## Notes

- `gi=none` means no GI; `gi=sdfgi` toggles `Environment.sdfgi_enabled`;
  `gi=voxelgi` shows the baked probe.
- `debug=shadow` switches the viewport to `DEBUG_DRAW_SHADOW_ATLAS` for
  inspecting the positional atlas directly.
- `dp=1` forces OmniLight3D's `omni_shadow_mode` to dual paraboloid natively
  (WebGPU always uses DP).
- Upload server used by the tests: a ~30-line Python POST handler that writes
  base64 PNG bodies to disk, listening on 127.0.0.1:8424.
