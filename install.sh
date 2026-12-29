#!/usr/bin/env bash
# ==============================================================================
# Dotfiles Installer — Symlink-based, idempotent, non-destructive
# Usage: ./install.sh [--dry-run]
# ==============================================================================
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
CREATED_BACKUP=false

log()   { printf '\033[0;34m[INFO]\033[0m  %s\n' "$1"; }
warn()  { printf '\033[0;33m[WARN]\033[0m  %s\n' "$1"; }
ok()    { printf '\033[0;32m[ OK ]\033[0m  %s\n' "$1"; }
skip()  { printf '\033[0;90m[SKIP]\033[0m  %s\n' "$1"; }

link_file() {
  local src="$1" dst="$2"

  if [[ -L "$dst" ]] && [[ "$(readlink -f "$dst")" == "$src" ]]; then
    skip "$dst → already linked"
    return
  fi

  if $DRY_RUN; then
    log "[DRY-RUN] Would link: $dst → $src"
    return
  fi

  # Backup existing file if it's not already a symlink to us
  if [[ -e "$dst" ]] || [[ -L "$dst" ]]; then
    if ! $CREATED_BACKUP; then
      mkdir -p "$BACKUP_DIR"
      CREATED_BACKUP=true
    fi
    local backup_path="$BACKUP_DIR/$(basename "$dst")"
    mv "$dst" "$backup_path"
    warn "Backed up: $dst → $backup_path"
  fi

  mkdir -p "$(dirname "$dst")"
  ln -sf "$src" "$dst"
  ok "$dst → $src"
}

echo ""
echo "  ╔══════════════════════════════════════╗"
echo "  ║       Dotfiles Installer v1.0        ║"
echo "  ╚══════════════════════════════════════╝"
echo ""
$DRY_RUN && warn "Running in DRY-RUN mode (no changes will be made)"
echo ""

# --- Shell ---
log "Linking shell configs..."
link_file "$DOTFILES_DIR/shell/.zshrc"          "$HOME/.zshrc"
link_file "$DOTFILES_DIR/shell/.bashrc"         "$HOME/.bashrc"
link_file "$DOTFILES_DIR/shell/.bash_profile"   "$HOME/.bash_profile"
link_file "$DOTFILES_DIR/shell/.shell_aliases"  "$HOME/.shell_aliases"
link_file "$DOTFILES_DIR/shell/.shell_env"      "$HOME/.shell_env"

# --- Git ---
log "Linking git configs..."
link_file "$DOTFILES_DIR/git/.gitconfig"        "$HOME/.gitconfig"
link_file "$DOTFILES_DIR/git/.gitmessage"       "$HOME/.gitmessage"

# --- App configs ---
log "Linking app configs..."
link_file "$DOTFILES_DIR/config/starship.toml"         "$HOME/.config/starship.toml"
link_file "$DOTFILES_DIR/config/bat/config"            "$HOME/.config/bat/config"
link_file "$DOTFILES_DIR/config/ghostty/config"        "$HOME/.config/ghostty/config"
link_file "$DOTFILES_DIR/config/fastfetch/config.jsonc" "$HOME/.config/fastfetch/config.jsonc"
link_file "$DOTFILES_DIR/config/glow/glow.yml"         "$HOME/.config/glow/glow.yml"

# --- Systemd user units ---
log "Linking systemd user units..."
link_file "$DOTFILES_DIR/systemd/user/rclone-gdrive.service"     "$HOME/.config/systemd/user/rclone-gdrive.service"
link_file "$DOTFILES_DIR/systemd/user/restic-backup.service"     "$HOME/.config/systemd/user/restic-backup.service"
link_file "$DOTFILES_DIR/systemd/user/restic-backup.timer"       "$HOME/.config/systemd/user/restic-backup.timer"
link_file "$DOTFILES_DIR/systemd/user/ai-memory.service"         "$HOME/.config/systemd/user/ai-memory.service"
link_file "$DOTFILES_DIR/systemd/user/ai-memory-backup.service"  "$HOME/.config/systemd/user/ai-memory-backup.service"
link_file "$DOTFILES_DIR/systemd/user/ai-memory-backup.timer"    "$HOME/.config/systemd/user/ai-memory-backup.timer"
link_file "$DOTFILES_DIR/systemd/user/gmail-organizer.service"       "$HOME/.config/systemd/user/gmail-organizer.service"
link_file "$DOTFILES_DIR/systemd/user/gmail-organizer.timer"         "$HOME/.config/systemd/user/gmail-organizer.timer"
link_file "$DOTFILES_DIR/systemd/user/agy-finops-snapshot.service"   "$HOME/.config/systemd/user/agy-finops-snapshot.service"
link_file "$DOTFILES_DIR/systemd/user/agy-finops-snapshot.timer"     "$HOME/.config/systemd/user/agy-finops-snapshot.timer"

passwd_home="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f6 || true)"
if ! $DRY_RUN && command -v systemctl >/dev/null 2>&1 && [[ -n "$passwd_home" && "$HOME" == "$passwd_home" && -z "${DOTFILES_SKIP_SYSTEMCTL:-}" ]]; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  ok "systemd --user daemon-reload executed"
fi

# --- Global Agent Config (~/.gemini/config) ---
# Note: gemini/antigravity-cli/* are reference templates only and are NOT symlinked
# into ~/.gemini/antigravity-cli/ because the CLI enforces self-protection on that dir.
log "Linking global agent config (~/.gemini/config)..."
link_file "$DOTFILES_DIR/gemini/config/rules/GLOBAL.md"   "$HOME/.gemini/config/rules/GLOBAL.md"
link_file "$DOTFILES_DIR/gemini/config/format-hook.sh"    "$HOME/.gemini/config/format-hook.sh"
link_file "$DOTFILES_DIR/gemini/config/hooks.json"        "$HOME/.gemini/config/hooks.json"
link_file "$DOTFILES_DIR/gemini/config/mcp_config.json"   "$HOME/.gemini/config/mcp_config.json"

ws_root="${WS_ROOT:-/mnt/dados/Workspace/workspace}"
if [[ -d "$ws_root/.agents/agents" ]]; then
  for agent_file in "$ws_root/.agents/agents"/*.md; do
    [[ -f "$agent_file" ]] || continue
    link_file "$agent_file" "$HOME/.gemini/config/agents/$(basename "$agent_file")"
  done
fi

# --- Scripts ---
log "Linking scripts..."
link_file "$DOTFILES_DIR/scripts/backup-restic.sh"        "$HOME/.local/bin/backup-restic.sh"
link_file "$DOTFILES_DIR/scripts/snapshot-agy-finops.sh"  "$HOME/.local/bin/snapshot-agy-finops.sh"

echo ""
if $CREATED_BACKUP; then
  warn "Backups saved to: $BACKUP_DIR"
fi
ok "Dotfiles installation complete!"
echo ""
