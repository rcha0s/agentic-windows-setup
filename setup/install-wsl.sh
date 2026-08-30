#!/bin/bash
#
# install-wsl.sh: quick (no-Nix) install path for the agentic-windows-setup
# *workspace* layer, run INSIDE WSL2 Ubuntu. Port of the upstream macOS
# setup/install-noix.sh, swapping `brew` for `apt-get` (+ nvm for Node,
# rustup, bun) and adding win32yank for the Windows clipboard bridge.
#
# What this does:
#   1. apt-get install: tmux, neovim, zsh, git, curl, wget, jq, fd-find,
#      ripgrep, tree, fastfetch, build-essential, unzip, zip,
#      zsh-autosuggestions, zsh-syntax-highlighting. Plus, from upstream
#      releases: starship, lazygit, bun, rustup, win32yank.
#   2. Symlinks the seeded configs from the repo into $HOME (nvim, tmux,
#      starship, zshrc.local). Backs up any existing non-symlink files first.
#   3. Appends a source line to ~/.zshrc so zshrc.local is loaded.
#   4. Runs setup/agentic.sh to install the AXI + gnhf + no-mistakes +
#      treehouse + firstmate stack.
#
# The GUI terminal (WezTerm) and fonts live on the Windows *host* and are
# provisioned by bootstrap.ps1 + dsc/configuration.dsc.yaml — NOT here.
#
# Flags (env vars, mirroring install-noix.sh):
#   DRY_RUN=1             preview commands without running them
#   SKIP_APT=1            skip apt installs (assumes tools present)
#   SKIP_TOOLS=1          skip the release-based tools (starship/lazygit/bun/rustup/win32yank/herdr)
#   SKIP_AGENTIC=1        skip the agentic stack install
#   SKIP_CLAUDE_CONFIG=1  skip the personal doctrine layer (setup/claude-config.sh)
#   SKIP_ZSHRC=1          don't touch ~/.zshrc
#   SKIP_SHELL=1          don't change the login shell to zsh
#
# Usage (from the Windows host, via bootstrap.ps1) or manually inside WSL:
#   cd /mnt/c/Users/<you>/Desktop/agentic-windows-setup
#   bash setup/install-wsl.sh

set -euo pipefail

DOTFILES_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && cd .. && pwd )
DRY_RUN="${DRY_RUN:-0}"
LOCAL_BIN="$HOME/.local/bin"

# Pinned release constants (named — no magic URLs inline).
LAZYGIT_VERSION="0.63.1"
WIN32YANK_VERSION="v0.1.1"
NVM_VERSION="v0.40.1"

log()  { printf '\033[1;34m[install-wsl]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[install-wsl]\033[0m %s\n' "$*" >&2; }
run()  {
  if [ "$DRY_RUN" = "1" ]; then
    printf '\033[2m  would run: %s\033[0m\n' "$*"
  else
    "$@"
  fi
}

# --- 1. apt packages --------------------------------------------------------

APT_PACKAGES=(
  tmux neovim zsh git curl wget jq fd-find ripgrep tree fastfetch gh
  build-essential unzip zip zsh-autosuggestions zsh-syntax-highlighting
)

install_apt() {
  [ "${SKIP_APT:-0}" = "1" ] && { log "skipping apt (SKIP_APT=1)"; return; }
  log "updating apt package lists"
  run sudo apt-get update -y
  log "installing apt packages"
  for pkg in "${APT_PACKAGES[@]}"; do
    # dpkg-query's Status is authoritative; `dpkg -s` also returns 0 for a
    # removed-but-not-purged package (Status: deinstall ok config-files).
    if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q '^install ok installed'; then
      log "  already installed: $pkg"
    else
      log "  installing: $pkg"
      run sudo apt-get install -y "$pkg" || warn "  failed to install $pkg; continuing"
    fi
  done
  # Ubuntu ships fd as `fdfind`; expose the conventional `fd` name on PATH.
  if [ "$DRY_RUN" != "1" ] && command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
    run mkdir -p "$LOCAL_BIN"
    run ln -sf "$(command -v fdfind)" "$LOCAL_BIN/fd"
  fi
}

# --- 2. release-based tools -------------------------------------------------

install_starship() {
  command -v starship >/dev/null 2>&1 && { log "  starship already installed"; return; }
  log "  installing starship"
  run mkdir -p "$LOCAL_BIN"
  run sh -c "curl -fsSL https://starship.rs/install.sh | sh -s -- --yes --bin-dir '$LOCAL_BIN'" \
    || warn "  starship install failed; continuing"
}

