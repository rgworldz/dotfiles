#!/usr/bin/env bash
# Send the on-chain price table (spot / realized / balanced), Binance BTCUSDT
# funding, and Fear & Greed to a Telegram chat.
#
# Configuration (all optional):
#   BTC_REPORT_CHAT   chat id, @username, or "me"   (default: 2026557834, ZGW Capital)
#   BTC_REPORT_TOPIC  forum topic id               (default: General)
#   BTC_REPORT_STYLE  compact | bold | mono        (default: compact)
#   BTC_REPORT_REF    idempotency ref prefix       (default: btc-onchain)
#   BTC_REPORT_CHART  Tree Capital command         (default: fc btc 1d; empty skips it)
#   BTC_REPORT_LOG    log file                     (default: ~/.local/state/realized-price/telegram.log)
#
# The ref is stable per UTC day, so re-running the same day never posts twice.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRAPER="$SCRIPT_DIR/scrape_via_leaf.py"
FORMATTER="$SCRIPT_DIR/format_telegram.py"

CHAT="${BTC_REPORT_CHAT:-2026557834}"
TOPIC="${BTC_REPORT_TOPIC:-}"
STYLE="${BTC_REPORT_STYLE:-compact}"
REF_PREFIX="${BTC_REPORT_REF:-btc-onchain}"
CHART_CMD="${BTC_REPORT_CHART-fc btc 1d}"
LOG="${BTC_REPORT_LOG:-$HOME/.local/state/realized-price/telegram.log}"

mkdir -p "$(dirname "$LOG")"
log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG"; }

# --- delivery -------------------------------------------------------------
# Prefer the Bot API for the text report when a token is available, so the
# `tele` daemon is optional. The chart command below still uses `tele`: Tree
# Capital only answers user accounts, and a bot cannot trigger a bot.
BOT_TOKEN_FILE="${ZGW_BOT_TOKEN_FILE:-$HOME/.config/zgw/telegram-bot-token}"
BOT_TOKEN="${ZGW_BOT_TOKEN:-}"
if [[ -z "$BOT_TOKEN" && -r "$BOT_TOKEN_FILE" ]]; then
  BOT_TOKEN="$(tr -d '[:space:]' <"$BOT_TOKEN_FILE")"
fi
SENT_REFS="${BTC_REPORT_SENT_REFS:-$HOME/.local/state/realized-price/sent-refs.log}"
mkdir -p "$(dirname "$SENT_REFS")"

# Return 0 on success, non-zero to fall back to `tele`.
send_via_bot() { # $1 text, $2 ref
  local text="$1" ref="$2" resp rc=0
  [[ -z "$BOT_TOKEN" ]] && return 2
  if grep -qxF "$ref" "$SENT_REFS" 2>/dev/null; then
    log "bot: ref $ref already sent"
    return 0
  fi
  local data=(--data-urlencode "chat_id=${BTC_REPORT_BOT_CHAT:-$CHAT}"
              --data-urlencode "text=$text")
  [[ -n "$TOPIC" ]] && data+=(--data-urlencode "message_thread_id=$TOPIC")
  resp="$(curl -sS --max-time 30 -X POST \
    "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" "${data[@]}" 2>>"$LOG")" || rc=$?
  if [[ $rc -eq 0 && "$resp" == *'"ok":true'* ]]; then
    printf '%s\n' "$ref" >>"$SENT_REFS"
    return 0
  fi
  log "bot: send failed (curl $rc): $(printf '%s' "$resp" | head -c 300)"
  return 1
}

# Fetch live data as JSON. A non-zero exit (e.g. Balanced >= Realized) still
# prints usable data, so only empty output is treated as a hard failure.
set +e
JSON="$(python3 "$SCRAPER" --fresh --json 2>>"$LOG")"
scrape_rc=$?
set -e

if [[ -z "${JSON//[[:space:]]/}" ]]; then
  log "scraper produced no data (exit $scrape_rc); not sending"
  exit 1
fi

