#!/usr/bin/env bash
# Daily FinOps quota snapshot for agy (atomic write, 90-day daily retention).
set -euo pipefail

if ! command -v agy >/dev/null 2>&1; then
  echo "snapshot-agy-finops: agy CLI not found in PATH" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "snapshot-agy-finops: jq is required" >&2
  exit 1
fi

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/agy-finops-baseline/daily"
mkdir -p "$state_dir"

target="$state_dir/usage-$(date +%F).json"
tmp="$(mktemp "$state_dir/.usage.XXXXXX.tmp")"
trap 'rm -f "$tmp"' EXIT

agy usage --json >"$tmp"
jq -e '.status == "SUCCESS"' "$tmp" >/dev/null

mv -f "$tmp" "$target"
trap - EXIT

# Prune only daily snapshots older than 90 days; never touch usage-before-*.json.
find "$state_dir" -maxdepth 1 -type f -name 'usage-*.json' -mtime +90 -delete
