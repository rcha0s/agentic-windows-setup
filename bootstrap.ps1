#Requires -Version 5.1
<#
.SYNOPSIS
  Windows host entry point for the agentic-windows-setup — the parallel to
  setup/mac.sh on macOS.

.DESCRIPTION
  Provisions the thin Windows *host* layer and hands off to the WSL2 Ubuntu
  *workspace* layer, mirroring the two-layer model of the upstream mac setup:

    Host layer  (this script + dsc/configuration.dsc.yaml):
      - Enable WSL2 Windows features (idempotent; reboot-aware)
      - Register the Ubuntu distro (wsl --install -d Ubuntu)
      - winget configure: WezTerm, Git, browser, komorebi/whkd
      - Install the Hack Nerd Font (not in the winget catalog)
      - Copy host-side dotfiles (WezTerm, PowerShell profile, komorebi)

    Workspace layer (setup/install-wsl.sh  or  setup/wsl.sh, run inside WSL):
      - the full CLI toolbelt, nvm+Node, dotfiles, and the agentic stack

  Every host step is idempotent: re-running makes no changes on an already
  provisioned machine.

.PARAMETER DryRun
  Print planned actions without changing anything. Parallels DRY_RUN=1.

.PARAMETER SkipHost
  Skip the Windows host provisioning (features, winget, fonts, dotfiles).

.PARAMETER SkipWsl
  Skip registering the Ubuntu distro and running the in-WSL installer.

.PARAMETER SkipAgentic
  Passed through to the in-WSL installer to skip the agentic stack.

.PARAMETER Nix
  Use the declarative Nix path (setup/wsl.sh) inside WSL instead of the quick
  apt/nvm path (setup/install-wsl.sh).

.PARAMETER RemoteAccess
  Enable the Windows OpenSSH server so you can reach this box remotely (over
  Tailscale) with `ssh -t <host> wsl` and land in your tmux session. Off by
  default because it opens an inbound SSH listener. See docs/REMOTE-ACCESS.md.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -DryRun
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -RemoteAccess
#>
[CmdletBinding()]
param(
  [switch]$DryRun,
  [switch]$SkipHost,
  [switch]$SkipWsl,
  [switch]$SkipAgentic,
  [switch]$Nix,
  [switch]$RemoteAccess
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- Named constants --------------------------------------------------------
$RepoRoot          = $PSScriptRoot
$DistroName        = 'Ubuntu'
$WslDefaultVersion = 2
$DscRelativePath   = 'dsc/configuration.dsc.yaml'
$NerdFontName      = 'Hack'
$NerdFontUrl       = 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Hack.zip'
$WslFeatures       = @(
  'Microsoft-Windows-Subsystem-Linux',
  'VirtualMachinePlatform'
)
$QuickInstaller    = 'setup/install-wsl.sh'
$NixInstaller      = 'setup/wsl.sh'
# Per-user font dir (NOT C:\Windows\Fonts, which needs admin). Windows 10 1809+
# recognizes fonts installed here + registered under HKCU.
$UserFontsDir      = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
$UserFontsRegKey   = 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
$UserProfile       = $env:USERPROFILE

$script:RebootRequired = $false

# --- Logging + dry-run wrapper ---------------------------------------------
function Write-Log  { param([string]$Msg) Write-Host "[bootstrap] $Msg" -ForegroundColor Cyan }
function Write-Warn { param([string]$Msg) Write-Warning "[bootstrap] $Msg" }

function Invoke-Step {
  param([string]$Describe, [scriptblock]$Action)
  if ($DryRun) { Write-Host "  would run: $Describe" -ForegroundColor DarkGray; return }
  Write-Log $Describe
  & $Action
}

# --- Preflight --------------------------------------------------------------
function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($id)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# --- WSL features (idempotent, reboot-aware) --------------------------------
function Enable-WslFeatures {
  foreach ($feature in $WslFeatures) {
    try {
      $state = (Get-WindowsOptionalFeature -Online -FeatureName $feature).State
    } catch {
      Write-Warn "could not query feature $feature ($($_.Exception.Message)); skipping"
      continue
    }
    if ($state -eq 'Enabled') { Write-Log "  feature already enabled: $feature"; continue }

    if ($DryRun) { Write-Host "  would enable feature: $feature" -ForegroundColor DarkGray; continue }
    Write-Log "  enabling feature: $feature"
    try {
      $result = Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart
      if ($result.RestartNeeded) { $script:RebootRequired = $true }
    } catch {
      throw "Failed to enable $feature. Run this script from an elevated (Administrator) PowerShell. Underlying error: $($_.Exception.Message)"
    }
  }
}

# --- Distro registration ----------------------------------------------------
function Test-DistroInstalled {
  try {
    # wsl -l -q emits UTF-16; strip embedded NULs AND a possible leading BOM
    # (U+FEFF, which \s does not match), then compare trimmed lines exactly.
    $raw = ((& wsl.exe -l -q) -join "`n") -replace "`0", '' -replace [char]0xFEFF, ''
    $names = $raw -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    return $names -contains $DistroName
  } catch { return $false }
}

function Wait-DistroReady {
  # A freshly registered distro may still be finishing first-run user setup;
  # `wsl -d <distro> -- true` succeeds only once it's actually usable.
  $maxAttempts = 10
  for ($i = 1; $i -le $maxAttempts; $i++) {
    try {
      & wsl.exe -d $DistroName -- true 2>$null
      if ($LASTEXITCODE -eq 0) { return $true }
    } catch { }
    Write-Log "  waiting for $DistroName first-run to finish ($i/$maxAttempts)"
    Start-Sleep -Seconds 3
  }
  return $false
}

function Install-Distro {
  if (Test-DistroInstalled) { Write-Log "  distro already registered: $DistroName"; return }
  Invoke-Step "wsl --set-default-version $WslDefaultVersion" {
    & wsl.exe --set-default-version $WslDefaultVersion | Out-Null
  }
  Invoke-Step "wsl --install -d $DistroName" {
    & wsl.exe --install -d $DistroName
    if ($LASTEXITCODE -ne 0) {
      throw "wsl --install -d $DistroName exited with code $LASTEXITCODE"
    }
  }
}

# --- Host apps via winget DSC ----------------------------------------------
function Invoke-HostDsc {
  $dscPath = Join-Path $RepoRoot $DscRelativePath
  if (-not (Test-Path $dscPath)) { throw "DSC file not found: $dscPath" }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Warn 'winget not found on PATH; install App Installer from the Microsoft Store, then re-run. Skipping host apps.'
    return
  }
  Invoke-Step "winget configure -f $DscRelativePath" {
    & winget configure -f $dscPath --accept-configuration-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) { Write-Warn "winget configure exited with code $LASTEXITCODE (some resources may be unsatisfied)" }
  }
}

