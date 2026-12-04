# TPS demo: lazy VoxelGI bake data

Status: **2026-12-05 — demo-side patch, verified natively** against the
`2b2630811a0` editor. A self-contained patch is kept here:
[`docs/tps-lazy-voxelgi/tps-demo-lazy-voxelgi.patch`](tps-lazy-voxelgi/tps-demo-lazy-voxelgi.patch)
(applies with `patch -p1` from the demo project root, verified against
`tps-demo-4.5-90f2e38`).

## Why

`level/level.tscn` referenced `res://level/geometry/giprobe_data.res` as an
`ext_resource` of the `VoxelGI` node — a 40.5 MB `VoxelGIData` bake. That made every
level load read 40.5 MB from the pack and upload the 3D texture to the GPU, even when
the demo runs SDFGI or LightmapGI (the VoxelGI node is hidden in those modes).

The engine does not load a `VoxelGIData` that a scene never references, so the demo can
make it lazy: the scene no longer references it, and `level.gd` loads it only from
`setup_voxelgi()` (i.e. when the saved GI setting is `VOXEL_GI`) and assigns it to the
node's `data` property before showing it.

## Behaviour

- `level/level.tscn`: the `VoxelGIData` `ext_resource` and the node's `data = ...` line
  are removed; the rest of the node (transform/subdiv/size) is unchanged.
- `level/level.gd::setup_voxelgi()`: `if voxel_gi.data == null: voxel_gi.data =
  load("res://level/geometry/giprobe_data.res")` before `$VoxelGI.show()`. The SDFGI and
  LightmapGI branches never touch the resource.
- Everything else (GI selection, quality settings, LightmapGI override handling) is
  unchanged; no other script reads `VoxelGI.data`.

## Verification (native, `2b2630811a0` editor, Metal)

Both runs use the measurement copy of the demo with the menu auto-press patch so the
level loads exactly like a user pressing Play, and `--verbose` to see resource loads:

| GI mode | `giprobe_data.res` lines in the log | level added / warm-up done |
|---|---:|---|
| SDFGI (`gi_type=0`) | **0** | 20 ms / 231 ms |
| VoxelGI (`gi_type=1`) | **2** (open + remap) | 19 ms / 222 ms |

Web note: the demo's fresh-profile default is VoxelGI, so a first-time web visitor still
reads the resource; the saving applies when SDFGI/LightmapGI is selected (for those
users the level load no longer reads/decrypts/uploads the 40.5 MB bake). The resource
stays in the pack (the HTML5 Fast preset exports all resources); excluding it from the
export filters as well would also shrink the download.

## Files (demo project)

- `level/level.tscn` — `VoxelGIData` ext_resource + `data` removed.
- `level/level.gd` — lazy load in `setup_voxelgi()`.
