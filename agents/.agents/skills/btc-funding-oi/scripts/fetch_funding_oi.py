#!/usr/bin/env python3
"""Fetch BTC perp funding, open interest, and long/short ratios.

Venues (public REST, no API key):
  - Binance USDT-M futures (fapi.binance.com)
  - Bybit v5 linear (api.bybit.com)
  - Hyperliquid perps (api.hyperliquid.xyz/info)

Funding intervals differ: Binance/Bybit settle every 8h, Hyperliquid hourly.
All rates are normalised to an 8h-equivalent and an annualised rate so the
venues are comparable. Averages cover the last 30 funding periods on
Binance/Bybit (10 days) and the last 240 hourly periods on Hyperliquid (10 days).
"""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

BINANCE_BASE = "https://fapi.binance.com"
BYBIT_BASE = "https://api.bybit.com"
HYPERLIQUID_INFO = "https://api.hyperliquid.xyz/info"
SYMBOL_BINANCE = "BTCUSDT"
SYMBOL_BYBIT = "BTCUSDT"
SYMBOL_HL = "BTC"

CACHE_PATH = Path.home() / ".cache" / "btc-funding-oi" / "latest.json"
CACHE_TTL_SECONDS = 300
REQUEST_TIMEOUT = 15
HEADERS = {"Accept": "application/json", "User-Agent": "Mozilla/5.0"}

# Funding periods per year: 8h -> 3/day; 1h -> 24/day.
PERIODS_PER_YEAR_8H = 3 * 365
PERIODS_PER_YEAR_1H = 24 * 365


def get_json(url: str, retries: int = 3) -> Any:
    """GET JSON with backoff on HTTP 429."""
    for attempt in range(retries):
        req = urllib.request.Request(url, headers=HEADERS)
        try:
            with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code == 429 and attempt < retries - 1:
                time.sleep(0.4 * (2**attempt))
                continue
            raise


