# agentic-windows-setup

A reproducible, terminal-centric, declarative agentic-engineering environment for
**Windows** machines — the Windows parallel of
[`rcha0s/agentic-mac-setup`](https://github.com/rcha0s/agentic-mac-setup), itself
a fork of Kun Chen's [`kunchenguid/dotfiles-mac-nix`](https://github.com/kunchenguid/dotfiles-mac-nix).

It preserves Kun's guiding principles — reproducibility ("written down, versioned,
reapply, evolve"), a keyboard-driven terminal flow, layered separation of concerns
(system / user / app), agent-agnostic CLI-native tooling, and cross-reboot session
persistence — rather than being a literal port of the macOS-only pieces.

## Why WSL2-centric

`tmux` is the load-bearing session primitive in Kun's setup (persistent layouts
across reboots), and it has **no native Windows port**. The whole agentic stack is
Unix shell + npm + curl-piped installers. So:

- **WSL2 Ubuntu is the workspace** and gets ~1:1 fidelity with the Mac setup.
- **A thin native-Windows host layer** supplies only what WSL can't: the GUI
  terminal, fonts, a real browser for CDP automation, and a tiling window manager.

This maps cleanly onto Kun's own two-layer model:

| Layer | macOS | Windows |
|---|---|---|
| **System / machine** (declarative) | nix-darwin + Homebrew casks + macOS defaults | **winget Configuration DSC** (`dsc/configuration.dsc.yaml`) on the host |
| **User / dev env** (declarative) | Home Manager (`nix/user.nix`) | **standalone Home Manager in WSL** (`nix/flake.nix` + `nix/home.nix`, `x86_64-linux`) |
| **Quick imperative path** | `setup/install-noix.sh` (brew) | **`setup/install-wsl.sh`** (apt + nvm + npm) inside WSL |

## What you get

**Terminal + shell + editor + multiplexer** (all inside WSL, rendered by WezTerm on the host)

- **WezTerm** (host): frameless single-window terminal, default domain `WSL:Ubuntu`
- **tmux** (WSL): persistent sessions (tmux-resurrect + tmux-continuum)
- **Neovim** (WSL): `oil.nvim`, `neogit`, `snacks.nvim` + `win32yank` clipboard bridge
- **zsh** (WSL): autosuggestions + syntax-highlighting + **Starship** prompt

