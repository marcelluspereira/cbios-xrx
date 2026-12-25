# Build derived\xm_check\NATIVE.COM and XM.COM: calltest.asm with the two SRAM builds (make.bat pasmo xrxram, xm)
$ErrorActionPreference = "Stop"
$b = Join-Path (Split-Path -Parent $PSScriptRoot) "ram_boot\build.ps1"
& $b -Target xrxram -Program tools\xm_check\calltest.asm -Output derived\xm_check\NATIVE.COM
& $b -Target xm -Program tools\xm_check\calltest.asm -Output derived\xm_check\XM.COM
