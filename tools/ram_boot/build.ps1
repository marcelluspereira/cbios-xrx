# Build derived\ram_boot\RAMBOOT.COM: first "make.bat pasmo xrxram", then
#   tools\ram_boot\build.ps1 [-Sjasmplus <path of sjasmplus.exe>]
#   -Target xm: the Extended mode BIOS. -Program, -Output, -Loader: another program for 8000h, another
#   file, another loader than ramboot.asm (tools\xm_check, tools\xmboot).
param([string]$Target = "xrxram", [string]$Program = "", [string]$Output = "", [string]$Loader = "", [string]$Sjasmplus = (Join-Path $env:USERPROFILE "source\repos\starflight\tools\bin\sjasmplus\sjasmplus-1.24.1.win\sjasmplus.exe"))
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $here)
$out = Join-Path $root $(if ($Target -eq "xrxram") { "derived\ram_boot" } else { "derived\ram_boot_$Target" })
if ($Output) { $out = Join-Path $root (Split-Path -Parent $Output) }
if (-not $Program) { $Program = Join-Path $here "ramtest.asm" }
if (-not $Loader) { $Loader = Join-Path $here "ramboot.asm" } elseif (-not [IO.Path]::IsPathRooted($Loader)) { $Loader = Join-Path $root $Loader }
$prog = [IO.Path]::GetFileNameWithoutExtension($Program)
$com_name = if ($Output) { Split-Path -Leaf $Output } else { "RAMBOOT.COM" }
New-Item -ItemType Directory -Force $out | Out-Null
Push-Location $out
try {
    $def = @(); if ($Target -eq "xm") { $def = @("-DXM=1") }       # the mode that ramtest.asm must find
    foreach ($src in $Loader, (Resolve-Path (Join-Path $root "." | ForEach-Object { if ([IO.Path]::IsPathRooted($Program)) { $Program } else { Join-Path $_ $Program } })).Path) {
        $f = [IO.Path]::GetFileNameWithoutExtension($src)
        $ErrorActionPreference = "Continue"
        & $Sjasmplus --nologo --msg=war "--lst=$f.lst" "--inc=$here" $def ($src -replace "\\", "/") 2>&1 | Write-Output
        if ($LASTEXITCODE -ne 0) { throw "$f.asm: assembly failed" }
        $ErrorActionPreference = "Stop"
    }
    $img = New-Object byte[] 0xCC00
    $at = 0
    foreach ($p in @("$root\derived\$Target\bin\cbios_main_msx2+.rom", 0x8000), @("$root\derived\$Target\bin\cbios_sub.rom", 0x4000), @("$out\$prog.bin", 0)) {
        $b = [IO.File]::ReadAllBytes($p[0])
        if ($p[1] -and $b.Length -ne $p[1]) { throw "$($p[0]): wrong size" }
        [Array]::Copy($b, 0, $img, $at, $b.Length); $at += $p[1]
    }
    $sum = 0; foreach ($v in $img) { $sum += $v }; $sum = $sum -band 0xFFFF
    $com = [IO.File]::ReadAllBytes(("$out\" + [IO.Path]::GetFileNameWithoutExtension($Loader) + ".bin")) + $img + [byte[]](($sum -band 255), ($sum -shr 8))
    [IO.File]::WriteAllBytes("$out\$com_name", $com)
    "{0}\{2}: {1} bytes" -f $out, $com.Length, $com_name
} finally { Pop-Location }