# --- Hack Nerd Font (not in winget) ----------------------------------------
function Install-NerdFont {
  # Per-user install: copy TTFs into %LOCALAPPDATA%\Microsoft\Windows\Fonts and
  # register them under HKCU so no elevation is needed (the CSIDL_FONTS /
  # Shell.Application 0x14 path is C:\Windows\Fonts and requires admin).
  $probe = Join-Path $UserFontsDir 'HackNerdFont-Regular.ttf'
  if (Test-Path $probe) { Write-Log "  Nerd Font already installed: $NerdFontName"; return }
  if ($DryRun) { Write-Host "  would install $NerdFontName Nerd Font (per-user) from $NerdFontUrl" -ForegroundColor DarkGray; return }

  $tmpZip = Join-Path $env:TEMP "$NerdFontName-nerd.zip"
  $tmpDir = Join-Path $env:TEMP "$NerdFontName-nerd"
  try {
    Write-Log "  downloading $NerdFontName Nerd Font"
    Invoke-WebRequest -Uri $NerdFontUrl -OutFile $tmpZip -UseBasicParsing
    if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
    Expand-Archive -Path $tmpZip -DestinationPath $tmpDir -Force
    if (-not (Test-Path $UserFontsDir)) { New-Item -ItemType Directory -Path $UserFontsDir -Force | Out-Null }
    if (-not (Test-Path $UserFontsRegKey)) { New-Item -Path $UserFontsRegKey -Force | Out-Null }
    foreach ($ttf in Get-ChildItem -Path $tmpDir -Filter '*.ttf' -Recurse) {
      $dest = Join-Path $UserFontsDir $ttf.Name
      Copy-Item -Path $ttf.FullName -Destination $dest -Force
      New-ItemProperty -Path $UserFontsRegKey -Name "$($ttf.BaseName) (TrueType)" `
        -Value $dest -PropertyType String -Force | Out-Null
    }
    Write-Log "  installed $NerdFontName Nerd Font (per-user)"
  } catch {
    Write-Warn "Nerd Font install failed ($($_.Exception.Message)); install $NerdFontName manually from nerdfonts.com"
  } finally {
    Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
    Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
  }
}

# --- Execution policy (so the installed PS profile can load) ----------------
function Set-ProfileExecutionPolicy {
  # bootstrap installs a CurrentUser PowerShell profile. On a machine whose
  # policy is Restricted/Undefined/AllSigned, that profile fails to load on
  # every shell launch (and this very script can only run via -ExecutionPolicy
  # Bypass). Raise the CurrentUser policy to RemoteSigned — enough to load local
  # scripts, still blocks unsigned *downloaded* ones — without touching the
  # machine-wide policy (which would need admin).
  $permissive = @('RemoteSigned', 'Unrestricted', 'Bypass')
  try { $current = [string](Get-ExecutionPolicy -Scope CurrentUser) } catch { $current = 'Undefined' }
  if ($permissive -contains $current) {
    Write-Log "  execution policy already permits local scripts (CurrentUser=$current)"
    return
  }
  if ($DryRun) {
    Write-Host "  would set CurrentUser execution policy to RemoteSigned (currently $current)" -ForegroundColor DarkGray
    return
  }
  Write-Log "  setting CurrentUser execution policy to RemoteSigned (was $current)"
  try {
    Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
  } catch {
    Write-Warn "could not set execution policy ($($_.Exception.Message)); run manually: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned"
  }
}

# --- OpenSSH server (remote entry point into WSL/tmux) ----------------------
function Enable-OpenSshServer {
  # Opt-in (-RemoteAccess). Installs + starts the Windows OpenSSH server so you
  # can reach this box over Tailscale with `ssh -t <host> wsl` and land straight
  # in your tmux session. Needs elevation (host layer already runs elevated).
  # Idempotent + dry-run aware. See docs/REMOTE-ACCESS.md.
  $capability = 'OpenSSH.Server~~~~0.0.1.0'
  try {
    $state = (Get-WindowsCapability -Online -Name $capability -ErrorAction Stop).State
  } catch {
    Write-Warn "could not query OpenSSH.Server ($($_.Exception.Message)); run bootstrap elevated. Skipping remote access."
    return
  }
  if ($DryRun) {
    if ($state -ne 'Installed') { Write-Host "  would install OpenSSH.Server capability" -ForegroundColor DarkGray }
    Write-Host "  would set sshd to Automatic + running and ensure its firewall rule" -ForegroundColor DarkGray
    return
  }
  if ($state -ne 'Installed') {
    Write-Log "  installing OpenSSH.Server capability"
    try { Add-WindowsCapability -Online -Name $capability | Out-Null }
    catch { Write-Warn "OpenSSH.Server install failed ($($_.Exception.Message)); skipping remote access"; return }
  } else {
    Write-Log "  OpenSSH.Server already installed"
  }
  try {
    Set-Service -Name sshd -StartupType Automatic
    if ((Get-Service sshd -ErrorAction Stop).Status -ne 'Running') { Start-Service sshd }
    Write-Log "  sshd service: Automatic + running"
  } catch {
    Write-Warn "could not configure sshd service ($($_.Exception.Message)); start it manually: Start-Service sshd"
  }
  try {
    if (-not (Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue)) {
      New-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -DisplayName 'OpenSSH Server (sshd)' `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 | Out-Null
      Write-Log "  added firewall rule for sshd (TCP 22)"
    }
  } catch {
    Write-Warn "could not verify sshd firewall rule ($($_.Exception.Message))"
  }
  Write-Log "  remote access ready - finish setup in docs/REMOTE-ACCESS.md (tailscale up + ssh key)"
}

