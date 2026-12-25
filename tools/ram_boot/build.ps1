# Build derived\ram_boot\RAMBOOT.COM: first "make.bat pasmo xrxram", then
#   tools\ram_boot\build.ps1 [-Sjasmplus <path of sjasmplus.exe>]
param([string]$Sjasmplus = (Join-Path $env:USERPROFILE "source\repos\starflight\tools\bin\sjasmplus\sjasmplus-1.24.1.win\sjasmplus.exe"))
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $here)
$out = Join-Path $root "derived\ram_boot"
New-Item -ItemType Directory -Force $out | Out-Null
Push-Location $out
try {
    foreach ($f in "ramboot", "ramtest") {
        $ErrorActionPreference = "Continue"
        & $Sjasmplus --nologo --msg=war "--lst=$f.lst" "--inc=$here" ((Join-Path $here "$f.asm") -replace "\\", "/") 2>&1 | Write-Output
        if ($LASTEXITCODE -ne 0) { throw "$f.asm: assembly failed" }
        $ErrorActionPreference = "Stop"
    }
    $img = New-Object byte[] 0xCC00
    $at = 0
    foreach ($p in @("$root\derived\xrxram\bin\cbios_main_msx2+.rom", 0x8000), @("$root\derived\xrxram\bin\cbios_sub.rom", 0x4000), @("$out\ramtest.bin", 0)) {
        $b = [IO.File]::ReadAllBytes($p[0])
        if ($p[1] -and $b.Length -ne $p[1]) { throw "$($p[0]): wrong size" }
        [Array]::Copy($b, 0, $img, $at, $b.Length); $at += $p[1]
    }
    $sum = 0; foreach ($v in $img) { $sum += $v }; $sum = $sum -band 0xFFFF
    $com = [IO.File]::ReadAllBytes("$out\ramboot.bin") + $img + [byte[]](($sum -band 255), ($sum -shr 8))
    [IO.File]::WriteAllBytes("$out\RAMBOOT.COM", $com)
    "{0}\RAMBOOT.COM: {1} bytes" -f $out, $com.Length
} finally { Pop-Location }
