#!/usr/bin/env python3
"""Fetch Bitcoin realized price and balanced price from public chart APIs.

The Bitbo-like charts are served as JSON by the LookIntoBitcoin frontend API
(no authentication, no browser, no Accessibility permission). The primary
realized and balanced charts are fetched concurrently with the CoinGecko spot
price. Checkonchain's Plotly chart is an optional cross-check (``--check``)
parsed from a single HTML document. All sources are fetched over HTTPS; no Leaf
overlay, osascript, or GUI keystrokes are involved.
"""

from __future__ import annotations

import argparse
import base64
import json
import math
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

LOOKINTO_CHART_API = "https://frontend.api.lookintobitcoin.com/api/v2/charts/{slug}/"
LOOKINTO_PAGE = "https://www.lookintobitcoin.com/charts/{slug}/"
REALIZED_SLUG = "realized-price"
BALANCED_SLUG = "balanced-price"

CHECKONCHAIN_PAGE = (
    "https://charts.checkonchain.com/btconchain/pricing/"
    "pricing_onchainoriginals/pricing_onchainoriginals_light.html"
)
CHECKONCHAIN_CHART = (
    "https://charts-cdn.checkonchain.com/btconchain/pricing/"
    "pricing_onchainoriginals/pricing_onchainoriginals_light.html"
)
COINGECKO_SPOT = (
    "https://api.coingecko.com/api/v3/simple/price"
    "?ids=bitcoin&vs_currencies=usd&include_last_updated_at=true"
)
COINBASE_SPOT = "https://api.coinbase.com/v2/prices/BTC-USD/spot"

CACHE_PATH = Path.home() / ".cache" / "realized-price" / "latest.json"
TTL_SECONDS = 15 * 60
USER_AGENT = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)


class ScrapeError(RuntimeError):
    pass


@dataclass
class Reading:
    value: float
    as_of: str | None
    source: str


