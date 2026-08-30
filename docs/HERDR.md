# herdr — the suggested default multiplexer

[herdr](https://herdr.dev) is "the runtime your coding agents live on": an
always-running background multiplexer purpose-built for hosting agent CLIs
(Claude Code, Codex, Cursor, etc.) rather than a general shell multiplexer that
happens to also work for agents. Each pane is marked **working**, **blocked**,
or **idle**, sessions survive a closed lid or dropped network, and agents can
drive it themselves through a socket API (spawn panes, prompt each other, wait
for a genuinely-blocked sibling).

Upstream ([`rcha0s/agentic-mac-setup`](https://github.com/rcha0s/agentic-mac-setup))
made herdr the primary daily-driver multiplexer, with tmux demoted to an
opt-in fallback. This repo follows the same shape:

| Tool | Role |
|---|---|
| **herdr** | Suggested default — richer agent-fleet UX, always-running |
| **tmux** | Opt-in fallback — set `AUTO_ATTACH_TMUX=1` to restore always-attach (see `files/zshrc.local.example`) |
| **WezTerm** | Unchanged — the GUI window either one runs inside |

## Why herdr runs inside WSL, not natively on the host

herdr ships two builds:

- **Linux/macOS** (the one this repo installs, inside WSL2 Ubuntu, via
  `curl -fsSL https://herdr.dev/install.sh | sh`) — no known limitations,
  and it's the build that actually sits next to the agentic stack, Node,
  and everything else that already lives in WSL.
- **Native Windows** — a labeled beta ("endpoint-protected Windows") using
  ConPTY instead of the Unix PTY model. As of this writing it's missing:
  direct terminal attachment, Windows as a remote host, live server
  handoff, and Unix file-descriptor operations; the clipboard-image bridge
  is unavailable in local native panes; IME composition anchoring and
  cursor rendering are only partial.

Given this project's whole premise — WSL2 is the real workspace, the Windows
host is a thin shell — the Linux build is the natural fit and is what
`setup/install-wsl.sh` installs (`install_herdr`, idempotent, non-fatal on
failure). The native-Windows beta is **not installed by this repo's scripts**.
If you want to try it anyway:

```powershell
powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"
```

## Config

`files/.config/herdr/config.toml` is symlinked to `~/.config/herdr/config.toml`
by `install-wsl.sh`. It sets:

- `ctrl+a` prefix with `hjkl` pane navigation — matches `.tmux.conf`'s prefix
  so muscle memory transfers between the two.
- `onboarding = false` — skip the first-run wizard.
- `gruvbox` theme, `auto_switch = false`.

Herdr's copy-mode internal keys (`v`/space to select, `y`/Enter to copy,
`q`/Esc to cancel) aren't user-configurable.

## Launching herdr

- Inside any WSL shell: `herdr`.
- From WezTerm on the host: **`Ctrl+Shift+H`** opens a new WezTerm window that
  spawns `herdr` directly in the `WSL:Ubuntu` domain (see
  `files/.config/wezterm/wezterm.lua`). `Ctrl+B q` detaches; running `herdr`
  again reattaches.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `herdr: command not found` after install | Restart the WSL shell (`exec zsh`) so a PATH change from the installer takes effect, or check where `https://herdr.dev/install.sh` placed the binary. |
| `Ctrl+Shift+H` does nothing | Confirm WezTerm picked up the new keybind — reload config (`Ctrl+Shift+R` or restart WezTerm) after editing `wezterm.lua`. |
| Window opens but hangs before herdr starts | herdr must be the directly-spawned program, not wrapped in a shell (`zsh -c "herdr"` hangs — see the comment in `wezterm.lua`). |
| Want the old always-attach-tmux behavior back | `export AUTO_ATTACH_TMUX=1` in your `files/zshrc.local`. |
