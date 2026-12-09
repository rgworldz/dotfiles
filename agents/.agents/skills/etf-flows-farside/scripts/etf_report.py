#!/usr/bin/env python3
"""Render Farside ETF flows as a Telegram-ready card (Markdown + PNG).

Input is JSON on stdin (or --input FILE) produced by the agent from the
webfetch tables, e.g.:

    {"btc": {"label": "US spot BTC ETF", "sessions": [
        {"date": "2026-12-08", "total_m": 418.2,
         "by_ticker": {"IBIT": 135.9, "FBTC": 298.2}, "pending": []}]},
     "eth": {"label": "US spot ETH ETF", "sessions": [
        {"date": "2026-12-08", "total_m": -10.3, "by_ticker": {...}, "pending": []}]}}

Units are US$ millions. Sessions with total_m=null are provisional
(all funds unreported) and are dropped from every computation; their
pending tickers are reported in the caption.

Output: Telegram Markdown on stdout (bold-label lines, no pipe table),
plus a portrait PNG card sized for Telegram mobile unless --no-image.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request
from datetime import datetime
from pathlib import Path
from typing import Any

STABLECOIN_API = "https://stablecoins.llama.fi/stablecoin/{}"
STABLECOIN_IDS = (("USDT", 1), ("USDC", 2))  # DefiLlama ids, as in stablecoin-supply-defillama

INFLOW = "#2a9d8f"   # teal — colourblind-safe pair with OUTflow orange
OUTFLOW = "#e76f51"  # burnt orange
BG = "#0f1115"
FG = "#f2f4f8"
MUTED = "#9aa4b2"


def _circulating(row: dict[str, Any]) -> float:
    c = row.get("circulating") or {}
    if "peggedUSD" in c:
        return float(c["peggedUSD"])
    return sum(float(v) for v in c.values() if isinstance(v, (int, float)))


def fetch_stablecoins(window_days: int = 7) -> dict[str, Any]:
    """USDT/USDC circulating supply from DefiLlama's public API (no key).

    Returns per-coin 7d change plus a combined daily series (oldest first)
    for the chart panel. Same source/ids as the stablecoin-supply-defillama skill.
    """
    coins: list[dict[str, Any]] = []
    combined: dict[int, float] = {}
    for symbol, cid in STABLECOIN_IDS:
        req = urllib.request.Request(
            STABLECOIN_API.format(cid),
            headers={"User-Agent": "Mozilla/5.0", "Accept": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=60) as r:
            payload = json.load(r)
        rows = sorted(
            (x for x in payload.get("tokens", []) if x.get("circulating")),
            key=lambda x: x["date"],
        )
        if not rows:
            raise RuntimeError(f"no circulating data for {symbol}")
        last = rows[-1]
        target = last["date"] - window_days * 86400
        base = next((x for x in reversed(rows) if x["date"] <= target), rows[0])
        latest_v, base_v = _circulating(last), _circulating(base)
        coins.append({
            "symbol": symbol,
            "latest": latest_v,
            "latest_date": time.strftime("%Y-%m-%d", time.gmtime(last["date"])),
            "change_7d": latest_v - base_v,
            "pct_7d": (latest_v - base_v) / base_v * 100 if base_v else None,
        })
        for x in rows:
            combined[x["date"]] = combined.get(x["date"], 0.0) + _circulating(x)
    series = [
        {"date": time.strftime("%Y-%m-%d", time.gmtime(ts)), "combined": v}
        for ts, v in sorted(combined.items())
    ]
    total_change = sum(c["change_7d"] for c in coins)
    return {"coins": coins, "series": series, "combined_change_7d": total_change,
            "window_days": window_days}


def fmt_usd(v: float | None) -> str:
    """Signed compact USD: +$1.2B / -$478.1m / +$53.0m."""
    if v is None:
        return "N/A"
    sign = "+" if v > 0 else "-" if v < 0 else ""
    a = abs(v)
    if a >= 1e9:
        return f"{sign}${a / 1e9:.2f}B"
    if a >= 1e6:
        return f"{sign}${a / 1e6:,.1f}m"
    return f"{sign}${a:,.0f}"


def fmt_m(v: float | None) -> str:
    if v is None:
        return "N/A"
    sign = "+" if v > 0 else "-" if v < 0 else ""
    return f"{sign}${abs(v):,.1f}m"


def clean_sessions(series: dict[str, Any]) -> list[dict[str, Any]]:
    """Sessions with a real total, oldest first, sorted by date."""
    out = []
    for s in series.get("sessions", []):
        if s.get("total_m") is None:
            continue
        out.append(s)
    out.sort(key=lambda s: s.get("date", ""))
    return out


def streak(sessions: list[dict[str, Any]]) -> tuple[int, str] | None:
    """(length, 'inflow'/'outflow') of the run ending at the latest session."""
    if not sessions:
        return None
    def kind(v: float) -> str:
        return "inflow" if v > 0 else "outflow" if v < 0 else "flat"
    latest_kind = kind(sessions[-1]["total_m"])
    if latest_kind == "flat":
        return None
    n = 0
    for s in reversed(sessions):
        if kind(s["total_m"]) != latest_kind:
            break
        n += 1
    return n, latest_kind


def sum_last(sessions: list[dict[str, Any]], n: int) -> float | None:
    if not sessions:
        return None
    return sum(s["total_m"] for s in sessions[-n:])


def pretty_date(iso: str) -> str:
    try:
        return datetime.strptime(iso, "%Y-%m-%d").strftime("%d %b %Y")
    except ValueError:
        return iso


def fmt_m_img(v: float | None) -> str:
    """fmt_m with the dollar escaped for matplotlib mathtext."""
    return fmt_m(v).replace("$", r"\$")


def headline(doc: dict[str, Any]) -> str:
    parts = []
    for key in ("btc", "eth"):
        series = doc.get(key) or {}
        sessions = clean_sessions(series)
        if sessions:
            parts.append(f"{key.upper()} {fmt_m(sessions[-1]['total_m'])}")
    return " · ".join(parts)


def telegram_markdown(doc: dict[str, Any], breakdown: bool,
                      stable: dict[str, Any] | None = None) -> str:
    lines: list[str] = []
    btc_sessions = clean_sessions(doc.get("btc") or {})
    as_of = btc_sessions[-1]["date"] if btc_sessions else ""
    title = "**US Spot ETF Flows**"
    if as_of:
        title += f" · {pretty_date(as_of)}"
    lines.append(title)
    lines.append("")

    for key, short in (("btc", "BTC ETF"), ("eth", "ETH ETF")):
        series = doc.get(key) or {}
        sessions = clean_sessions(series)
        if not sessions:
            lines.append(f"**{short}** · N/A")
            continue
        latest = sessions[-1]
        word = "inflow" if latest["total_m"] > 0 else "outflow" if latest["total_m"] < 0 else "flat"
        lines.append(f"**{short}** · **{fmt_m(latest['total_m'])}** {word}")
        s5 = sum_last(sessions, 5)
        bits = [f"5-session {fmt_m(s5)}"]
        run = streak(sessions)
        if run:
            bits.append(f"{run[0]} {run[1]}{'s' if run[0] != 1 else ''} in a row")
        lines.append(" · ".join(bits))
        if breakdown:
            by_ticker = latest.get("by_ticker") or {}
            ranked = sorted(by_ticker.items(), key=lambda kv: -abs(kv[1]))
            top = ", ".join(f"{t} {fmt_m(v)}" for t, v in ranked[:4])
            if top:
                lines.append(f"Top funds: {top}")
        lines.append("")
        _ = short  # keep label stable for future series

    if stable:
        lines.append(f"**Stablecoins · {stable['window_days']}d supply**")
        coin_bits = []
        for c in stable["coins"]:
            pct = f" ({c['pct_7d']:+.2f}%)" if c.get("pct_7d") is not None else ""
            coin_bits.append(f"{c['symbol']} {fmt_usd(c['change_7d'])}{pct}")
        lines.append(" · ".join(coin_bits))
        lines.append(f"Combined {fmt_usd(stable['combined_change_7d'])}")
        lines.append("")

    notes = []
    for key in ("btc", "eth"):
        series = doc.get(key) or {}
        sessions = series.get("sessions", [])
        if not sessions:
            continue
        newest = max(sessions, key=lambda s: s.get("date", ""))
        if newest.get("total_m") is None:
            notes.append(f"{key.upper()} today unreported yet")
        elif newest.get("pending"):
            notes.append(f"{key.upper()} pending: {', '.join(newest['pending'])}")
    if notes:
        lines.append("Provisional — " + "; ".join(notes))
    lines.append("Source: Farside Investors" + (" · DefiLlama" if stable else ""))
    return "\n".join(lines).rstrip() + "\n"


def make_image(doc: dict[str, Any], out: str, days: int,
               stable: dict[str, Any] | None = None) -> bool:
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        from matplotlib.ticker import FuncFormatter
    except ImportError:
        print("matplotlib not installed; image skipped", file=sys.stderr)
        return False

    plt.rcParams.update({
        "font.family": "DejaVu Sans",
        "text.color": FG,
        "axes.edgecolor": MUTED,
        "axes.labelcolor": FG,
        "xtick.color": MUTED,
        "ytick.color": MUTED,
    })

    series_list = []
    for key, label in (("btc", "BTC ETF flows"), ("eth", "ETH ETF flows")):
        sessions = clean_sessions(doc.get(key) or {})[-days:]
        if sessions:
            series_list.append((key, label, sessions))
    if not series_list:
        print("no complete sessions to chart", file=sys.stderr)
        return False

    stable_series = (stable or {}).get("series", [])[-days:] if stable else []
    n_panels = len(series_list) + (1 if stable_series else 0)
    fig, axes = plt.subplots(n_panels, 1, figsize=(6.2, 2.6 * n_panels + 1.4), dpi=200, sharex=False)
    if n_panels == 1:
        axes = [axes]
    ax_list = list(axes)
    axes = ax_list[:len(series_list)]
    fig.patch.set_facecolor(BG)

    hl = headline(doc).replace("$", r"\$")
    as_of = series_list[0][2][-1]["date"]
    fig.text(0.06, 0.96, "US Spot ETF Flows", fontsize=19, fontweight="bold", color=FG, va="top")
    fig.text(0.06, 0.915, f"{hl}  ·  {pretty_date(as_of)}", fontsize=12.5, color=MUTED, va="top")

    for ax, (_key, label, sessions) in zip(axes, series_list):
        ax.set_facecolor(BG)
        dates = [pretty_date(s["date"]) for s in sessions]
        vals = [s["total_m"] for s in sessions]
        colors = [INFLOW if v > 0 else OUTFLOW if v < 0 else MUTED for v in vals]
        x = range(len(vals))
        ax.bar(x, vals, color=colors, width=0.72)
        ax.axhline(0, color=FG, linewidth=0.9)
        ax.set_title(label, fontsize=13, fontweight="bold", color=FG, loc="left", pad=8)
        ax.set_ylabel("US$m", fontsize=10)
        ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:+,.0f}"))
        ax.tick_params(axis="x", labelsize=8.5, rotation=45)
        ax.tick_params(axis="y", labelsize=9)
        # Show every other date label to stay legible on a phone.
        labels = [d if i % 2 == 0 or i == len(dates) - 1 else "" for i, d in enumerate(dates)]
        ax.set_xticks(list(x))
        ax.set_xticklabels(labels, ha="right")
        for spine in ("top", "right"):
            ax.spines[spine].set_visible(False)
        ax.grid(axis="y", color="#ffffff", alpha=0.08, linewidth=0.7)
        ax.set_axisbelow(True)
        # Label the latest bar — sign + colour, never colour alone.
        last = vals[-1]
        ax.annotate(
            fmt_m_img(last), (len(vals) - 1, last),
            textcoords="offset points", xytext=(0, 8 if last >= 0 else -16),
            ha="center", fontsize=11, fontweight="bold", color=FG,
        )

    if stable_series:
        ax = ax_list[-1]
        ax.set_facecolor(BG)
        vals_b = [s["combined"] / 1e9 for s in stable_series]
        dates = [pretty_date(s["date"]) for s in stable_series]
        chg = stable["combined_change_7d"] if stable else 0
        ax.plot(range(len(vals_b)), vals_b, color="#7fbbe7", linewidth=2.2, marker="o", markersize=4)
        ax.set_title(
            f"Stablecoin supply — USDT+USDC · 7d {fmt_usd(chg).replace('$', chr(92) + '$')}",
            fontsize=13, fontweight="bold", color=FG, loc="left", pad=8,
        )
        ax.set_ylabel("US$B", fontsize=10)
        ax.tick_params(axis="x", labelsize=8.5, rotation=45)
        ax.tick_params(axis="y", labelsize=9)
        labels = [d if i % 2 == 0 or i == len(dates) - 1 else "" for i, d in enumerate(dates)]
        ax.set_xticks(range(len(dates)))
        ax.set_xticklabels(labels, ha="right")
        for spine in ("top", "right"):
            ax.spines[spine].set_visible(False)
        ax.grid(axis="y", color="#ffffff", alpha=0.08, linewidth=0.7)
        ax.set_axisbelow(True)
        ax.annotate(
            f"${vals_b[-1]:,.1f}B".replace("$", r"\$"), (len(vals_b) - 1, vals_b[-1]),
            textcoords="offset points", xytext=(-8, 10), ha="right",
            fontsize=11, fontweight="bold", color=FG,
        )

    src = "Farside Investors" + (" · DefiLlama" if stable_series else "")
    fig.text(0.06, 0.02, f"Source: {src} · teal=inflow, orange=outflow · panels own scale",
             fontsize=8.5, color=MUTED)
    fig.tight_layout(rect=(0, 0.04, 1, 0.88))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out, facecolor=BG)
    plt.close(fig)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="ETF flows: Telegram Markdown + PNG card.")
    parser.add_argument("--input", default="-", help="JSON input file (default: stdin)")
    parser.add_argument("--out", default="etf-flows.png", help="PNG path (default: ./etf-flows.png)")
    parser.add_argument("--days", type=int, default=15, help="Chart sessions per series (default 15)")
    parser.add_argument("--breakdown", action="store_true", help="Add top funds per series to caption")
    parser.add_argument("--stablecoins", action="store_true",
                        help="Fetch USDT/USDC supply (DefiLlama, 7d change) and add caption section + chart panel")
    parser.add_argument("--no-image", action="store_true", help="Print Markdown only")
    args = parser.parse_args()

    raw = sys.stdin.read() if args.input == "-" else Path(args.input).read_text(encoding="utf-8")
    try:
        doc = json.loads(raw)
    except json.JSONDecodeError as exc:
        print(f"invalid JSON input: {exc}", file=sys.stderr)
        return 1

    if not clean_sessions(doc.get("btc") or {}) and not clean_sessions(doc.get("eth") or {}):
        print("Error: no complete sessions in input (all provisional?)", file=sys.stderr)
        return 1

    stable = None
    if args.stablecoins:
        try:
            stable = fetch_stablecoins(7)
        except Exception as exc:  # stablecoin leg is optional; ETF card must still render
            print(f"stablecoin fetch failed, continuing without it: {exc}", file=sys.stderr)

    print(telegram_markdown(doc, args.breakdown, stable), end="")
    if not args.no_image:
        if make_image(doc, args.out, args.days, stable):
            print(f"Image saved to {args.out}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