def http_get(url: str, timeout: float = 6.0, attempts: int = 2) -> bytes:
    last_error: Exception | None = None
    for attempt in range(attempts):
        request = urllib.request.Request(
            url,
            headers={
                "User-Agent": USER_AGENT,
                "Accept": "application/json,text/html;q=0.9,*/*;q=0.8",
                "Accept-Language": "en-US,en;q=0.9",
            },
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                if response.status != 200:
                    raise ScrapeError(f"GET {url} returned HTTP {response.status}")
                return response.read()
        except urllib.error.HTTPError as exc:
            if 400 <= exc.code < 500 and exc.code != 429:
                raise ScrapeError(f"GET {url} returned HTTP {exc.code}") from exc
            last_error = exc
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_error = exc
        if attempt + 1 < attempts:
            time.sleep(0.25)
    raise ScrapeError(f"GET {url} failed: {last_error}")


def as_sequence(value) -> list:
    if isinstance(value, list):
        return value
    if not isinstance(value, dict) or "bdata" not in value:
        return []
    raw = base64.b64decode(str(value["bdata"]) + "=" * (-len(str(value["bdata"])) % 4))
    dtype = value.get("dtype")
    if dtype == "f8":
        width, code = 8, "d"
    elif dtype == "f4":
        width, code = 4, "f"
    elif dtype == "i4":
        width, code = 4, "i"
    else:
        raise ScrapeError(f"unsupported chart array dtype: {dtype!r}")
    count = len(raw) // width
    return list(struct.unpack(f"<{count}{code}", raw[: count * width]))


def trace_last(trace: dict) -> tuple[float, str | None] | None:
    """Return the last finite y value and its matching x label."""
    x = as_sequence(trace.get("x"))
    y = as_sequence(trace.get("y"))
    if not y:
        return None
    limit = min(len(x), len(y)) if x else len(y)
    for index in range(limit - 1, -1, -1):
        value = y[index]
        if isinstance(value, (int, float)) and math.isfinite(value):
            label = x[index] if x and index < len(x) else None
            return float(value), str(label) if label is not None else None
    return None


def series_from_traces(traces: list, source: str) -> dict[str, Reading]:
    series: dict[str, Reading] = {}
    for trace in traces:
        if not isinstance(trace, dict):
            continue
        name = str(trace.get("name") or "").strip()
        last = trace_last(trace)
        if name and last is not None:
            series[name.lower()] = Reading(last[0], last[1], source)
    return series


def pick(series: dict[str, Reading], *names: str) -> Reading | None:
    for name in names:
        found = series.get(name.lower())
        if found is not None:
            return found
    return None


def fetch_lookinto(slug: str) -> tuple[dict[str, Reading], list]:
    page = LOOKINTO_PAGE.format(slug=slug)
    payload = http_get(LOOKINTO_CHART_API.format(slug=slug))
    try:
        document = json.loads(payload)
    except json.JSONDecodeError as exc:
        raise ScrapeError(f"LookIntoBitcoin returned invalid JSON for {slug}: {exc}") from exc
    traces = document.get("data") if isinstance(document, dict) else None
    if not isinstance(traces, list):
        raise ScrapeError(f"LookIntoBitcoin chart {slug} had no data traces")
    return series_from_traces(traces, page), traces


def days_below_realized(traces: list) -> int | None:
    """Trailing daily closes below that day's realized price, newest first."""
    price: list = []
    realized: list = []
    for trace in traces:
        if not isinstance(trace, dict):
            continue
        name = str(trace.get("name") or "").strip().lower()
        if name == "btc price":
            price = as_sequence(trace.get("y"))
        elif name in ("realized price", "realised price"):
            realized = as_sequence(trace.get("y"))
    if not price or not realized:
        return None
    streak = 0
    for index in range(min(len(price), len(realized)) - 1, -1, -1):
        close, level = price[index], realized[index]
        if not (
            isinstance(close, (int, float))
            and isinstance(level, (int, float))
            and math.isfinite(close)
            and math.isfinite(level)
        ):
            break
        if close < level:
            streak += 1
        else:
            break
    return streak


def parse_checkonchain(html: str) -> dict[str, Reading]:
    marker = html.find("Plotly.newPlot(")
    if marker < 0:
        raise ScrapeError("Checkonchain page did not include a Plotly chart")
    decoder = json.JSONDecoder()
    traces = None
    start = html.find("[", marker)
    while start >= 0:
        try:
            candidate, _ = decoder.raw_decode(html[start:])
        except json.JSONDecodeError:
            candidate = None
        if isinstance(candidate, list) and candidate and isinstance(candidate[0], dict):
            traces = candidate
            break
        start = html.find("[", start + 1)
    if traces is None:
        raise ScrapeError("could not decode Checkonchain Plotly trace data")
    return series_from_traces(traces, CHECKONCHAIN_CHART)


def fetch_checkonchain() -> dict[str, Reading]:
    payload = http_get(CHECKONCHAIN_CHART)
    return parse_checkonchain(payload.decode("utf-8", "replace"))


def fetch_coingecko_spot() -> Reading:
    payload = http_get(COINGECKO_SPOT)
    try:
        document = json.loads(payload)
        entry = document["bitcoin"]
        value = float(entry["usd"])
    except (json.JSONDecodeError, KeyError, TypeError, ValueError) as exc:
        raise ScrapeError(f"CoinGecko spot response was invalid: {exc}") from exc
    as_of = None
    stamp = entry.get("last_updated_at")
    if isinstance(stamp, (int, float)):
        as_of = datetime.fromtimestamp(stamp, timezone.utc).isoformat(timespec="seconds")
    return Reading(value, as_of, COINGECKO_SPOT)


def fetch_coinbase_spot() -> Reading:
    payload = http_get(COINBASE_SPOT)
    try:
        document = json.loads(payload)
        value = float(document["data"]["amount"])
    except (json.JSONDecodeError, KeyError, TypeError, ValueError) as exc:
        raise ScrapeError(f"Coinbase spot response was invalid: {exc}") from exc
    return Reading(value, None, COINBASE_SPOT)


def fetch_live(check: bool = False) -> dict:
    """Fetch the primary charts concurrently and fail fast on slow sources.

    Spot comes from CoinGecko so it cannot inherit a stale value from the
    chart's price trace. Checkonchain is fetched only when ``check`` is true.
    Coinbase and the chart price trace are fallbacks if CoinGecko fails.
    """
    failures: list[str] = []
    tasks: dict[str, tuple] = {
        "realized": (fetch_lookinto, REALIZED_SLUG),
        "balanced": (fetch_lookinto, BALANCED_SLUG),
        "spot": (fetch_coingecko_spot,),
    }
    if check:
        tasks["check"] = (fetch_checkonchain,)

    results: dict = {}
    with ThreadPoolExecutor(max_workers=len(tasks)) as pool:
        futures = {
            pool.submit(function, *arguments): name
            for name, (function, *arguments) in tasks.items()
        }
        for future in as_completed(futures):
            name = futures[future]
            try:
                results[name] = future.result()
            except ScrapeError as exc:
                failures.append(f"{name}: {exc}")

    lookinto_realized, realized_traces = results.get("realized") or ({}, [])
    lookinto_balanced, _balanced_traces = results.get("balanced") or ({}, [])
    check_series = results.get("check", {})

    realized = pick(lookinto_realized, "Realized Price", "Realised Price")
    if realized is None:
        realized = pick(check_series, "Realised Price", "Realized Price")
    balanced = pick(lookinto_balanced, "Balanced Price")
    if balanced is None:
        balanced = pick(check_series, "Balanced Price")

    spot = results.get("spot")
    if not isinstance(spot, Reading):
        spot = None
    if spot is None:
        try:
            spot = fetch_coinbase_spot()
        except ScrapeError as exc:
            failures.append(f"coinbase spot: {exc}")
    if spot is None:
        spot = pick(check_series, "Price") or pick(
            lookinto_realized, "BTC Price"
        ) or pick(lookinto_balanced, "BTC Price")

    if realized is None or balanced is None or spot is None:
        missing = [
            name
            for name, value in (("realized", realized), ("balanced", balanced), ("spot", spot))
            if value is None
        ]
        detail = "; ".join(failures) if failures else "no usable chart data"
        raise ScrapeError("missing " + ", ".join(missing) + " — " + detail)

    realized_cross = pick(check_series, "Realised Price", "Realized Price")
    balanced_cross = pick(check_series, "Balanced Price")
    if realized_cross is not None and realized_cross.source == realized.source:
        realized_cross = None
    if balanced_cross is not None and balanced_cross.source == balanced.source:
        balanced_cross = None

    return build_document(
        spot,
        realized,
        balanced,
        realized_cross,
        balanced_cross,
        days_below_realized(realized_traces),
    )


def pct_vs_spot(value: float | None, spot: float | None) -> float | None:
    if value is None or not spot:
        return None
    return (value / spot - 1.0) * 100.0


def build_document(
    spot: Reading,
    realized: Reading,
    balanced: Reading,
    realized_cross: Reading | None,
    balanced_cross: Reading | None,
    zone_days: int | None = None,
) -> dict:
    for name, reading in (
        ("spot", spot),
        ("realized", realized),
        ("balanced", balanced),
    ):
        if not 1000 <= reading.value <= 10_000_000:
            raise ScrapeError(f"{name} price is out of range: {reading.value}")

    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    below_realized = spot.value < realized.value
    if below_realized and not zone_days:
        zone_days = 1
    if not below_realized:
        zone_days = None
    if below_realized:
        zone = "buy_dca"
    elif spot.value > realized.value:
        zone = "no_buy"
    else:
        zone = None
    sources = {
        "spot": spot.source,
        "realized": realized.source,
        "balanced": balanced.source,
    }
    if realized_cross is not None:
        sources["realized_crosscheck"] = realized_cross.source
    if balanced_cross is not None:
        sources["balanced_crosscheck"] = balanced_cross.source

    return {
        "fetched_at": now,
        "ttl_seconds": TTL_SECONDS,
        "method": "public chart APIs (no browser automation)",
        "spot_usd": spot.value,
        "realized_usd": realized.value,
        "balanced_usd": balanced.value,
        "realized_crosscheck_usd": realized_cross.value if realized_cross else None,
        "balanced_crosscheck_usd": balanced_cross.value if balanced_cross else None,
        "vs_spot_pct": {
            "realized": pct_vs_spot(realized.value, spot.value),
            "balanced": pct_vs_spot(balanced.value, spot.value),
            "realized_crosscheck": pct_vs_spot(
                realized_cross.value if realized_cross else None, spot.value
            ),
            "balanced_crosscheck": pct_vs_spot(
                balanced_cross.value if balanced_cross else None, spot.value
            ),
        },
        "as_of": {
            "spot": spot.as_of,
            "realized": realized.as_of,
            "balanced": balanced.as_of,
            "realized_crosscheck": realized_cross.as_of if realized_cross else None,
            "balanced_crosscheck": balanced_cross.as_of if balanced_cross else None,
        },
        "sanity_balanced_below_realized": balanced.value < realized.value,
        "zone": zone,
        "zone_days": zone_days,
        "chart_url": LOOKINTO_PAGE.format(slug=BALANCED_SLUG),
        "sources": sources,
    }


def load_cache() -> dict | None:
    try:
        document = json.loads(CACHE_PATH.read_text())
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(document, dict) or "fetched_at" not in document:
        return None
    return document


def cache_is_fresh(document: dict) -> bool:
    try:
        fetched = datetime.fromisoformat(document["fetched_at"])
    except (TypeError, ValueError):
        return False
    if fetched.tzinfo is None:
        fetched = fetched.replace(tzinfo=timezone.utc)
    age = (datetime.now(timezone.utc) - fetched).total_seconds()
    return 0 <= age < TTL_SECONDS


def save_cache(document: dict) -> None:
    CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
    tmp = CACHE_PATH.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(document, indent=2) + "\n")
    tmp.replace(CACHE_PATH)


