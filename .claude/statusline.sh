#!/usr/bin/env bash

# ── Read stdin JSON from Claude Code ─────────────────────────
input=$(cat)

# ── Colors ───────────────────────────────────────────────────
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[91m'
CYAN=$'\033[36m'
RESET=$'\033[0m'

# ── Helper: make a color-coded bar ───────────────────────────
make_bar() {
  local pct=$1 width=8
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar=""
  for ((i=0; i<filled; i++)); do bar="${bar}█"; done
  for ((i=0; i<empty;  i++)); do bar="${bar}░"; done

  local color="$GREEN"
  [ "$pct" -ge 50 ] && color="$YELLOW"
  [ "$pct" -ge 80 ] && color="$RED"
  echo -e "${color}${bar}${RESET} ${pct}%"
}

# ── Helper: format reset time ────────────────────────────────
format_reset() {
  local resets_at="$1"
  [ -z "$resets_at" ] || [ "$resets_at" = "null" ] && echo "" && return

  local reset_epoch
  reset_epoch=$(python -c "
import sys
from datetime import datetime, timezone
try:
    s = '$resets_at'.replace('Z','+00:00')
    dt = datetime.fromisoformat(s)
    print(int(dt.timestamp()))
except:
    print(0)
" 2>/dev/null)

  local now_epoch
  now_epoch=$(date +%s)

  local diff=$(( reset_epoch - now_epoch ))
  [ "$diff" -le 0 ] && echo "soon" && return

  local hrs=$(( diff / 3600 ))
  local mins=$(( (diff % 3600) / 60 ))

  if [ "$hrs" -ge 24 ]; then
    local days=$(( hrs / 24 ))
    local rem_hrs=$(( hrs % 24 ))
    echo "${days}d ${rem_hrs}h"
  elif [ "$hrs" -gt 0 ]; then
    echo "${hrs}h ${mins}m"
  else
    echo "${mins}m"
  fi
}

# ── Extract fields from stdin JSON ───────────────────────────
MODEL=$(echo "$input" | jq -r '.model.display_name // "..."')
PCT=$(echo "$input"   | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
COST=$(echo "$input"  | jq -r '.cost.total_cost_usd // 0')
CWD=$(echo "$input"   | jq -r '.workspace.current_dir // ""')

# ── Cost color ───────────────────────────────────────────────
COST_INT=$(printf "%.0f" "$COST" 2>/dev/null || echo 0)
COST_COLOR="$GREEN"
[ "$COST_INT" -ge 1 ] && COST_COLOR="$YELLOW"
[ "$COST_INT" -ge 5 ] && COST_COLOR="$RED"
COST_FMT=$(printf "%.3f" "$COST")

# ── Usage limits (cached 60s to avoid hammering the API) ─────
CACHE_FILE="/tmp/cship_usage_cache.json"
CACHE_AGE=60
FIVE_H_PCT=0
SEVEN_D_PCT=0
FIVE_H_RESET=""
SEVEN_D_RESET=""

fetch_usage() {
  local CREDS_FILE="$HOME/.claude/.credentials.json"
  [ ! -f "$CREDS_FILE" ] && return

  local TOKEN
  TOKEN=$(jq -r '.claudeAiOauth.accessToken // empty' "$CREDS_FILE" 2>/dev/null)
  [ -z "$TOKEN" ] && return

  local RESP
  RESP=$(curl -s --max-time 5 "https://api.anthropic.com/api/oauth/usage" \
    -H "Authorization: Bearer $TOKEN" \
    -H "anthropic-beta: oauth-2025-04-20" \
    -H "Content-Type: application/json")

  echo "$RESP" > "$CACHE_FILE"
}

# Use cache if fresh, otherwise fetch
if [ -f "$CACHE_FILE" ]; then
  CACHE_MOD=$(date -r "$CACHE_FILE" +%s 2>/dev/null || stat -c %Y "$CACHE_FILE" 2>/dev/null)
  NOW=$(date +%s)
  AGE=$(( NOW - CACHE_MOD ))
  [ "$AGE" -gt "$CACHE_AGE" ] && fetch_usage
else
  fetch_usage
fi

if [ -f "$CACHE_FILE" ]; then
  FIVE_H_RAW=$(jq -r '.five_hour.utilization // 0' "$CACHE_FILE" 2>/dev/null)
  SEVEN_D_RAW=$(jq -r '.seven_day.utilization // 0' "$CACHE_FILE" 2>/dev/null)
  FIVE_H_RESET=$(jq -r '.five_hour.resets_at // empty' "$CACHE_FILE" 2>/dev/null)
  SEVEN_D_RESET=$(jq -r '.seven_day.resets_at // empty' "$CACHE_FILE" 2>/dev/null)
  FIVE_H_PCT=$(printf "%.0f" "$FIVE_H_RAW" 2>/dev/null || echo 0)
  SEVEN_D_PCT=$(printf "%.0f" "$SEVEN_D_RAW" 2>/dev/null || echo 0)
fi

FIVE_H_TIME=$(format_reset "$FIVE_H_RESET")
SEVEN_D_TIME=$(format_reset "$SEVEN_D_RESET")

# ── Git info ─────────────────────────────────────────────────
GIT_PART=""
if [ -n "$CWD" ] && git -C "$CWD" rev-parse --git-dir &>/dev/null 2>&1; then
  BRANCH=$(git -C "$CWD" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null)
  STAGED=$(git -C "$CWD"   --no-optional-locks diff --cached --name-only 2>/dev/null | wc -l | tr -d ' ')
  MODIFIED=$(git -C "$CWD" --no-optional-locks diff --name-only 2>/dev/null | wc -l | tr -d ' ')
  GIT_PART=" ${CYAN}⎇ ${BRANCH}${RESET}"
  [ "$STAGED"   -gt 0 ] && GIT_PART="${GIT_PART} ${GREEN}+${STAGED}${RESET}"
  [ "$MODIFIED" -gt 0 ] && GIT_PART="${GIT_PART} ${YELLOW}~${MODIFIED}${RESET}"
fi

# ── Build bars ───────────────────────────────────────────────
CTX_BAR=$(make_bar "$PCT")
FIVE_BAR=$(make_bar "$FIVE_H_PCT")
SEVEN_BAR=$(make_bar "$SEVEN_D_PCT")

# ── Build reset labels ───────────────────────────────────────
[ -n "$FIVE_H_TIME" ]  && FIVE_LABEL="5h ${FIVE_BAR} (↺${FIVE_H_TIME})"   || FIVE_LABEL="5h ${FIVE_BAR}"
[ -n "$SEVEN_D_TIME" ] && SEVEN_LABEL="7d ${SEVEN_BAR} (↺${SEVEN_D_TIME})" || SEVEN_LABEL="7d ${SEVEN_BAR}"

# ── Output ───────────────────────────────────────────────────
echo -e "${CYAN}${MODEL}${RESET} | ${COST_COLOR}\$${COST_FMT}${RESET} | ctx ${CTX_BAR} | ${FIVE_LABEL} | ${SEVEN_LABEL}${GIT_PART}"