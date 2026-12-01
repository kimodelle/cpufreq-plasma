#!/usr/bin/env python3
"""Measure the right-edge background-only column run in offscreen renders."""
from collections import Counter
from pathlib import Path
import re
import sys

try:
    from PIL import Image
except ImportError as exc:
    print(f"ANALYZE_ERROR: Pillow unavailable: {exc}")
    sys.exit(1)

ROOT = Path(__file__).resolve().parents[2]
RENDERS = ROOT / "tests/headless/renders"
LOG = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/cpufreq-render.log")

meta = {}
if LOG.exists():
    for line in LOG.read_text(errors="replace").splitlines():
        if "RENDER_META " not in line:
            continue
        m = re.search(r"RENDER_META (\S+) kind=(\w+) width=([0-9.]+) height=([0-9.]+) implicitWidth=([0-9.]+) padding=([0-9.]*) contentWidth=([^ ]+) inset=([^ ]*) scrollVisible=(\S*) explicitWidth=(\S*)", line)
        if m:
            meta[m.group(1)] = {
                "kind": m.group(2),
                "width": float(m.group(3)),
                "height": float(m.group(4)),
                "implicitWidth": float(m.group(5)),
                "padding": float(m.group(6)) if m.group(6) else None,
                "contentWidth": m.group(7),
                "inset": float(m.group(8)) if m.group(8) else None,
                "scrollVisible": m.group(9),
                "explicitWidth": m.group(10) == "1",
            }

rows = []
failures = []
for path in sorted(RENDERS.glob("*.png")):
    name = path.stem
    im = Image.open(path).convert("RGBA")
    width, height = im.size
    counts = Counter(im.getdata())
    bg = counts.most_common(1)[0][0]
    bg_transparent = bg[3] <= 2
    empty_columns = []
    for x in range(width):
        empty = True
        for y in range(height):
            p = im.getpixel((x, y))
            if bg_transparent:
                non_bg = p[3] > 2
            else:
                non_bg = max(abs(p[i] - bg[i]) for i in range(3)) > 8 or abs(p[3] - bg[3]) > 8
            if non_bg:
                empty = False
                break
        empty_columns.append(empty)
    trailing = 0
    for x in range(width - 1, -1, -1):
        if empty_columns[x]:
            trailing += 1
        else:
            break
    info = meta.get(name, {})
    expected = info.get("padding") if info.get("kind") == "compact" else info.get("inset")
    allowed = expected if expected is not None else 0
    # A one-pixel allowance covers anti-aliasing/rounding at the edge.
    ok = trailing <= allowed + 1
    if not ok:
        failures.append(name)
    if (info.get("kind") == "compact" and not info.get("explicitWidth")
            and info.get("contentWidth") not in (None, "missing")):
        content = float(info["contentWidth"])
        expected_width = content + 2 * info["padding"]
        if abs(info["width"] - expected_width) > 0.01:
            failures.append(name + ".width")
            ok = False
    rows.append((name, width, bg, trailing, trailing / width, allowed, ok))

print("name,width,background,trailing_empty_px,trailing_fraction,allowed_gutter_px,ok")
for name, width, bg, trailing, fraction, allowed, ok in rows:
    print(f"{name},{width},{bg},{trailing},{fraction:.6f},{allowed},{'PASS' if ok else 'FAIL'}")

print("\nCOMPACT_WIDTH_CHECKS")
for name, info in sorted(meta.items()):
    if info.get("kind") != "compact" or info.get("explicitWidth") or info.get("contentWidth") in (None, "missing"):
        continue
    content = float(info["contentWidth"])
    expected = content + 2 * info["padding"]
    ok = abs(info["width"] - expected) <= 0.01
    print(f"{name}: width={info['width']} content={content} padding={info['padding']} expected={expected} {'PASS' if ok else 'FAIL'}")
    if not ok and name + '.width' not in failures:
        failures.append(name + '.width')

print(f"\nANALYZE_IMAGES={len(rows)} FAILURES={len(failures)}")
if failures:
    print("ANALYZE_FAILURES=" + ",".join(failures))
    print("ANALYZE_RESULT=FAIL")
    sys.exit(1)
print("ANALYZE_RESULT=PASS")
