# Archive — historical notes, not current state

Everything in this folder is kept for provenance. It describes how the port got
here; **none of it is part of the shipped stack** unless the current docs
(`../WEBGPU_HANDOFF.md`, `../PATCH_STACK.md`, `../GI_PARITY.md`) say so.

| file | what it is |
|---|---|
| `HISTORY.md` | the dated build/port log that used to live in `WEBGPU_HANDOFF.md` (2026-11-26 → 2026-12-02): per-fix investigations, artifact stamps, Forward Mobile removal, pmndrs upscaler milestones (later removed), shader-bake history, rebase details |
| `TPS_WEBGPU_VS_NATIVE_PERF.md` | TPS web-vs-native perf study (2026-11-30); includes pmndrs upscaler A/Bs that no longer exist |
| `WEBGPU_FORWARD_PLUS_PERF.md` | Forward+ steady-state perf investigation (2026-11-30) |
| `WGSL_COMPUTE_PATH.md` | design/as-built notes for the raw-WGSL compute path in the WebGPU driver (formerly used by the removed pmndrs upscalers; the driver support itself remains) |
| `WEBGPU_DRIVER_MIGRATION.md` | archived history of adopting the komm64 4.7 WebGPU driver |
| `webgpu_forward_plus_perf.patch` | demo-side harness patch for the perf study above |

Current state lives in the repository root [`README.md`](../../README.md); the
historically important handoff/patch-stack snapshots remain in `docs/`, and the
repo git history keeps every intermediate state.
