# CDP browser bridge (WSL → host)

`chrome-devtools-axi` (a Kun Chen agentic CLI, also exposed as a Claude Code skill)
runs **inside WSL2 Ubuntu**, but browser automation needs a **real, GUI browser**.
WSL2 has no GUI browser of its own, so the tool must drive a browser running on the
**Windows host** and talk to it over the **Chrome DevTools Protocol (CDP)**.

This doc explains how to wire the two sides together. For the WSL side of the setup
(distro, `.wslconfig`, shell), see [`docs/PRIMER-WSL.md`](./PRIMER-WSL.md) — this doc
only covers the CDP bridge and does not repeat WSL basics.

---

## 1. The problem

`chrome-devtools-axi` speaks CDP to a browser at `localhost:9222`. It expects that
address from **inside WSL**. So WSL's `localhost:9222` has to reach the browser's
debugging port on the **Windows host**. There are two networking options.

### Mirrored networking (recommended)

On current Windows 11 + WSL2, mirrored networking makes WSL share the host's network
namespace, so `localhost` is the same on both sides. Create or edit
`C:\Users\<you>\.wslconfig`:

```ini
[wsl2]
networkingMode=mirrored

# See the note below — without this, the VM (and every WezTerm window) dies on idle.
vmIdleTimeout=-1
```

Then apply it from PowerShell:

```powershell
wsl --shutdown
```

After WSL restarts, **WSL `localhost:9222` == host `localhost:9222`** with no extra
firewall rules and no address juggling. This is the mode assumed by the rest of this
doc. (See `docs/PRIMER-WSL.md` for the broader `.wslconfig` context.)

> **Why `vmIdleTimeout=-1`?** WSL2's default idle timeout shuts the VM down about a
> minute after the last activity. Since every WezTerm window runs inside this VM and
> the login shell does `exec tmux`, that shutdown kills `wsl.exe` and closes every
> open terminal at once — indistinguishable from WezTerm "crashing" after a few
> commands, except there's no crash dump or event-log entry because it's an *orderly*
> VM shutdown. `-1` disables idle shutdown. On a RAM-constrained machine, use a large
> finite value in milliseconds instead (e.g. `3600000` = 1 hour).

### NAT mode (fallback, older/default WSL2)

In the legacy NAT mode, WSL sits behind a virtual NAT and `localhost` does **not**
reach the host. Instead the host is reachable via the default gateway / nameserver IP.
Find it from inside WSL:

```bash
# Default gateway (the Windows host) — usually the address you want
ip route show default | awk '{print $3}'

# Older WSL images also publish the host as the nameserver
cat /etc/resolv.conf
```

You would then point the tool at `http://<that-ip>:9222` instead of `localhost`.
But NAT mode has two extra costs:

