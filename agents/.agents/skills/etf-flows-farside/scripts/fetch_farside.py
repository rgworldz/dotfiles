#!/usr/bin/env python3
"""Fetch Farside BTC/ETH ETF flow tables and emit etf_report.py input JSON.

Designed for unattended runs (e.g. GitHub Actions) where there is no
webfetch tool. Fetch order per page:
  1. Direct page with urllib (a browser UA gets a 200 HTML page here,
     while curl gets 403) parsed as HTML, or as Markdown if that is
     what came back.
  2. r.jina.ai reader proxy (same Markdown table) on any failure.
     The proxy anonymous tier rejects some IPs/UAs, so it is only a
     fallback; it needs a curl-style UA + text Accept when it works.

Locally the agent still prefers its own webfetch per SKILL.md.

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
from html.parser import HTMLParser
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


def fetch_url(url: str, headers: dict[str, str], timeout: int = 30) -> str:
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", "replace")


def parse_value(cell: str) -> float | None:
    """Parse a Farside cell: (1,234.5) -> -1234.5, - -> None (pending)."""
    cell = cell.strip().replace("\\.", ".").replace("\\-", "-")
    if cell in ("-", "", "–"):
        return None
    negative = cell.startswith("(") and cell.endswith(")")
    cell = cell.strip("()").replace(",", "")
    value = float(cell)
    return -value if negative else value


def extract_sessions(rows: list[list[str]], tickers: list[str]) -> list[dict]:
    """Sessions from table rows of cells (date row = [date, *funds, total])."""
    sessions: list[dict] = []
    for cells in rows:
        if len(cells) < 2 or not DATE_RE.match(cells[0].strip()):
            continue  # headers, fee/seed rows, trailing statistics rows
        if len(cells) != len(tickers) + 2:
            continue  # malformed/unexpected row; never guess alignment
        date = datetime.strptime(cells[0].strip(), "%d %b %Y").strftime("%Y-%m-%d")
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


def parse_markdown(text: str, tickers: list[str]) -> list[dict]:
    rows = []
    for line in text.splitlines():
        if line.lstrip().startswith("|"):
            rows.append([c.strip() for c in line.strip().strip("|").split("|")])
    return extract_sessions(rows, tickers)


class _TableRows(HTMLParser):
    """Collect <tr> rows as lists of cell text."""

    def __init__(self) -> None:
        super().__init__()
        self.rows: list[list[str]] = []
        self._row: list[str] | None = None
        self._cell: list[str] | None = None

    def handle_starttag(self, tag: str, attrs) -> None:
        if tag == "tr":
            self._row = []
        elif tag in ("td", "th") and self._row is not None:
            self._cell = []

    def handle_data(self, data: str) -> None:
        if self._cell is not None:
            self._cell.append(data)

    def handle_endtag(self, tag: str) -> None:
        if tag in ("td", "th") and self._cell is not None and self._row is not None:
            self._row.append("".join(self._cell).strip())
            self._cell = None
        elif tag == "tr" and self._row is not None:
            if self._row:
                self.rows.append(self._row)
            self._row = None


def parse_html(text: str, tickers: list[str]) -> list[dict]:
    parser = _TableRows()
    parser.feed(text)
    return extract_sessions(parser.rows, tickers)


def fetch_sessions(url: str, tickers: list[str]) -> list[dict]:
    """Sessions for one page: direct (HTML or Markdown), then reader proxy."""
    errors: list[str] = []
    try:
        text = fetch_url(url, {"User-Agent": UA, "Accept": "text/html"})
        sessions = parse_html(text, tickers) or parse_markdown(text, tickers)
        if sessions:
            return sessions
        errors.append("direct response contained no flow table")
    except Exception as exc:  # 403 etc.
        errors.append(f"direct fetch failed: {exc}")

    print(f"{url}: {'; '.join(errors)}; trying reader proxy", file=sys.stderr)
    # The reader 403s/401s browser-style UAs; a curl-style UA + text Accept works.
    text = fetch_url(
        READER_PREFIX + url,
        {"User-Agent": "curl/8.7.1", "Accept": "text/plain"},
    )
    return parse_markdown(text, tickers) or parse_html(text, tickers)


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch Farside ETF flows as etf_report JSON.")
    parser.add_argument("--out", default=None, help="Write JSON to FILE instead of stdout.")
    args = parser.parse_args()

    doc: dict[str, dict] = {}
    for key, (url, tickers) in PAGES.items():
        try:
            sessions = fetch_sessions(url, tickers)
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
