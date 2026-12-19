#!/usr/bin/env python3
"""Recolor the current desktop wallpaper (/Users/rg8/Pictures/2-dragon.webp)
into three blood-red variants for the Sumi Blood Red Scene theme."""

from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

SRC = Path.home() / "Pictures" / "2-dragon.webp"
OUT = Path(__file__).resolve().parent / "wallpapers"
PREVIEW = Path(__file__).resolve().parent / ".preview"

RAMP = [
    (0.00, (4, 0, 0)),
    (0.10, (22, 1, 2)),
    (0.25, (64, 3, 4)),
    (0.45, (126, 6, 9)),
    (0.65, (184, 12, 17)),
    (0.82, (224, 36, 42)),
    (1.00, (255, 214, 205)),
]

RAMP_EMBER = [
    (0.00, (5, 0, 0)),
    (0.10, (28, 1, 1)),
    (0.25, (78, 4, 3)),
    (0.45, (146, 9, 8)),
    (0.65, (205, 22, 18)),
    (0.82, (240, 58, 42)),
    (1.00, (255, 224, 205)),
]

RAMP_DARK = [
    (0.00, (2, 0, 0)),
    (0.12, (14, 0, 1)),
    (0.28, (44, 2, 3)),
    (0.48, (96, 4, 6)),
    (0.68, (156, 9, 13)),
    (0.85, (208, 24, 30)),
    (1.00, (255, 196, 186)),
]


def recolor(lum: np.ndarray, ramp, gamma: float) -> np.ndarray:
    t = np.clip(lum, 0.0, 1.0) ** gamma
    stops = np.array([p for p, _ in ramp], dtype=np.float32)
    cols = np.array([c for _, c in ramp], dtype=np.float32)
    out = np.zeros(t.shape + (3,), dtype=np.float32)
    for i in range(3):
        out[..., i] = np.interp(t, stops, cols[:, i])
    return np.clip(out, 0, 255).astype(np.uint8)


def s_curve(lum: np.ndarray, amount: float) -> np.ndarray:
    x = np.clip(lum, 0.0, 1.0)
    smooth = x * x * (3.0 - 2.0 * x)
    return x * (1.0 - amount) + smooth * amount


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(exist_ok=True)
    img = Image.open(SRC).convert("RGB")
    lum_img = ImageOps.grayscale(img)
    lum = np.asarray(lum_img, dtype=np.float32) / 255.0

    # Gentle contrast lift so the dragon's dark forms stay readable in red.
    lum = s_curve(lum, 0.25)

    variants = [
        ("dark-1.jpg", RAMP, 1.05),
        ("dark-2.jpg", RAMP_EMBER, 0.90),
        ("dark-3.jpg", RAMP_DARK, 1.35),
    ]
    for name, ramp, gamma in variants:
        rgb = recolor(lum, ramp, gamma)
        out = Image.fromarray(rgb, mode="RGB")
        path = OUT / name
        out.save(path, quality=92, subsampling=0, optimize=True)
        out.resize((960, 540), Image.LANCZOS).save(PREVIEW / (Path(name).stem + ".png"))
        print(name, out.size, f"{path.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
