# Assemble XMTEST.COM (tools/xm_test/xmtest.asm) -> derived/xm_test/XMTEST.COM
#   tools/xm_test/build.ps1 [-Sjasmplus <path of sjasmplus.exe>]
# z380.inc: from the Starflight port (kernel_xrx/z380.inc), the bytes ZDS 3.68 gives.
param([string]$Sjasmplus = (Join-Path $env:USERPROFILE "source\repos\starflight\tools\bin\sjasmplus\sjasmplus-1.24.1.win\sjasmplus.exe"))
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$out = Join-Path (Split-Path -Parent (Split-Path -Parent $here)) "derived\xm_test"
New-Item -ItemType Directory -Force $out | Out-Null
Push-Location $out
try {
    $ErrorActionPreference = "Continue"
    & $Sjasmplus --nologo --msg=war --lst=xmtest.lst "--inc=$here" ((Join-Path $here "xmtest.asm") -replace "\\", "/") 2>&1 | Write-Output
    if ($LASTEXITCODE -ne 0) { throw "assembly failed" }
} finally { Pop-Location }
Get-Item (Join-Path $out "XMTEST.COM") | ForEach-Object { "{0}: {1} bytes" -f $_.FullName, $_.Length }
