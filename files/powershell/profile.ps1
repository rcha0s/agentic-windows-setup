# profile.ps1 — OPTIONAL native-Windows PowerShell profile.
#
# The primary workspace is WSL2 Ubuntu (zsh + tmux + Starship). This profile is
# only for the occasional native-host PowerShell session — it mirrors a few of
# the zsh conveniences (Starship prompt, git aliases, a `cc` -> claude shim) so
# the host shell doesn't feel foreign.
#
# Installed to $PROFILE.CurrentUserAllHosts by bootstrap.ps1's Copy-HostDotfiles.
# Starship for Windows is NOT part of the DSC layer (the host prompt is
# optional). If you want it, install it on the host with:
#   winget install Starship.Starship

# --- Starship prompt --------------------------------------------------------
if (Get-Command starship -ErrorAction SilentlyContinue) {
  # Point Starship at the shared config so the host prompt matches WSL.
  $sharedToml = Join-Path $HOME '.config/starship.toml'
  if (Test-Path $sharedToml) { $env:STARSHIP_CONFIG = $sharedToml }
  Invoke-Expression (& starship init powershell)
}

# --- git aliases (parallel to the zsh shellAliases) -------------------------
function m      { git switch main @args }
function mst    { git switch master @args }
function pull   { git pull @args }
function push   { git push @args }
function pushf  { git push --force @args }
function add    { git add . @args }
function amend  { git commit --amend @args }

# --- agent workflow shortcut ------------------------------------------------
# From the host, `cc` opens Claude Code in the current directory. The full
# agentic stack (gnhf/treehouse/no-mistakes) lives inside WSL.
function cc { claude @args }

# --- quick jump into the WSL workspace --------------------------------------
function ws {
  # Drop into WSL Ubuntu at $HOME (which auto-attaches tmux `main`).
  wsl.exe -d Ubuntu --cd "~"
}
