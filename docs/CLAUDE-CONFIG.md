# claude-config — the personal doctrine layer

[`rcha0s/claude-config`](https://github.com/rcha0s/claude-config) is a private
companion repo (same GitHub user as this project) holding the *personal*
Claude Code configuration layer: `AGENTS.md`/`OPINIONS.md` doctrine, and two
skill sets (`skills/core/*` — the skills the `files/claude-hooks/` scripts
depend on — and `skills/vendor/mattpocock/*`, 12 MIT-licensed skills vendored
from Matt Pocock). It's the doctrine-layer counterpart to this repo, which
only ships generic, no-personal-data tooling.

`setup/claude-config.sh` (run automatically at the end of
`setup/install-wsl.sh`, or standalone) installs it — but **only the doctrine
and skills**, never the parts of claude-config's own `install.sh` that seed
employer-specific placeholders.

## What gets installed automatically

- `~/.claude/AGENTS.md`, `~/.claude/OPINIONS.md` — symlinked from the clone.
- `~/.claude/CLAUDE.md` — symlinked to `AGENTS.md` (only if it doesn't
  already exist).
- `~/.claude/skills/{auto-permissions-from-plan,auto-permissions-from-prompt,
  writing-style,no-mistakes,update-memory-bank}` — symlinked from
  `skills/core/*`. These are what make the matching `files/claude-hooks/*.sh`
  scripts in *this* repo actually do something — without them, those hooks
  just nudge Claude to invoke a skill that isn't there.
- `~/.claude/skills/matt-*` — the 12 vendored Matt Pocock skills.

The clone lives at `~/github/claude-config` inside WSL. Since it's a private
repo, this requires `gh auth login` first (the same login `gh-axi` /
`no-mistakes` / `firstmate` need) — the script skips non-fatally if `gh`
isn't authenticated or you don't have access.

## What's deliberately NOT installed automatically

`claude-config`'s own `install.sh` also seeds `~/.claude/settings.json` (if
absent) and `~/.claude/mcp-configs/mcp-servers.json` (if absent) from
templates — both carry **employer-specific placeholders**: AWS profile/
region/account ID, Bedrock inference-profile IDs, and a Sourcegraph token
pointer. `setup/claude-config.sh` never runs that part. Nothing in this
repo's automated path touches `settings.json` or `mcp-servers.json`.

## If you ever want those too

The clone is already at `~/github/claude-config` after the first run. Layer
them in by hand, on your own terms:

```bash
cd ~/github/claude-config
cat settings.json.template   # review it, fill in your own values
cp settings.json.template ~/.claude/settings.json   # only if ~/.claude/settings.json doesn't already exist
cp mcp-servers.json.template ~/.claude/mcp-configs/mcp-servers.json
```

Or just run claude-config's own `install.sh`, which does the same
doctrine+skills symlinking `setup/claude-config.sh` does (idempotent, so
re-running it is safe) plus this settings/mcp seeding step.

## Using a different companion repo

`setup/claude-config.sh` reads `CLAUDE_CONFIG_REPO` (default
`rcha0s/claude-config`). If you fork this project, point it at your own:

```bash
CLAUDE_CONFIG_REPO="<you>/claude-config" bash setup/claude-config.sh
```

Skip the step entirely with `SKIP_CLAUDE_CONFIG=1 bash setup/install-wsl.sh`.