install_lazygit() {
  command -v lazygit >/dev/null 2>&1 && { log "  lazygit already installed"; return; }
  log "  installing lazygit $LAZYGIT_VERSION"
  # NOTE: the asset name is lowercase `linux_x86_64`. An earlier version of this
  # script used `Linux_x86_64` (macOS-style capitalization), which 404s.
  local url="https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_linux_x86_64.tar.gz"
  run mkdir -p "$LOCAL_BIN"
  run sh -c "curl -fsSL '$url' | tar -xz -C '$LOCAL_BIN' lazygit" \
    || warn "  lazygit install failed; continuing"
}

install_win32yank() {
  # Bridges Neovim's clipboard=unnamedplus to the Windows clipboard so yank/paste
  # crosses the WSL boundary. This is the Windows parallel to macOS pbcopy.
  command -v win32yank.exe >/dev/null 2>&1 && { log "  win32yank already installed"; return; }
  log "  installing win32yank $WIN32YANK_VERSION"
  local url="https://github.com/equalsraf/win32yank/releases/download/${WIN32YANK_VERSION}/win32yank-x64.zip"
  local tmp; tmp="$(mktemp -d)"
  run mkdir -p "$LOCAL_BIN"
  if [ "$DRY_RUN" != "1" ]; then
    if curl -fsSL "$url" -o "$tmp/win32yank.zip" && unzip -o -q "$tmp/win32yank.zip" -d "$tmp"; then
      install -m 0755 "$tmp/win32yank.exe" "$LOCAL_BIN/win32yank.exe"
    else
      warn "  win32yank install failed; clipboard bridge will be unavailable"
    fi
    rm -rf "$tmp"
  fi
}

