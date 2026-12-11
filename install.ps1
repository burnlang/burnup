<#
.SYNOPSIS
Installs burnup, the Burn version manager, and with it the newest Burn and ash, on Windows.

.DESCRIPTION
    irm https://raw.githubusercontent.com/burnlang/burnup/master/install.ps1 | iex

With options:

    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/burnlang/burnup/master/install.ps1))) -Toolchain 26.1

Everything goes into %USERPROFILE%\.burn, and %USERPROFILE%\.burn\bin is added to your user PATH.
Afterwards, burnup manages everything: burnup help

.PARAMETER Prefix
Install into this folder instead of %USERPROFILE%\.burn (or $env:BURN_HOME).

.PARAMETER Toolchain
The Burn version to install first (default: the latest release with a Windows build).

.PARAMETER NoAsh
Do not install ash, the package manager.

.PARAMETER NoModifyPath
Do not add the bin folder to your user PATH.
#>
param(
    [string]$Prefix = '',
    [string]$Toolchain = '',
    [switch]$NoAsh,
    [switch]$NoModifyPath
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Step([string]$Text) {
    Write-Host '==> ' -NoNewline -ForegroundColor Cyan
    Write-Host $Text
}

function Fail([string]$Text) {
    Write-Host 'error: ' -NoNewline -ForegroundColor Red
    Write-Host $Text
    exit 1
}

if (-not $Prefix) {
    if ($env:BURN_HOME) { $Prefix = $env:BURN_HOME } else { $Prefix = Join-Path $env:USERPROFILE '.burn' }
}
$Prefix = [IO.Path]::GetFullPath($Prefix)
$Bin = Join-Path $Prefix 'bin'
$env:BURN_HOME = $Prefix

if (-not [Environment]::Is64BitOperatingSystem) {
    Fail 'Burn needs 64-bit Windows.'
}

$Releases = $env:BURNUP_RELEASES
if (-not $Releases) { $Releases = 'https://github.com/burnlang/burnup/releases/latest/download' }

New-Item -ItemType Directory -Force -Path $Bin | Out-Null
$Marker = Join-Path $Prefix '.burnup'
if (-not (Test-Path $Marker)) { New-Item -ItemType File -Path $Marker | Out-Null }

$Burnup = Join-Path $Bin 'burnup.exe'
$Fresh = Join-Path $Bin 'burnup-new.exe'
if ($env:BURNUP_EXE) {
    Step "Using burnup from $($env:BURNUP_EXE)"
    Copy-Item -Force $env:BURNUP_EXE $Fresh
} else {
    Step 'Downloading burnup for windows-x86_64'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    try {
        Invoke-WebRequest -UseBasicParsing -Uri "$Releases/burnup-windows-x86_64.exe" -OutFile $Fresh
    } catch {
        Fail "could not download burnup from $Releases ($($_.Exception.Message))"
    }
}
& $Fresh version *> $null
if ($LASTEXITCODE -ne 0) {
    Remove-Item -Force $Fresh -ErrorAction SilentlyContinue
    Fail 'the downloaded burnup does not run on this computer'
}
if (Test-Path $Burnup) {
    Remove-Item -Force "$Burnup.old" -ErrorAction SilentlyContinue
    try { Remove-Item -Force $Burnup } catch { Rename-Item -Force $Burnup "$Burnup.old" }
}
Move-Item -Force $Fresh $Burnup

if (-not $NoAsh -and -not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host 'warning: ' -NoNewline -ForegroundColor Yellow
    Write-Host 'git is not installed, so ash cannot download packages; get it from https://git-scm.com'
}

$Arguments = @('setup')
if ($Toolchain) { $Arguments += @('--toolchain', $Toolchain) }
if ($NoAsh) { $Arguments += '--no-ash' }
if ($NoModifyPath) { $Arguments += '--no-modify-path' }

Step 'Setting up'
& $Burnup @Arguments
$Code = $LASTEXITCODE
if ($Code -ne 0) { exit $Code }

if (-not $NoModifyPath) {
    $Parts = $env:Path -split ';' | Where-Object { $_ -and ($_.TrimEnd('\') -ne $Bin.TrimEnd('\')) }
    $env:Path = (@($Bin) + $Parts) -join ';'
    Write-Host ''
    Write-Host 'This window can use burn right away; other windows see it after they are reopened.'
}