- The browser must be launched with `--remote-debugging-address=0.0.0.0` so it listens
  on all interfaces (by default CDP binds to loopback only, which NAT can't reach).
- A **Windows firewall** inbound rule must allow TCP 9222.

Opening CDP to `0.0.0.0` plus a firewall hole widens your exposure, which is exactly
why **mirrored mode is strongly preferred** — it keeps the port on loopback.

---

## 2. Launching the host browser with CDP enabled

Chrome is installed on the host by the winget DSC layer. Launch it **from Windows**
(PowerShell) with a **dedicated `user-data-dir`** so the debug session does not touch
your everyday browsing profile:

```powershell
& "C:\Program Files\Google\Chrome\Application\chrome.exe" `
  --remote-debugging-port=9222 `
  --user-data-dir="$env:USERPROFILE\.chrome-cdp"
```

Microsoft Edge ships with Windows and works identically — same flags, different exe:

```powershell
& "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe" `
  --remote-debugging-port=9222 `
  --user-data-dir="$env:USERPROFILE\.edge-cdp"
```

> **Security note.** An open CDP port lets **any local process** fully control that
> browser — read pages, cookies, and session tokens, and drive navigation. So:
> - Use a **throwaway** `user-data-dir` (e.g. `.chrome-cdp`), never your logged-in
>   profile.
> - Do **not** add `--remote-debugging-address=0.0.0.0` unless you truly need NAT mode.
> - **Close the browser when done** so the port stops listening.

---

## 3. Verifying the bridge from inside WSL

With the browser running on the host and mirrored networking on, check the bridge
**from inside WSL**:

```bash
curl http://localhost:9222/json/version
```

A **successful** response is JSON describing the browser and includes a
`webSocketDebuggerUrl` field:

```json
{
  "Browser": "Chrome/...",
  "Protocol-Version": "1.3",
  "webSocketDebuggerUrl": "ws://localhost:9222/devtools/browser/<id>"
}
```

If you get that, the bridge works — CDP clients in WSL can now attach.

A **`Connection refused`** (or a hang) means the networking or the launch is wrong.
Troubleshoot in this order:

- **Is the browser actually running with the flag?** Confirm the PowerShell launch
  is still open and used `--remote-debugging-port=9222`.
- **Is mirrored networking active?** Verify `.wslconfig` has
  `networkingMode=mirrored` and that you ran `wsl --shutdown` **after** editing it —
  the change only takes effect on the next WSL start.
- **Is something else on 9222?** Another CDP browser or process may already own the
  port. From PowerShell: `Get-NetTCPConnection -LocalPort 9222`. Pick a different
  port (and match it on both sides) or close the other process.
- **NAT mode only:** confirm `--remote-debugging-address=0.0.0.0`, the firewall rule,
  and that you are hitting the gateway IP rather than `localhost`.

---

## 4. Using it with chrome-devtools-axi

Once `curl` returns the version JSON, the transport is wired. But there's one more
step that's easy to miss: **by default `chrome-devtools-axi` *launches* its own
browser**, which cannot work inside headless WSL (there is no Linux GUI Chrome). You
must tell it to **attach to the host browser** instead, by pointing it at the CDP
endpoint:

```bash
export CHROME_DEVTOOLS_AXI_BROWSER_URL="http://localhost:9222"
```

With mirrored networking on (section 1), `localhost:9222` inside WSL is the host's
debug port, so the tool attaches to the running Chrome/Edge rather than trying to
spawn one. Put that `export` in your `~/.zshrc.local` so every WSL shell (and the
Claude Code skill) picks it up automatically — see
[`files/zshrc.local.example`](../files/zshrc.local.example) for the annotated entry.

> If the browser is **not** running, a tool with `BROWSER_URL` set will fail to
> connect (rather than launch one) — which is the correct behavior in WSL. Start the
> host browser (section 2 / `Start-CdpBrowser`) first.

After that, the contract is: **host browser up on 9222 + `BROWSER_URL` set → the tool
and its skill drive the host browser** (navigate, click, read the DOM, screenshot).
The command surface belongs to `chrome-devtools-axi`'s own docs — refer there for
what the tool and skill can actually do.

Other relevant env vars (from `chrome-devtools-axi --help`):

| Var | Purpose |
|---|---|
| `CHROME_DEVTOOLS_AXI_BROWSER_URL` | CDP endpoint to attach to, e.g. `http://localhost:9222` (**required in WSL**) |
| `CHROME_DEVTOOLS_AXI_AUTO_CONNECT` | `1` = attach to a running Chrome 144+ via `chrome://inspect` instead of launching |
| `CHROME_DEVTOOLS_AXI_PORT` | the tool's own bridge server port (default 9224 — *not* the browser's 9222) |
| `CHROME_DEVTOOLS_AXI_MCP_PATH` | absolute path to a local `chrome-devtools-mcp` to skip the ~30s `npx` cold-start |

---

## 5. A convenience launcher

Typing the full path and flags every time is tedious. Add a small function to your
**host** PowerShell profile (open it with `notepad $PROFILE`, create it if prompted):

```powershell
function Start-CdpBrowser {
    param(
        [int]$Port = 9222,
        [string]$ProfileDir = "$env:USERPROFILE\.chrome-cdp"
    )
    & "C:\Program Files\Google\Chrome\Application\chrome.exe" `
        --remote-debugging-port=$Port `
        --user-data-dir="$ProfileDir"
}
```

Reload the profile (`. $PROFILE`) or open a new terminal, then just run:

```powershell
Start-CdpBrowser
# or a different port:
Start-CdpBrowser -Port 9333
```

Swap the exe path for `msedge.exe` if you prefer the Edge variant.

---

## 6. Teardown / hygiene

- **Close the CDP browser** when you finish. The debugging port only listens while
  that browser window is open — close it and 9222 stops accepting connections.
- The throwaway profile is disposable. Delete it any time from PowerShell:

  ```powershell
  Remove-Item -Recurse -Force "$env:USERPROFILE\.chrome-cdp"
  ```

- Because the profile is dedicated and short-lived, there are no cookies or sessions
  worth protecting in it — that is the point. Recreate it fresh on the next launch.
