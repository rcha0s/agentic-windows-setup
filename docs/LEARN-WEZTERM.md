# Learn WezTerm

WezTerm is your terminal emulator. In Kun's setup it's intentionally boring: **one frameless window, no tabs, no title bar, no status line**. All multiplexing (splits, sessions, windows) is done by tmux running *inside* WezTerm. Learn tmux, not WezTerm.

## Install

`bootstrap.ps1` installs WezTerm on the Windows host for you via winget DSC
(see `dsc/configuration.dsc.yaml`). To do it by hand:

```powershell
winget install --id wez.wezterm --source winget
```

Or download the installer directly from <https://wezterm.org/install/windows.html>.

WezTerm runs on the **Windows host**, not inside WSL — it is the GUI layer.
The workspace it opens into is WSL2 Ubuntu (`default_domain = "WSL:Ubuntu"`).

## Config location

`C:\Users\<you>\.config\wezterm\wezterm.lua`, copied from
`files/.config/wezterm/wezterm.lua` in this repo by `bootstrap.ps1`.

Unlike the WSL dotfiles (which are symlinks into the repo), this is a **copy** —
Windows only creates symlinks with Developer Mode or admin rights. After editing
the repo copy, re-run `bootstrap.ps1` or copy the file across manually. WezTerm
watches the file and reloads changes live.

## What our config sets

- **`window_decorations = "RESIZE"`**: no title bar, just a resize border
- **`enable_tab_bar = false`**: no tab bar
- **`default_domain = "WSL:Ubuntu"`**: every window opens straight into WSL
- **`win32_system_backdrop = "Acrylic"`** + 70% opacity: Windows 11 blur
- **`Ctrl+V` bound to paste**: WezTerm's Windows default is `Ctrl+Shift+V` only,
  and bare `Ctrl+V` sends `0x16` (readline quoted-insert) instead of pasting —
  which silently breaks pasting auth codes. `Ctrl+C` copies when text is
  selected and otherwise sends a real interrupt.
- Rose-pine-moon color scheme, Hack Nerd Font, 11pt

## Essential keybinds (all defaults)

| Action | Keybind |
|---|---|
| Copy | `Ctrl+C` (with a selection) or `Ctrl+Shift+C` |
| Paste | `Ctrl+V` or `Ctrl+Shift+V` |
| Open herdr in a new window | `Ctrl+Shift+H` |
| Increase font size | `Ctrl+Shift+=` |
| Decrease font size | `Ctrl+Shift+-` |
| Reset font size | `Ctrl+Shift+0` |
| Show launcher | `Ctrl+Shift+P` |
| Show debug overlay | `Ctrl+Shift+L` |
| Fullscreen | `Alt+Enter` |

`Ctrl+C` / `Ctrl+V` / `Ctrl+Shift+H` are added by this repo's config; the rest
are WezTerm's Windows defaults. Note `Ctrl+C` still sends an interrupt when
nothing is selected, so it does not shadow SIGINT. `Ctrl+Shift+H` spawns
`herdr` directly in the `WSL:Ubuntu` domain — see `docs/HERDR.md`.

That's all you need to know about WezTerm keybinds. Everything else lives in tmux.

## Debugging

- Renders weird / crashes: logs are in `C:\Users\<you>\.local\share\wezterm\`
  (`wezterm-gui.exe-log-*.txt`). Set `$env:WEZTERM_LOG="debug"` before launching
  for verbose output.
- Config error: `wezterm --config-file C:\Users\<you>\.config\wezterm\wezterm.lua show-keys`
  loads the config and prints any Lua error.
- Font missing: `winget install --id DEVCOM.HackNerdFont`, required for the icons
  in the tmux status line and Neovim UI. `bootstrap.ps1` installs it per-user.
- **Windows closes after a few commands**: that is not a WezTerm crash — it is
  the WSL2 VM idle-shutdown killing `wsl.exe`. See `vmIdleTimeout` in
  `files/wslconfig` and the note in `docs/CDP-BROWSER.md`.

## Learn more

- Official docs: <https://wezterm.org/> (short, well-organized)
- Config reference: <https://wezterm.org/config/files.html>
- Every option: <https://wezterm.org/config/lua/config/index.html>
- **[Josean Martinez: How I Use Wezterm & Zsh For An Amazing Terminal Setup On My Mac](https://www.youtube.com/watch?v=TTgQV21X0SQ)**: concrete config walkthrough
- See `docs/RESOURCES.md` for the full index

Kun's rationale for WezTerm-over-Alacritty/kitty: cross-platform, actively maintained, native Lua config, great macOS integration. He doesn't customize it much, tmux does the work.
