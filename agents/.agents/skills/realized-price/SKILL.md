---
name: realized-price
description: >
  Fetch Bitcoin Realized Price and Balanced Price from public chart APIs
  (the Bitbo/LookIntoBitcoin chart feed and Checkonchain's Plotly chart) without
  opening a browser or driving the GUI. Use when the user asks for realized
  price, balanced price, on-chain Bitcoin price levels, or runs
  /realized-price.
---

# On-chain prices from public chart APIs

```bash
python3 "${SKILL_DIR}/scripts/scrape_via_leaf.py"
```

All flags and defaults are in `--help`. The script needs no browser, GUI, or
Accessibility permission.

Invariants that are not visible from `--help`:

- Data sources are Realized/Balanced from the LookIntoBitcoin chart JSON; spot
  from CoinGecko, then Coinbase, then the chart price trace.
- Exit status 2 means Balanced Price is **not below** Realized Price. Report that
  as a data/sanity failure; do not present the pair as a ranking.
- Two image renderers share the same exit-2 sanity rule:
  `scripts/render_card.py` (dark KPI card from `--json` input) and
  `scripts/plot_prices.py` (halving-tracker-style log chart of Spot vs
  Realized vs Balanced since the latest halving; `--halving YYYY-MM-DD` and
  `--date YYYY-MM-DD` optional, live CoinGecko spot for today).
- Default output is the table only. Return it with no prose, summary, or
  introduction. When spot is below Realized Price the table ends with a
  🟢 "Bitcoin is below Realized Price and in Buy and DCA zone" line, plus
  "· N days and counting" once the streak is known from the daily chart
  closes. When spot is above Realized Price the table instead ends with a
  🚩 "Bitcoin is above Realized Price — no Buy and DCA" warning. On failure,
  report the stderr line briefly.
