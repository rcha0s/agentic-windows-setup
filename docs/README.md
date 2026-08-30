# Documentation

The project overview, architecture, and install instructions live in the
**[root README](../README.md)**. This folder holds the deep-dive docs.

| Doc | Covers |
|---|---|
| [HANDOFF.md](HANDOFF.md) | post-install checklist |
| [PRIMER-WSL.md](PRIMER-WSL.md) | WSL2 concepts, mirrored networking, the `/mnt/c` mount |
| [HERDR.md](HERDR.md) | herdr (suggested default multiplexer): WSL install, config, keybind, native-Windows beta caveats |
| [CLAUDE-CONFIG.md](CLAUDE-CONFIG.md) | the personal `claude-config` doctrine layer — what's wired in vs. explicitly excluded |
| [CDP-BROWSER.md](CDP-BROWSER.md) | `chrome-devtools-axi` ↔ host browser wiring over CDP |
| [REMOTE-ACCESS.md](REMOTE-ACCESS.md) | reach your tmux session from anywhere (Tailscale + OpenSSH → WSL) |
| [DICTATION.md](DICTATION.md) | local voice dictation (Whisper/Parakeet) |
| [PRIMER-TMUX.md](PRIMER-TMUX.md), [PRIMER-ZSH.md](PRIMER-ZSH.md), `LEARN-*.md` | ported primers from upstream |

> New here? Start with the [root README](../README.md), then work through
> [HANDOFF.md](HANDOFF.md) after your first `bootstrap.ps1` run.