# --- Host-side dotfiles ------------------------------------------------------
function Copy-HostDotfiles {
  $map = @(
    @{ Src = 'files/.config/wezterm/wezterm.lua'; Dst = Join-Path $UserProfile '.config/wezterm/wezterm.lua' },
    @{ Src = 'files/powershell/profile.ps1';      Dst = $PROFILE.CurrentUserAllHosts },
    @{ Src = 'komorebi/komorebi.json';            Dst = Join-Path $UserProfile 'komorebi.json' },
    @{ Src = 'komorebi/whkdrc';                   Dst = Join-Path $UserProfile '.config/whkdrc' },
    # .wslconfig enables mirrored networking, required for the CDP browser bridge
    # (docs/CDP-BROWSER.md). Never clobber an existing one — the user may have
    # their own WSL2 tuning; installing it needs a `wsl --shutdown` to take effect.
    @{ Src = 'files/wslconfig'; Dst = Join-Path $UserProfile '.wslconfig'; SkipIfExists = $true }
  )
  foreach ($item in $map) {
    $src = Join-Path $RepoRoot $item.Src
    if (-not (Test-Path $src)) { Write-Warn "  source missing, skipping: $($item.Src)"; continue }
    if ($item.SkipIfExists -and (Test-Path $item.Dst)) {
      Write-Log "  exists, not overwriting: $($item.Dst) (ensure it has networkingMode=mirrored)"
      continue
    }
    $dstDir = Split-Path -Parent $item.Dst
    Invoke-Step "copy $($item.Src) -> $($item.Dst)" {
      if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
      Copy-Item -Path $src -Destination $item.Dst -Force
    }
  }
}

