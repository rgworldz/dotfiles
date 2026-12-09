---
name: btc-funding-oi
description: >
  Fetch live BTC perpetual funding rates, open interest, and long/short
  account ratios across Binance, Bybit, and Hyperliquid. Use when the user
  asks for BTC funding rate, perp funding, open interest, OI, long/short
  ratio, leverage/crowding in BTC perps, or a derivatives positioning snapshot.
---

# BTC Perp Funding & Open Interest

Fetches BTCUSDT perp data from three public REST APIs — no API key needed:

- Binance USDT-M futures (`fapi.binance.com`)
- Bybit v5 linear (`api.bybit.com`)
- Hyperliquid perps (`api.hyperliquid.xyz/info`)

## Fetch

Run the bundled script:

```bash
python3 ~/.agents/skills/btc-funding-oi/scripts/fetch_funding_oi.py
```

### Flags

- `--fresh`: Bypass the 5-minute cache (`~/.cache/btc-funding-oi/latest.json`).
- `--json`: Output JSON instead of a Markdown table.

## Output

Run the script and return **only** the table printed by the script, with no
extra prose, commentary, or status lines unless the user explicitly asks for
analysis or interpretation.

## Reading the numbers

- **Funding intervals differ by venue** — Binance/Bybit settle every 8h,
  Hyperliquid hourly. The script normalises everything to an 8h-equivalent
  rate plus an annualised rate, so venues are directly comparable. Do not
  compare raw per-period rates across venues.
- **Avg funding (10d)** is the mean of the last 30 funding periods
  (Binance/Bybit) or last 240 hourly periods (Hyperliquid), shown as an
  8h-equivalent. It shows whether current funding is a spike or a regime.
- Positive funding = longs pay shorts (bullish crowding); negative = shorts pay.
- L/S is the global long/short **account** ratio (latest 5m bucket), not
  position-weighted. Hyperliquid publishes no account ratio (`N/A`).
- Total OI sums the three venues only; it is not market-wide OI.
- Rough crowding thresholds (8h-equivalent): above `+0.03%` elevated,
  above `+0.10%` extreme long crowding; mirror for negative/shorts.
  L/S above ~1.5 is crowded on that venue.

## Failure modes

- One venue failing does not sink the others: the table prints the surviving
  venues and an `Unavailable:` line, and stderr/exit stay clean.
- Exit 1 means every venue failed (see `--json` `errors` or stderr).
- No public liquidation feed is included — Binance/Bybit do not expose an
  unauthenticated aggregate liquidations endpoint.