# Fear & Greed and funding are optional and must never block the report.
# Funding is the Binance USDT-M BTCUSDT predicted rate (lastFundingRate).
# BTCUSDT settles every 8 hours; fundingInfo is the check if that changes.
set +e
FNG_JSON="$(curl -fsS --max-time 20 'https://api.alternative.me/fng/?limit=1&format=json' 2>>"$LOG")"
FUND_JSON="$(curl -fsS --max-time 15 'https://fapi.binance.com/fapi/v1/premiumIndex?symbol=BTCUSDT' 2>>"$LOG")"
FUND_INFO="$(curl -fsS --max-time 15 'https://fapi.binance.com/fapi/v1/fundingInfo' 2>>"$LOG")"
set -e
FNG_VALUE=""
FNG_LABEL=""
if [[ -n "$FNG_JSON" ]]; then
  FNG_VALUE="$(printf '%s' "$FNG_JSON" | jq -r '.data[0].value // empty' 2>/dev/null || true)"
  FNG_LABEL="$(printf '%s' "$FNG_JSON" | jq -r '.data[0].value_classification // empty' 2>/dev/null || true)"
fi
FUND_RATE=""
FUND_HOURS="8"
if [[ -n "$FUND_JSON" ]]; then
  FUND_RATE="$(printf '%s' "$FUND_JSON" | jq -r '.lastFundingRate // empty' 2>/dev/null || true)"
fi
if [[ -n "$FUND_INFO" ]]; then
  HOURS="$(printf '%s' "$FUND_INFO" | jq -r '.[] | select(.symbol=="BTCUSDT") | .fundingIntervalHours // empty' 2>/dev/null || true)"
  if [[ "$HOURS" =~ ^[0-9]+$ && "$HOURS" -gt 0 ]]; then
    FUND_HOURS="$HOURS"
  fi
fi

FMT_ARGS=(--style "$STYLE")
if [[ -n "$FNG_VALUE" && -n "$FNG_LABEL" ]]; then
  FMT_ARGS+=(--fng-value "$FNG_VALUE" --fng-label "$FNG_LABEL")
fi
if [[ -n "$FUND_RATE" ]]; then
  FMT_ARGS+=(--funding-rate "$FUND_RATE" --funding-hours "$FUND_HOURS")
fi

set +e
MESSAGE="$(printf '%s' "$JSON" | python3 "$FORMATTER" "${FMT_ARGS[@]}" 2>>"$LOG")"
fmt_rc=$?
set -e

if [[ $fmt_rc -ne 0 || -z "${MESSAGE//[[:space:]]/}" ]]; then
  log "formatter failed (exit $fmt_rc); not sending"
  exit 1
fi

REF="${REF_PREFIX}-$(date -u +%Y%m%d)"
ARGS=(send "$CHAT" --ref "$REF" --json)
if [[ -n "$TOPIC" ]]; then
  ARGS+=(--topic "$TOPIC")
fi

set +e
if [[ -n "$BOT_TOKEN" ]] && send_via_bot "$MESSAGE" "$REF"; then
  send_rc=0
  log "send ok via bot (ref $REF)"
else
  printf '%s' "$MESSAGE" | tele "${ARGS[@]}" >>"$LOG" 2>&1
  send_rc=$?
  log "send exit $send_rc via tele (scraper exit $scrape_rc, ref $REF, style $STYLE)"
fi
set -e
if [[ $send_rc -ne 0 || -z "$CHART_CMD" ]]; then
  exit "$send_rc"
fi

# Tree Capital answers "fc btc …" with a chart photo in this chat. A separate
# ref keeps a chart retry from posting the price text a second time.
CHART_REF="${REF}-chart"
CHART_ARGS=(send "$CHAT" --ref "$CHART_REF" --plain --json -- "$CHART_CMD")
if [[ -n "$TOPIC" ]]; then
  CHART_ARGS=(send "$CHAT" --ref "$CHART_REF" --topic "$TOPIC" --plain --json -- "$CHART_CMD")
fi

set +e
tele "${CHART_ARGS[@]}" >>"$LOG" 2>&1
chart_rc=$?
set -e

log "chart exit $chart_rc (ref $CHART_REF, cmd $CHART_CMD)"
exit "$chart_rc"
