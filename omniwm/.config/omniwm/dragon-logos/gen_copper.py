#!/usr/bin/env python3
"""Trace the terracotta circular-dragon reference PNG into a clean SVG.

Marching-squares -> Douglas-Peucker -> Catmull-Rom pipeline, ported
verbatim from gen_yinyang.py. Foreground separates from the
checkerboard on R-G (foreground ~86, checker squares ~7), so the trace
ignores the board entirely. Output keeps the set's black silhouette
convention; swap fill="#111111" for fill="#B05A39" (sampled median)
for the copper version of the same artwork.
"""
import math
import subprocess
from collections import defaultdict

import numpy as np
from PIL import Image

SRC = "/var/folders/wn/8lqg3rm554s5vbx2fmm895zc0000gn/T/rex-clipboard-0177A9B4-248B-4AF5-8BFB-CCFDF2F1C786.png"
OUT = "dragon-logos/d-copper.svg"

a = np.array(Image.open(SRC).convert("RGB")).astype(int)
mask = (a[:, :, 0] - a[:, :, 1] > 45) & (a[:, :, 0] > 110)
f = np.pad(mask.astype(float), 2, constant_values=0)
H, W = f.shape

def interp(p1, v1, p2, v2):
    t = 0.5 if v1 == v2 else (0.5 - v1) / (v2 - v1)
    return (p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1]))

# idx bits: TL=8, TR=4, BR=2, BL=1
TABLE = {
    1: [("L", "B")], 2: [("B", "R")], 3: [("L", "R")], 4: [("T", "R")],
    5: [("T", "R"), ("L", "B")], 6: [("T", "B")], 7: [("T", "L")],
    8: [("T", "L")], 9: [("T", "B")], 10: [("T", "L"), ("R", "B")],
    11: [("T", "R")], 12: [("L", "R")], 13: [("R", "B")], 14: [("L", "B")],
}
segs = []
for y in range(H - 1):
    for x in range(W - 1):
        tl, tr, br, bl = f[y, x], f[y, x + 1], f[y + 1, x + 1], f[y + 1, x]
        idx = (tl > .5) << 3 | (tr > .5) << 2 | (br > .5) << 1 | (bl > .5)
        if idx in (0, 15):
            continue
        pts = {"T": interp((x + .5, y), tl, (x + 1.5, y), tr),
               "R": interp((x + 1.5, y), tr, (x + 1.5, y + 1), br),
               "B": interp((x + 1.5, y + 1), br, (x + .5, y + 1), bl),
               "L": interp((x + .5, y + 1), bl, (x + .5, y), tl)}
        pairs = TABLE[idx]
        if idx in (5, 10):  # saddle: decide by centre
            c = .5 * (tl + tr + br + bl)
            if idx == 5:
                pairs = [("L", "T"), ("R", "B")] if c >= .5 else [("T", "R"), ("L", "B")]
            else:
                pairs = [("T", "L"), ("R", "B")] if c >= .5 else [("L", "B"), ("T", "R")]
        segs += [(pts[e1], pts[e2]) for e1, e2 in pairs]

adj = defaultdict(list)
for k, (p1, p2) in enumerate(segs):
    adj[p1].append((k, p2)); adj[p2].append((k, p1))
used, loops = set(), []
for k in range(len(segs)):
    if k in used:
        continue
    loop = [segs[k][0], segs[k][1]]; used.add(k)
    while True:
        nxt = next(((kk, nb) for kk, nb in adj[loop[-1]] if kk not in used), None)
        if nxt is None:
            break
        used.add(nxt[0]); loop.append(nxt[1])
        if loop[-1] == loop[0]:
            break
    if len(loop) > 3 and loop[-1] == loop[0]:
        loops.append(loop[:-1])

def area(poly):
    return .5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                    for i in range(len(poly)))

# fp coords -> source coords (pad 2, pixel centres at +.5)
loops = [[(p[0] - 2.5, p[1] - 2.5) for p in lp] for lp in loops]
loops = [lp for lp in loops if abs(area(lp)) >= 20]  # drop 1px speck / AA crumbs
print(f"loops: {[(len(lp), round(area(lp))) for lp in loops]}")

def dp(pts, eps):
    """Douglas-Peucker, closed loop anchored at pts[0]."""
    def rec(i0, i1):
        if i1 - i0 < 2:
            return []
        ax, ay = pts[i0]; bx, by = pts[i1]
        dx, dy = bx - ax, by - ay
        d = math.hypot(dx, dy) or 1.0
        best, besti = -1, None
        for i in range(i0 + 1, i1):
            dperp = abs(dy * pts[i][0] - dx * pts[i][1] + bx * ay - by * ax) / d
            if dperp > best:
                best, besti = dperp, i
        if best > eps:
            return rec(i0, besti) + [besti] + rec(besti, i1)
        return []
    return [pts[i] for i in [0] + rec(0, len(pts) - 1) + [len(pts) - 1]]

def smooth(pts):
    """Catmull-Rom closed loop -> cubic Bezier path data."""
    n = len(pts)
    d = f"M {pts[0][0]:.1f} {pts[0][1]:.1f} "
    for i in range(n):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f"C {c1[0]:.1f} {c1[1]:.1f}, {c2[0]:.1f} {c2[1]:.1f}, {p2[0]:.1f} {p2[1]:.1f} "
    return d + "Z"

# fit bbox into 512 with 8% margin, centred
xs = [p[0] for lp in loops for p in lp]; ys = [p[1] for lp in loops for p in lp]
x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
s = (512 * .84) / max(x1 - x0, y1 - y0)
ox, oy = (512 - (x1 - x0) * s) / 2 - x0 * s, (512 - (y1 - y0) * s) / 2 - y0 * s
subs = []
for lp in loops:
    subs.append(smooth([(p[0] * s + ox, p[1] * s + oy) for p in dp(lp, 8.0)]))
print("simplified:", [len(dp(lp, 8.0)) for lp in loops])
path = " ".join(subs)
open(OUT, "w").write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" fill-rule="evenodd">\n'
    f'<path fill="#111111" d="{path}"/>\n</svg>\n')
print("wrote", OUT, "path chars:", len(path))
subprocess.run(["rsvg-convert", "-w", "512", "-h", "512", "-b", "white",
                OUT, "-o", "dragon-logos/d-copper.png"], check=True)
print("rendered dragon-logos/d-copper.png")
