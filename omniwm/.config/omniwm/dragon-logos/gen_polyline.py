#!/usr/bin/env python3
"""Flatten dragon-logos/d-copper.svg into an M/L-only path for ui.path.

ui.path fills the original C-curve trace as a scribble (the same viewBox
crop renders correctly in rsvg). The other ui.path call sites in this repo
use only M/H/V/Q; the polyline keeps the same vertex order and winding, so
the evenodd holes stay holes under a nonzero fill.
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SVG = ROOT / "dragon-logos/d-copper.svg"
LUAU = ROOT / "shell/widgets/apple-menu/init.luau"

d = re.search(r'd="([^"]+)"', SVG.read_text()).group(1)
toks = re.findall(r"[MLCZ]|-?\d+(?:\.\d+)?", d)
subs = []
i = 0
while i < len(toks):
    if toks[i] == "M":
        subs.append([(float(toks[i + 1]), float(toks[i + 2]))]); i += 3
    elif toks[i] == "C":
        for k in range(3):
            subs[-1].append((float(toks[i + 1 + 2 * k]), float(toks[i + 2 + 2 * k])))
        i += 7
    elif toks[i] == "Z":
        i += 1
    else:
        sys.exit(f"unsupported token {toks[i]!r}")

def flatten(p0, p1, p2, p3, n=8):
    return [((1 - t) ** 3 * p0[0] + 3 * (1 - t) ** 2 * t * p1[0]
             + 3 * (1 - t) * t * t * p2[0] + t ** 3 * p3[0],
             (1 - t) ** 3 * p0[1] + 3 * (1 - t) ** 2 * t * p1[1]
             + 3 * (1 - t) * t * t * p2[1] + t ** 3 * p3[1])
            for t in (k / n for k in range(1, n + 1))]

out = []
for sub in subs:
    rest = sub[1:]
    assert len(rest) % 3 == 0
    s = f"M {sub[0][0]:.1f} {sub[0][1]:.1f}"
    cur = sub[0]
    for j in range(0, len(rest), 3):
        c1, c2, p = rest[j], rest[j + 1], rest[j + 2]
        for pt in flatten(cur, c1, c2, p):
            s += f" L {pt[0]:.1f} {pt[1]:.1f}"
        cur = p
    out.append(s + " Z")

flat = " ".join(out)
chunks = [flat[k:k + 100] for k in range(0, len(flat), 100)]
block = "local DRAGON = " + "\n            .. ".join(f'"{c}"' for c in chunks)

text = LUAU.read_text()
new, n = re.subn(r"local DRAGON = .*?(?=\nfunction render)", block, text, count=1, flags=re.S)
if n != 1:
    sys.exit("DRAGON block not found")
LUAU.write_text(new)
print(f"wrote {LUAU}: {len(chunks)} chunks, {len(flat)} chars, {flat.count(' L ')} L segments")
