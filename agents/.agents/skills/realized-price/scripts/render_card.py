#!/usr/bin/env python3
"""Render the realized-price JSON as a portrait PNG card (Telegram mobile).

Input: JSON from scrape_via_leaf.py --json, via stdin or --input FILE.
Output: PNG to --out (default ./realized-price.png), dark card matching the
ETF/Derive report cards. Honest 0-based bars for Spot / Realized / Balanced.

Exit 2 (and no image) when Balanced is NOT below Realized — the same
sanity failure the scraper signals; never present that pair as a ranking.
"""

from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime
from pathlib import Path

BG = "#0f1115"
FG = "#f2f4f8"
MUTED = "#9aa4b2"
TEAL = "#2a9d8f"
BLUE = "#7fbbe7"
ORANGE = "#e76f51"


def zone_text(doc: dict) -> tuple[str, str]:
    """(label, colour): spot below Realized Price is the accumulation zone."""
    zone = doc.get("zone")
    spot, realized = doc.get("spot_usd"), doc.get("realized_usd")
    if zone is None and isinstance(spot, (int, float)) and isinstance(realized, (int, float)):
        zone = "buy_dca" if spot < realized else "no_buy"
    if zone == "no_buy":
        return "ABOVE REALIZED PRICE — no Buy and DCA", ORANGE
    label = "BUY AND DCA ZONE · spot below Realized"
    days = doc.get("zone_days")
    if isinstance(days, int) and days > 0:
        label += f" · {days} day{'s' if days != 1 else ''} and counting"
    return label, TEAL


def make_image(doc: dict, out: str) -> bool:
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib not installed; image skipped", file=sys.stderr)
        return False

    plt.rcParams.update({
        "font.family": "DejaVu Sans",
        "text.color": FG,
        "axes.edgecolor": MUTED,
        "axes.labelcolor": FG,
        "xtick.color": MUTED,
        "ytick.color": FG,
    })
    fig, ax = plt.subplots(figsize=(6.2, 3.9), dpi=200)
    fig.patch.set_facecolor(BG)
    ax.set_facecolor(BG)

    stamp_raw = (doc.get("as_of") or {}).get("spot", "")
    try:
        stamp = datetime.fromisoformat(stamp_raw).strftime("%d %b %Y")
    except ValueError:
        stamp = stamp_raw[:10]
    fig.text(0.06, 0.96, "Bitcoin On-Chain Prices", fontsize=19, fontweight="bold", color=FG, va="top")
    fig.text(0.06, 0.885, stamp, fontsize=12.5, color=MUTED, va="top")

    rows = [
        ("Spot", doc["spot_usd"], "spot", TEAL),
        ("Realized", doc["realized_usd"], "realized", BLUE),
        ("Balanced", doc["balanced_usd"], "balanced", ORANGE),
    ]
    labels = [r[0] for r in rows][::-1]
    values = [r[1] for r in rows][::-1]
    colors = [r[3] for r in rows][::-1]
    keys = [r[2] for r in rows][::-1]
    bars = ax.barh(labels, values, color=colors, height=0.58)
    vs = doc.get("vs_spot_pct") or {}
    for bar, key, value in zip(bars, keys, values):
        pct = vs.get(key)
        label = f"${value:,.0f}" + (f"  ({pct:+.1f}% vs spot)" if isinstance(pct, (int, float)) and key != "spot" else "")
        ax.text(value * 1.015, bar.get_y() + bar.get_height() / 2, label,
                va="center", ha="left", fontsize=11.5, fontweight="bold", color=FG)
    ax.set_xlim(0, max(values) * 1.58)
    ax.set_xlabel("US$", fontsize=10)
    ax.tick_params(axis="y", labelsize=12)
    ax.tick_params(axis="x", labelsize=9)
    for spine in ("top", "right"):
        ax.spines[spine].set_visible(False)
    ax.grid(axis="x", color="#ffffff", alpha=0.08, linewidth=0.7)
    ax.set_axisbelow(True)

    label, color = zone_text(doc)
    fig.text(0.06, 0.045, label, fontsize=11.5, fontweight="bold", color=color, va="bottom")
    fig.text(0.06, 0.005, "Source: LookIntoBitcoin realized/balanced charts · CoinGecko spot",
             fontsize=8.5, color=MUTED, va="bottom")

    fig.tight_layout(rect=(0, 0.10, 1, 0.84))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out, facecolor=BG)
    plt.close(fig)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="Render realized-price JSON as a PNG card.")
    parser.add_argument("--input", default="-", help="JSON input file (default: stdin)")
    parser.add_argument("--out", default="realized-price.png", help="PNG path (default: ./realized-price.png)")
    args = parser.parse_args()

    raw = sys.stdin.read() if args.input == "-" else Path(args.input).read_text(encoding="utf-8")
    try:
        doc = json.loads(raw)
    except json.JSONDecodeError as exc:
        print(f"invalid JSON input: {exc}", file=sys.stderr)
        return 1

    spot, realized, balanced = doc.get("spot_usd"), doc.get("realized_usd"), doc.get("balanced_usd")
    if not all(isinstance(v, (int, float)) for v in (spot, realized, balanced)):
        print("Error: missing spot/realized/balanced values", file=sys.stderr)
        return 1
    if not doc.get("sanity_balanced_below_realized", balanced < realized) or balanced >= realized:
        print("Error: Balanced Price is not below Realized Price (sanity failure); no card rendered",
              file=sys.stderr)
        return 2

    if make_image(doc, args.out):
        print(f"Image saved to {args.out}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
