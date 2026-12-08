# Third-party notices

This repository patches **Godot Engine** and vendors or compiles a number of third-party
components. This file lists the components whose licenses require attribution when binaries are
distributed. The authoritative, complete list shipped with Godot is
[`COPYRIGHT.txt`](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt), and every build
shows it in the editor at **Help → About → Third-party Licenses**.

If you distribute binaries built from this patch stack, **ship this file and `LICENSE` next to the
binary** (and inside any archive).

## Godot Engine

MIT License. Copyright (c) 2014-present Godot Engine contributors; (c) 2007-2014 Juan Linietsky,
Ariel Manzur. <https://github.com/godotengine/godot/blob/master/LICENSE.txt>

## Mozilla Public License 2.0 — source availability (MPL §3.2)

- **libdatachannel** 0.24.6 and its bundled **libjuice** 1.7.4 (native WebRTC, layer
  `patches/0008-webrtc-native/`), plus the Mozilla CA certificate bundle
  (`thirdparty/certs/ca-bundle.crt`).

The MPL-2.0 is file-level copyleft. The **Source Code Form** of these components — including our
modifications (the Mbed TLS 4 port and the MinGW/MSVC build glue) — is published in this
repository, in `patches/0008-webrtc-native/0008-webrtc-native.patch` and the vendored tree it
applies. You may obtain a copy there. MPL-2.0 text: <https://www.mozilla.org/en-US/MPL/2.0/>.

## SIL Open Font License 1.1 (OFL)

Fonts compiled into the editor and default theme: **Inter**, **JetBrains Mono**, **Noto Sans**,
**Open Sans**, **Vazirmatn**, **Droid Sans**. License texts:
`thirdparty/fonts/LICENSE.<Font>.txt` in the engine tree. OFL requires the copyright notice and
license text to accompany each distributed copy; redisplay of the font in a UI is permitted.

## FreeType License (FTL)

**FreeType** — "Portions of this software are copyright © The FreeType Project
(<https://freetype.org>). All rights reserved." License: `thirdparty/freetype/LICENSE.TXT`.

## Independent JPEG Group (IJG)

**libjpeg-turbo** — BSD-3-Clause plus the IJG notice: "This software is based in part on the work
of the Independent JPEG Group." License: `thirdparty/libjpeg-turbo/LICENSE.md`.

## BSD-3-Clause

Includes **Tint**, **ANGLE**, **libwebp**, **zstd**, **libpng**-related code, **HarfBuzz**, and
others. Binary redistribution requires reproduction of the copyright notice, the conditions and
the disclaimer in the accompanying materials — this file, plus the in-editor license display.

## Apache License 2.0

Includes **SPIRV-Tools**, **MABA upscaler** (with its AMD FSR-1 MIT notice), **mbedtls**,
**embree**, **basis_universal**, **astcenc**, **libktx**, **metal-cpp**, **openxr**, **rvo2**,
**vulkan** headers. Apache-2.0 requires the license text to accompany distribution and notices to
be retained.

## Unicode License v3

**ICU4C** — the copyright and permission notice must appear with copies or in associated
documentation. License: `thirdparty/icu4c/LICENSE`.

## Boost Software License 1.0

**Clipper2** — copyright notice: `thirdparty/clipper2/LICENSE`.

## GPL-family code with exceptions

- **glslang** generated parser (`glslang_tab.cpp`) — GPLv3 with the **Bison special exception**,
  which permits distribution of the larger work under terms of your choice.
  License: `thirdparty/glslang/LICENSE.txt`.
- **GCC/MinGW runtime** (`libgcc`, `libstdc++`) linked into Linux/Windows builds — GPLv3 with the
  **GCC Runtime Library Exception**, which permits distribution of the resulting binaries under
  the distributor's own terms.

## Proprietary redistributables

- **Microsoft D3D12 Agility SDK** (`D3D12Core.dll`, `d3d12SDKLayers.dll`) and
  **WinPixEventRuntime.dll** — fetched at build time from Microsoft and redistributed under
  Microsoft's terms as part of the application; not open source.
- **Apple MetalFX** — macOS system framework; linked at runtime, no Apple code is redistributed.

## Creative Commons Attribution 4.0 — Godot logo art

The Godot logo artwork is CC BY 4.0, copyright © 2017 Andrea Calabró
(`misc/logo/LICENSE.txt`). This patch stack does **not** add or modify Godot branding assets;
builds use the upstream artwork, whose attribution appears in the editor's third-party license
list. If you redistribute builds, keep that list intact.
