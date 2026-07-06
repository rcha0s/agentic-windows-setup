# Voice dictation — the OpenSuperWhisper replacement

[OpenSuperWhisper](https://github.com/Starmel/OpenSuperWhisper) is **macOS-only**,
so it has no direct port here. The Windows equivalent is a native app that runs a
**local Whisper model fully offline**, listens for a **global hotkey**, and types
the transcription **at your cursor in any window** — including WezTerm, so it
flows straight into your WSL/tmux shell like any other keyboard input.

None of these are in the winget catalog yet, so they install from their GitHub
releases rather than the DSC.

## Recommended: OpenWhispr

Closest match to OpenSuperWhisper — a cross-platform native app, fully-offline
local transcription (OpenAI Whisper **or** NVIDIA Parakeet), global hotkey →
speak → text at cursor, privacy-first (audio never leaves the device).

- Repo: <https://github.com/OpenWhispr/openwhispr>
- Docs / quickstart: <https://docs.openwhispr.com/>

**Install (Windows):**
1. Download the latest Windows `.exe` from the
   [releases page](https://github.com/OpenWhispr/openwhispr/releases) and run it.
2. On first launch, grant **microphone** permission.
3. Pick a **local model** (Whisper `base`/`small` is a good speed/accuracy start;
   Parakeet is faster on NVIDIA GPUs) and let it download once.
4. Set your **global hotkey** (push-to-talk or toggle).
5. Focus any window (e.g. WezTerm), hold the hotkey, speak — the text is typed at
   the cursor.

> GPU note: local Whisper is much faster with an NVIDIA GPU + CUDA. On CPU, prefer
> a smaller model (`base`/`tiny`) to keep latency usable.

## Lightweight alternative: GigaWhisper

Tiny Tauri/Rust app — minimal RAM, fast startup, small installer. Hold a
customizable shortcut to dictate, release to stop. Fully local.

- Site: <https://gigawhisper.com/en>

## Hackable alternative: WhisperWriter

Python app using `faster-whisper` locally; background listener on a hotkey
(default `Ctrl+Shift+Space`). The `TomFrankly` fork adds LLM-cleanup hotkeys.
More setup (Python env) but very customizable.

- Original: <https://github.com/savbell/whisper-writer>
- Windows-focused fork: <https://github.com/TomFrankly/whisper-writer>

## Why not automated in `bootstrap.ps1`?

These are GUI apps that need interactive first-run setup anyway — microphone
permission, model download, and hotkey choice — none of which scripts cleanly or
idempotently, and none are in winget. A one-time manual install from the release
page is more reliable than a fragile silent-install. If any of them lands in
winget later, it can move into `dsc/configuration.dsc.yaml` like the other host
apps.
