# HANDOFF — post-install checklist

You've run `bootstrap.ps1`. This is the manual checklist to get from "installed"
to "working," plus the Windows-specific steps that can't be fully automated.
Ported from the upstream macOS HANDOFF and adapted for the WSL2-centric split.

## 1. Verify the host layer

In PowerShell on the Windows host:

```powershell
winget list --id wez.wezterm         # WezTerm present
winget list --id Google.Chrome       # CDP browser present
winget list --id LGUG2Z.komorebi     # tiling WM (optional)
wsl -l -v                            # Ubuntu listed, VERSION 2
```

Confirm the **Hack Nerd Font** is installed (Settings → Personalization → Fonts,
search "Hack Nerd"). Without it the tmux status line and Starship prompt render
with missing-glyph boxes.

## 2. First WSL launch

Open **WezTerm**. Because `default_domain = WSL:Ubuntu`, it drops straight into
the Ubuntu login shell. On the very first launch WSL prompts you to create a UNIX
username + password — this setup assumes username **`risawe`** (matches
`nix/home.nix`); use that unless you also edit the Nix config.

**herdr** (`docs/HERDR.md`) is the suggested default multiplexer now — just run
`herdr`, or press `Ctrl+Shift+H` in WezTerm to open it in a new window. tmux no
longer auto-attaches by default; set `AUTO_ATTACH_TMUX=1` in `files/zshrc.local`
to restore the old always-attach behavior, or attach manually:

```bash
tmux new -A -s main
```

## 3. Login shell (set automatically)

`install-wsl.sh` sets zsh as your login shell for you (via `sudo usermod`).
Restart WSL so it takes effect:

```powershell
wsl --shutdown        # from Windows PowerShell, then reopen WezTerm
```

If it didn't change (e.g. you passed `SKIP_SHELL=1`), set it manually. Prefer
`usermod` over `chsh`: `chsh` authenticates *your* account through PAM and fails
on the password-less UNIX users WSL commonly creates, whereas `usermod` runs as
root and just writes the shell field:

```bash
sudo usermod -s "$(command -v zsh)" "$USER"
```

(The Nix path sets zsh via Home Manager already.)

## 4. Install the tmux plugins (once)

Inside tmux, press the prefix then `I` (capital i):

```
C-a  I
```

This bootstraps `tpm` and installs tmux-resurrect + tmux-continuum. After this,
layouts auto-save every 15 min and auto-restore on tmux server start.

## 5. Authenticate GitHub

Needed by `gh-axi`, `no-mistakes`, and `firstmate`:

```bash
gh auth login
```

## 6. Neovim first run + clipboard check

```bash
nvim
```

lazy.nvim bootstraps and installs plugins on first launch. Then verify the
Windows clipboard bridge (`win32yank`):

```bash
echo hello | win32yank.exe -i     # copy into Windows clipboard
win32yank.exe -o                  # → hello
```

In Neovim, `yy` then paste into a Windows app (and vice-versa) should now work,
because `clipboard=unnamedplus` routes through `win32yank`.

## 7. Per-repo pre-push validation

In each repo where you want `no-mistakes` to gate pushes:

```bash
cd ~/your-repo
no-mistakes init
```

## 8. CDP browser bridge (for chrome-devtools-axi)

`chrome-devtools-axi` runs in WSL but drives a browser on the host. One-time
setup:

1. Enable WSL2 **mirrored networking** — create `C:\Users\<you>\.wslconfig`:
   ```ini
   [wsl2]
   networkingMode=mirrored
   ```
   then `wsl --shutdown` (from PowerShell) and reopen WezTerm.
2. Launch the host browser with CDP enabled (PowerShell):
   ```powershell
   & "C:\Program Files\Google\Chrome\Application\chrome.exe" --remote-debugging-port=9222 --user-data-dir="$env:USERPROFILE\.chrome-cdp"
   ```
3. From WSL, confirm the bridge:
   ```bash
   curl http://localhost:9222/json/version
   ```

Full details + a `Start-CdpBrowser` convenience function: **`docs/CDP-BROWSER.md`**.

## 9. Session persistence check

The payoff of the tmux-centric design:

1. In tmux, split a couple of panes (`C-a |`, `C-a -`) and start something.
2. Detach (`C-a d`), close WezTerm, **reboot Windows**.
3. Reopen WezTerm → tmux-continuum restores the prior session and layout.

## 10. Claude Code hooks + doctrine layer

`install-wsl.sh` symlinks the generic turn-lifecycle hooks
(`files/claude-hooks/*.sh`) into `~/.claude/hooks/` and clones + links the
personal `claude-config` doctrine layer via `setup/claude-config.sh` — but
never touches your `~/.claude/settings.json`. Two manual steps to finish:

1. Merge the `hooks` block from `files/claude-hooks/settings.example.json`
   into your own `~/.claude/settings.json` (do not overwrite the whole file).
2. `gh auth login` (step 5, above) also gates the `claude-config` clone — if
   you ran `install-wsl.sh` before authenticating, re-run
   `bash setup/claude-config.sh` afterward.

Restart Claude Code (or `exec zsh` + reopen) to pick up the new hooks/doctrine.
Full picture: `docs/CLAUDE-CONFIG.md`.

## Optional: komorebi tiling WM

If you installed komorebi + whkd (they're in the DSC by default), start them:

```powershell
komorebic start --whkd
```

Hotkeys are in `~/.config/whkdrc` (Alt + h/j/k/l to focus, Alt+Shift to move,
Alt+1..4 for workspaces). Edit and `komorebic reload-configuration` to apply.

## Alternative: the Nix path

If you provisioned with `-Nix` (or want to switch), the workspace is declarative:

```bash
# apply / re-apply the Home Manager config:
home-manager switch --flake /mnt/c/Users/rohan/Desktop/agentic-windows-setup/nix#risawe
# or just:
rebuild        # zsh alias for the above
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| WezTerm opens PowerShell, not WSL | Confirm `wsl -l -q` shows `Ubuntu`; the domain name in `wezterm.lua` must match the distro name. |
| Missing-glyph boxes in prompt/status | Install the Hack Nerd Font on the host (re-run `bootstrap.ps1`, it's idempotent). |
| `win32yank.exe: command not found` | Ensure `~/.local/bin` is on PATH (`zshrc.local` adds it); re-run `install-wsl.sh`. |
| CDP `curl` connection refused | Browser not launched with `--remote-debugging-port=9222`, or mirrored networking not active (`wsl --shutdown` after editing `.wslconfig`). |
| `wsl --install` says reboot required | Reboot Windows, then re-run `powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1` — it resumes. |
| Features won't enable | Run `bootstrap.ps1` from an **elevated** (Administrator) PowerShell. |
| `running scripts is disabled on this system` (running `bootstrap.ps1` or on shell startup from the installed profile) | Machine policy is `Restricted`. Launch the script with `-ExecutionPolicy Bypass` (see Install order); the script then sets your CurrentUser policy to `RemoteSigned`. To fix an existing shell now: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. |
| Login shell still `sh`/`bash`, or `chsh` fails with a PAM/password error | Set it as root: `sudo usermod -s "$(command -v zsh)" "$USER"`, then `wsl --shutdown` and reopen. |
