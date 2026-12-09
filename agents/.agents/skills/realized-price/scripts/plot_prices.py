#!/usr/bin/env python3
"""Plot Spot vs Realized vs Balanced price since the latest halving.

Halving-tracker style: x = days after the halving, y = price (log scale).
Series come from the same LookIntoBitcoin chart APIs as scrape_via_leaf.py
(BTC Price trace + Realized/Balanced traces, daily, aligned by date);
today's spot point is the live CoinGecko quote, as in halving_tracker.py.

Usage:
    python3 plot_prices.py [--date YYYY-MM-DD] [--halving YYYY-MM-DD]
                           [--out prices-after-halving.png]

Exit 2 (no chart) when the latest Balanced is not below Realized — the
same sanity failure the scraper signals.
"""

from __future__ import annotations

import argparse
import importlib.util
import math
import sys
from datetime import date, datetime, timezone
from pathlib import Path

# Reuse the scraper's fetching/decoding (same directory).
_spec = importlib.util.spec_from_file_location(
    "scrape_via_leaf", Path(__file__).resolve().parent / "scrape_via_leaf.py"
)
scrape = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(scrape)

HALVINGS = [
    date(2012, 11, 28),
    date(2016, 7, 9),
    date(2020, 5, 11),
    date(2024, 4, 20),
]

SERIES_STYLE = {
    "Spot": ("#111111", 2.4, "-"),
    "Realized": ("#2f6fb2", 1.9, "-"),
    "Balanced": ("#e76f51", 1.9, "--"),
}


def trace_by_date(traces: list, name: str) -> dict[date, float]:
    """{date: value} for one trace, finite positive values only."""
    out: dict[date, float] = {}
    for trace in traces:
        if not isinstance(trace, dict) or str(trace.get("name") or "").strip().lower() != name.lower():
            continue
        xs = scrape.as_sequence(trace.get("x"))
        ys = scrape.as_sequence(trace.get("y"))
        for x, y in zip(xs, ys):
            if not (isinstance(y, (int, float)) and math.isfinite(y) and y > 0):
                continue
            try:
                d = datetime.strptime(str(x)[:10], "%Y-%m-%d").date()
            except ValueError:
                continue
            out[d] = float(y)
    return out


def latest_halving(asof: date) -> date:
    past = [h for h in HALVINGS if h <= asof]
    return past[-1] if past else HALVINGS[0]


def build_series(asof: date) -> dict[str, dict[date, float]]:
    _, realized_traces = scrape.fetch_lookinto(scrape.REALIZED_SLUG)
    _, balanced_traces = scrape.fetch_lookinto(scrape.BALANCED_SLUG)
    series = {
        "Spot": trace_by_date(realized_traces, "BTC Price"),
        "Realized": trace_by_date(realized_traces, "Realized Price"),
        "Balanced": trace_by_date(balanced_traces, "Balanced Price"),
    }
    if asof == datetime.now(timezone.utc).date():
        try:
            spot = scrape.fetch_coingecko_spot()
            series["Spot"][asof] = float(spot.value)
        except Exception as exc:  # trace close is an acceptable fallback
            print(f"live spot unavailable ({exc}); using chart trace", file=sys.stderr)
    return series


def zone_info(series: dict[str, dict[date, float]]) -> tuple[bool, int]:
    """(is_buy_zone, trailing days spot has closed below realized)."""
    spot, realized = series.get("Spot", {}), series.get("Realized", {})
    common = sorted(set(spot) & set(realized), reverse=True)
    if not common or spot[common[0]] >= realized[common[0]]:
        return False, 0
    days = 0
    for d in common:
        if spot[d] < realized[d]:
            days += 1
        else:
            break
    return True, days


def zone_label(series: dict[str, dict[date, float]]) -> str:
    is_buy, days = zone_info(series)
    if not is_buy:
        return "ABOVE REALIZED PRICE — no Buy and DCA"
    label = "BUY AND DCA ZONE · spot below Realized"
    if days:
        label += f" · {days} day{'s' if days != 1 else ''} and counting"
    return label


def telegram_caption(series: dict[str, dict[date, float]],
                     latest: dict[str, tuple[date, float]]) -> str:
    """Fun Telegram caption sent below the chart photo (zone info as text)."""
    spot = latest["Spot"][1]
    realized = latest["Realized"][1]
    balanced = latest["Balanced"][1]
    is_buy, days = zone_info(series)
    if is_buy:
        day_part = f"{days} day{'s' if days != 1 else ''} and counting" if days else "today"
        return (
            "🟢 Buy and DCA Zone! 🙌\n"
            f"Spot ${spot:,.0f} is below Realized ${realized:,.0f} — {day_part} 🚀✨\n"
            f"Balanced Price ${balanced:,.0f} is comfortably below too 😎"
        )
    return (
        "🚩 Above Realized Price — no Buy and DCA for now 🙂\n"
        f"Spot ${spot:,.0f} is above Realized ${realized:,.0f}, "
        f"with Balanced at ${balanced:,.0f} below 👀"
    )


