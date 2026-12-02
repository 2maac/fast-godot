# MABA upscaler parity scene (`demos/maba_parity`)

A deterministic, all-procedural Godot 4.8 scene used to A/B the **MABA 3 temporal
upscaler** (`Viewport.SCALING_3D_MODE_MABA`, mode 6) against bilinear, FSR 1 and FSR 2,
and against a native-resolution / supersampled reference — natively (Metal) and on
WebGPU. It is a test harness, not part of the patch stack.

The scene builds a floor and back wall with generated high-frequency checker/grid
textures, a few prop boxes, an emissive moving box, a shadow-casting sun and a fixed
camera. Everything is generated at startup (`Image` textures, `BoxMesh`/`PlaneMesh`/
`SphereMesh`), so there are no imported assets and no nondeterministic time dependence:
the camera pose and the moving object's offset are functions of the frame counter only.

## Options

Pass `key=value` pairs (native: after `--`; web: in the URL query):

| key | default | notes |
| --- | --- | --- |
| `mode` | `0` | `0` bilinear, `1` FSR 1, `2` FSR 2, `6` MABA 3 |
| `scale` | `1.0` | 0.5 / 0.59 / 0.67 / 0.77 / 1.0 (`1.0` + a temporal mode = native AA) |
| `phase` | `static` | `static`, or `motion` (fixed per-frame camera orbit + moving box) |
| `settle` | `120` | frames rendered before the first shot (the captured frame index is printed) |
| `shots` | `2` | consecutive shots; two shots give a static-stability metric |
| `res` | window size | window override, e.g. `res=2560x1440` for a supersampled reference |
| `tag` | `native` | shot name prefix (`<tag>_s1.png`, `<tag>_s2.png`) |
| `upload` | — | optional HTTP POST target; each shot is a base64 PNG body (`?name=<shot>`) |

Shots are saved to `user://<shot>.png` (printed with its globalised path) and, when
`upload` is set, POSTed there; the scene prints `[MABA] ready/capture/shot/done/quit`
lines and exits by itself.

## Native runs

```sh
cd demos/maba_parity
./run_native.sh mode=0 scale=1.0  phase=static settle=120 shots=1 tag=ref           # 1x reference
./run_native.sh mode=0 scale=1.0  phase=static settle=120 shots=1 tag=ssaa res=2560x1440
./run_native.sh mode=0 scale=0.59 phase=static settle=120 tag=bilinear059
./run_native.sh mode=1 scale=0.59 phase=static settle=120 tag=fsr1_059
./run_native.sh mode=2 scale=0.59 phase=static settle=120 tag=fsr2_059
./run_native.sh mode=6 scale=0.59 phase=static settle=120 tag=maba059
./run_native.sh mode=6 scale=0.59 phase=motion settle=200 shots=1 tag=maba059_m
```

`run_native.sh` uses the installed `~/Applications/Fast_Godot_4.8.app` by default;
override with `GODOT=/path/to/Godot` (e.g. a `/tmp/godot48-rc1/bin` build). It needs a
display (not `--headless`).

## Web (WebGPU) runs

Export the project with the Fast Godot editor (`HTML5 Fast` preset, `threads=no`), serve
it with COOP/COEP headers, and drive headless Chrome with `/tmp/fg-verify/cdp.mjs`:

```sh
EDITOR=~/Applications/Fast_Godot_4.8.app/Contents/MacOS/Godot
"$EDITOR" --path . --headless --export-release "HTML5 Fast" exports/web/index.html

python3 /tmp/fg-verify/serve_coop.py exports/web 8398 &
# tiny POST server for the shots: see the verification doc
NODE=/Users/orangetek/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node
$NODE /tmp/fg-verify/cdp.mjs \
  --url 'http://127.0.0.1:8398/index.html?mode=6&scale=0.59&phase=static&settle=120&shots=2&tag=web_maba059&upload=http://127.0.0.1:8424/' \
  --tag web_maba059 --timeout 300 --wait-region '\[MABA\] done' --quiet-console
```

The browser console must show `[MABA] ready driver=webgpu ...`, the `[MABA] shot/done`
lines and **no** `GPUValidationError`, `SPIR-V to WGSL failed` or Tint errors.

## Metrics

The reference used for the numbers in `docs/MABA_UPSCALER.md` is a native 2×
supersampled render (`res=2560x1440`, `mode=0`, `scale=1.0`) box-downsampled 2×2 to
1280×720. Calculate PSNR/MAE per shot (the `flat` checker chart is deliberately
pathological: near-Nyquist detail at grazing angles, so absolute PSNR is low and only the
deltas between modes are meaningful). Static stability is the PSNR between the two
consecutive shots of a static run; native-vs-WebGPU parity is the PSNR between the same
mode/scale/phase on both platforms.

Measured 2026-12-02 (Apple M5, Chrome 158/Dawn-Metal, 1280×720, scale 0.59, vs 2× SSAA):

| mode | static | motion |
|---|---:|---:|
| bilinear | 21.63 dB | 21.74 dB |
| FSR 1.0 | 21.81 dB | 22.00 dB |
| FSR 2.2 (native Metal / WebGPU) | 26.79 / 23.68 dB | 23.10 / 22.79 dB |
| MABA 3 native Metal / WebGPU | 23.99 / 23.99 dB | 22.74 / 22.74 dB |

Native vs WebGPU: MABA 74.8 dB (0.000 % pixels > 2/255), bilinear 79.5 dB, FSR 1 43.7 dB,
FSR 2 27.3 dB. MABA at scale 1.0 (temporal AA): 26.87 dB static (native reference render:
25.19 dB). Full context in `docs/MABA_UPSCALER.md`.
