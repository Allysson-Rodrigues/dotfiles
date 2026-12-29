#!/usr/bin/env bash
# Hardened FinOps & telemetry statusline v2.1 for Antigravity CLI (agy v1.6+)
# Reads official JSON payload from STDIN; resistant to malformed JSON and ANSI/newline injection.

set -u

readarray -d "" -t fields < <(jq -j '
  def clean: tostring | gsub("\u001b\\[[0-9;?]*[ -/]*[@-~]"; "") | gsub("[[:cntrl:]]"; "");
  if type == "object" then
    (
      ((.model.id // "") + " " + (.model.display_name // ""))
      | if test("claude|sonnet|opus|gpt"; "i") then "3p" else "gemini" end
    ) as $q_prefix
    | (
      (.quota // {}) | to_entries
      | map(select((.value | type) == "object" and (.value.remaining_fraction? != null)))
    ) as $all_q
    | (
      ($all_q | map(select(.key | test("^" + $q_prefix; "i"))))
      | if length > 0 then . else $all_q end
      | sort_by(.value.remaining_fraction)
      | first // null
    ) as $q
    | (
      (.context_window.current_usage.input_tokens // 0 | tonumber? // 0) as $in
      | (.context_window.current_usage.cache_creation_input_tokens // 0 | tonumber? // 0) as $cc
      | (.context_window.current_usage.cache_read_input_tokens // 0 | tonumber? // 0) as $cr
      | if ($in + $cc + $cr) > 0 then (($cr * 100) / ($in + $cc + $cr) | floor) else -1 end
    ) as $cache_pct
    | (
      (.subagents // []) | map(select(.status == "running")) | length
    ) as $active_subagents
    | [
        ((.cycle_mode // .execution_mode // "") | clean),
        ((.vcs.branch // "") | clean),
        (if .vcs.dirty == true then "*" else "" end),
        ((.vcs.type // "") | clean),
        ((.cwd // .workspace.current_dir // "") | clean),
        ((.model.display_name // "AGY") | clean),
        (((.context_window.used_percentage // 0) | tonumber? // 0 | floor) | tostring),
        (if $q != null then ((($q.value.remaining_fraction * 100) | floor) | tostring) else "" end),
        (if $q != null then
          (if ($q.key | test("5h"; "i")) then "5h"
           elif ($q.key | test("week"; "i")) then "wk"
           else "" end)
        else "" end),
        (if $q != null and ($q.value.reset_in_seconds? != null) then
          (
            ($q.value.reset_in_seconds | tonumber? // 0 | floor) as $s
            | if $s >= 86400 then
                (($s / 86400) | floor) as $d
                | ((($s % 86400) / 3600) | floor) as $h
                | if $h > 0 then "\($d)d\($h)h" else "\($d)d" end
              elif $s >= 3600 then
                (($s / 3600) | floor) as $h
                | ((($s % 3600) / 60) | floor) as $m
                | if $m > 0 then "\($h)h\($m)m" else "\($h)h" end
              elif $s >= 60 then "\(($s / 60) | floor)m"
              elif $s > 0 then "<1m"
              else "" end
          )
        else "" end),
        (if (.cost.total_usd? != null) and ((.cost.total_usd | tonumber? // 0) > 0) then
          (.cost.total_usd | tonumber | tostring)
        else "" end),
        (if $cache_pct >= 0 then ($cache_pct | tostring) else "" end),
        ($active_subagents | tostring),
        (((.task_count // 0) | tonumber? // 0 | floor) | tostring),
        ((.agent_state // "idle") | clean),
        ((.vim.mode // "") | clean)
      ][] | . + "\u0000"
  else
    empty
  end
' 2>/dev/null)

[ "${#fields[@]}" -lt 16 ] && exit 0

mode="${fields[0]}"
branch="${fields[1]}"
dirty="${fields[2]}"
vcs_type="${fields[3]}"
cwd="${fields[4]}"
model="${fields[5]}"
used_pct="${fields[6]}"
quota_pct="${fields[7]}"
quota_bucket="${fields[8]}"
quota_reset="${fields[9]}"
cost_usd="${fields[10]}"
cache_pct="${fields[11]}"
subagents="${fields[12]}"
tasks="${fields[13]}"
state="${fields[14]}"
vim_mode="${fields[15]}"

# Official agy statusline payload sends vcs.type="git" without branch/dirty; resolve safely without locks.
if [ -z "$branch" ] && [ "$vcs_type" = "git" ] && [ -n "$cwd" ] && [ -d "$cwd" ]; then
  raw_branch=$(git --no-optional-locks -C "$cwd" symbolic-ref --quiet --short HEAD 2>/dev/null || git --no-optional-locks -C "$cwd" rev-parse --short HEAD 2>/dev/null || true)
  branch=$(printf '%s' "$raw_branch" | sed -E $'s/\x1b\\[[0-9;?]*[ -/]*[@-~]//g' | tr -d '\000-\037\177')
  if [ -n "$branch" ] && [ -n "$(git --no-optional-locks -C "$cwd" status --porcelain --untracked-files=no 2>/dev/null | head -n 1)" ]; then
    dirty="*"
  fi
fi

CYAN=$'\033[36m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
MAGENTA=$'\033[35m'
BLUE=$'\033[34m'
GRAY=$'\033[90m'
RED=$'\033[31m'
RESET=$'\033[0m'

out=""

[ -n "$vim_mode" ] && out+="${YELLOW}--${vim_mode}--${RESET} "
[ -n "$mode" ] && out+="${MAGENTA}[${mode}]${RESET} "
[ -n "$branch" ] && out+="${BLUE}${branch}${YELLOW}${dirty}${RESET} "
out+="${GRAY}|${RESET} ${CYAN}${model}${RESET} "

if [[ "$used_pct" =~ ^[0-9]+$ ]] && [ "$used_pct" -ge 75 ]; then
  out+="${GRAY}|${RESET} ${RED}ctx:${used_pct}%${RESET} "
elif [[ "$used_pct" =~ ^[0-9]+$ ]] && [ "$used_pct" -ge 50 ]; then
  out+="${GRAY}|${RESET} ${YELLOW}ctx:${used_pct}%${RESET} "
else
  out+="${GRAY}|${RESET} ${GREEN}ctx:${used_pct}%${RESET} "
fi

if [[ "$cache_pct" =~ ^[0-9]+$ ]]; then
  out+="${GRAY}cache:${cache_pct}%${RESET} "
fi

if [[ "$quota_pct" =~ ^[0-9]+$ ]]; then
  q_label="q"
  [ -n "$quota_bucket" ] && q_label="q${quota_bucket}"
  q_suffix=""
  [ -n "$quota_reset" ] && q_suffix="(${quota_reset})"
  if [ "$quota_pct" -le 20 ]; then
    out+="${GRAY}|${RESET} ${RED}${q_label}:${quota_pct}%${q_suffix}${RESET} "
  elif [ "$quota_pct" -le 50 ]; then
    out+="${GRAY}|${RESET} ${YELLOW}${q_label}:${quota_pct}%${q_suffix}${RESET} "
  else
    out+="${GRAY}|${RESET} ${GREEN}${q_label}:${quota_pct}%${q_suffix}${RESET} "
  fi
fi

if [ -n "$cost_usd" ]; then
  cost_fmt=$(LC_ALL=C printf '%.2f' "$cost_usd" 2>/dev/null || printf '%s' "$cost_usd")
  out+="${GRAY}|${RESET} ${GRAY}~\$${cost_fmt}${RESET} "
fi

if [[ "$subagents" =~ ^[0-9]+$ ]] && [ "$subagents" -gt 0 ]; then
  out+="${GRAY}|${RESET} ${MAGENTA}ag:${subagents}${RESET} "
fi

if [[ "$tasks" =~ ^[0-9]+$ ]] && [ "$tasks" -gt 0 ]; then
  out+="${GRAY}|${RESET} ${GREEN}tasks:${tasks}${RESET} "
fi

if [ -n "$state" ] && [ "$state" != "idle" ]; then
  out+="${GRAY}(${state})${RESET} "
fi

printf '%s\n' "$out"