def post_json(url: str, payload: dict[str, Any], retries: int = 3) -> Any:
    """POST JSON with backoff on HTTP 429."""
    body = json.dumps(payload).encode("utf-8")
    headers = {**HEADERS, "Content-Type": "application/json"}
    for attempt in range(retries):
        req = urllib.request.Request(url, data=body, headers=headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code == 429 and attempt < retries - 1:
                time.sleep(0.4 * (2**attempt))
                continue
            raise


def fnum(value: Any) -> float | None:
    """Parse a numeric string/float, or return None."""
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def avg(values: list[float]) -> float | None:
    return sum(values) / len(values) if values else None


def ann_from_8h(rate_8h: float) -> float:
    return rate_8h * PERIODS_PER_YEAR_8H


def countdown(ts_ms: float | None) -> str | None:
    """Format milliseconds-until-timestamp as H:MM."""
    if ts_ms is None:
        return None
    secs = int((ts_ms / 1000.0) - time.time())
    if secs < 0:
        return "0:00"
    return f"{secs // 3600}:{(secs % 3600) // 60:02d}"


def base_row(venue: str) -> dict[str, Any]:
    return {
        "venue": venue,
        "mark_price": None,
        "funding_8h_pct": None,
        "funding_ann_pct": None,
        "funding_interval": None,
        "avg_funding_8h_pct": None,
        "avg_window_days": 10,
        "oi_btc": None,
        "oi_usd": None,
        "long_short_ratio": None,
        "next_funding_in": None,
    }


def fill_funding(row: dict[str, Any], rate: float, interval_hours: int, history_8h: list[float]) -> None:
    """Fill funding fields from a per-period rate, normalised to 8h-equivalent."""
    periods_per_year = PERIODS_PER_YEAR_1H if interval_hours == 1 else PERIODS_PER_YEAR_8H
    rate_8h = rate * (8 / interval_hours)
    row["funding_8h_pct"] = round(rate_8h * 100, 4)
    row["funding_ann_pct"] = round(rate * periods_per_year * 100, 1)
    row["funding_interval"] = f"{interval_hours}h"
    mean_hist = avg(history_8h)
    row["avg_funding_8h_pct"] = round(mean_hist * 100, 4) if mean_hist is not None else None


def fetch_binance() -> dict[str, Any]:
    row = base_row("Binance")
    prem = get_json(f"{BINANCE_BASE}/fapi/v1/premiumIndex?symbol={SYMBOL_BINANCE}")
    mark = fnum(prem.get("markPrice"))
    row["mark_price"] = round(mark, 2) if mark is not None else None

    rate = fnum(prem.get("lastFundingRate"))
    if rate is not None:
        hist = get_json(f"{BINANCE_BASE}/fapi/v1/fundingRate?symbol={SYMBOL_BINANCE}&limit=30")
        hist_rates = [fnum(h.get("fundingRate")) for h in hist] if isinstance(hist, list) else []
        hist_8h = [r for r in hist_rates if r is not None]
        fill_funding(row, rate, 8, hist_8h)

    row["next_funding_in"] = countdown(fnum(prem.get("nextFundingTime")))

    oi = get_json(f"{BINANCE_BASE}/fapi/v1/openInterest?symbol={SYMBOL_BINANCE}")
    oi_btc = fnum(oi.get("openInterest"))
    row["oi_btc"] = round(oi_btc, 3) if oi_btc is not None else None
    if oi_btc is not None and mark is not None:
        row["oi_usd"] = round(oi_btc * mark, 2)

    ls = get_json(
        f"{BINANCE_BASE}/futures/data/globalLongShortAccountRatio"
        f"?symbol={SYMBOL_BINANCE}&period=5m&limit=1"
    )
    if isinstance(ls, list) and ls:
        ratio = fnum(ls[-1].get("longShortRatio"))
        row["long_short_ratio"] = round(ratio, 2) if ratio is not None else None
    return row


def fetch_bybit() -> dict[str, Any]:
    row = base_row("Bybit")
    data = get_json(f"{BYBIT_BASE}/v5/market/tickers?category=linear&symbol={SYMBOL_BYBIT}")
    items = (data.get("result") or {}).get("list") or []
    if not items:
        raise RuntimeError(f"Bybit returned no ticker: {str(data)[:200]}")
    t = items[0]
    mark = fnum(t.get("markPrice"))
    row["mark_price"] = round(mark, 2) if mark is not None else None

    rate = fnum(t.get("fundingRate"))
    if rate is not None:
        hist = get_json(
            f"{BYBIT_BASE}/v5/market/funding/history?category=linear&symbol={SYMBOL_BYBIT}&limit=30"
        )
        hist_list = ((hist.get("result") or {}).get("list")) or []
        hist_8h = [r for r in (fnum(h.get("fundingRate")) for h in hist_list) if r is not None]
        fill_funding(row, rate, 8, hist_8h)

    row["next_funding_in"] = countdown(fnum(t.get("nextFundingTime")))

    oi_btc = fnum(t.get("openInterest"))
    oi_usd = fnum(t.get("openInterestValue"))
    row["oi_btc"] = round(oi_btc, 3) if oi_btc is not None else None
    if oi_usd is not None:
        row["oi_usd"] = round(oi_usd, 2)
    elif oi_btc is not None and mark is not None:
        row["oi_usd"] = round(oi_btc * mark, 2)

    acct = get_json(
        f"{BYBIT_BASE}/v5/market/account-ratio?category=linear&symbol={SYMBOL_BYBIT}"
        "&period=5min&limit=1"
    )
    acct_list = ((acct.get("result") or {}).get("list")) or []
    if acct_list:
        buy = fnum(acct_list[0].get("buyRatio"))
        sell = fnum(acct_list[0].get("sellRatio"))
        if buy is not None and sell:
            row["long_short_ratio"] = round(buy / sell, 2)
    return row


def fetch_hyperliquid() -> dict[str, Any]:
    row = base_row("Hyperliquid")
    meta_ctxs = post_json(HYPERLIQUID_INFO, {"type": "metaAndAssetCtxs"})
    universe = meta_ctxs[0].get("universe", [])
    ctxs = meta_ctxs[1]
    idx = next((i for i, u in enumerate(universe) if u.get("name") == SYMBOL_HL), None)
    if idx is None:
        raise RuntimeError("Hyperliquid universe has no BTC perp")
    ctx = ctxs[idx]

    mark = fnum(ctx.get("markPx"))
    row["mark_price"] = round(mark, 2) if mark is not None else None

    rate = fnum(ctx.get("funding"))
    if rate is not None:
        hist_8h: list[float] = []
        try:
            start_ms = int((time.time() - 10 * 86400) * 1000)
            hist = post_json(
                HYPERLIQUID_INFO,
                {"type": "fundingHistory", "coin": SYMBOL_HL, "startTime": start_ms},
            )
            if isinstance(hist, list):
                # Hourly rates -> 8h-equivalent for a comparable average.
                hist_8h = [r * 8 for r in (fnum(h.get("fundingRate")) for h in hist) if r is not None]
        except (urllib.error.URLError, RuntimeError):
            hist_8h = []
        fill_funding(row, rate, 1, hist_8h)

    # Hyperliquid settles hourly on the hour.
    now = datetime.now(timezone.utc)
    secs_to_hour = 3600 - (now.minute * 60 + now.second)
    row["next_funding_in"] = f"{secs_to_hour // 3600}:{(secs_to_hour % 3600) // 60:02d}"

    oi_btc = fnum(ctx.get("openInterest"))
    row["oi_btc"] = round(oi_btc, 3) if oi_btc is not None else None
    if oi_btc is not None and mark is not None:
        row["oi_usd"] = round(oi_btc * mark, 2)
    return row


FETCHERS = {"Binance": fetch_binance, "Bybit": fetch_bybit, "Hyperliquid": fetch_hyperliquid}


def fetch_all() -> dict[str, Any]:
    rows: list[dict[str, Any]] = []
    errors: dict[str, str] = {}
    for venue, fetcher in FETCHERS.items():
        try:
            rows.append(fetcher())
        except Exception as exc:  # one venue down must not sink the others
            errors[venue] = str(exc)

    total_oi_usd = sum(r["oi_usd"] for r in rows if r.get("oi_usd") is not None) or None
    return {
        "timestamp": time.time(),
        "timestamp_utc": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "rows": rows,
        "total_oi_usd": round(total_oi_usd, 2) if total_oi_usd is not None else None,
        "errors": errors,
    }


def load_cache() -> dict[str, Any] | None:
    if not CACHE_PATH.exists():
        return None
    try:
        data = json.loads(CACHE_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if time.time() - data.get("timestamp", 0) > CACHE_TTL_SECONDS:
        return None
    if not isinstance(data.get("rows"), list) or not data["rows"]:
        return None
    return data


def save_cache(data: dict[str, Any]) -> None:
    CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
    CACHE_PATH.write_text(json.dumps(data, indent=2), encoding="utf-8")


def _pct(rate_pct: float | None, digits: int = 4) -> str:
    return f"{rate_pct:+.{digits}f}%" if rate_pct is not None else "N/A"


def _usd(value: float | None) -> str:
    if value is None:
        return "N/A"
    if abs(value) >= 1e9:
        return f"${value / 1e9:.2f}B"
    return f"${value / 1e6:,.0f}M"


def _render_markdown_table(headers: list[str], formatted_rows: list[list[str]]) -> str:
    widths = [
        max(len(headers[i]), *(len(row[i]) for row in formatted_rows))
        for i in range(len(headers))
    ]

    def fmt_line(cols: list[str]) -> str:
        return "| " + " | ".join(cols[i].ljust(widths[i]) for i in range(len(cols))) + " |"

    sep = "|-" + "-|-".join("-" * w for w in widths) + "-|"
    lines = [fmt_line(headers), sep]
    lines.extend(fmt_line(row) for row in formatted_rows)
    return "\n".join(lines)


def format_table(data: dict[str, Any]) -> str:
    headers = [
        "Venue", "Mark", "Funding (8h eq.)", "Funding (ann.)",
        "Avg funding (10d)", "Open Interest", "OI (BTC)", "L/S", "Next funding",
    ]
    formatted_rows: list[list[str]] = []
    for r in data["rows"]:
        mark = f"${r['mark_price']:,.0f}" if r.get("mark_price") is not None else "N/A"
        ann = f"{r['funding_ann_pct']:+.1f}%" if r.get("funding_ann_pct") is not None else "N/A"
        oi_btc = f"{r['oi_btc']:,.0f}" if r.get("oi_btc") is not None else "N/A"
        ls = f"{r['long_short_ratio']:.2f}" if r.get("long_short_ratio") is not None else "N/A"
        formatted_rows.append([
            str(r["venue"]),
            mark,
            _pct(r.get("funding_8h_pct")),
            ann,
            _pct(r.get("avg_funding_8h_pct")),
            _usd(r.get("oi_usd")),
            oi_btc,
            ls,
            str(r.get("next_funding_in") or "N/A"),
        ])
    table = _render_markdown_table(headers, formatted_rows)
    total = _usd(data.get("total_oi_usd"))
    lines = [table, "", f"Total OI (3 venues): {total} · {data.get('timestamp_utc', '')}"]
    if data.get("errors"):
        failed = ", ".join(data["errors"].keys())
        lines.append(f"Unavailable: {failed}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch BTC perp funding & open interest.")
    parser.add_argument("--fresh", action="store_true", help="Bypass 5-minute cache.")
    parser.add_argument("--json", action="store_true", help="Output JSON.")
    args = parser.parse_args()

    data: dict[str, Any] | None = None
    if not args.fresh:
        data = load_cache()

    if data is None:
        try:
            data = fetch_all()
        except Exception as exc:
            print(f"Error: {exc}", file=sys.stderr)
            return 1
        if data["rows"]:
            save_cache(data)

    if not data["rows"]:
        print(f"Error: all venues failed: {data.get('errors')}", file=sys.stderr)
        return 1

    if args.json:
        print(json.dumps(data, indent=2))
    else:
        print(format_table(data))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
