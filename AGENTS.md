# Project agent memory

This file is the project's committed home for project-intrinsic agent knowledge:
build, test, release, architecture, and sharp-edge notes that should travel with
the code.

- Add durable project-specific notes here as they are discovered through real work.

This repo is the **Windows parallel** of
[`rcha0s/agentic-mac-setup`](https://github.com/rcha0s/agentic-mac-setup) (itself
a fork of Kun Chen's [`kunchenguid/dotfiles-mac-nix`](https://github.com/kunchenguid/dotfiles-mac-nix)).
Attribution and the Mac→Windows mapping live in the root [`README.md`](README.md).

## Architecture: two layers, WSL-centric

- **Host layer (Windows):** `bootstrap.ps1` + `dsc/configuration.dsc.yaml`. Owns
  the GUI terminal (WezTerm), fonts, a CDP browser, the tiling WM (komorebi/whkd),
  and Git-for-Windows. This is the parallel to nix-darwin + Homebrew casks.
- **Workspace layer (WSL2 Ubuntu):** `setup/install-wsl.sh` (quick, apt/nvm) or
  `setup/wsl.sh` (declarative, Nix + standalone Home Manager). Owns the CLI
  toolbelt, Node, dotfiles, and the agentic stack. This is the parallel to the
  macOS Home-Manager user layer.

tmux is the load-bearing session primitive and has no native Windows port —
that is *the* reason the workspace lives in WSL, not on the host.

## bootstrap.ps1 / setup/wsl.sh: never run them for real in CI or on a machine you care about

`bootstrap.ps1` enables Windows optional features, runs `wsl --install -d Ubuntu`,
applies a winget configuration, installs fonts, and copies host dotfiles — all of
which mutate the host, some requiring elevation and possibly a reboot.
`setup/wsl.sh` installs Nix via the Determinate installer and runs a real
`home-manager switch` activation. `setup/install-wsl.sh` runs apt installs and
curl-piped installers. Treat all three like upstream `setup/mac.sh`: **never
execute them against a dev machine or CI host** except deliberately, on a machine
provisioned for it. Validate with `-DryRun` (PowerShell) / `DRY_RUN=1` (bash) and
by reading the scripts, not by running them live.

## Idempotency + flags contract

Every step must be idempotent (presence-check before mutate) and re-runnable with
no changes on an already-provisioned machine. Flags mirror across layers:
`-DryRun`/`DRY_RUN`, `-SkipHost`, `-SkipWsl`, `-SkipAgentic`/`SKIP_AGENTIC`,
plus `SKIP_APT`/`SKIP_TOOLS`/`SKIP_ZSHRC` inside `install-wsl.sh`. Any edit to the
bootstrap logic must preserve: single reboot-aware pass on a fresh machine, the
already-installed fast path, and the dry-run preview.

## Elevation + reboot are real boundaries

Enabling `Microsoft-Windows-Subsystem-Linux` / `VirtualMachinePlatform` and
`wsl --install` need an **Administrator** shell and may force a reboot before the
distro registers. `bootstrap.ps1` detects `RestartNeeded`, prints the resume
instruction, and exits 0 so re-entry continues. Don't paper over this — a
non-elevated run should warn and hand the user the elevated command.

## Shared dotfiles are copied verbatim from upstream

`files/.config/nvim/**`, `files/.tmux.conf`, `files/.config/starship.toml`, and
`files/zshrc.local.example` are byte-for-byte the upstream files and should stay
that way so improvements can be pulled from upstream cleanly. The Windows-specific
divergence is isolated to `files/.config/wezterm/wezterm.lua` (adds the
`WSL:Ubuntu` default domain), `files/.config/herdr/config.toml` (same keys/theme
as upstream, header comment rewritten — no mac/CMD-key references), the
PowerShell profile, komorebi configs, and the new provisioning scripts. Neovim's
`clipboard = unnamedplus` is load-bearing: it relies on `win32yank.exe` (installed
into WSL) to bridge to the Windows clipboard.

## herdr, tmux, and the Claude Code hooks/doctrine layer

**herdr** (`docs/HERDR.md`) is the suggested default multiplexer, installed
inside WSL2 (`install_herdr` in `setup/install-wsl.sh`) — not the native-Windows
beta, which is still missing features tmux/herdr-in-WSL already has. tmux stays
available as an opt-in fallback: interactive shells no longer auto-attach it by
default, gated behind `AUTO_ATTACH_TMUX=1` in `files/zshrc.local.example`.

**`files/claude-hooks/*.sh`** are generic, no-personal-data turn-lifecycle +
auto-permissions hook scripts, symlinked into `~/.claude/hooks/` by
`link_claude_hooks()`. Three of them (`auto-permissions-from-plan`,
`auto-permissions-from-prompt`, `writing-style`) only do anything once the
matching skills exist under `~/.claude/skills/` — those come from the private
`claude-config` companion repo, wired via `setup/claude-config.sh` (doctrine +
skills only, deliberately never the employer-specific settings/mcp templates —
see `docs/CLAUDE-CONFIG.md`).

## CDP browser bridge

`chrome-devtools-axi` runs in WSL but drives the browser on the Windows host.
This needs WSL2 mirrored networking (`.wslconfig` → `networkingMode=mirrored`) so
`localhost:9222` in WSL reaches the host, and the host browser launched with
`--remote-debugging-port=9222`. Full wiring in `docs/CDP-BROWSER.md`.
