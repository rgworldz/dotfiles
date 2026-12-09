#!/usr/bin/env python3
"""Bitcoin halving tracker.

Prints days elapsed since the most recent halving, the current price, and the
days until the next halving, then renders a "Bitcoin Price After Halvings"
chart that compares cycles at the same day offset, scaled to the base cycle's
halving price (the @HalvingTracker method).

Data: Blockchain.info market-price chart (keyless) for history, fallback
CoinGecko (public tier limited to the past 365 days). The current price for
today's as-of date comes from a live spot quote (median of Coinbase, Kraken,
Binance, Bitstamp, CoinGecko) because the Blockchain.info chart lags by a day.

Usage:
    python3 halving_tracker.py [--date YYYY-MM-DD] [--out chart.png]
"""

import argparse
import json
import sys
import urllib.request
from datetime import date, datetime, timedelta, timezone

HALVINGS = {
    2012: date(2012, 11, 28),
    2016: date(2016, 7, 9),
    2020: date(2020, 5, 11),
    2024: date(2024, 4, 20),
}
# Estimate: ~210k blocks after 2024-04-20. Update after the 2028 halving.
NEXT_HALVING_ESTIMATE = date(2028, 4, 17)

COLORS = {
    2012: "#b349e8",
    2016: "#4caf6e",
    2020: "#7fbbe7",
    2024: "#111111",
}


def http_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "halving-tracker/1.0"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode())


def fetch_blockchain_info():
    data = http_json(
        "https://api.blockchain.info/charts/market-price"
        "?timespan=all&format=json&sampled=false"
    )
    return [
        (datetime.fromtimestamp(p["x"], tz=timezone.utc).date(), float(p["y"]))
        for p in data["values"]
        if float(p["y"]) > 0
    ]


def fetch_coingecko():
    data = http_json(
        "https://api.coingecko.com/api/v3/coins/bitcoin/market_chart"
        "?vs_currency=usd&days=max"
    )
    return [
        (datetime.fromtimestamp(ts / 1000, tz=timezone.utc).date(), float(p))
        for ts, p in data["prices"]
    ]


SPOT_SOURCES = [
    (
        "Coinbase",
        "https://api.coinbase.com/v2/prices/BTC-USD/spot",
        lambda d: float(d["data"]["amount"]),
    ),
    (
        "Kraken",
        "https://api.kraken.com/0/public/Ticker?pair=XBTUSD",
        lambda d: float(d["result"]["XXBTZUSD"]["c"][0]),
    ),
    (
        "Binance",
        "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT",
        lambda d: float(d["price"]),
    ),
    (
        "Bitstamp",
        "https://www.bitstamp.net/api/v2/ticker/btcusd/",
        lambda d: float(d["last"]),
    ),
    (
        "CoinGecko",
        "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd",
        lambda d: float(d["bitcoin"]["usd"]),
    ),
]


