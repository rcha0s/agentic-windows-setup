#!/bin/bash
# Notification hook: fires when Claude Code wants the human's input mid-run
# (e.g., a permission prompt, a tool needs confirmation, or an ambiguous
# decision). Mark the tmux window as "attention needed" so a glance at the
# status bar reveals which agent is waiting.
#
# Windows/WSL port: upstream uses macOS `osascript`; this repo uses
# `notify-windows` (installed by setup/install-wsl.sh) instead.

"$HOME/.claude/hooks/tmux-mark.sh" attention 2>/dev/null || true

# Also send an OS notification (regardless of duration — attention events
# are always worth surfacing).
notify-windows "Claude Code" "Claude needs input" 2>/dev/null || true
