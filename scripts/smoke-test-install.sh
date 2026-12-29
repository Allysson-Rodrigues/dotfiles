#!/usr/bin/env bash
# Isolated clean-HOME smoke test for install.sh (--dry-run, first run, idempotency).
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_SH="$DOTFILES_DIR/install.sh"

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-install-smoke.XXXXXX")"
trap 'rm -rf "$tmp_root"' EXIT

fake_home="$tmp_root/home"
fake_ws="$tmp_root/ws"
mkdir -p "$fake_home" "$fake_ws/.agents/agents"
printf '%s\n' '---' 'name: sample-agent' '---' >"$fake_ws/.agents/agents/sample-agent.md"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

assert_symlink() {
  local rel="$1"
  local full="$fake_home/$rel"
  [[ -L "$full" ]] || fail "expected symlink: $rel"
  [[ -e "$full" ]] || fail "expected non-dangling symlink target: $rel"
}

echo "[smoke] 1/3 dry-run must not create symlinks"
HOME="$fake_home" WS_ROOT="$fake_ws" "$INSTALL_SH" --dry-run >/dev/null
[[ ! -e "$fake_home/.zshrc" && ! -L "$fake_home/.zshrc" ]] || fail "--dry-run created .zshrc"

echo "[smoke] 2/3 first install creates expected symlinks"
HOME="$fake_home" WS_ROOT="$fake_ws" "$INSTALL_SH" >/dev/null

expected_links=(
  ".zshrc"
  ".gitconfig"
  ".config/starship.toml"
  ".config/systemd/user/ai-memory.service"
  ".config/systemd/user/agy-finops-snapshot.timer"
  ".gemini/config/rules/GLOBAL.md"
  ".gemini/config/hooks.json"
  ".gemini/config/mcp_config.json"
  ".gemini/config/agents/sample-agent.md"
  ".local/bin/backup-restic.sh"
  ".local/bin/snapshot-agy-finops.sh"
)
for rel in "${expected_links[@]}"; do
  assert_symlink "$rel"
done

echo "[smoke] 3/3 second install is idempotent (no backup dir created)"
HOME="$fake_home" WS_ROOT="$fake_ws" "$INSTALL_SH" >/dev/null
[[ ! -e "$fake_home/.dotfiles-backup" ]] || fail "second run created .dotfiles-backup"

echo "PASS: dotfiles install.sh smoke test succeeded."