**Agentic stack** (Kun's tools, run verbatim inside WSL)

- **gh-axi**, **chrome-devtools-axi**, **tasks-axi**, **lavish-axi** (Claude Code skills)
- **gnhf** (overnight loop), **no-mistakes** (pre-push validation), **treehouse**
  (worktree pool), **firstmate** (multi-agent fleet)

**Host extras**

- **Hack Nerd Font** (for tmux status + Starship glyphs)
- **Chrome** for the CDP browser bridge (`chrome-devtools-axi` → host browser)
- **komorebi + whkd** — optional tiling window manager (the amethyst parallel)

## Full Mac → Windows tooling map

| Mac layer | Mac impl | Windows parallel |
|---|---|---|
| System, declarative | nix-darwin + casks + macOS defaults | winget DSC (`dsc/configuration.dsc.yaml`) |
| User env, declarative | Home Manager (`nix/user.nix`) | standalone Home Manager in WSL (`nix/home.nix`) |
| Quick imperative | `install-noix.sh` (brew) | `install-wsl.sh` (apt+nvm+npm) in WSL |
| GUI terminal | WezTerm | WezTerm on host, `default_domain = WSL:Ubuntu` |
| Multiplexer | tmux | tmux in WSL (unchanged `.tmux.conf`) |
| Editor | Neovim | Neovim in WSL, same config + `win32yank` |
| Shell + prompt | zsh + Starship | same in WSL; optional PowerShell `profile.ps1` |
| CLI toolbelt | gh, ripgrep, fd, jq, lazygit, fastfetch, tree, bun, rustup | same, apt/nix in WSL |
| Node | nvm + Node LTS | nvm + Node LTS in WSL |
| Agentic stack | `agentic.sh` | `setup/agentic.sh` runs verbatim in WSL |
| Window manager | amethyst (cask) | komorebi + whkd on host (DSC, optional) |
| Fonts | Nerd/Noto via Nix | Nerd Fonts installed on the Windows host |

## Prerequisites

- **Windows 11** (or Windows 10 21H2+) with virtualization enabled in BIOS.
- **Administrator access** — enabling WSL features and `wsl --install` need it.
- **winget** (App Installer) — ships with modern Windows; install from the
  Microsoft Store if missing.
- A GitHub account for `gh auth login` (needed by gh-axi / no-mistakes / firstmate).

## Install order

Everything is driven from the host entry point, `bootstrap.ps1`:

```powershell
# 1. Preview — no changes made:
powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -DryRun

# 2. Real run (from an ELEVATED PowerShell — features + wsl --install need admin):
powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1
```

> **Why `-ExecutionPolicy Bypass`?** A stock Windows machine ships with the
> script execution policy set to `Restricted`, which blocks `.ps1` files from
> running at all — so without this flag the command above fails immediately with
> *"running scripts is disabled on this system."* `Bypass` applies only to this
> one invocation. The script then raises your *CurrentUser* policy to
> `RemoteSigned` so the PowerShell profile it installs (and future runs) work
> without the flag.
>
> **`powershell` vs `pwsh`:** these commands use `powershell.exe` (Windows
> PowerShell 5.1), which is present on every Windows box. If you have PowerShell 7
> you can use `pwsh` instead, but don't assume it's installed. To *elevate*,
> right-click the terminal and "Run as administrator," or:
> `Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','bootstrap.ps1'`.

`bootstrap.ps1`:

1. Enables the WSL2 Windows features (idempotent, reboot-aware — if a reboot is
   needed it tells you and exits; just reboot and re-run).
2. Registers the Ubuntu distro (`wsl --install -d Ubuntu`).
3. Applies the host apps via `winget configure -f dsc/configuration.dsc.yaml`.
4. Installs the Hack Nerd Font (not in the winget catalog).
5. Copies host dotfiles (WezTerm, PowerShell profile, komorebi) into your profile.
6. Runs the in-WSL installer — `setup/install-wsl.sh` (quick) by default, or
   `setup/wsl.sh` (Nix) with `-Nix`.

### Choosing the WSL path

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1        # quick: apt + nvm + npm  (install-wsl.sh)
powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -Nix   # declarative: Nix + Home Manager (wsl.sh)
```

### Useful flags

| Flag | Effect |
|---|---|
| `-DryRun` | print planned actions, change nothing |
| `-SkipHost` | skip host features/winget/fonts/dotfiles |
| `-SkipWsl` | skip distro registration + in-WSL installer |
| `-SkipAgentic` | skip the agentic stack (passed into WSL) |
| `-Nix` | use the Nix path inside WSL |
| `-RemoteAccess` | enable the Windows OpenSSH server (opt-in) for remote tmux access — see `docs/REMOTE-ACCESS.md` |

Inside WSL, `setup/install-wsl.sh` additionally honors `DRY_RUN`, `SKIP_APT`,
`SKIP_TOOLS`, `SKIP_ZSHRC`, `SKIP_AGENTIC`, `SKIP_SHELL`.

## After install

See **`docs/HANDOFF.md`** for the post-install checklist. In short: open WezTerm
(it drops into WSL + tmux `main`), press `C-a I` once to install tmux plugins,
run `gh auth login` in WSL, and for browser automation wire up the CDP bridge
(**`docs/CDP-BROWSER.md`**).

- **Remote access** to your tmux session (Tailscale + OpenSSH → WSL):
  **`docs/REMOTE-ACCESS.md`**.
- **Voice dictation** (the OpenSuperWhisper replacement, local Whisper):
  **`docs/DICTATION.md`**.

## Layer ownership (why some macOS pieces are "missing")

The macOS `nix-darwin`/`system.defaults` block has **no equivalent in
`nix/home.nix`** — on Windows those system concerns move up to the host winget
DSC layer by design. Fonts likewise live on the host (WezTerm renders host-side),
not in the WSL Nix config. This is deliberate layer separation, documented so the
absence reads as intent, not omission.

## Docs

- `docs/HANDOFF.md` — post-install checklist
- `docs/PRIMER-WSL.md` — WSL2 concepts, mirrored networking, the CDP bridge
- `docs/CDP-BROWSER.md` — `chrome-devtools-axi` ↔ host browser wiring
- `docs/PRIMER-TMUX.md`, `docs/PRIMER-ZSH.md`, `docs/LEARN-*.md` — ported from upstream

## Credits

Ported from [`rcha0s/agentic-mac-setup`](https://github.com/rcha0s/agentic-mac-setup)
(the `rcha0s` fork), which derives from Kun Chen's
[`kunchenguid/dotfiles-mac-nix`](https://github.com/kunchenguid/dotfiles-mac-nix)
and his agentic tooling (gh-axi, chrome-devtools-axi, tasks-axi, lavish-axi, gnhf,
no-mistakes, treehouse, firstmate). All shared dotfiles are kept byte-for-byte
identical to upstream so improvements flow both ways.
