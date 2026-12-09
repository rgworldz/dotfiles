#!/usr/bin/env python3
"""Fetch Farside BTC/ETH ETF flow tables and emit etf_report.py input JSON.

Designed for unattended runs (e.g. GitHub Actions) where there is no
webfetch tool: tries the Farside page directly, and on 403/failure falls
back to the r.jina.ai reader proxy, which returns the same Markdown pipe
table. Locally the agent still prefers its own webfetch per SKILL.md.

Output JSON shape (stdout, or --out FILE):
  {"btc": {"sessions": [{"date": "2026-12-08", "total_m": 418.2,
                          "by_ticker": {"IBIT": 135.9, ...},
                          "pending": []}, ...]},
   "eth": {...}}

Units US$m. Parentheses are negative. A session whose fund cells are all
pending (`-`) gets total_m=null and every ticker in pending; a session
with some pending funds keeps its total and lists them in pending.
The trailing Total/Average/Maximum/Minimum statistics rows are ignored.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

PAGES = {
    "btc": (
        "https://farside.co.uk/btc/",
        ["IBIT", "FBTC", "BITB", "ARKB", "BTCO", "EZBC", "BRRR", "HODL", "BTCW", "MSBT", "GBTC", "BTC"],
    ),
    "eth": (
        "https://farside.co.uk/eth/",
        ["ETHA", "ETHB", "FETH", "ETHW", "TETH", "ETHV", "QETH", "EZET", "MSSE", "ETHE", "ETH"],
    ),
}
READER_PREFIX = "https://r.jina.ai/"
UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"
DATE_RE = re.compile(r"^(\d{2} [A-Z][a-z]{2} \d{4})$")


def fetch_text(url: str, timeout: int = 30) -> str:
    """Fetch Markdown for a page: direct first, reader proxy on any failure."""
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "text/html"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            text = resp.read().decode("utf-8", "replace")
        # A 200 can still be the raw HTML page (which happens to contain
        # "|" and "ETF Flow"); only accept actual Markdown date rows.
        if re.search(r"^\|\s*\d{2} [A-Z][a-z]{2} \d{4}\s*\|", text, re.MULTILINE):
            return text
        raise ValueError("direct response is not the Markdown flow table")
    except Exception as direct_exc:  # 403 is expected; fall through to the reader
        print(f"direct fetch failed for {url} ({direct_exc}); trying reader proxy", file=sys.stderr)
    # The reader 403s browser-style UAs; a curl-style UA + text Accept works.
    req = urllib.request.Request(
        READER_PREFIX + url,
        headers={"User-Agent": "curl/8.7.1", "Accept": "text/plain"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", "replace")


def parse_value(cell: str) -> float | None:
    """Parse a Farside cell: (1,234.5) -> -1234.5, \\- -> None (pending)."""
    cell = cell.strip().replace("\\.", ".").replace("\\-", "-")
    if cell in ("-", "", "–"):
        return None
    negative = cell.startswith("(") and cell.endswith(")")
    cell = cell.strip("()").replace(",", "")
    value = float(cell)
    return -value if negative else value


def parse_sessions(markdown: str, tickers: list[str]) -> list[dict]:
    sessions: list[dict] = []
    for line in markdown.splitlines():
        if not line.lstrip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < 2 or not DATE_RE.match(cells[0]):
            continue  # headers, fee/seed rows, trailing statistics rows
        if len(cells) != len(tickers) + 2:
            continue  # malformed/unexpected row; never guess alignment
        date = datetime.strptime(cells[0], "%d %b %Y").strftime("%Y-%m-%d")
        by_ticker: dict[str, float] = {}
        pending: list[str] = []
        for ticker, cell in zip(tickers, cells[1:-1]):
            value = parse_value(cell)
            if value is None:
                pending.append(ticker)
            else:
                by_ticker[ticker] = value
        total = parse_value(cells[-1])
        if len(pending) == len(tickers):
            total = None  # unreported session; Farside prints 0.0 here — do not trust it
        sessions.append({"date": date, "total_m": total, "by_ticker": by_ticker, "pending": pending})
    sessions.sort(key=lambda s: s["date"])
    return sessions


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch Farside ETF flows as etf_report JSON.")
    parser.add_argument("--out", default=None, help="Write JSON to FILE instead of stdout.")
    args = parser.parse_args()

    doc: dict[str, dict] = {}
    for key, (url, tickers) in PAGES.items():
        try:
            sessions = parse_sessions(fetch_text(url), tickers)
        except Exception as exc:
            print(f"Error: fetching {key} ({url}) failed: {exc}", file=sys.stderr)
            return 1
        if not sessions:
            print(f"Error: no sessions parsed for {key} from {url}", file=sys.stderr)
            return 1
        doc[key] = {"sessions": sessions}
        complete = [s for s in sessions if s["total_m"] is not None]
        print(f"{key}: {len(sessions)} sessions, latest complete {complete[-1]['date']} "
              f"total {complete[-1]['total_m']}", file=sys.stderr)

    text = json.dumps(doc, indent=2)
    if args.out:
        Path(args.out).write_text(text + "\n", encoding="utf-8")
        print(f"Wrote {args.out}", file=sys.stderr)
    else:
        print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