# --- Hand off to the in-WSL installer ---------------------------------------
function Invoke-WslInstaller {
  $installer = if ($Nix) { $NixInstaller } else { $QuickInstaller }
  if ($DryRun) {
    Write-Host "  would run: wsl -d $DistroName -- bash <repo>/$installer (DRY_RUN, SKIP_AGENTIC passed through)" -ForegroundColor DarkGray
    return
  }
  # wsl.exe strips backslashes from arguments, which mangles a Windows path
  # before wslpath sees it. Hand wslpath a forward-slash path (it accepts
  # either); fall back to a direct /mnt/<drive> mapping if that still fails.
  $repoFwd = $RepoRoot -replace '\\', '/'
  try {
    $wslRepo = ((& wsl.exe -d $DistroName wslpath -a "$repoFwd") -replace "`0", '').Trim()
  } catch { $wslRepo = '' }
  if (-not $wslRepo -or $wslRepo -notmatch '^/') {
    if ($RepoRoot -match '^([A-Za-z]):[\\/](.*)$') {
      $wslRepo = "/mnt/$($Matches[1].ToLower())/" + ($Matches[2] -replace '\\', '/')
    } else {
      Write-Warn "could not translate repo path into WSL; run manually: wsl -d $DistroName -- bash <repo>/$installer"
      return
    }
  }
  $dry  = if ($DryRun)      { '1' } else { '0' }
  $skip = if ($SkipAgentic) { '1' } else { '0' }
  $cmd  = "DRY_RUN=$dry SKIP_AGENTIC=$skip bash '$wslRepo/$installer'"
  Invoke-Step "wsl -d $DistroName -- $cmd" {
    & wsl.exe -d $DistroName -- bash -lc $cmd
    if ($LASTEXITCODE -ne 0) { Write-Warn "in-WSL installer exited with code $LASTEXITCODE" }
  }
}

# --- Orchestration ----------------------------------------------------------
Write-Log "agentic-windows-setup bootstrap (repo: $RepoRoot)"
if ($DryRun) { Write-Log 'DRY RUN - no changes will be made.' }

if (-not (Test-Admin) -and -not $SkipHost -and -not $DryRun) {
  Write-Warn 'Not running as Administrator. Enabling WSL features and registering the distro need elevation.'
  Write-Warn 'Re-run from an elevated PowerShell:  Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","`"$($MyInvocation.MyCommand.Path)`""'
}

if (-not $SkipHost) {
  Write-Log '=== Host layer ==='
  Enable-WslFeatures
  if ($script:RebootRequired) {
    Write-Warn 'A reboot is required to finish enabling WSL features.'
    Write-Warn 'Reboot Windows, then re-run:  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1'
    exit 0
  }
  Invoke-HostDsc
  Install-NerdFont
  Set-ProfileExecutionPolicy
  Copy-HostDotfiles
  if ($RemoteAccess) {
    Write-Log 'Enabling remote access (OpenSSH server)'
    Enable-OpenSshServer
  } else {
    Write-Log 'Remote access not enabled (pass -RemoteAccess to turn on the SSH entry point).'
  }
} else {
  Write-Log 'Skipping host layer (-SkipHost).'
}

if (-not $SkipWsl) {
  Write-Log '=== Workspace layer (WSL) ==='
  Install-Distro
  if ($script:RebootRequired) {
    Write-Warn 'Distro registration needs a reboot. Reboot, then re-run:  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1'
    exit 0
  }
  if (-not $DryRun -and -not (Wait-DistroReady)) {
    Write-Warn "$DistroName is registered but not responding yet (first-run user setup may still be pending)."
    Write-Warn "Open WezTerm (or run 'wsl -d $DistroName') once to create your Linux user, then re-run:  powershell -NoProfile -ExecutionPolicy Bypass -File bootstrap.ps1 -SkipHost"
    exit 0
  }
  Invoke-WslInstaller
} else {
  Write-Log 'Skipping WSL layer (-SkipWsl).'
}

Write-Log 'bootstrap complete.'
Write-Log 'Next steps:'
Write-Log '  1. Open WezTerm - it drops straight into WSL Ubuntu + tmux `main`.'
Write-Log '  2. In tmux, press C-a + I once to install the tmux plugins.'
Write-Log '  3. Inside WSL: gh auth login   (needed by gh-axi / no-mistakes / firstmate).'
Write-Log '  4. For the CDP browser bridge, see docs/CDP-BROWSER.md.'
