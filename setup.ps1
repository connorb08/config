# One-liner workstation bootstrap for Windows PowerShell. No manual git clone needed:
#
#   irm https://raw.githubusercontent.com/connorb08/config/main/setup.ps1 | iex
#
# Optional environment variables:
#   DOTFILES_DIR, DOTFILES_REPO, DOTFILES_BRANCH, SETUP_NON_INTERACTIVE,
#   SETUP_ONLY, SETUP_SKIP, SETUP_GOPASS_STORE, SETUP_GOPASS_MODE,
#   SETUP_DOTFILES_LIVE_REPO, SETUP_PROFILE
$ErrorActionPreference = "Stop"

$RepoSlug = "connorb08/config"
$DotfilesDir = if ($env:DOTFILES_DIR) { $env:DOTFILES_DIR } else { Join-Path $HOME ".dotfiles" }
$DotfilesRepo = if ($env:DOTFILES_REPO) { $env:DOTFILES_REPO } else { "https://github.com/$RepoSlug.git" }
$DotfilesBranch = if ($env:DOTFILES_BRANCH) { $env:DOTFILES_BRANCH } else { "main" }

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "setup: installing Git via winget..."
    winget install --id Git.Git -e --accept-package-agreements --accept-source-agreements
}

if (-not (Get-Command mise -ErrorAction SilentlyContinue)) {
    Write-Host "setup: installing mise via winget..."
    winget install --id jdx.mise -e --accept-package-agreements --accept-source-agreements
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
}

if (-not (Test-Path (Join-Path $DotfilesDir ".git"))) {
    Write-Host "setup: cloning $DotfilesRepo into $DotfilesDir..."
    try {
        git clone --branch $DotfilesBranch $DotfilesRepo $DotfilesDir
    } catch {
        git clone $DotfilesRepo $DotfilesDir
    }
} else {
    Write-Host "setup: reusing existing checkout at $DotfilesDir"
}

mise -C $DotfilesDir trust --all 2>$null
mise trust (Join-Path $HOME ".config\mise\config.local.toml") 2>$null

Write-Host "setup: ensuring nushell is installed..."
mise -C $DotfilesDir install nushell

$ArgsList = @("-C", $DotfilesDir, "run", "--skip-tools", "setup")
if ($env:SETUP_PROFILE) { $ArgsList += @("--profile", $env:SETUP_PROFILE) }
if ($env:SETUP_GOPASS_STORE) { $ArgsList += @("--gopass-store", $env:SETUP_GOPASS_STORE) }
if ($env:SETUP_GOPASS_MODE) { $ArgsList += @("--gopass-mode", $env:SETUP_GOPASS_MODE) }
if ($env:SETUP_DOTFILES_LIVE_REPO) { $ArgsList += @("--dotfiles-live-repo", $env:SETUP_DOTFILES_LIVE_REPO) }
if ($env:SETUP_ONLY) { $ArgsList += @("--only", $env:SETUP_ONLY) }
if ($env:SETUP_SKIP) { $ArgsList += @("--skip", $env:SETUP_SKIP) }
if ($env:SETUP_NON_INTERACTIVE -eq "1" -or [Console]::IsInputRedirected) {
    $ArgsList += @("--non-interactive", "--all")
}

Write-Host "setup: launching setup wizard..."
& mise @ArgsList
