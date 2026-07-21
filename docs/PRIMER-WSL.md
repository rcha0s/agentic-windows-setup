# WSL2 primer

A concept primer for developers who are comfortable on Unix but new to the Windows
Subsystem for Linux. This repo (`agentic-windows-setup`) is the Windows parallel of a
macOS agentic-engineering setup. The Windows host runs only a thin layer — WezTerm,
fonts, Chrome, komorebi, Git. The real workspace (tmux + zsh + Neovim + Starship +
the CLI toolbelt + the agentic stack) lives inside **WSL2 Ubuntu**, because tmux has
no native Windows port. This document explains the WSL2 concepts you need to
understand that split.

---

## 1. What WSL2 is

WSL2 runs a **real Linux kernel** inside a lightweight, tightly-integrated Hyper-V
virtual machine. This is a fundamental change from **WSL1**, which was a translation
layer that mapped Linux syscalls onto the Windows kernel. WSL1 had no real kernel, so
anything that needed genuine Linux behavior — full syscall coverage, real block
devices, systemd — either misbehaved or was impossible.

WSL2 is required for this setup because we depend on:

- **systemd** — for user services and a faithful Linux session.
- **Real networking** — a proper network stack (and mirrored-mode networking, see §5).
- **tmux / session fidelity** — tmux, ptys, and job control behave exactly as they do
  on a Linux server, which is the whole point of moving the workspace into WSL.

Check your install from PowerShell:

```powershell
wsl --version    # kernel, WSLg, and WSL app versions
wsl --status      # default distro, default version, kernel version
```

If `wsl --version` errors, your WSL is too old (pre-store version). Run
`wsl --update` to pull the current kernel and app.

---

## 2. Distro lifecycle

Everything is driven from PowerShell on the Windows host.

```powershell
wsl --set-default-version 2      # make WSL2 the default for new distros
wsl --install -d Ubuntu          # download + register Ubuntu
wsl -l -v                        # list distros with their WSL version + state
wsl -d Ubuntu                    # open a shell in Ubuntu
wsl --shutdown                   # stop ALL distros + the WSL VM (fast restart)
```

On **first launch** Ubuntu prompts you to create a **UNIX username and password**.
This account is independent of your Windows login; the password is used for `sudo`
inside Linux. **This repo assumes the username `risawe`** — paths and the installer's
symlink targets are written against `/home/risawe`.

Destructive operation — warn:

```powershell
wsl --unregister Ubuntu          # DELETES the distro and its entire ext4 disk
```

`--unregister` wipes `/home`, installed packages, everything. There is no undo. Use it
only to start completely clean.

---

## 3. The filesystem boundary

There are two filesystems and it matters which one your files sit on.

- **Windows drives inside WSL** appear under `/mnt/`:
  `C:\Users\rohan` is `/mnt/c/Users/rohan`. This is a cross-OS bridge (9P protocol) and
  is **slow** for lots of small file operations.
- **The Linux home** `/home/<user>` lives on a **native ext4** virtual disk and is
  **fast**. This is where real work belongs.
- **Linux files from Windows** are reachable at `\\wsl$\Ubuntu\` (or `\\wsl.localhost\Ubuntu\`)
  in Explorer and Windows tools.

**Performance rule:** keep active project working trees in the **Linux home**
(`~/projects/...`), not under `/mnt/c`. Git status, `node_modules`, and build tools are
dramatically faster on ext4.

The exception is **this repo itself**. It lives on the Windows side at:

```
/mnt/c/Users/rohan/Desktop/agentic-windows-setup
```

The installer **symlinks its config files into `$HOME`**. Because these are dotfiles
(read occasionally, not hot build paths), the `/mnt/c` performance penalty is
negligible — and keeping the repo on the Windows side means you can edit it with
Windows tooling and it stays in one place for both the host and WSL layers.

---

## 4. systemd

Modern Ubuntu on WSL2 supports **systemd**, but you may need to enable it. Edit (with
`sudo`) the WSL config **inside** the distro at `/etc/wsl.conf`:

```ini
[boot]
systemd=true
```

Then restart WSL from PowerShell so the change takes effect:

```powershell
wsl --shutdown
```

systemd matters because it gives you real service management — `systemctl`,
user units (`systemctl --user`), socket activation, and correctly-ordered boot
services. Parts of the agentic stack and background daemons expect a systemd session
rather than the legacy WSL init.

---

## 5. Mirrored networking

This is the key feature for the **CDP browser bridge**. Create a file on the
**Windows side** (NOT inside WSL) at `C:\Users\<you>\.wslconfig`:

```ini
[wsl2]
networkingMode=mirrored

