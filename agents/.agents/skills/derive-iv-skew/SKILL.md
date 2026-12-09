---
name: derive-iv-skew
description: >
  Fetch live Derive v3 BTC option implied volatility, 25Δ skew, 10Δ wing skew,
  and put/call open interest ratio across nearest, ~30D, and quarterly expiries.
  Use when the user asks for Derive BTC options IV, volatility skew, 25-delta
  skew, tail-risk wing skew, Derive option term structure, or an options
  IV/skew card or report to post or share (e.g. to Telegram).
---

# Derive BTC IV & Skew

Fetches live BTC option instruments and tickers from Derive's v3 public REST API
(`https://api.derive.xyz/v3/public/`).

## Fetch

Run the bundled script:

```bash
python3 ~/.agents/skills/derive-iv-skew/scripts/fetch_derive_iv.py
```

### Flags

- `--fresh`: Bypass the 5-minute cache (`~/.cache/derive-iv-skew/latest.json`).
- `--expiry <DDMMMYY>`: Inspect a single expiry date (e.g., `--expiry 25DEC26`).
- `--rr`: Show the strike & risk-reversal breakdown table (`ATM Strike`, `25Δ Put/Call Strike (IV)`, `25Δ RR (C-P)`, `10Δ Put/Call Strike (IV)`).
- `--json`: Output JSON instead of a Markdown table.
- `--table`: Output the pipe table (pre-image default; combine with `--rr` for the risk-reversal table).
- `--telegram`: Output Telegram-mobile Markdown (short bold-label lines per expiry, including the ATM strike price) instead of a pipe table. This is the default text output.
- `--image[=PATH]`: Render a portrait PNG card to `PATH` (default `./derive-iv.png`) — ATM IV term structure (top, IV % and ATM strike labelled per point) + 25Δ skew diverging bars (bottom, signed labels, ATM strike in the axis labels). The `Image saved to ...` line goes to stderr, so stdout stays clean.
- `--no-image`: Suppress the PNG; print the Markdown caption only.

## Output

**Image-first by default.** The bare command above writes `./derive-iv.png`
and prints the Telegram Markdown caption. Send the image **only** (no caption/text below
the infographic) and reference the image path — for every request type
(plain chat, Telegram, share, post), unless the user explicitly asks for
the table or text. No extra prose, commentary, or status lines unless the user
explicitly asks for analysis or interpretation.

Pass an explicit path when the working directory matters:

```bash
python3 ~/.agents/skills/derive-iv-skew/scripts/fetch_derive_iv.py \
  --image derive-iv.png
```
