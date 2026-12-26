# Build derived\xm_sdk\ADRIFT.XMX. First "make.bat pasmo xm" (the BIOS's font) and, in WSL or Linux with numpy:
#   python3 tools/xm_sdk/adrift/art.py
param([string]$Sjasmplus = (Join-Path $env:USERPROFILE "source\repos\starflight\tools\bin\sjasmplus\sjasmplus-1.24.1.win\sjasmplus.exe"))
$ErrorActionPreference = "Stop"
$sdk = Split-Path -Parent $PSScriptRoot; $root = Split-Path -Parent (Split-Path -Parent $sdk); $out = Join-Path $root "derived\xm_sdk"
if (-not (Test-Path "$out\adrift_art.bin")) { throw "run art.py first" }
Push-Location $out
try {
    $ErrorActionPreference = "Continue"
    & $Sjasmplus --nologo --msg=war --longptr "--sym=adrift.sym" "--inc=$sdk" "--inc=$root\tools\xm_test" "--inc=$out" ("$PSScriptRoot\adrift.asm" -replace "\\", "/") 2>&1 | Write-Output
    if ($LASTEXITCODE -ne 0) { throw "adrift.asm: assembly failed" }
    $ErrorActionPreference = "Stop"
    & "$sdk\xmpack.ps1" -Output ADRIFT.XMX -Title "Penguin Adrift" -Start 040000 -Blocks "adrift.bin@040000,adrift_art.bin@050000" -MemoryEnd 100000
} finally { Pop-Location }