# Disable idle shutdown — otherwise the VM (and every WezTerm window running in it)
# dies about a minute after you stop typing. See docs/CDP-BROWSER.md for the full note.
vmIdleTimeout=-1
```

Then apply it:

```powershell
wsl --shutdown
```

In **mirrored** networking mode, `localhost` is **shared** between Windows and WSL.
A browser running on the Windows host and listening on `localhost:9222` (Chrome's
DevTools Protocol port) is reachable **from inside WSL at the same address** —
`localhost:9222` — with no port-forwarding, no `host.docker.internal`-style hostname,
and no digging the Windows IP out of `/etc/resolv.conf`. The default NAT mode does not
give you this, which is why mirrored mode is mandatory here.

For the full browser wiring (launching Chrome with the debug port, connecting the agent
over CDP), see **`docs/CDP-BROWSER.md`** — this primer intentionally does not duplicate it.

> Note: `.wslconfig` (VM-wide, Windows side) and `/etc/wsl.conf` (per-distro, Linux
> side) are two different files. Don't confuse them.

---

## 6. Clipboard

Neovim is configured with `clipboard=unnamedplus`, so yanks and deletes go to the
system clipboard. Bridging Linux's clipboard to the **Windows clipboard** is done by
**`win32yank.exe`**, which the installer places in `~/.local/bin`:

- `setup/install-wsl.sh` downloads `win32yank.exe` into `~/.local/bin`.
- The Nix path (`setup/wsl.sh`) provides it via the `win32yank` nixpkg instead.

Quick sanity check from inside WSL:

```bash
echo hi | win32yank.exe -i   # copy "hi" into the Windows clipboard
win32yank.exe -o             # paste it back — prints "hi"
```

If those round-trip correctly, Neovim yank/paste will sync with Windows apps.

---

## 7. Where WezTerm fits

WezTerm is a Windows-host application, but its config sets:

```lua
default_domain = 'WSL:Ubuntu'
```

So **every new WezTerm window opens directly into the Ubuntu login shell** rather than
a Windows shell. That login shell in turn **auto-attaches tmux `main`**. The practical
result: you open a terminal and you are already inside Linux, inside tmux, ready to
work. You **rarely type `wsl` directly** — the `wsl.exe` commands in this primer are for
lifecycle and troubleshooting, not daily use.

---

## 8. Common gotchas

- **Line endings.** Linux tooling expects **LF**. Keep `core.autocrlf` sane (this repo
  is LF-normalized) so files don't sprout `\r` and break shell scripts. Prefer editing
  repo files with an editor that respects the existing line endings.
- **`/mnt/c` permissions and case.** Files on `/mnt/c` show as mode **`0777`** and the
  underlying NTFS is case-**insensitive**. Don't rely on Unix permission bits or
  case-only filename differences for anything living under `/mnt/c`.
- **Changes need a restart.** Edits to `.wslconfig` (Windows side) or `/etc/wsl.conf`
  (Linux side) only take effect after **`wsl --shutdown`** and a fresh launch. If a
  config change "did nothing," you probably forgot this.
- **GUI apps and fonts are a host concern.** Terminal appearance, Nerd Font glyphs,
  window tiling (komorebi), and Chrome all live on the **Windows host** layer — they are
  provisioned by `bootstrap.ps1` / `dsc/configuration.dsc.yaml`, not by anything inside
  WSL. Don't try to fix a missing glyph from inside Ubuntu.

---

**In one sentence:** WSL2 gives you a real Linux VM with shared `localhost` (mirrored
networking) and a clipboard bridge, so the Windows host can stay thin while the entire
tmux/zsh/Neovim agentic workspace runs natively on ext4 in Ubuntu.
