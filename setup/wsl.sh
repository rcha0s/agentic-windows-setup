#!/bin/bash
#
# wsl.sh: declarative (Nix) install path for the agentic-windows-setup *workspace*
# layer, run INSIDE WSL2 Ubuntu. Port of the upstream macOS setup/mac.sh, but
# targeting standalone Home Manager (x86_64-linux) instead of nix-darwin —
# because on Windows the system layer is the host (winget DSC), not Nix.
#
# What this does:
#   1. Installs Nix via the Determinate installer if missing, and sources the
#      daemon profile so `nix` works for the rest of this run (single-pass).
#   2. Applies the Home Manager config: nix/flake.nix -> homeConfigurations.risawe
#   3. Installs nvm + Node LTS (the agentic stack needs Node; Node is not in
#      home.nix, matching upstream where nvm is installed outside Nix).
#   4. Runs setup/agentic.sh.
#
# Flags (env vars):
#   DRY_RUN=1       preview commands without running them
#   SKIP_AGENTIC=1  skip the agentic stack install
#
# WARNING: like upstream mac.sh, this mutates the machine (installs Nix, runs a
# real home-manager activation). Review before running on a machine you care
# about. For a lighter, reversible path use setup/install-wsl.sh instead.

set -euo pipefail

DOTFILES_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && cd .. && pwd )
DRY_RUN="${DRY_RUN:-0}"
HM_FLAKE="${DOTFILES_DIR}/nix#risawe"
: "${NIX_DAEMON_PROFILE:=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh}"

log()  { printf '\033[1;34m[wsl]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[wsl]\033[0m %s\n' "$*" >&2; }
run()  {
  if [ "$DRY_RUN" = "1" ]; then
    printf '\033[2m  would run: %s\033[0m\n' "$*"
  else
    "$@"
  fi
}

# --- 1. Nix (Determinate installer) ----------------------------------------

install_nix() {
  if command -v nix >/dev/null 2>&1; then log "nix already installed"; return; fi
  log "installing Nix via the Determinate installer"
  run sh -c "curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm" \
    || { warn "Nix install failed. If a prior run left a partial /nix, uninstall with '/nix/nix-installer uninstall' and retry."; exit 1; }
  # The installer wires Nix into new shells, but this shell predates it. Source
  # the daemon profile now so `nix` works for the rest of the run.
  if [ "$DRY_RUN" != "1" ] && [ -f "$NIX_DAEMON_PROFILE" ]; then
    set +u; # shellcheck disable=SC1090
    . "$NIX_DAEMON_PROFILE"; set -u
  fi
}

# --- 2. Home Manager activation --------------------------------------------

apply_home_manager() {
  log "applying Home Manager config ($HM_FLAKE)"
  if command -v home-manager >/dev/null 2>&1; then
    run home-manager switch --flake "$HM_FLAKE"
  else
    # First activation: home-manager isn't on PATH yet, fetch + run via nix.
    local nix_bin; nix_bin="$(command -v nix || echo /nix/var/nix/profiles/default/bin/nix)"
    run "$nix_bin" --extra-experimental-features "nix-command flakes" \
      run home-manager/master -- switch --flake "$HM_FLAKE"
  fi
}

# --- 3. nvm + Node LTS ------------------------------------------------------

install_node() {
  export NVM_DIR="$HOME/.nvm"
  # Check nvm.sh, not just the dir — a partial prior install would skip forever.
  if [ -s "$NVM_DIR/nvm.sh" ]; then log "nvm already installed"; return; fi
  log "installing nvm + Node LTS"
  run sh -c "curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | PROFILE=/dev/null bash" \
    || { warn "nvm install failed; skipping Node (the agentic stack needs Node)"; return; }
  if [ "$DRY_RUN" != "1" ] && [ -s "$NVM_DIR/nvm.sh" ]; then
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh" && nvm install --lts || warn "nvm install --lts failed; continuing"
  fi
}

# --- 4. Agentic stack -------------------------------------------------------

run_agentic() {
  [ "${SKIP_AGENTIC:-0}" = "1" ] && { log "skipping agentic stack (SKIP_AGENTIC=1)"; return; }
  log "installing agentic tooling stack (skip with SKIP_AGENTIC=1)"
  export NVM_DIR="$HOME/.nvm"
  # shellcheck disable=SC1091
  [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" || true
  DRY_RUN="$DRY_RUN" run bash "$DOTFILES_DIR/setup/agentic.sh" \
    || warn "agentic.sh failed; re-run manually: bash $DOTFILES_DIR/setup/agentic.sh"
}

# --- main -------------------------------------------------------------------

install_nix
apply_home_manager
install_node
run_agentic

log "Nix + Home Manager + nvm bootstrap complete."
log "Restart your shell if needed. Future config changes: 'rebuild' (alias) or"
log "  home-manager switch --flake ${DOTFILES_DIR}/nix#risawe"
