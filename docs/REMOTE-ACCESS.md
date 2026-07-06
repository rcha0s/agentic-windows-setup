# Remote access — reach your WSL tmux from anywhere

The payoff of the tmux-centric design is that your work lives in a persistent
session you can detach from and re-attach to later — including from another
device. On macOS that's just `ssh`/`mosh` + `tmux attach`. On **Windows + WSL2**
there's one extra hop, because your tmux session runs *inside WSL*, which has its
own NAT'd network and no SSH server of its own.

The Windows-native path (the one this repo wires up):

```
your laptop ──Tailscale──▶ Windows host ──OpenSSH──▶ cmd runs `wsl` ──▶ zsh login ──▶ tmux main
```

- **Tailscale** gives the host a stable private address reachable from your other
  devices, without exposing anything to the public internet.
- The **Windows OpenSSH server** is the entry point on the host.
- `ssh -t <host> wsl` makes the SSH session launch WSL, whose login shell
  auto-attaches tmux `main` (via `~/.zshrc.local`).

---

## 1. Install + enable (on the host, once)

Tailscale is installed by the DSC. The SSH server is **opt-in** — enable it from
an **elevated** PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -RemoteAccess
```

That installs the `OpenSSH.Server` capability, sets the `sshd` service to
Automatic + running, and adds the inbound firewall rule for TCP 22. (Re-running
is idempotent.)

## 2. Bring up Tailscale

```powershell
tailscale up
```

Log in through the browser prompt. Then note this machine's address:

```powershell
tailscale ip -4          # e.g. 100.x.y.z
tailscale status         # shows the MagicDNS name too
```

Install Tailscale on the device you'll connect *from* and log into the same
tailnet. With MagicDNS on, you can use the hostname instead of the IP.

## 3. Set up key authentication (recommended)

Password auth over SSH is brittle and less safe. Add your client's public key to
the host. **Windows OpenSSH has a gotcha:** for accounts in the Administrators
group, keys go in a single shared file, *not* the per-user `authorized_keys`.

- **Admin user** (most personal setups): append your public key to
  `C:\ProgramData\ssh\administrators_authorized_keys`, then fix its ACLs:
  ```powershell
  $f = "$env:ProgramData\ssh\administrators_authorized_keys"
  # paste your id_ed25519.pub as one line into $f, then:
  icacls $f /inheritance:r /grant "Administrators:F" /grant "SYSTEM:F"
  ```
- **Standard (non-admin) user:** append it to `%USERPROFILE%\.ssh\authorized_keys`.

Restart the service after changes: `Restart-Service sshd`.

Optional hardening — in `C:\ProgramData\ssh\sshd_config`, set
`PasswordAuthentication no` once keys work, then `Restart-Service sshd`.

## 4. Connect and land in tmux

From your remote device:

```bash
ssh -t <user>@<tailscale-host> wsl
```

- `-t` forces a PTY (tmux needs one).
- `wsl` starts your default distro's login shell → zsh → auto-attaches tmux
  `main`. You're now in the exact session you left, layout restored by
  tmux-continuum.

To target a specific distro or start in `$HOME`:

```bash
ssh -t <user>@<tailscale-host> "wsl -d Ubuntu ~"
```

Detach as usual with `C-a d`; the session keeps running on the host for next time.

---

## Security notes

- Keep SSH reachable **only over Tailscale** — do **not** port-forward TCP 22 on
  your home router. Tailscale traffic reaches the host's `sshd` without any
  public exposure.
- Prefer key auth; disable password auth once keys work.
- To scope the listener to the Tailscale interface only, you can restrict the
  `OpenSSH-Server-In-TCP` firewall rule or set `ListenAddress` to the Tailscale
  IP in `sshd_config` (advanced; the Tailscale ACLs already gate who can reach it).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `ssh: connect ... Connection refused` | `sshd` not running: `Get-Service sshd`; `Start-Service sshd`. Confirm you ran `bootstrap.ps1 -RemoteAccess` (elevated). |
| Connects but drops you in `cmd`, not WSL | You omitted the command — use `ssh -t <host> wsl` (not a bare `ssh <host>`). |
| `wsl` : command not found over SSH | The SSH session's PATH lacks `System32`; use the full path: `ssh -t <host> C:\Windows\System32\wsl.exe`. |
| Key auth ignored, still asks for password | Admin user: key must be in `administrators_authorized_keys` with locked-down ACLs (see step 3), not `~/.ssh/authorized_keys`. |
| Reachable on LAN but not remotely | Both devices must be `tailscale up` on the same tailnet; check `tailscale status`. |
| mosh instead of SSH? | Not wired up here — mosh needs UDP forwarding into WSL and is finicky through WSL2 NAT. SSH over Tailscale is the supported path. |