SOURCE_LABELS = {
    "charts-cdn.checkonchain.com": "checkonchain.com",
    "charts.checkonchain.com": "checkonchain.com",
    "frontend.api.lookintobitcoin.com": "lookintobitcoin.com",
    "api.coinbase.com": "coinbase.com",
    "api.coingecko.com": "coingecko.com",
}


def short_source(url: str) -> str:
    parsed = urllib.parse.urlparse(url)
    host = parsed.netloc.removeprefix("www.")
    label = SOURCE_LABELS.get(host)
    if label:
        return label
    tail = parsed.path.rstrip("/").split("/")[-1]
    return f"{host}/{tail}" if tail else host


def format_as_of(value: str | None) -> str:
    if not value:
        return "—"
    text = value.replace("T", " ").replace("Z", "")
    return text[:16] + " UTC" if value.endswith("Z") else text[:16]


def fmt_usd(value) -> str:
    if not isinstance(value, (int, float)):
        return "—"
    return f"${value:,.2f}"


def fmt_pct(value, spot_row: bool = False) -> str:
    if spot_row:
        return "0.00%"
    if not isinstance(value, (int, float)):
        return "—"
    return f"{value:+.2f}%"


def zone_status(document: dict) -> str | None:
    """Spot below realized price is the accumulation zone; above it is not."""
    zone = document.get("zone")
    if zone is None:
        spot = document.get("spot_usd")
        realized = document.get("realized_usd")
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
    days = document.get("zone_days")
    if isinstance(days, int) and days > 0:
        unit = "day" if days == 1 else "days"
        line += f" · {days} {unit} and counting"
    return line


