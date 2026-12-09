---
name: etf-flows-farside
description: >
  Latest daily US spot Bitcoin and Ethereum ETF net flows from Farside
  Investors. Use when the user asks for spot ETF inflows or outflows,
  IBIT/FBTC/GBTC/ETHA flows, a daily ETF flow table, or an ETF flow
  card/report/image to post or share (e.g. to Telegram).
---

# US spot ETF flows (Farside)

Source: `https://farside.co.uk/btc/` and `https://farside.co.uk/eth/`.
Do not use a DefiLlama MCP tool or open a browser for these figures.

## Fetch

Call `webfetch` twice in parallel, both with `format: "markdown"`. The
markdown renderer turns the flow table into a clean pipe table.

```
webfetch https://farside.co.uk/btc/  format=markdown
webfetch https://farside.co.uk/eth/  format=markdown
```

`curl` returns HTTP 403 for these pages; always use `webfetch`.

Unattended runs (no webfetch tool, e.g. GitHub Actions) instead use the
bundled fetcher, which emits the same JSON input directly — direct fetch
first, `r.jina.ai` reader proxy on failure (the proxy 403s browser UAs, so
the script sends a curl-style UA):

```bash
python3 ~/.agents/skills/etf-flows-farside/scripts/fetch_farside.py --out flows.json
```

## Read the table

- The table sits under the `# Bitcoin ETF Flow (US$m)` / `# Ethereum ETF
  Flow (US$m)` heading.
- Header rows: blank, ticker symbols, fee. Data rows start with a date in
  `DD Mon YYYY` form, e.g. `03 Dec 2026`.
- Column order is the ticker row: after the date come the fund columns,
  then `Total` last. BTC tickers: IBIT, FBTC, BITB, ARKB, BTCO, EZBC,
  BRRR, HODL, BTCW, MSBT, GBTC, BTC. ETH tickers: ETHA, ETHB, FETH,
  ETHW, TETH, ETHV, QETH, EZET, MSSE, ETHE, ETH.
- Units are **US$ millions**.
- Parentheses mean negative: `(295.2)` is **-295.2**, not +295.2.
- `\-` (a dash) means the fund has not reported yet. Treat it as missing,
  never as zero.
- The ETH table also has `Staking fee` and `Seed` rows between the fee row
  and the first date. Neither is a daily flow; ignore them.
- Ignore the trailing `Total`, `Average`, `Maximum`, `Minimum` rows. They
  are inception-to-date statistics, not trading days.
- Trading days only: weekends and US market holidays have no row, so the
  latest row can be one or more calendar days old.

## Reduce

- The latest session is the most recent `DD Mon YYYY` row.
- Net flow for that asset is the `Total` cell of that row, in US$m.
- Positive is a net inflow, negative (parenthesised) a net outflow.
- If any fund cell on that row is `\-`, the total is provisional. Say so
  and name the funds still pending.
- For a streak or trend, read consecutive date rows; do not sum the
  `Average`/`Total` statistics rows.

## Report (Telegram card)

Pipe tables do not survive Telegram mobile, so default reporting goes
through the bundled reporter. Build its JSON input from the Farside rows
you already parsed — one entry per trading day, newest or oldest first,
`total_m` in US$m as a signed number, `by_ticker` for the latest complete
session, and the provisional newest session (if any) with
`"total_m": null` plus its unreported tickers in `pending`:

```json
{"btc": {"sessions": [{"date": "2026-12-08", "total_m": 418.2,
                        "by_ticker": {"IBIT": 135.9, "FBTC": 298.2},
                        "pending": []},
                       {"date": "2026-12-09", "total_m": null,
                        "by_ticker": {}, "pending": ["IBIT", "FBTC"]}]},
 "eth": {"sessions": [{"date": "2026-12-08", "total_m": -10.3,
                        "by_ticker": {"ETHA": 52.0}, "pending": []}]}}
```

Include at least the last 15 sessions per asset (the card charts them).
Then run:

```bash
python3 ~/.agents/skills/etf-flows-farside/scripts/etf_report.py \
  --input flows.json --out etf-flows.png --breakdown --stablecoins
```

The script prints Telegram Markdown (bold-label lines: latest net,
5-session sum, streak, top funds, provisional note) and writes a portrait
PNG card (diverging daily bars, latest bar labelled). **Image-first: always
generate and send the image only** (no caption/text below the infographic),
unless the user explicitly asks for text only. Flags: `--no-image` for text only, `--days N`
to change the chart window, stdin works when `--input` is omitted with `-`.

`--stablecoins` (include by default) fetches USDT/USDC circulating supply
from DefiLlama's public API — the same source as the
`stablecoin-supply-defillama` skill, no key — and adds a caption section
(per-coin and combined 7d change) plus a combined-supply line panel to the
card. If that fetch fails the reporter warns on stderr and still renders
the ETF-only card; do not block the report on it.

Only if the reporter fails (bad input, no matplotlib and no image wanted):
fall back to text lines per asset — asset, signed net in US$m (e.g.
`-$295.2m`), row date, streak. If one page failed to fetch, report the
asset that succeeded and say which page failed.
