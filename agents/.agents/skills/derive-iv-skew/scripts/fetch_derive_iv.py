#!/usr/bin/env python3
"""Fetch BTC option IV & skew metrics from Derive's v3 public REST API."""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

DERIVE_BASE = "https://api.derive.xyz/v3/public"
CACHE_PATH = Path.home() / ".cache" / "derive-iv-skew" / "latest.json"
CACHE_TTL_SECONDS = 300
MAX_WORKERS = 4
REQUEST_TIMEOUT = 10
HEADERS = {
    "Content-Type": "application/json",
    "Accept": "application/json",
    "User-Agent": "Mozilla/5.0",
}


def post_json(endpoint: str, payload: dict[str, Any], retries: int = 4) -> Any:
    """Perform a POST request against Derive v3 public API and return `result`."""
    url = f"{DERIVE_BASE}/{endpoint}"
    body = json.dumps(payload).encode("utf-8")
    for attempt in range(retries):
        req = urllib.request.Request(url, data=body, headers=HEADERS, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            if "error" in data:
                raise RuntimeError(f"Derive API error on {endpoint}: {data['error']}")
            return data["result"]
        except urllib.error.HTTPError as exc:
            if exc.code == 429 and attempt < retries - 1:
                time.sleep(0.4 * (2**attempt))
                continue
            raise


def fetch_active_expiries() -> list[tuple[str, str, datetime, float]]:
    """Fetch all non-expired BTC option instruments and return sorted expiry metadata.

    Returns list of (yyyymmdd, ddmmmyy, exp_dt_utc, dte_days).
    """
    now = datetime.now(timezone.utc)
    seen_ymd: set[str] = set()
    page = 1
    while True:
        res = post_json(
            "get_all_instruments",
            {
                "instrument_type": "option",
                "currency": "BTC",
                "expired": False,
                "page": page,
                "page_size": 1000,
            },
        )
        for inst in res.get("instruments", []):
            parts = inst.get("instrument_name", "").split("-")
            if len(parts) == 4 and parts[0] == "BTC":
                seen_ymd.add(parts[1])
        pagination = res.get("pagination") or {}
        if page >= int(pagination.get("num_pages", 1)):
            break
        page += 1

    meta: list[tuple[str, str, datetime, float]] = []
    for ymd in seen_ymd:
        try:
            exp_dt = datetime.strptime(ymd, "%Y%m%d").replace(
                hour=8, minute=0, second=0, microsecond=0, tzinfo=timezone.utc
            )
        except ValueError:
            continue
        dte_days = (exp_dt - now).total_seconds() / 86400.0
        ddmmmyy = f"{exp_dt.day}{exp_dt.strftime('%b%y').upper()}"
        meta.append((ymd, ddmmmyy, exp_dt, dte_days))

    meta.sort(key=lambda x: x[3])
    return meta


def is_quarterly(exp_dt: datetime) -> bool:
    """Return True if expiry is a quarterly (last Friday of Mar/Jun/Sep/Dec)."""
    return exp_dt.month in (3, 6, 9, 12) and exp_dt.weekday() == 4 and exp_dt.day >= 24


def select_target_expiries(
    expiries_meta: list[tuple[str, str, datetime, float]], target_expiry: str | None
) -> list[tuple[str, str, datetime, float]]:
    """Select nearest, 25DEC26 (when active), ~30D-60D monthly, and quarterly expiries."""
    if target_expiry:
        wanted = target_expiry.upper()
        matches = [
            item
            for item in expiries_meta
            if item[1].upper() == wanted or item[0] == wanted
        ]
        if not matches:
            available = ", ".join(item[1] for item in expiries_meta)
            raise ValueError(f"Expiry '{target_expiry}' not found. Available: {available}")
        return matches

    active = [item for item in expiries_meta if item[3] > 0.05]
    if not active:
        active = expiries_meta
    if not active:
        return []

    selected: list[tuple[str, str, datetime, float]] = []
    seen: set[str] = set()

    def add_item(item: tuple[str, str, datetime, float]) -> None:
        if item[0] not in seen:
            seen.add(item[0])
            selected.append(item)

    # 1. Nearest weekly/monthly expiry
    add_item(active[0])

    # 2. 25DEC26 when active
    for item in active:
        if item[1].upper() == "25DEC26":
            add_item(item)
            break

    # 3. ~30D / next monthly expiry (prefer 25-70 DTE, closest to 45 DTE)
    remaining = [item for item in active if item[0] not in seen]
    mid_band = [item for item in remaining if 25.0 <= item[3] <= 70.0]
    if mid_band:
        add_item(min(mid_band, key=lambda x: abs(x[3] - 45.0)))
    elif remaining:
        add_item(min(remaining, key=lambda x: abs(x[3] - 35.0)))

    # 4. Next major quarterly expiry (>45 DTE quarterly, fallback to any quarterly)
    remaining = [item for item in active if item[0] not in seen]
    quarterlies_far = [item for item in remaining if is_quarterly(item[2]) and item[3] > 45.0]
    quarterlies_any = [item for item in remaining if is_quarterly(item[2])]
    if quarterlies_far:
        add_item(quarterlies_far[0])
    elif quarterlies_any:
        add_item(quarterlies_any[-1])

    selected.sort(key=lambda x: x[3])
    return selected


def compute_expiry_metrics(
    ddmmmyy: str, dte_days: float, tickers: dict[str, dict[str, Any]]
) -> dict[str, Any]:
    """Compute Spot, ATM IV, 25D Skew, 10D Skew, and Put/Call OI ratio from tickers."""
    spots: list[float] = []
    by_strike: dict[float, list[float]] = {}
    otm_puts: list[tuple[float, float, float]] = []
    otm_calls: list[tuple[float, float, float]] = []
    put_oi = 0.0
    call_oi = 0.0

    parsed_items: list[tuple[float, str, dict[str, Any]]] = []
    for name, t in tickers.items():
        parts = name.split("-")
        if len(parts) != 4:
            continue
        try:
            strike = float(parts[2])
        except ValueError:
            continue
        opt_type = parts[3]
        if opt_type not in ("C", "P"):
            continue

        idx_str = t.get("I")
        if idx_str is not None:
            try:
                idx_val = float(idx_str)
                if idx_val > 0:
                    spots.append(idx_val)
            except (TypeError, ValueError):
                pass
        parsed_items.append((strike, opt_type, t))

    spot = sum(spots) / len(spots) if spots else 0.0

    for strike, opt_type, t in parsed_items:
        stats = t.get("stats") or {}
        try:
            oi = float(stats.get("oi") or 0.0)
        except (TypeError, ValueError):
            oi = 0.0
        if opt_type == "P":
            put_oi += oi
        else:
            call_oi += oi

        pricing = t.get("option_pricing") or {}
        iv_raw = pricing.get("i")
        delta_raw = pricing.get("d")
        if iv_raw is None:
            continue
        try:
            iv_pct = float(iv_raw) * 100.0
        except (TypeError, ValueError):
            continue
        if iv_pct <= 0:
            continue

        by_strike.setdefault(strike, []).append(iv_pct)

        if delta_raw is not None and spot > 0:
            try:
                delta_f = float(delta_raw)
            except (TypeError, ValueError):
                continue
            if opt_type == "P" and strike <= spot:
                otm_puts.append((delta_f, strike, iv_pct))
            elif opt_type == "C" and strike >= spot:
                otm_calls.append((delta_f, strike, iv_pct))

    atm_strike: float | None = None
    atm_iv: float | None = None
    if by_strike and spot > 0:
        atm_strike = min(by_strike.keys(), key=lambda k: abs(k - spot))
        ivs = by_strike[atm_strike]
        atm_iv = sum(ivs) / len(ivs)

    put_25 = min(otm_puts, key=lambda x: abs(x[0] - (-0.25))) if otm_puts else None
    call_25 = min(otm_calls, key=lambda x: abs(x[0] - 0.25)) if otm_calls else None
    put_10 = min(otm_puts, key=lambda x: abs(x[0] - (-0.10))) if otm_puts else None
    call_10 = min(otm_calls, key=lambda x: abs(x[0] - 0.10)) if otm_calls else None

    skew_25d = (put_25[2] - call_25[2]) if (put_25 and call_25) else None
    rr_25d = (call_25[2] - put_25[2]) if (put_25 and call_25) else None
    skew_10d = (put_10[2] - call_10[2]) if (put_10 and call_10) else None
    pc_oi = (put_oi / call_oi) if call_oi > 0 else None

    return {
        "expiry": ddmmmyy,
        "dte": round(dte_days, 1),
        "spot": round(spot, 2),
        "atm_strike": atm_strike,
        "atm_iv": round(atm_iv, 2) if atm_iv is not None else None,
        "put_25d_strike": put_25[1] if put_25 else None,
        "put_25d_iv": round(put_25[2], 2) if put_25 else None,
        "call_25d_strike": call_25[1] if call_25 else None,
        "call_25d_iv": round(call_25[2], 2) if call_25 else None,
        "skew_25d": round(skew_25d, 2) if skew_25d is not None else None,
        "rr_25d": round(rr_25d, 2) if rr_25d is not None else None,
        "put_10d_strike": put_10[1] if put_10 else None,
        "put_10d_iv": round(put_10[2], 2) if put_10 else None,
        "call_10d_strike": call_10[1] if call_10 else None,
        "call_10d_iv": round(call_10[2], 2) if call_10 else None,
        "skew_10d": round(skew_10d, 2) if skew_10d is not None else None,
        "pc_oi": round(pc_oi, 2) if pc_oi is not None else None,
    }


def fetch_all_metrics(target_expiry: str | None = None) -> dict[str, Any]:
    """Fetch active expiries, fetch option tickers concurrently, and compute metrics."""
    expiries_meta = fetch_active_expiries()
    if target_expiry:
        candidates = select_target_expiries(expiries_meta, target_expiry)
    else:
        candidates = [item for item in expiries_meta if 0.05 < item[3] <= 200.0]
        if not candidates:
            candidates = expiries_meta

    tickers_by_exp: dict[str, dict[str, dict[str, Any]]] = {}
    with ThreadPoolExecutor(max_workers=MAX_WORKERS) as pool:
        futures = {
            pool.submit(
                post_json,
                "get_tickers",
                {"instrument_type": "option", "currency": "BTC", "expiry_date": ymd},
            ): ymd
            for ymd, _, _, _ in candidates
        }
        for fut in as_completed(futures):
            ymd = futures[fut]
            res = fut.result()
            tickers = res.get("tickers", res) if isinstance(res, dict) else {}
            if tickers:
                tickers_by_exp[ymd] = tickers

    if target_expiry:
        selected = candidates
    else:
        live_meta = [item for item in candidates if item[0] in tickers_by_exp]
        selected = select_target_expiries(live_meta, None)

    rows = [
        compute_expiry_metrics(ddmmmyy, dte_days, tickers_by_exp.get(ymd, {}))
        for ymd, ddmmmyy, _, dte_days in selected
    ]
    return {"timestamp": time.time(), "rows": rows}


def load_cache(target_expiry: str | None) -> dict[str, Any] | None:
    """Load cached payload if fresh (<5m) and matching requested expiry."""
    if not CACHE_PATH.exists():
        return None
    try:
        data = json.loads(CACHE_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None

    ts = data.get("timestamp", 0)
    if time.time() - ts > CACHE_TTL_SECONDS:
        return None

    rows = data.get("rows")
    if not isinstance(rows, list) or not rows:
        return None

    if target_expiry:
        wanted = target_expiry.upper()
        matched = [r for r in rows if str(r.get("expiry", "")).upper() == wanted]
        if not matched:
            return None
        return {"timestamp": ts, "rows": matched}

    return data


def save_cache(data: dict[str, Any]) -> None:
    """Persist default fetch result to ~/.cache/derive-iv-skew/latest.json."""
    CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
    CACHE_PATH.write_text(json.dumps(data, indent=2), encoding="utf-8")


def _render_markdown_table(headers: list[str], formatted_rows: list[list[str]]) -> str:
    """Render an aligned Markdown pipe table."""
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


def format_table(rows: list[dict[str, Any]]) -> str:
    """Format rows as the compact summary Markdown table."""
    headers = ["Expiry", "DTE", "Spot", "ATM Strike", "ATM IV", "25Δ Skew", "10Δ Skew", "P/C OI"]
    formatted_rows: list[list[str]] = []
    for r in rows:
        dte_str = f"{r['dte']:.1f}d"
        spot_str = f"${r['spot']:,.0f}" if r.get("spot") is not None else "N/A"
        atm_str = f"{r['atm_iv']:.1f}%" if r.get("atm_iv") is not None else "N/A"
        atm_strike_str = f"${r['atm_strike']:,.0f}" if r.get("atm_strike") is not None else "N/A"
        s25_str = f"{r['skew_25d']:+.1f}%" if r.get("skew_25d") is not None else "N/A"
        s10_str = f"{r['skew_10d']:+.1f}%" if r.get("skew_10d") is not None else "N/A"
        oi_str = f"{r['pc_oi']:.2f}" if r.get("pc_oi") is not None else "N/A"
        formatted_rows.append(
            [str(r["expiry"]), dte_str, spot_str, atm_strike_str, atm_str, s25_str, s10_str, oi_str]
        )
    return _render_markdown_table(headers, formatted_rows)


def _fmt_strike_iv(strike: float | None, iv: float | None) -> str:
    if strike is None or iv is None:
        return "N/A"
    return f"${strike:,.0f} ({iv:.1f}%)"


def format_rr_table(rows: list[dict[str, Any]]) -> str:
    """Format rows as the strike & risk-reversal breakdown Markdown table."""
    headers = [
        "Expiry",
        "ATM Strike",
        "25Δ Put Strike (IV)",
        "25Δ Call Strike (IV)",
        "25Δ RR (C-P)",
        "10Δ Put Strike (IV)",
        "10Δ Call Strike (IV)",
    ]
    formatted_rows: list[list[str]] = []
    for r in rows:
        atm_s = f"${r['atm_strike']:,.0f}" if r.get("atm_strike") is not None else "N/A"
        p25 = _fmt_strike_iv(r.get("put_25d_strike"), r.get("put_25d_iv"))
        c25 = _fmt_strike_iv(r.get("call_25d_strike"), r.get("call_25d_iv"))
        rr25 = f"{r['rr_25d']:+.1f}%" if r.get("rr_25d") is not None else "N/A"
        p10 = _fmt_strike_iv(r.get("put_10d_strike"), r.get("put_10d_iv"))
        c10 = _fmt_strike_iv(r.get("call_10d_strike"), r.get("call_10d_iv"))
        formatted_rows.append([str(r["expiry"]), atm_s, p25, c25, rr25, p10, c10])
    return _render_markdown_table(headers, formatted_rows)


IMG_INFLOW = "#2a9d8f"
IMG_OUTFLOW = "#e76f51"
IMG_BG = "#0f1115"
IMG_FG = "#f2f4f8"
IMG_MUTED = "#9aa4b2"


def _signed_pct(value: float | None, digits: int = 1) -> str:
    return f"{value:+.{digits}f}%" if value is not None else "N/A"


def format_telegram(rows: list[dict[str, Any]]) -> str:
    """Telegram-mobile Markdown: short bold-label lines, no wide pipe table."""
    spot = next((r["spot"] for r in rows if r.get("spot")), None)
    stamp = datetime.now(timezone.utc).strftime("%d %b %Y")
    head = "**BTC Options · Derive**"
    if spot:
        head += f" · Spot ${spot:,.0f}"
    lines = [head + f" · {stamp}", ""]
    for r in rows:
        lines.append(f"**{r['expiry']} ({r['dte']:.0f}d)**")
        atm = f"{r['atm_iv']:.1f}%" if r.get("atm_iv") is not None else "N/A"
        strike = f"${r['atm_strike']:,.0f}" if r.get("atm_strike") is not None else "N/A"
        lines.append(
            f"ATM {strike} · IV {atm} · 25Δ skew {_signed_pct(r.get('skew_25d'))}"
            f" · 10Δ {_signed_pct(r.get('skew_10d'))}"
        )
        pc = f"{r['pc_oi']:.2f}" if r.get("pc_oi") is not None else "N/A"
        lines.append(f"P/C OI {pc}")
        lines.append("")
    lines.append("Source: Derive v3")
    return "\n".join(lines)


def make_image(rows: list[dict[str, Any]], out: str) -> bool:
    """Portrait PNG card for Telegram mobile: IV term structure + 25Δ skew bars."""
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib not installed; image skipped", file=sys.stderr)
        return False

    plt.rcParams.update({
        "font.family": "DejaVu Sans",
        "text.color": IMG_FG,
        "axes.edgecolor": IMG_MUTED,
        "axes.labelcolor": IMG_FG,
        "xtick.color": IMG_MUTED,
        "ytick.color": IMG_FG,
    })
    fig, (ax_iv, ax_skew) = plt.subplots(2, 1, figsize=(6.2, 6.4), dpi=200)
    fig.patch.set_facecolor(IMG_BG)
    for ax in (ax_iv, ax_skew):
        ax.set_facecolor(IMG_BG)
        for spine in ("top", "right"):
            ax.spines[spine].set_visible(False)
        ax.grid(axis="y", color="#ffffff", alpha=0.08, linewidth=0.7)
        ax.set_axisbelow(True)

    spot = next((r["spot"] for r in rows if r.get("spot")), None)
    stamp = datetime.now(timezone.utc).strftime("%d %b %Y")
    title = "BTC Options · Derive"
    subtitle = f"{stamp}" + (f"  ·  Spot \\${spot:,.0f}" if spot else "")
    fig.text(0.06, 0.97, title, fontsize=19, fontweight="bold", color=IMG_FG, va="top")
    fig.text(0.06, 0.93, subtitle, fontsize=12.5, color=IMG_MUTED, va="top")

    iv_rows = [r for r in rows if r.get("atm_iv") is not None]
    if iv_rows:
        dtes = [r["dte"] for r in iv_rows]
        ivs = [r["atm_iv"] for r in iv_rows]
        ax_iv.plot(dtes, ivs, color=IMG_INFLOW, linewidth=2.2, marker="o", markersize=6,
                   markerfacecolor=IMG_BG, markeredgewidth=1.8)
        span = max(dtes) - min(dtes)
        ax_iv.set_xlim(min(dtes) - span * 0.08, max(dtes) + span * 0.08)
        for i, r in enumerate(iv_rows):
            ha = "left" if i == 0 else "right" if i == len(iv_rows) - 1 else "center"
            ax_iv.annotate(
                f"{r['atm_iv']:.1f}%", (r["dte"], r["atm_iv"]),
                textcoords="offset points", xytext=(0, 9), ha=ha,
                fontsize=11, fontweight="bold", color=IMG_FG,
            )
            if r.get("atm_strike") is not None:
                ax_iv.annotate(
                    f"ATM \\${r['atm_strike']:,.0f}", (r["dte"], r["atm_iv"]),
                    textcoords="offset points", xytext=(0, -18), ha=ha,
                    fontsize=9.5, color=IMG_MUTED,
                )
        lo, hi = min(ivs), max(ivs)
        pad = max((hi - lo) * 0.35, 2.0)
        ax_iv.set_ylim(lo - pad, hi + pad)
    ax_iv.set_title("ATM IV term structure", fontsize=13, fontweight="bold", color=IMG_FG, loc="left", pad=8)
    ax_iv.set_xlabel("Days to expiry", fontsize=10)
    ax_iv.set_ylabel("ATM IV %", fontsize=10)
    ax_iv.tick_params(labelsize=10)

    skew_rows = [r for r in rows if r.get("skew_25d") is not None]
    if skew_rows:
        labels = [
            f"{r['expiry']} ({r['dte']:.0f}d)\nATM \\${r['atm_strike']:,.0f}"
            if r.get("atm_strike") is not None else f"{r['expiry']} ({r['dte']:.0f}d)"
            for r in skew_rows
        ]
        vals = [r["skew_25d"] for r in skew_rows]
        colors = [IMG_OUTFLOW if v > 0 else IMG_INFLOW for v in vals]
        ax_skew.bar(range(len(vals)), vals, color=colors, width=0.62)
        ax_skew.axhline(0, color=IMG_FG, linewidth=0.9)
        ax_skew.set_xticks(range(len(vals)))
        ax_skew.set_xticklabels(labels, fontsize=9.5)
        for i, v in enumerate(vals):
            ax_skew.annotate(
                f"{v:+.1f}%", (i, v), textcoords="offset points",
                xytext=(0, 8 if v >= 0 else -16), ha="center",
                fontsize=11, fontweight="bold", color=IMG_FG,
            )
    ax_skew.set_title("25Δ skew (put IV − call IV)", fontsize=13, fontweight="bold", color=IMG_FG, loc="left", pad=8)
    ax_skew.set_ylabel("Skew %", fontsize=10)
    ax_skew.tick_params(labelsize=10)

    fig.text(0.06, 0.015, "Source: Derive v3  ·  orange = puts bid, teal = calls bid",
             fontsize=9, color=IMG_MUTED)
    fig.tight_layout(rect=(0, 0.04, 1, 0.90))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out, facecolor=IMG_BG)
    plt.close(fig)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch Derive v3 BTC option IV & skew.")
    parser.add_argument("--fresh", action="store_true", help="Bypass 5-minute cache.")
    parser.add_argument(
        "--expiry", type=str, default=None, help="Specific expiry (e.g. 25DEC26)."
    )
    parser.add_argument(
        "--rr", action="store_true", help="Show strike & risk-reversal breakdown table."
    )
    parser.add_argument("--json", action="store_true", help="Output JSON.")
    parser.add_argument(
        "--table", action="store_true",
        help="Output the pipe table (the pre-image default).",
    )
    parser.add_argument(
        "--telegram", action="store_true",
        help="Output Telegram-mobile Markdown (bold-label lines) instead of a pipe table.",
    )
    parser.add_argument(
        "--image", type=str, nargs="?", const="derive-iv.png", default=None, metavar="PATH",
        help="Render a portrait PNG card (IV term structure + 25Δ skew) to PATH "
        "(default report mode writes ./derive-iv.png).",
    )
    parser.add_argument(
        "--no-image", action="store_true",
        help="Suppress the default PNG; print the Markdown caption only.",
    )
    args = parser.parse_args()

    data: dict[str, Any] | None = None
    if not args.fresh:
        data = load_cache(args.expiry)

    if data is None:
        try:
            data = fetch_all_metrics(args.expiry)
        except (urllib.error.URLError, RuntimeError, ValueError) as exc:
            print(f"Error: {exc}", file=sys.stderr)
            return 1
        if args.expiry is None:
            save_cache(data)

    # Default report mode is image-first: PNG card + Telegram Markdown caption.
    # The pipe table is now opt-in (--table / --rr); --json stays machine-readable.
    image_path = None
    if not args.no_image:
        if args.image:
            image_path = args.image
        elif not args.json and not args.table and not args.rr:
            image_path = "derive-iv.png"
    if image_path and make_image(data["rows"], image_path):
        print(f"Image saved to {image_path}", file=sys.stderr)

    if args.json:
        print(json.dumps(data["rows"], indent=2))
    elif args.table:
        print(format_rr_table(data["rows"]) if args.rr else format_table(data["rows"]))
    elif args.rr and not args.telegram:
        print(format_rr_table(data["rows"]))
    else:
        print(format_telegram(data["rows"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
