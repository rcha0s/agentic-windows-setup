#!/bin/bash
# claude-config.sh — install the personal Claude Code doctrine layer
# (AGENTS.md, OPINIONS.md, skills) from the private rcha0s/claude-config repo.
#
# Deliberately reimplements only the doctrine+skills subset of claude-config's
# own install.sh — never the settings.json.template / mcp-servers.json.template
# seeding, which carries employer-specific AWS Bedrock / Sourcegraph
# placeholders that don't belong on this machine's automated path. Layer
# those in by hand later if you ever want them — see docs/CLAUDE-CONFIG.md.
#
# claude-config's three "core" skills (auto-permissions-from-{plan,prompt},
# writing-style) are what make the matching files/claude-hooks/*.sh scripts
# actually do anything — without them, those hooks just nudge Claude to
# invoke a skill that doesn't exist.
#
# Configurable so a fork of this project can point at their own companion
# repo:
#   CLAUDE_CONFIG_REPO (default: rcha0s/claude-config)
# Skip with: SKIP_CLAUDE_CONFIG=1
#
# Called at the end of setup/install-wsl.sh. Safe to run standalone and
# re-run (idempotent per symlink).

set -euo pipefail

DOTFILES_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && cd .. && pwd )
CLAUDE_CONFIG_REPO="${CLAUDE_CONFIG_REPO:-rcha0s/claude-config}"
CLAUDE_CONFIG_DIR="$HOME/github/claude-config"
CLAUDE_DIR="$HOME/.claude"
DRY_RUN="${DRY_RUN:-0}"

log()  { printf '\033[1;34m[claude-config]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[claude-config]\033[0m %s\n' "$*" >&2; }
run()  {
  if [ "$DRY_RUN" = "1" ]; then
    printf '\033[2m  would run: %s\033[0m\n' "$*"
  else
    "$@"
  fi
}

[ "${SKIP_CLAUDE_CONFIG:-0}" = "1" ] && { log "skipping (SKIP_CLAUDE_CONFIG=1)"; exit 0; }
command -v gh >/dev/null 2>&1 || { warn "gh not found; skipping (install-wsl.sh installs it via apt)"; exit 0; }

if [ -d "$CLAUDE_CONFIG_DIR/.git" ]; then
  log "updating $CLAUDE_CONFIG_REPO"
  run git -C "$CLAUDE_CONFIG_DIR" pull --ff-only || warn "  pull failed; continuing with existing checkout"
else
  log "cloning $CLAUDE_CONFIG_REPO (private repo — requires gh auth login)"
  run mkdir -p "$(dirname "$CLAUDE_CONFIG_DIR")"
  run gh repo clone "$CLAUDE_CONFIG_REPO" "$CLAUDE_CONFIG_DIR" \
    || { warn "  clone failed (no access, or 'gh auth login' not run yet) — skipping doctrine layer"; exit 0; }
fi

[ "$DRY_RUN" = "1" ] && exit 0

# Mirrors setup/install-wsl.sh's backup_and_link semantics (this script is
# also runnable standalone, so it doesn't source that file).
symlink() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then log "  ok: $dst"; return; fi
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    local bkp="${dst}.pre-claude-config-$(date +%Y%m%d-%H%M%S)"
    warn "  existing $dst -> backing up as $bkp"
    mv "$dst" "$bkp"
  fi
  [ -L "$dst" ] && rm "$dst"
  ln -s "$src" "$dst"
  log "  linked: $dst -> $src"
}

log "symlinking doctrine (AGENTS.md, OPINIONS.md)"
symlink "$CLAUDE_CONFIG_DIR/AGENTS.md" "$CLAUDE_DIR/AGENTS.md"
symlink "$CLAUDE_CONFIG_DIR/OPINIONS.md" "$CLAUDE_DIR/OPINIONS.md"
[ -e "$CLAUDE_DIR/CLAUDE.md" ] || { ln -s AGENTS.md "$CLAUDE_DIR/CLAUDE.md"; log "  linked: CLAUDE.md -> AGENTS.md"; }

link_skills() {  # $1=prefix $2=source dir
  local prefix="$1" dir="$2"
  if [ ! -d "$dir" ]; then
    warn "  $dir not found — skipping"
    return
  fi
  mkdir -p "$CLAUDE_DIR/skills"
  for d in "$dir"/*/; do
    [ -d "$d" ] || continue
    symlink "${d%/}" "$CLAUDE_DIR/skills/${prefix}$(basename "$d")"
  done
}

log "symlinking core skills (hook dependencies: auto-permissions-from-{plan,prompt}, writing-style, no-mistakes, update-memory-bank)"
link_skills "" "$CLAUDE_CONFIG_DIR/skills/core"

log "symlinking Matt Pocock skills as matt-*"
link_skills "matt-" "$CLAUDE_CONFIG_DIR/skills/vendor/mattpocock"

log "done. NOT touched: settings.json, mcp-servers.json — see docs/CLAUDE-CONFIG.md if you want those later."