install_open_browser() {
  # Bridges browser-based auth flows (claude login, gh auth login) to the
  # Windows default browser. WSL has no browser of its own, so without this the
  # auth URL is printed but never opens. $BROWSER is wired to this in
  # files/zshrc.local.example. Parallel to macOS `open`.
  local dst="$LOCAL_BIN/open-browser"
  [ -x "$dst" ] && { log "  open-browser already installed"; return; }
  log "  installing open-browser (Windows browser handoff for WSL)"
  run mkdir -p "$LOCAL_BIN"
  [ "$DRY_RUN" = "1" ] && return
  cat > "$dst" <<'SHIM'
#!/usr/bin/env bash
# open-browser — open a URL in the Windows default browser from inside WSL.
# Uses PowerShell Start-Process (explorer.exe returns non-zero even on success).
set -u
PS='/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
url="${1:-}"
[ -n "$url" ] || { echo "usage: open-browser <url>" >&2; exit 2; }
[ -x "$PS" ] || { echo "open-browser: powershell.exe unreachable (is /mnt/c mounted?)" >&2; exit 1; }
esc=${url//\'/\'\'}   # inert-ify single quotes for the PS single-quoted literal
exec "$PS" -NoProfile -NonInteractive -Command "Start-Process '$esc'"
SHIM
  chmod +x "$dst"
}

install_notify_windows() {
  # Bridges the claude-hooks turn-lifecycle notifications (upstream uses
  # macOS `osascript`) to a Windows balloon notification from inside WSL.
  # Uses System.Windows.Forms.NotifyIcon via PowerShell -- no extra module
  # (BurntToast etc.) required. Parallel to install_open_browser.
  local dst="$LOCAL_BIN/notify-windows"
  [ -x "$dst" ] && { log "  notify-windows already installed"; return; }
  log "  installing notify-windows (Windows balloon notifications for WSL)"
  run mkdir -p "$LOCAL_BIN"
  [ "$DRY_RUN" = "1" ] && return
  cat > "$dst" <<'SHIM'
#!/usr/bin/env bash
# notify-windows <title> <message> — show a Windows balloon notification
# from inside WSL. Fire-and-forget: backgrounded so hooks never block on it.
set -u
PS='/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
title="${1:-Claude Code}"
message="${2:-}"
[ -x "$PS" ] || exit 0
esc_title=${title//\'/\'\'}
esc_message=${message//\'/\'\'}
(
  "$PS" -NoProfile -NonInteractive -WindowStyle Hidden -Command "
    Add-Type -AssemblyName System.Windows.Forms
    \$n = New-Object System.Windows.Forms.NotifyIcon
    \$n.Icon = [System.Drawing.SystemIcons]::Information
    \$n.Visible = \$true
    \$n.ShowBalloonTip(4000, '$esc_title', '$esc_message', [System.Windows.Forms.ToolTipIcon]::Info)
    Start-Sleep -Seconds 4
    \$n.Dispose()
  " >/dev/null 2>&1
) &
disown 2>/dev/null || true
SHIM
  chmod +x "$dst"
}

install_nvm_node() {
  export NVM_DIR="$HOME/.nvm"
  # Check for nvm.sh, not just the dir: a partial prior install leaves ~/.nvm
  # present but empty, and a bare -d check would skip forever (never self-heal).
  if [ -s "$NVM_DIR/nvm.sh" ]; then log "  nvm already installed"; return; fi
  log "  installing nvm $NVM_VERSION + Node LTS"
  run sh -c "curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh | PROFILE=/dev/null bash" \
    || { warn "  nvm install failed; skipping Node (the agentic stack needs Node — install manually)"; return; }
  if [ "$DRY_RUN" != "1" ] && [ -s "$NVM_DIR/nvm.sh" ]; then
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh" && nvm install --lts || warn "  nvm install --lts failed; continuing"
  fi
}

install_rustup() {
  command -v rustup >/dev/null 2>&1 && { log "  rustup already installed"; return; }
  log "  installing rustup"
  run sh -c "curl -fsSL https://sh.rustup.rs | sh -s -- -y --no-modify-path" \
    || warn "  rustup install failed; continuing"
}

install_bun() {
  if command -v bun >/dev/null 2>&1 || [ -x "$HOME/.bun/bin/bun" ]; then
    log "  bun already installed"; return
  fi
  log "  installing bun"
  run sh -c "curl -fsSL https://bun.sh/install | bash" || warn "  bun install failed; continuing"
}

install_herdr() {
  # herdr: always-running terminal multiplexer purpose-built for hosting agent
  # CLIs (Claude Code, etc.) -- per-pane working/blocked/idle status, reattach
  # from anywhere. Runs inside WSL (the Linux build has no known limitations);
  # herdr also ships a native-Windows beta, but this project deliberately
  # doesn't use it -- see docs/HERDR.md for why. The suggested daily-driver
  # multiplexer now; tmux stays available as an opt-in fallback
  # (AUTO_ATTACH_TMUX=1, see files/zshrc.local.example).
  command -v herdr >/dev/null 2>&1 && { log "  herdr already installed"; return; }
  log "  installing herdr"
  run sh -c "curl -fsSL https://herdr.dev/install.sh | sh" || warn "  herdr install failed; continuing"
}

install_tools() {
  [ "${SKIP_TOOLS:-0}" = "1" ] && { log "skipping release tools (SKIP_TOOLS=1)"; return; }
  log "installing release-based tools"
  install_starship
  install_lazygit
  install_win32yank
  install_open_browser
  install_notify_windows
  install_nvm_node
  install_rustup
  install_bun
  install_herdr
}

# --- 3. Symlink configs (mirrors install-noix.sh backup_and_link) ----------

backup_and_link() {
  local src="$1" dst="$2" dst_dir
  dst_dir=$(dirname "$dst")
  run mkdir -p "$dst_dir"
  if [ -L "$dst" ]; then
    if [ "$(readlink "$dst")" = "$src" ]; then log "  symlink already correct: $dst"; return; fi
    log "  replacing existing symlink: $dst"; run rm "$dst"
  elif [ -e "$dst" ]; then
    local bkp="${dst}.pre-kun-$(date +%Y%m%d-%H%M%S)"
    log "  backing up existing $dst -> $bkp"; run mv "$dst" "$bkp"
  fi
  log "  linking $src -> $dst"; run ln -s "$src" "$dst"
}

link_configs() {
  log "symlinking seeded configs"
  backup_and_link "$DOTFILES_DIR/files/.config/nvim"          "$HOME/.config/nvim"
  backup_and_link "$DOTFILES_DIR/files/.config/starship.toml" "$HOME/.config/starship.toml"
  backup_and_link "$DOTFILES_DIR/files/.tmux.conf"            "$HOME/.tmux.conf"
  backup_and_link "$DOTFILES_DIR/files/.config/herdr/config.toml" "$HOME/.config/herdr/config.toml"

  # zshrc.local is a personal file bootstrapped from the public template on
  # first run. Never overwrite an existing one.
  if [ ! -f "$DOTFILES_DIR/files/zshrc.local" ]; then
    log "creating files/zshrc.local from files/zshrc.local.example"
    run cp "$DOTFILES_DIR/files/zshrc.local.example" "$DOTFILES_DIR/files/zshrc.local"
  fi
  backup_and_link "$DOTFILES_DIR/files/zshrc.local" "$HOME/.zshrc.local"
}

link_claude_hooks() {
  # Generic Claude Code turn-lifecycle + auto-permissions hooks. See
  # files/claude-hooks/settings.example.json for the hooks{} block to merge
  # into ~/.claude/settings.json (never auto-merged -- that file may already
  # have your own env vars/permissions).
  log "symlinking Claude Code hooks"
  for h in tmux-mark turn-start turn-done-notify turn-attention session-reflect \
           auto-permissions-from-plan auto-permissions-from-prompt writing-style; do
    backup_and_link "$DOTFILES_DIR/files/claude-hooks/$h.sh" "$HOME/.claude/hooks/$h.sh"
  done
}

# --- 4. Wire zshrc.local into ~/.zshrc -------------------------------------

wire_zshrc() {
  [ "${SKIP_ZSHRC:-0}" = "1" ] && { log "skipping ~/.zshrc wiring (SKIP_ZSHRC=1)"; return; }
  local zshrc="$HOME/.zshrc"
  local marker="# kun-chen agentic stack: source zshrc.local"
  [ -f "$zshrc" ] || { log "creating $zshrc"; run touch "$zshrc"; }
  if grep -qF "$marker" "$zshrc" 2>/dev/null; then
    log "$zshrc already sources zshrc.local"
  else
    log "appending zshrc.local source line to $zshrc"
    if [ "$DRY_RUN" != "1" ]; then
      {
        printf '\n%s\n' "$marker"
        printf '[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"\n'
      } >> "$zshrc"
    fi
  fi
}

# --- 4b. Set zsh as the login shell ----------------------------------------

set_login_shell() {
  [ "${SKIP_SHELL:-0}" = "1" ] && { log "skipping login-shell change (SKIP_SHELL=1)"; return; }
  local zsh_path current
  zsh_path="$(command -v zsh || true)"
  [ -n "$zsh_path" ] || { warn "zsh not found; skipping login-shell change"; return; }
  current="$(getent passwd "$USER" | cut -d: -f7)"
  if [ "$current" = "$zsh_path" ]; then
    log "login shell already zsh: $zsh_path"
    return
  fi
  # WSL users are frequently created without a UNIX password, so `chsh` (which
  # authenticates the *current* user via PAM) fails. Set the shell as root with
  # usermod instead — no password prompt, and no /etc/shells requirement.
  if ! grep -qxF "$zsh_path" /etc/shells 2>/dev/null; then
    run sudo sh -c "echo '$zsh_path' >> /etc/shells" \
      || warn "could not add $zsh_path to /etc/shells (non-fatal)"
  fi
  log "setting login shell to zsh: $zsh_path"
  run sudo usermod -s "$zsh_path" "$USER" \
    || warn "could not set login shell; run manually: sudo usermod -s $zsh_path $USER"
}

# --- 5. Agentic stack -------------------------------------------------------

run_agentic() {
  [ "${SKIP_AGENTIC:-0}" = "1" ] && { log "skipping agentic stack (SKIP_AGENTIC=1)"; return; }
  log "running setup/agentic.sh"
  # nvm was just installed; make node visible to agentic.sh right now.
  export NVM_DIR="$HOME/.nvm"
  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" || true
  export PATH="$LOCAL_BIN:$HOME/.bun/bin:$HOME/.cargo/bin:$PATH"
  DRY_RUN="$DRY_RUN" run bash "$DOTFILES_DIR/setup/agentic.sh" \
    || warn "agentic.sh failed; re-run manually: bash $DOTFILES_DIR/setup/agentic.sh"
}

# --- 6. Personal Claude Code doctrine layer (claude-config) -----------------

run_claude_config() {
  log "running setup/claude-config.sh"
  DRY_RUN="$DRY_RUN" run bash "$DOTFILES_DIR/setup/claude-config.sh" \
    || warn "claude-config.sh failed; re-run manually: bash $DOTFILES_DIR/setup/claude-config.sh"
}

# --- main -------------------------------------------------------------------

install_apt
install_tools
link_configs
link_claude_hooks
wire_zshrc
set_login_shell
run_agentic
run_claude_config

log "install-wsl complete."
log ""
log "next steps:"
log "  1. Restart WSL so the new login shell takes effect:"
log "       from Windows PowerShell:  wsl --shutdown   (then reopen WezTerm)"
log "       or in this shell:         exec zsh"
log "  2. Run 'herdr' (or Ctrl+Shift+H in WezTerm) -- the suggested default"
log "       multiplexer now (docs/HERDR.md). tmux is opt-in: press prefix"
log "       (C-a) + I to install its plugins if you use it, or set"
log "       AUTO_ATTACH_TMUX=1 to restore always-attach."
log "  3. gh auth login (needed by gh-axi, no-mistakes, firstmate, and the"
log "       claude-config clone -- re-run 'bash setup/claude-config.sh'"
log "       afterward if it skipped on this run)."
log "  4. If the login shell did not change, run: sudo usermod -s \$(command -v zsh) \$USER"
log "  5. Merge the hooks block from files/claude-hooks/settings.example.json"
log "       into ~/.claude/settings.json (never auto-merged; do not overwrite"
log "       the whole file)."
log "  6. In each repo where you want pre-push validation: no-mistakes init"
