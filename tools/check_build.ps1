# Check that the board's changes stay selectable, so they can be merged back into C-BIOS:
#   1. the standard build gives the official C-BIOS 0.29a ROMs, byte for byte (pasmo, and ZDS if it is there);
#   2. the XRX build gives the same ROMs with pasmo and with ZDS.
#   powershell -ExecutionPolicy Bypass -File tools\check_build.ps1 [-NoZds]
# After a merge with a newer C-BIOS, make official_0.29a.sha256 again from that release's ROMs.
param([switch]$NoZds)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$bad = 0
function Build([string]$Asm, [string]$Target) {
    $log = & cmd.exe /c "`"$root\make.bat`" $Asm $Target"
    if ($LASTEXITCODE -ne 0) { $log | Select-Object -Last 15 | Write-Host; throw "make.bat $Asm $Target failed" }
}
function Get-Hashes([string]$Dir) {
    $h = @{}; Get-ChildItem "$root\$Dir\*.rom" | ForEach-Object { $h[$_.Name] = (Get-FileHash $_.FullName).Hash }; $h
}
function Compare-Roms($Want, $Got, [string]$What) {
    $diff = @($Want.Keys | Where-Object { $Got[$_] -ne $Want[$_] } | Sort-Object)
    if ($diff.Count) { Write-Host "BAD  ${What}: $($diff -join ', ')"; $script:bad++ }
    else { Write-Host "ok   ${What}: $($Want.Count) ROMs" }
}
$official = @{}
Get-Content "$root\tools\official_0.29a.sha256" | Where-Object { $_ -match '^([0-9a-f]{64})\s+(\S+)$' } |
    ForEach-Object { $official[$Matches[2]] = $Matches[1].ToUpper() }
if ($official.Count -ne 19) { throw "official_0.29a.sha256: 19 ROMs expected" }

if (-not $NoZds) {
    Build zds "";    Compare-Roms $official (Get-Hashes "derived\bin") "standard, ZDS = official 0.29a"
    Build zds xrx;   $zds = Get-Hashes "derived\xrx\bin"
    Build zds xrxram; $zdsram = Get-Hashes "derived\xrxram\bin"
    Build zds xm;    $zdsxm = Get-Hashes "derived\xm\bin"
}
Build pasmo "";      Compare-Roms $official (Get-Hashes "derived\bin") "standard, pasmo = official 0.29a"
Build pasmo xrx;     $xrx = Get-Hashes "derived\xrx\bin"
Build pasmo xrxram;  $ram = Get-Hashes "derived\xrxram\bin"
Build pasmo xm;      $xm = Get-Hashes "derived\xm\bin"
if (-not $NoZds) { Compare-Roms $zds $xrx "XRX, pasmo = ZDS"; Compare-Roms $zdsram $ram "XRX in SRAM, pasmo = ZDS"; Compare-Roms $zdsxm $xm "XM, pasmo = ZDS" }
$std = Get-Hashes "derived\bin"
if ($std["cbios_main_msx2+.rom"] -eq $xrx["cbios_main_msx2+.rom"]) { Write-Host "BAD  the XRX build is the standard one"; $bad++ }
exit $bad
