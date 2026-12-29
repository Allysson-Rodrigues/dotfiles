#!/usr/bin/env bash
# Governed PostToolUse Auto-Formatter Hook (Antigravity CLI)
# Formats edited JS/TS/JSON/CSS files synchronously using ONLY project-local biome/eslint binaries.

set -u

target_file=$(jq -r '.toolCall.args.Path // .toolCall.args.TargetFile // empty' 2>/dev/null || true)

if [ -n "$target_file" ] && [ -f "$target_file" ]; then
  abs_file=$(realpath "$target_file" 2>/dev/null || printf '%s' "$target_file")
  ext="${abs_file##*.}"
  dir="${abs_file%/*}"

  case "$ext" in
    ts|tsx|js|jsx|json|jsonc|css)
      curr="$dir"
      formatted=false
      while [ -n "$curr" ] && [ "$curr" != "/" ]; do
        if [ -f "$curr/biome.json" ] || [ -f "$curr/biome.jsonc" ]; then
          if [ -x "$curr/node_modules/.bin/biome" ]; then
            "$curr/node_modules/.bin/biome" format --write "$abs_file" >/dev/null 2>&1 || true
          fi
          formatted=true
          break
        fi
        curr="${curr%/*}"
      done

      if [ "$formatted" = false ]; then
        curr="$dir"
        while [ -n "$curr" ] && [ "$curr" != "/" ]; do
          if [ -f "$curr/eslint.config.js" ] || [ -f "$curr/eslint.config.mjs" ] || [ -f "$curr/eslint.config.cjs" ] || [ -f "$curr/eslint.config.ts" ]; then
            if [ -x "$curr/node_modules/.bin/eslint" ]; then
              "$curr/node_modules/.bin/eslint" --fix "$abs_file" >/dev/null 2>&1 || true
            fi
            break
          fi
          curr="${curr%/*}"
        done
      fi
      ;;
  esac
fi

printf '{}\n'