def fetch_spot():
    """Median live BTC/USD spot quote, or None if every source fails."""
    quotes = []
    for _name, url, parse in SPOT_SOURCES:
        try:
            quotes.append(parse(http_json(url)))
        except Exception:  # noqa: BLE001 - one bad source must not break the rest
            continue
    quotes = sorted(q for q in quotes if q > 0)
    if not quotes:
        return None
    return quotes[len(quotes) // 2]


def fetch_series():
    errors = []
    for fn in (fetch_blockchain_info, fetch_coingecko):
        try:
            series = fn()
        except Exception as exc:  # noqa: BLE001 - report any fetch failure
            errors.append(f"{fn.__name__}: {exc}")
            continue
        if series:
            by_date = {}
            for d, p in series:  # keep the last close per date
                by_date[d] = p
            return by_date
    raise SystemExit(
        "Could not fetch BTC price history. " + " | ".join(errors)
    )


def price_on(by_date, day, max_back=4):
    """Close for `day`, or the nearest earlier date within `max_back` days."""
    for i in range(max_back):
        price = by_date.get(day - timedelta(days=i))
        if price is not None:
            return price
    return None


def build_summary(by_date, asof):
    cycle_years = sorted(HALVINGS)
    base_year = max(y for y in cycle_years if HALVINGS[y] <= asof)
    halving = HALVINGS[base_year]
    days_after = (asof - halving).days
    base_price = price_on(by_date, halving)
    current = price_on(by_date, asof)
    if current is None:
        raise SystemExit(f"No BTC price available for {asof.isoformat()}.")

    lines = [
        f"{asof.isoformat()}",
        "",
        f"{days_after} days after halving",
        "",
        f"Current: ${current:,.2f}",
    ]

    upcoming = [h for h in sorted(HALVINGS.values()) if h > asof]
    next_halving = upcoming[0] if upcoming else NEXT_HALVING_ESTIMATE
    days_to_next = (next_halving - asof).days
    if days_to_next > 0:
        lines.append("")
        lines.append(
            f"Next halving (est. {next_halving.isoformat()}): "
            f"{days_to_next} days away"
        )
    return lines, days_after, base_year, base_price


def make_chart(by_date, asof, days_after, base_year, base_price, out):
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        from matplotlib.ticker import FuncFormatter, LogLocator, MultipleLocator, NullLocator
    except ImportError:
        print(
            "matplotlib not installed; chart skipped "
            "(pip install matplotlib, or --break-system-packages on Homebrew Python)",
        )
        return False

    fig, ax = plt.subplots(figsize=(11, 7.5), dpi=150)
    plotted = []
    for year in sorted(HALVINGS):
        if HALVINGS[year] > asof:
            continue
        if year != base_year and price_on(by_date, HALVINGS[year]) is None:
            continue
        cycle_halving_price = (
            base_price if year == base_year else price_on(by_date, HALVINGS[year])
        )
        xs, ys = [], []
        for day in range(days_after + 1):
            price = price_on(by_date, HALVINGS[year] + timedelta(days=day))
            if price is None:
                continue
            xs.append(day)
            ys.append(price * (base_price / cycle_halving_price))
        if not xs:
            continue
        plotted.extend(ys)
        ax.plot(
            xs,
            ys,
            color=COLORS.get(year, "#555555"),
            linewidth=1.8 if year == base_year else 1.1,
            label=str(year),
        )

    ax.set_title("Bitcoin Price After Halvings", fontsize=15, fontweight="bold")
    ax.set_xlabel("Days After Halving")
    ax.set_ylabel(f"Price (Scaled to {base_year} Halving, log scale)")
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
    ax.legend(loc="upper right", frameon=False, title=None)
    fig.tight_layout()
    fig.savefig(out, facecolor="white")
    plt.close(fig)
    return True


def main():
    parser = argparse.ArgumentParser(description="Bitcoin halving tracker")
    parser.add_argument(
        "--date", default=None, help="As-of date YYYY-MM-DD (default: today UTC)"
    )
    parser.add_argument(
        "--out",
        default="bitcoin-price-after-halvings.png",
        help="Output chart path (default: ./bitcoin-price-after-halvings.png)",
    )
    parser.add_argument(
        "--caption-out",
        default=None,
        metavar="PATH",
        help="Also write a Telegram caption (days after halving, current price, "
        "next halving) to PATH, for sending below the chart photo",
    )
    args = parser.parse_args()

    asof = (
        date.fromisoformat(args.date)
        if args.date
        else datetime.now(timezone.utc).date()
    )
    by_date = fetch_series()
    if asof == datetime.now(timezone.utc).date():
        spot = fetch_spot()
        if spot is not None:
            by_date[asof] = spot  # live quote, since the chart data lags a day

    lines, days_after, base_year, base_price = build_summary(by_date, asof)
    print("\n".join(lines))

    if args.caption_out:
        current = next((l for l in lines if l.startswith("Current:")), "")
        nxt = next((l for l in lines if l.startswith("Next halving")), "")
        caption = f"⛏️ {days_after} days after the {base_year} halving\n{current}"
        if nxt:
            caption += f"\n{nxt} 📅"
        with open(args.caption_out, "w", encoding="utf-8") as fh:
            fh.write(caption + "\n")
        print(f"Caption saved to {args.caption_out}", file=sys.stderr)

    made = make_chart(by_date, asof, days_after, base_year, base_price, args.out)
    if made:
        print(f"\nChart saved to {args.out}")


if __name__ == "__main__":
    main()
