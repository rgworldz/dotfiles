#!/usr/bin/env python3
"""Format the scraper's JSON into a Telegram-friendly message.

Reads the JSON document from stdin, writes message text to stdout.

Styles:
  compact  (default) heading + monospace lines + one-line takeaway
  bold     heading + bold-label lines, no code block (font independent)
  mono     monospace table, no long source URLs

Fear & Greed is optional: pass --fng-value and --fng-label.
Funding is optional: pass --funding-rate (decimal per interval, e.g. 0.0001)
and --funding-hours (default 8, Binance BTCUSDT).
"""

import argparse
import json
import sys
from datetime import datetime, timedelta, timezone

TZ = timezone(timedelta(hours=8))
TZ_LABEL = "+08"
LABEL = 14


def usd(v: float) -> str:
    return f"${v:,.0f}"


def usd2(v: float) -> str:
    return f"${v:,.2f}"


def pct(v: float) -> str:
    return f"{v:+.2f}%"


def heading(doc: dict) -> str:
    stamp = datetime.fromisoformat(doc["as_of"]["spot"]).astimezone(TZ)
    return f"**₿ Bitcoin on-chain** · {stamp.day} {stamp:%b %Y}, {stamp:%H:%M} ({TZ_LABEL})"


def zone_line(doc: dict) -> str | None:
    """Spot below realized price is the accumulation zone; above it is not."""
    zone = doc.get("zone")
    if zone is None:
        spot = doc.get("spot_usd")
        realized = doc.get("realized_usd")
        if isinstance(spot, (int, float)) and isinstance(realized, (int, float)):
            if spot < realized:
                zone = "buy_dca"
            elif spot > realized:
                zone = "no_buy"
    if zone == "no_buy":
        return "🚩 Bitcoin is above Realized Price — no Buy and DCA"
    if zone != "buy_dca":
        return None
    line = "🟢 Bitcoin is below Realized Price and in Buy and DCA zone"
    days = doc.get("zone_days")
    if isinstance(days, int) and days > 0:
        unit = "day" if days == 1 else "days"
        line += f" · {days} {unit} and counting"
    return line


def takeaway(doc: dict) -> str:
    realized = doc["realized_usd"]
    balanced = doc["balanced_usd"]
    below = (realized - balanced) / realized * 100
    lines = [f"Balanced is {below:.1f}% below realized."]
    zone = zone_line(doc)
    if zone:
        lines.append(zone)
    return "\n".join(lines)


def fng_row(fng: tuple[str, str] | None) -> str | None:
    if not fng:
        return None
    return f"{'Fear & Greed':<{LABEL}}{fng[0]} · {fng[1]}"


def funding_text(rate: float, hours: int) -> str:
    """Period rate, plus the annualized rate if the interval stayed constant."""
    period = rate * 100
    annual = rate * (24 / hours) * 365 * 100
    return f"{period:+.4f}% / {hours}h · {annual:+.1f}%/yr"


def funding_row(funding: tuple[float, int] | None) -> str | None:
    if not funding:
        return None
    return f"{'Funding':<{LABEL}}{funding_text(*funding)}"


def style_compact(doc: dict, fng: tuple[str, str] | None, funding: tuple[float, int] | None) -> str:
    rows = [
        f"{'Spot':<{LABEL}}{usd(doc['spot_usd'])}",
        f"{'Realized':<{LABEL}}{usd(doc['realized_usd'])}  {pct(doc['vs_spot_pct']['realized'])}",
        f"{'Balanced':<{LABEL}}{usd(doc['balanced_usd'])}  {pct(doc['vs_spot_pct']['balanced'])}",
    ]
    for extra in (funding_row(funding), fng_row(fng)):
        if extra:
            rows.append(extra)
    return f"{heading(doc)}\n```\n" + "\n".join(rows) + f"\n```\n{takeaway(doc)}"


def style_bold(doc: dict, fng: tuple[str, str] | None, funding: tuple[float, int] | None) -> str:
    r = doc["vs_spot_pct"]["realized"]
    b = doc["vs_spot_pct"]["balanced"]
    rows = [
        f"**Spot** · {usd(doc['spot_usd'])}",
        f"**Realized** · {usd(doc['realized_usd'])} · {pct(r)} vs spot",
        f"**Balanced** · {usd(doc['balanced_usd'])} · {pct(b)} vs spot",
    ]
    if funding:
        rows.append(f"**Funding** · {funding_text(*funding)}")
    if fng:
        rows.append(f"**Fear & Greed** · {fng[0]} · {fng[1]}")
    return f"{heading(doc)}\n\n" + "\n".join(rows) + f"\n\n{takeaway(doc)}"


def style_mono(doc: dict, fng: tuple[str, str] | None, funding: tuple[float, int] | None) -> str:
    rows = [
        "Metric        USD          vs spot",
        f"{'Spot':<{LABEL}}{usd2(doc['spot_usd']):<12} 0.00%",
        f"{'Realized':<{LABEL}}{usd2(doc['realized_usd']):<12}{pct(doc['vs_spot_pct']['realized'])}",
        f"{'Balanced':<{LABEL}}{usd2(doc['balanced_usd']):<12}{pct(doc['vs_spot_pct']['balanced'])}",
    ]
    for extra in (funding_row(funding), fng_row(fng)):
        if extra:
            rows.append(extra)
    return f"{heading(doc)}\n```\n" + "\n".join(rows) + f"\n```\n{takeaway(doc)}"


STYLES = {"compact": style_compact, "bold": style_bold, "mono": style_mono}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--style", choices=STYLES, default="compact")
    parser.add_argument("--fng-value", default="")
    parser.add_argument("--fng-label", default="")
    parser.add_argument("--funding-rate", default="", help="decimal rate per interval")
    parser.add_argument("--funding-hours", type=int, default=8)
    args = parser.parse_args()

    try:
        doc = json.load(sys.stdin)
    except json.JSONDecodeError as exc:
        print(f"invalid JSON on stdin: {exc}", file=sys.stderr)
        return 1

    fng = (args.fng_value, args.fng_label) if args.fng_value and args.fng_label else None
    funding = None
    if args.funding_rate and args.funding_hours > 0:
        try:
            funding = (float(args.funding_rate), args.funding_hours)
        except ValueError:
            print(f"ignoring invalid funding rate: {args.funding_rate}", file=sys.stderr)
    print(STYLES[args.style](doc, fng, funding))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
