#!/usr/bin/env python3
"""Compare [GIPAR] SDFGI parity dump lines from two Godot logs (native vs WebGPU).

Usage:
  gi-parity-cmp.py native.log web.log [--tol 1e-3] [--list]

The engine prints lines like:
  [GIPAR] params tag=first_update driver=metal cascade_size=128 ...
  [GIPAR] tag=first_update frame=2 tex=render_albedo size=128x128x128 bytes=4194304 hash=... mean=3.854 ... slices=...
  [GIPAR] tag=first_update frame=2 tex=jfa_full0 ... used=1.0 meanpos=(63.63,65.64,63.58) ...
  [GIPAR] done tag=first_update frame=2 entries=9

Web logs are captured through the CDP harness and may be prefixed with
"[console.log] ". Lines are matched by (tag, tex); the diff reports every field
that differs beyond tolerance, plus the hash comparison (hash equality is the
only full-precision check; slice means are sampled x16).
"""
import re
import sys

LINE_RE = re.compile(r"\[GIPAR\]\s+(.*)$")
KV_RE = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)="([^"]*)"|([A-Za-z_][A-Za-z0-9_]*)=([^\s]+)|([A-Za-z_][A-Za-z0-9_]*)')
NUM_RE = re.compile(r"^-?\d+(\.\d+)?([eE][+-]?\d+)?$")


def parse_value(raw):
    raw = raw.rstrip(",")
    if NUM_RE.match(raw):
        try:
            return float(raw)
        except ValueError:
            return raw
    return raw


def parse_lines(path):
    """Return {(tag, tex): {field: value}} plus {(tag,): params} entries."""
    out = {}
    with open(path, "r", errors="replace") as f:
        for line in f:
            m = LINE_RE.search(line)
            if not m:
                continue
            body = m.group(1).strip()
            fields = {}
            # key="quoted value"
            body2 = body
            for qm in re.finditer(r'([A-Za-z_][A-Za-z0-9_]*)="([^"]*)"', body):
                fields[qm.group(1)] = qm.group(2)
            body2 = re.sub(r'([A-Za-z_][A-Za-z0-9_]*)="([^"]*)"', "", body2)
            # meanpos=(a,b,c)
            for pm in re.finditer(r"([A-Za-z_][A-Za-z0-9_]*)=\(([^)]*)\)", body2):
                fields[pm.group(1)] = [parse_value(x.strip()) for x in pm.group(2).split(",") if x.strip()]
            body2 = re.sub(r"([A-Za-z_][A-Za-z0-9_]*)=\(([^)]*)\)", "", body2)
            # key=a,b,c (lists) and key=value singles
            for tm in re.finditer(r"([A-Za-z_][A-Za-z0-9_]*)=([^\s=]+)", body2):
                k, v = tm.group(1), tm.group(2)
                if "," in v:
                    fields[k] = [parse_value(x) for x in v.split(",") if x]
                else:
                    fields[k] = parse_value(v)
            # bare flags
            for bm in re.finditer(r"(?<![=\w])([A-Za-z_][A-Za-z0-9_]*)(?=\s|$)", body2):
                k = bm.group(1)
                if k not in ("tag", "frame", "tex") and k not in fields:
                    fields[k] = True
            tag = fields.get("tag", "?")
            tex = fields.get("tex")
            buf = fields.get("buf")
            if buf:
                key = (tag, "buf:" + str(buf))
            elif tex:
                key = (tag, str(tex))
            else:
                key = (tag, "<params>")
            out.setdefault(key, {}).update(fields)
    return out


def fmt(v):
    if isinstance(v, list):
        return "[" + ",".join(fmt(x) for x in v) + "]"
    if isinstance(v, float):
        if v == 0.0:
            return "0"
        if abs(v) >= 1000 or abs(v) < 1e-3:
            return f"{v:.6g}"
        return f"{v:.6f}".rstrip("0").rstrip(".")
    return str(v)


def rel(a, b):
    if isinstance(a, float) and isinstance(b, float):
        denom = max(abs(a), abs(b), 1e-9)
        return abs(a - b) / denom
    return 0.0 if a == b else 1.0


def compare_list(a, b):
    if not isinstance(a, list) or not isinstance(b, list):
        return 1.0
    if len(a) != len(b):
        return 1.0
    worst = 0.0
    for x, y in zip(a, b):
        worst = max(worst, rel(x, y))
    return worst


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    tol = 1e-3
    for a in sys.argv[1:]:
        if a.startswith("--tol="):
            tol = float(a.split("=", 1)[1])
    if len(args) < 2:
        print(__doc__)
        sys.exit(2)
    left, right = parse_lines(args[0]), parse_lines(args[1])
    mismatches = 0
    keys = sorted(set(left) | set(right))
    for key in keys:
        tag, tex = key if isinstance(key, tuple) else (key, "<params>")
        a, b = left.get(key, {}), right.get(key, {})
        if not a:
            print(f"MISSING-IN-NATIVE  tag={tag} tex={tex}")
            mismatches += 1
            continue
        if not b:
            print(f"MISSING-IN-WEBGPU  tag={tag} tex={tex}")
            mismatches += 1
            continue
        diffs = []
        for field in sorted(set(a) | set(b)):
            if field in ("tag", "tex", "frame", "done", "entries"):
                continue
            va, vb = a.get(field), b.get(field)
            if isinstance(va, list) or isinstance(vb, list):
                d = compare_list(va, vb)
            else:
                d = rel(va, vb)
            if d > tol:
                diffs.append((d, field, va, vb))
        diffs.sort(reverse=True, key=lambda x: x[0])
        label = f"tag={tag} tex={tex}"
        if not diffs:
            print(f"MATCH            {label}")
        else:
            mismatches += 1
            print(f"DIFF             {label}")
            for d, field, va, vb in diffs[:8]:
                print(f"    {field:16s} native={fmt(va):50s} web={fmt(vb):50s} rel={d:.3g}")
    print()
    print(f"{mismatches} divergent buffer/params row(s) of {len(keys)}")
    return 0 if mismatches == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
