#!/usr/bin/env python3
"""Turn the three Mahsuri / Langkawi naga source artworks in art/ into the
dark blood-red wallpapers of the Mahsuri Scene theme (3840x2160).

- art/mahsuri-dragon-moon*.jpg : ink-on-paper -> high-pass ink extraction so
  only brush lines and the red moon glow, paper falls to near-black.
- art/mahsuri-naga*.jpg and art/mahsuri-keris*.jpg are already dark art ->
  luminance mapped straight through the red ramp.

Run from this folder:  python3 recolor_wallpapers.py
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
ART = HERE / "art"
OUT = HERE / "wallpapers"
SIZE = (3840, 2160)

RAMPS = {
    "crimson": [
        (0.00, (4, 0, 0)), (0.10, (18, 1, 2)), (0.25, (58, 3, 4)),
        (0.45, (116, 5, 8)), (0.65, (170, 10, 15)), (0.82, (210, 26, 32)),
        (1.00, (240, 96, 90)),
    ],
    "ember": [
        (0.00, (5, 0, 0)), (0.10, (28, 1, 1)), (0.25, (78, 4, 3)),
        (0.45, (146, 9, 8)), (0.65, (205, 22, 18)), (0.82, (238, 56, 40)),
        (1.00, (252, 150, 120)),
    ],
    "dark": [
        (0.00, (2, 0, 0)), (0.12, (14, 0, 1)), (0.28, (42, 2, 3)),
        (0.48, (92, 4, 6)), (0.68, (150, 9, 13)), (0.85, (200, 22, 28)),
        (1.00, (232, 84, 80)),
    ],
}


def recolor(t: np.ndarray, ramp) -> np.ndarray:
    stops = np.array([p for p, _ in ramp], dtype=np.float32)
    cols = np.array([c for _, c in ramp], dtype=np.float32)
    out = np.zeros(t.shape + (3,), dtype=np.float32)
    for i in range(3):
        out[..., i] = np.interp(t, stops, cols[:, i])
    return np.clip(out, 0, 255).astype(np.uint8)


def load(prefix: str) -> np.ndarray:
    src = sorted(ART.glob(prefix + "*.jpg"))[0]
    img = Image.open(src).convert("RGB").resize(SIZE, Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


def luma(a: np.ndarray) -> np.ndarray:
    return 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]


def ink_on_paper(a: np.ndarray, gamma: float, red_k: float, cap: float) -> np.ndarray:
    """Ink-on-paper art: glow the dark brush marks and the red moon only."""
    l = luma(a)
    gray = Image.fromarray((l * 255).astype(np.uint8))
    blur = np.asarray(gray.filter(ImageFilter.GaussianBlur(55)), dtype=np.float32) / 255.0
    ink = np.clip((blur - l) * 3.2 + 0.02, 0, 1)
    redness = np.clip((a[..., 0] - np.maximum(a[..., 1], a[..., 2])) * 1.8, 0, 1)
    t = np.clip(ink + redness * red_k, 0, cap) ** gamma
    return t


def dark_art(a: np.ndarray, scale: float, gamma: float, cap: float = 0.85) -> np.ndarray:
    """Already dark art: stretch the luminance through the ramp."""
    return np.clip(luma(a) * scale, 0, cap) ** gamma


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [
        ("dark-1.jpg", "mahsuri-dragon-moon", ink_on_paper,
         dict(gamma=1.15, red_k=0.38, cap=0.80), "crimson"),
        ("dark-2.jpg", "mahsuri-naga", dark_art,
         dict(scale=1.6, gamma=1.15), "ember"),
        ("dark-3.jpg", "mahsuri-keris", dark_art,
         dict(scale=1.4, gamma=1.20), "dark"),
    ]
    for name, prefix, fn, kw, ramp in jobs:
        a = load(prefix)
        t = fn(a, **kw)
        img = Image.fromarray(recolor(t, RAMPS[ramp]), "RGB")
        img = img.filter(ImageFilter.UnsharpMask(radius=2, percent=35, threshold=2))
        dst = OUT / name
        img.save(dst, quality=92, subsampling=0, optimize=True)
        print(f"{name} <- {prefix} [{ramp}] mean={t.mean():.3f} {dst.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
