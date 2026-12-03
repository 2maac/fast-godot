# Fast Godot — patch stack

This repository holds **our changes to Godot as patches**, not a copy of the
engine. There is a single active stack (**`4.8-rc1`**, rebased 2026-11-28 from
the previous `4.8-beta5` stack), stored directly at the repository root:

```
patches/                      # self-contained portable stack bundle:
  *.patch                     #   ordered .patch files (git format)
  layers/                     #   path lists used to regenerate the stack
  upstream.lock               #   Godot repo + exact commit the stack applies to
tools/apply.sh                # apply the stack to a Godot checkout
tools/make-patches.sh         # regenerate the stack from a modified checkout
docs/PATCH_STACK.md           # what every patch does and why
docs/WEBGPU_HANDOFF.md        # primary handoff (start here)
docs/GI_PARITY.md             # SDFGI/VoxelGI parity contract and A/B harness
docs/archive/                 # historical notes (not current state)
```

The Godot source itself is a link, not content: clone it from
<https://github.com/godotengine/godot> at the commit pinned in `upstream.lock`.
The current pin is upstream master **`7c97c29779`** ("Bump version to 4.8-rc",
`version.py` status `rc`, 86 commits after the previous 4.8.0-beta pin
`67421f36e5`). Upstream has **no git tag named `4.8-rc1`** — that is our
branch name for this master rc-state commit; `patches/upstream.lock` calls
it `master (4.8.0-rc1)`.

**Start here:** [`docs/WEBGPU_HANDOFF.md`](docs/WEBGPU_HANDOFF.md) — current
state, build/export flow, MSAA/ring status, encryption and open work.

The WebGPU device runs the **Forward+** renderer only: as of 2026-11-30 the
HTML5/WebGPU backend no longer contains Forward Mobile, and Web export is
WebGPU-only — `rendering/renderer/rendering_method.web` has the single
**webgpu(forward_plus)** option, and HTML5 Fast always builds the WebGPU
Forward+ template (there is no WebGL 2 web export). Legacy stored values are
normalized to `forward_plus`. The editor and native exports still expose the
native renderers unchanged. The TPS demo exported through HTML5 Fast renders
the full 3D level with 0 WebGPU validation errors, 0 SPIR-V→WGSL failures and
60 fps in Chrome/Dawn, with MSAA 4x and TAA also verified
([screenshot](docs/webgpu_forward_plus_tps.png)).

3D upscalers: bilinear, nearest, FSR 1.0, FSR 2.2 (MetalFX on native Metal) and,
since 2026-12-02, the engine-integrated **MABA 3 temporal upscaler**
(`rendering/scaling_3d/mode = 6`) on native **and** WebGPU, including its upstream
**dynamic-resolution ("Auto") controller** as an engine-level `Viewport` governor: a faithful port
of the upstream MABA Upscaler 3 reference — the 0.35..1.00 ladder in 1 % rungs, Dynamic starting at
the upstream Balanced rung (0.59), a default target of the display's VSync interval (or an explicit
FPS limit), EMA-smoothed frame time,
**one 1 % rung down per 20 over-budget frames** and **headroom-predicted step-up probes** (at most
16 rungs), driven by the GPU-only frame time (native timestamp queries, or the WebGPU driver's
queue-completion measurement) so both backends behave the same; the Resolution Scale preset is
greyed out while it is active — see [`docs/MABA_UPSCALER.md`](docs/MABA_UPSCALER.md).

## Quick start

```sh
git clone https://github.com/godotengine/godot ../godot
git -C ../godot checkout $(sed -n 's/^godot_commit *= *"\(.*\)"/\1/p' patches/upstream.lock)

./tools/apply.sh ../godot
```

Then build the editor / web template as usual (see `docs/PATCH_STACK.md`).

## Rules

- Do not modify upstream `ResourceLoader::_run_load_task()`.
- Built editors are staged to `out/editor-staging/Fast_Godot_4.8.app`.
- HTML5 exports are written straight to the Godot Web Server site folder
  (`~/site`, the Web Server app's configured `root_dir`, served as
  `godotexamples.com`; the old `…/app_userdata/Godot Web Server/site/` copy
  stopped being served on 2026-11-30).
- Patch order matters; keep the numbering when adding a patch.

## Branch

| ref | Godot base |
|---|---|
| **`4.8-rc1`** branch — current stack (self-contained bundle in `patches/`) | godot master **`7c97c29779`** (4.8-rc state: `version.py` status `rc`; no upstream `4.8-rc1` git tag — that is our name) |
| ~~`4.7.2` branch~~ — **deleted 2026-12-03** | was godot 4.7.2 full-source snapshot (`d8cb1fd77c`), history only, not maintained |

The repository holds **one branch and no tags**. **`4.8-rc1`** is the current
stack, created with the 2026-11-28 rebase and the repo default branch since
2026-11-28. **All tags were deleted on 2026-11-28**, so fresh toolchain boots
fetch the patch-stack archive from the branch:
`https://github.com/2maac/fast-godot/archive/refs/heads/4.8-rc1.tar.gz` (the
provisioner in patch `0001` points at it). The old `4.8-beta5` branch and tag
were removed the same day — their commits are ancestors of `4.8-rc1`, so
nothing was lost. The history-only `4.7.2` full-source branch was deleted from
`origin` on **2026-12-03**; `d8cb1fd77c` is no longer reachable from any remote
ref (it remains in existing local clones).

The `4.7.2` full-source branch (deleted from `origin` on 2026-12-03) is not
maintained. The stale local branches (`fresh`, `main`, `webgpu-4.8`, `port48`)
were deleted on 2026-11-28; the only local branch is `4.8-rc1` (the `/tmp/godot48`
history worktree is kept as a detached checkout).

## Documentation

| doc | what it is |
|---|---|
| [`docs/WEBGPU_HANDOFF.md`](docs/WEBGPU_HANDOFF.md) | **primary handoff** — current state (2026-12-03), build/export flow, verification recipe, open work |
| [`docs/PATCH_STACK.md`](docs/PATCH_STACK.md) | what every patch layer contains and how to apply/regenerate |
| [`docs/GI_PARITY.md`](docs/GI_PARITY.md) | SDFGI/VoxelGI parity contract + internal-buffer A/B harness |
| [`docs/WEBGPU_GI_PIPELINE_AUDIT.md`](docs/WEBGPU_GI_PIPELINE_AUDIT.md) | SDFGI/VoxelGI pipeline audit notes |
| [`docs/MABA_UPSCALER.md`](docs/MABA_UPSCALER.md) | MABA 3 temporal upscaler (scaling mode 6), native + WebGPU contract, verification |
| [`docs/MABA_FRAMEGEN_PLAN.md`](docs/MABA_FRAMEGEN_PLAN.md) | MABA 3 Frame Generation: upstream method, pitfalls, measurement-first plan (not implemented) |
| [`docs/GDSCRIPT_API_ADDITIONS.md`](docs/GDSCRIPT_API_ADDITIONS.md) | GDScript API this stack adds on top of upstream (dynamic-resolution `Viewport`/`RenderingServer` members, MABA enum, the CFFI module) |
| [`demos/maba_parity/`](demos/maba_parity/README.md) | deterministic native-vs-WebGPU upscaler A/B scene (MABA / FSR 1 / FSR 2 / bilinear) |
| [`docs/archive/`](docs/archive/README.md) | archived history: dated port log, superseded perf research, raw-WGSL port notes, 4.7 driver migration |
