---
name: halving-tracker
description: Bitcoin halving cycle tracker. Use when the user asks for a halving tracker, days since the last Bitcoin halving, cycle-over-cycle BTC price comparison, scaled prices after halvings, or the @HalvingTracker-style "Bitcoin Price After Halvings" chart.
---

# Halving Tracker

Reproduces the @HalvingTracker format: days elapsed since the most recent
Bitcoin halving, the current price, and days until the next halving, plus a
"Bitcoin Price After Halvings" chart where every cycle's price is scaled to
the base cycle's halving price for comparison.

## Usage

Run the script (no arguments needed):

```bash
python3 "$HOME/.agents/skills/halving-tracker/halving_tracker.py"
```

Options:

- `--date YYYY-MM-DD` — as-of date (default: today, UTC)
- `--out PATH` — output PNG path (default: `./bitcoin-price-after-halvings.png` in the working directory)
- `--caption-out PATH` — also write the Telegram caption below the photo (days after halving, current price, next halving) to PATH

The script prints the text summary to stdout and writes the chart PNG. Present
the text block to the user verbatim and reference the image path. When the
user asks to "post", "tweet", or share it, format the text block as the post
body and attach the image.

## Requirements

- `matplotlib` for the chart (`pip install matplotlib`; on Homebrew Python use
  `pip3 install --break-system-packages matplotlib`). The text output works
  without it.
- Internet access. Daily prices come from Blockchain.info's keyless
  market-price chart API, with CoinGecko as fallback (public tier only covers
  the past 365 days, so the fallback works only for recent as-of dates). That
  chart lags about a day, so when the as-of date is today the current price is
  a live spot quote — the median of Coinbase, Kraken, Binance, Bitstamp, and
  CoinGecko. If everything fails, show the error and suggest retrying rather
  than inventing prices.

## Method

- Halving dates are in the `HALVINGS` dict at the top of the script:
  2012-11-28, 2016-07-09, 2020-05-11, 2024-04-20. The 2028 halving date is an
  estimate — update `HALVINGS` and `NEXT_HALVING_ESTIMATE` after it happens.
- Scaled price for cycle Y at day N = price of cycle Y at (Y's halving + N days)
  × (base cycle halving price / cycle Y halving price). The base cycle is the
  most recent halving as of the as-of date.
- Chart is a log y-axis with comma-formatted dollar labels, x-axis from day 0
  to just past the current cycle's day offset, one colored line per cycle
  (2012 purple, 2016 green, 2020 light blue, current cycle black and thicker).
  Log scale keeps the 2012 cycle's extreme peak from flattening the current
  cycle.
