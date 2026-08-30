#!/bin/bash
# Stop hook: (a) mark tmux window as done, (b) notify if this turn took
# longer than THRESHOLD seconds. Reads turn-start timestamp written by
# turn-start.sh.
#
# Windows/WSL port: upstream uses macOS `osascript` for the toast; this
# repo uses `notify-windows` (installed by setup/install-wsl.sh), a shim
# that bridges to a Windows balloon notification via PowerShell. See
# files/claude-hooks/README-esque notes and docs/HERDR.md.

STATE_DIR="${HOME}/.claude/state"
START_FILE="$STATE_DIR/turn-start.epoch"
THRESHOLD_SECONDS="${CLAUDE_NOTIFY_THRESHOLD_SECONDS:-10}"

# Always mark the window as done, regardless of duration.
"$HOME/.claude/hooks/tmux-mark.sh" done 2>/dev/null || true

# --- duration-gated notification -------------------------------------------

[ -f "$START_FILE" ] || exit 0

start_epoch=$(cat "$START_FILE" 2>/dev/null)
now_epoch=$(date +%s)

case "$start_epoch" in
  ''|*[!0-9]*) exit 0 ;;
esac

elapsed=$(( now_epoch - start_epoch ))
rm -f "$START_FILE"

[ "$elapsed" -ge "$THRESHOLD_SECONDS" ] || exit 0

notify-windows "Claude Code done" "Turn took ${elapsed}s" 2>/dev/null || true