def render_table(document: dict) -> str:
    pcts = document.get("vs_spot_pct") or {}
    as_of = document.get("as_of") or {}
    sources = document.get("sources") or {}

    rows = [
        (
            "BTC Spot Price",
            fmt_usd(document.get("spot_usd")),
            fmt_pct(0, spot_row=True),
            format_as_of(as_of.get("spot")),
            short_source(sources.get("spot", "")),
        ),
        (
            "Realized Price",
            fmt_usd(document.get("realized_usd")),
            fmt_pct(pcts.get("realized")),
            format_as_of(as_of.get("realized")),
            short_source(sources.get("realized", "")),
        ),
        (
            "Balanced Price",
            fmt_usd(document.get("balanced_usd")),
            fmt_pct(pcts.get("balanced")),
            format_as_of(as_of.get("balanced")),
            short_source(sources.get("balanced", "")),
        ),
    ]
    if document.get("realized_crosscheck_usd") is not None:
        rows.append(
            (
                "Realized Price (Checkonchain)",
                fmt_usd(document.get("realized_crosscheck_usd")),
                fmt_pct(pcts.get("realized_crosscheck")),
                format_as_of(as_of.get("realized_crosscheck")),
                short_source(sources.get("realized_crosscheck", "")),
            )
        )
    if document.get("balanced_crosscheck_usd") is not None:
        rows.append(
            (
                "Balanced Price (Checkonchain)",
                fmt_usd(document.get("balanced_crosscheck_usd")),
                fmt_pct(pcts.get("balanced_crosscheck")),
                format_as_of(as_of.get("balanced_crosscheck")),
                short_source(sources.get("balanced_crosscheck", "")),
            )
        )

    headers = ("Metric", "USD Value", "% vs Spot", "Data As Of", "Source")
    widths = [len(header) for header in headers]
    for row in rows:
        for index, cell in enumerate(row):
            widths[index] = max(widths[index], len(cell))

    def line(cells):
        return "  ".join(cell.ljust(widths[index]) for index, cell in enumerate(cells)).rstrip()

    output = [line(headers), line(tuple("-" * width for width in widths))]
    output.extend(line(row) for row in rows)
    status = zone_status(document)
    if status:
        output.extend(("", status))
    return "\n".join(output)


def emit(document: dict, as_json: bool, cached: bool) -> None:
    if as_json:
        printed = dict(document)
        printed["cached"] = cached
        print(json.dumps(printed, indent=2))
        return
    print(render_table(document))


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Fetch Bitcoin realized price and balanced price from public chart APIs."
    )
    parser.add_argument(
        "--fresh",
        action="store_true",
        help="ignore the cache and fetch the public chart APIs again",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="also fetch Checkonchain cross-check data (slower)",
    )
    parser.add_argument("--json", action="store_true", help="print the JSON document")
    parser.add_argument(
        "--quiet",
        action="store_true",
        help="print only the table (the default)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    if not args.fresh:
        cached = load_cache()
        if cached and cache_is_fresh(cached):
            emit(cached, args.json, cached=True)
            return 0 if cached.get("sanity_balanced_below_realized") else 2
    document = fetch_live(check=args.check)
    save_cache(document)
    emit(document, args.json, cached=False)
    return 0 if document["sanity_balanced_below_realized"] else 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except ScrapeError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        print("error: interrupted", file=sys.stderr)
        sys.exit(1)
