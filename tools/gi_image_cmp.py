#!/usr/bin/env python3
"""Numeric image A/B for the GI parity scene (supporting evidence only).

The primary parity evidence is the [GIPAR] internal-buffer dump
(tools/gi_parity_cmp.py). This script is a final end-to-end sanity check that the
whole chain (SDFGI/VoxelGI -> scene shader -> tonemap -> framebuffer) converges to
the same image on both drivers.

Usage: gi-image-cmp.py native.png web.png [--save-diff out.png]
"""
import sys
import numpy as np
from PIL import Image


def load(path):
    im = Image.open(path).convert("RGB")
    return np.asarray(im).astype(np.float32) / 255.0, im.size


def linearize(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    save_diff = None
    if "--save-diff" in sys.argv:
        save_diff = sys.argv[sys.argv.index("--save-diff") + 1]
    if len(args) < 2:
        print(__doc__)
        return 2
    a, sa = load(args[0])
    b, sb = load(args[1])
    if sa != sb:
        print(f"size mismatch: {sa} vs {sb}")
        return 1
    la, lb = linearize(a), linearize(b)
    d = np.abs(la - lb)
    lum_a = 0.2126 * la[:, :, 0] + 0.7152 * la[:, :, 1] + 0.0722 * la[:, :, 2]
    lum_b = 0.2126 * lb[:, :, 0] + 0.7152 * lb[:, :, 1] + 0.0722 * lb[:, :, 2]
    dl = np.abs(lum_a - lum_b)
    # Ignore a 3-pixel border (window chrome / resample edge differences).
    core = (slice(3, -3), slice(3, -3))
    d, dl = d[core], dl[core]
    print(f"image size          : {sa[0]}x{sa[1]}")
    print(f"mean linear lum     : native={lum_a[core].mean():.6f} web={lum_b[core].mean():.6f} ratio={lum_b[core].mean()/max(lum_a[core].mean(),1e-9):.4f}")
    print(f"median linear lum   : native={np.median(lum_a[core]):.6f} web={np.median(lum_b[core]):.6f}")
    print(f"mean |rgb diff|     : {d.mean():.6f}  (linear 0..1)")
    print(f"mean |lum diff|     : {dl.mean():.6f}")
    print(f"p99 |lum diff|      : {np.percentile(dl, 99):.6f}")
    print(f"max |lum diff|      : {dl.max():.6f}")
    total = dl.size
    for t in (0.01, 0.02, 0.05, 0.1):
        frac = float((dl > t).sum()) / total
        print(f"pixels |lumdiff|>{t:<5}: {frac*100:.3f} %")
    if save_diff:
        vis = (np.clip(dl / max(dl.max(), 1e-9), 0, 1) * 255).astype(np.uint8)
        Image.fromarray(vis, "L").save(save_diff)
        print(f"diff image          : {save_diff}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
