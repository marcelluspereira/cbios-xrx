# Build a program for XMBOOT.COM: tools\xm_sdk\build.ps1 [-Source <file.asm>] [-Title <text>] -> derived\xm_sdk\<NAME>.XMX
# The source has "output <name>.bin", org XM_LOAD, and starts there. For more files or addresses use xmpack.ps1.
param([string]$Source = (Join-Path $PSScriptRoot "example.asm"), [string]$Title = "", [string]$Sjasmplus = (Join-Path $env:USERPROFILE "source\repos\starflight\tools\bin\sjasmplus\sjasmplus-1.24.1.win\sjasmplus.exe"))
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Source = (Resolve-Path -LiteralPath $Source).ProviderPath
$n = [IO.Path]::GetFileNameWithoutExtension($Source)
$out = Join-Path $root "derived\xm_sdk"
New-Item -ItemType Directory -Force $out | Out-Null
Push-Location $out
try {
    $ErrorActionPreference = "Continue"
    & $Sjasmplus --nologo --msg=war --longptr "--sym=$n.sym" "--inc=$PSScriptRoot" "--inc=$root\tools\xm_test" ($Source -replace "\\", "/") 2>&1 | Write-Output
    if ($LASTEXITCODE -ne 0) { throw "$n.asm: assembly failed" }
    $ErrorActionPreference = "Stop"
    & (Join-Path $PSScriptRoot "xmpack.ps1") -Output "$($n.ToUpper()).XMX" -Start 040000 -Blocks "$n.bin@040000" -Title $(if ($Title) { $Title } else { $n })
} finally { Pop-Location }
