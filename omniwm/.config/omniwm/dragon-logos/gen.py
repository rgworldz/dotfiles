#!/usr/bin/env python3
"""Generate 3 dragon logo SVGs from smooth (Catmull-Rom) outlines."""
import subprocess, os

def smooth_path(pts, closed=True):
    """Catmull-Rom -> cubic Bezier path string."""
    n = len(pts)
    def get(i):
        return pts[i % n] if closed else pts[min(max(i, 0), n - 1)]
    d = f"M {pts[0][0]} {pts[0][1]}"
    rng = range(n) if closed else range(n - 1)
    for i in rng:
        p0, p1, p2, p3 = get(i - 1), get(i), get(i + 1), get(i + 2)
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f" C {c1[0]:.1f} {c1[1]:.1f}, {c2[0]:.1f} {c2[1]:.1f}, {p2[0]} {p2[1]}"
    return d + (" Z" if closed else "")

def path(pts, fill="#111111", closed=True):
    return f'<path fill="{fill}" d="{smooth_path(pts, closed)}"/>'

def circle(cx, cy, r, fill="#ffffff"):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}"/>'

def svg(inner):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" fill-rule="evenodd">\n{inner}\n</svg>'

# --- A: head profile facing RIGHT. Snout -> brow -> horns/mane -> neck -> jaw.
A_head = [
    (452, 236), (428, 208), (392, 190), (352, 178), (320, 168),
    (302, 78), (274, 160), (242, 104), (216, 172), (186, 128),
    (156, 190), (140, 268), (150, 350), (186, 398), (248, 420),
    (318, 404), (372, 366), (404, 328), (432, 292), (452, 272),
]
a_inner = path(A_head) + circle(336, 208, 13)

# --- B: circular serpent. Thick ring (outer minus inner circle) + head.
B_ring = (
    '<path fill="#111111" d="M 256 44 '
    'A 212 212 0 1 1 44 256 A 212 212 0 0 1 256 44 Z '
    'M 256 122 A 134 134 0 1 0 390 256 A 134 134 0 0 0 256 122 Z"/>'
)
B_head = [(340, 92), (416, 104), (446, 150), (424, 196), (368, 202), (336, 158)]
B_horn = [(352, 100), (318, 34), (376, 62), (392, 100)]
b_inner = B_ring + path(B_head) + path(B_horn) + circle(398, 146, 10)

# --- C: front-facing head + swept wings (fan of 3 feather blades each side)
def wing(side):
    s = 1 if side == "L" else -1
    base_x = 222 if side == "L" else 290
    pts = []
    for i, (dx, dy, tip) in enumerate([
        (-210, -120, (-248, -84)), (-205, -60, (-240, -40)),
        (-190, 10, (-232, 56)), (-150, 80, (-198, 128)),
        (-95, 130, (-130, 196)),
    ]):
        pts.append((base_x + s * dx, 260 + dy))
    return pts

C_head = [
    (256, 148), (296, 162), (318, 200), (312, 252), (282, 296),
    (256, 310), (230, 296), (200, 252), (194, 200), (216, 162),
]
C_horn_l = [(222, 170), (150, 60), (210, 120), (232, 160)]
C_horn_r = [(290, 170), (362, 60), (302, 120), (280, 160)]
C_body = [(234, 384), (278, 384), (262, 452), (256, 498), (250, 452)]
c_inner = (
    path(C_horn_l) + path(C_horn_r) + path(C_head) + path(C_body) +
    circle(232, 208, 12) + circle(280, 208, 12)
)
# wings as feather blades: 3 tapered shapes per side
def blade(pts):
    return path(pts)
c_wings = ""
for side in ("L", "R"):
    s = -1 if side == "L" else 1
    bx = 218 if side == "L" else 294
    for i, (reach, drop, tip_r, tip_d) in enumerate([
        (215, -130, 248, 84), (205, -60, 238, 36), (185, 20, 226, 60),
        (140, 95, 190, 130), (90, 145, 118, 200),
    ]):
        blade_pts = [
            (bx, 262 + drop * 0.4),
            (bx + s * reach * 0.55, 262 + drop * 0.7),
            (bx + s * tip_r, 262 + tip_d),
            (bx + s * (tip_r - 40), 262 + tip_d - 18),
            (bx + s * reach * 0.45, 262 + drop * 0.15),
        ]
        c_wings += blade(blade_pts)
c_inner = c_wings + c_inner

os.makedirs("dragon-logos", exist_ok=True)
for name, inner in [("a-tribal", a_inner), ("b-serpent", b_inner), ("c-crest", c_inner)]:
    p = f"dragon-logos/{name}.svg"
    open(p, "w").write(svg(inner))
    # light background so black silhouettes read
    subprocess.run(["rsvg-convert", "-w", "512", "-h", "512", "-b", "white",
                    p, "-o", f"dragon-logos/{name}.png"], check=True)
    print("rendered", name)
