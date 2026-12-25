# Build derived\xmboot\XMBOOT.COM: first "make.bat pasmo xm"; needs sjasmplus (see tools\ram_boot\build.ps1)
param([string]$Program = "tools\xmboot\xmdemo.asm")
$ErrorActionPreference = "Stop"
$b = Join-Path (Split-Path -Parent $PSScriptRoot) "ram_boot\build.ps1"
& $b -Target xm -Loader tools\xmboot\xmboot.asm -Pack -Program $Program -Output derived\xmboot\XMBOOT.COM