def make_chart(series: dict[str, dict[date, float]], halving: date, asof: date, out: str) -> bool:
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        from matplotlib.ticker import FuncFormatter, LogLocator, MultipleLocator, NullLocator
    except ImportError:
        print("matplotlib not installed; chart skipped", file=sys.stderr)
        return False

    days_after = (asof - halving).days
    fig, ax = plt.subplots(figsize=(11, 7.5), dpi=150)
    plotted: list[float] = []
    for name, by_date in series.items():
        xs, ys = [], []
        for day in range(days_after + 1):
            value = by_date.get(halving.fromordinal(halving.toordinal() + day))
            if value is None:
                continue
            xs.append(day)
            ys.append(value)
        if not xs:
            continue
        plotted.extend(ys)
        color, linewidth, linestyle = SERIES_STYLE[name]
        ax.plot(xs, ys, color=color, linewidth=linewidth, linestyle=linestyle,
                label=f"{name}  ${ys[-1]:,.0f}")

    ax.set_title(f"Spot, Realized & Balanced Price After the {halving.year} Halving",
                 fontsize=15, fontweight="bold")
    ax.set_xlabel("Days After Halving")
    ax.set_ylabel("Price (log scale)")
    ax.set_yscale("log")
    ax.xaxis.set_major_locator(MultipleLocator(50))
    ax.tick_params(axis="x", labelsize=8)
    ax.set_xlim(0, days_after + 25)
    if plotted:
        ax.set_ylim(min(plotted) * 0.85, max(plotted) * 1.25)
    ax.yaxis.set_major_locator(LogLocator(base=10, subs=(1, 2, 5), numticks=20))
    ax.yaxis.set_minor_locator(NullLocator())
    ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _: f"${v:,.0f}"))
    ax.grid(True, which="major", linestyle="--", linewidth=0.4, alpha=0.5)
    ax.legend(loc="upper left", frameon=False, title=None)
    fig.tight_layout()
    fig.savefig(out, facecolor="white")
    plt.close(fig)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="Spot/Realized/Balanced since the halving.")
    parser.add_argument("--date", default=None, help="As-of date YYYY-MM-DD (default: today UTC)")
    parser.add_argument("--halving", default=None, help="Halving date YYYY-MM-DD (default: latest)")
    parser.add_argument("--out", default="prices-after-halving.png",
                        help="Output chart path (default: ./prices-after-halving.png)")
    parser.add_argument("--caption-out", default=None, metavar="PATH",
                        help="Also write the fun emoji Telegram caption (Buy/DCA zone text) to PATH")
    args = parser.parse_args()

    asof = date.fromisoformat(args.date) if args.date else datetime.now(timezone.utc).date()
    halving = date.fromisoformat(args.halving) if args.halving else latest_halving(asof)

    try:
        series = build_series(asof)
    except Exception as exc:
        print(f"Error: fetching series failed: {exc}", file=sys.stderr)
        return 1

    latest: dict[str, tuple[date, float]] = {}
    for name, by_date in series.items():
        usable = {d: v for d, v in by_date.items() if halving <= d <= asof}
        if not usable:
            print(f"Error: no {name} data between {halving} and {asof}", file=sys.stderr)
            return 1
        series[name] = usable
        d = max(usable)
        latest[name] = (d, usable[d])

    if latest["Balanced"][1] >= latest["Realized"][1]:
        print("Error: Balanced Price is not below Realized Price (sanity failure); no chart rendered",
              file=sys.stderr)
        return 2

    days_after = (asof - halving).days
    print(f"{asof.isoformat()}")
    print()
    print(f"{days_after} days after {halving.year} halving ({halving.isoformat()})")
    print()
    for name in ("Spot", "Realized", "Balanced"):
        d, v = latest[name]
        print(f"{name}: ${v:,.2f} (as of {d.isoformat()})")
    print(zone_label(series))
    if args.caption_out:
        Path(args.caption_out).write_text(telegram_caption(series, latest) + "\n", encoding="utf-8")
        print(f"Caption saved to {args.caption_out}", file=sys.stderr)

    if make_chart(series, halving, asof, args.out):
        print(f"\nChart saved to {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
