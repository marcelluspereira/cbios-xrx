# Make a program file for XMBOOT.COM. Guide: doc\xm-programs.md
#   xmpack.ps1 -Output GAME.XMX -Start 040000 -Title "My game" -Blocks "code.bin@040000,pictures.bin@100000"
#              [-MemoryEnd 300000]    the first address after all memory the program uses, if it is more than the files
# Addresses are hexadecimal. 1 to 8 blocks, at 040000-3EFFFF.
param([Parameter(Mandatory)][string]$Output, [Parameter(Mandatory)][string]$Start, [Parameter(Mandatory)][string[]]$Blocks,
      [string]$Title = "", [string]$MemoryEnd = "0")
$ErrorActionPreference = "Stop"
Add-Type -TypeDefinition @"
public static class XmPack {
    public static uint Sum(byte[] b, uint s) {      // words, the carry goes back in
        for (int i = 0; i < b.Length; i += 2) { s += (uint)(b[i] | b[i + 1] << 8); s = (s & 0xFFFF) + (s >> 16); }
        return s;
    }
    public static int Hole(byte[] b, int at) {      // data at nnFFFF?
        for (int i = 0xFFFF - (at & 0xFFFF); i < b.Length; i += 0x10000) if (b[i] != 0 && b[i] != 255) return at + i;
        return -1;
    }
}
"@
function Read-Hex([string]$s) { [Convert]::ToInt32(($s.Trim() -replace '^0x|^\$|h$', ''), 16) }
$list = @()
foreach ($b in ($Blocks -join ",") -split ",") {
    $i = $b.LastIndexOf("@"); if ($i -lt 1) { throw "$b`: write file@address" }
    $file = $b.Substring(0, $i).Trim(); $at = Read-Hex $b.Substring($i + 1)
    $data = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $file).ProviderPath)
    if ($data.Length % 2) { $data = [byte[]]($data + [byte]0) }
    if (-not $data.Length) { throw "$file is empty" }
    if ($at % 2) { throw "$file`: the address must be even" }
    if ($at -lt 0x40000 -or $at + $data.Length -gt 0x3F0000) { throw ("{0}: {1:X6}-{2:X6} is outside 040000-3EFFFF" -f $file, $at, ($at + $data.Length - 1)) }
    $hole = [XmPack]::Hole($data, $at)
    if ($hole -ge 0) { throw ("{0} has data at {1:X6}: the last byte of each 64 KB can't be used on the XRX; leave it 0" -f $file, $hole) }
    foreach ($o in $list) { if ($at -lt $o.End -and $o.At -lt $at + $data.Length) { throw "$file and $($o.File) overlap" } }
    $list += [pscustomobject]@{ File = $file; At = $at; End = $at + $data.Length; Data = $data }
}
if ($list.Count -gt 8) { throw "more than 8 blocks" }
$go = Read-Hex $Start
if (-not ($list | Where-Object { $go -ge $_.At -and $go -lt $_.End })) { throw "the start address is in none of the files" }
$top = [Math]::Max((Read-Hex $MemoryEnd), ($list | Measure-Object End -Maximum).Maximum)
if ($top -gt 0x400000) { throw "the memory ends at 400000" }
$sum = [uint32]0; foreach ($b in $list) { $sum = [XmPack]::Sum($b.Data, $sum) }
$head = New-Object byte[] 128
$put = { param($at, $v, $n) for ($i = 0; $i -lt $n; $i++) { $head[$at + $i] = ($v -shr (8 * $i)) -band 255 } }
& $put 0 0x1A314D58 4               # "XM1", 1Ah
& $put 4 $go 4; & $put 8 ([int]$sum) 2; & $put 10 $list.Count 1; & $put 12 $top 4
$p = 16; foreach ($b in $list) { & $put $p $b.At 4; & $put ($p + 4) $b.Data.Length 4; $p += 8 }
$t = [Text.Encoding]::ASCII.GetBytes($Title); [Array]::Copy($t, 0, $head, 80, [Math]::Min(32, $t.Length))
$Output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$f = [IO.File]::Create($Output)
try { $f.Write($head, 0, 128); foreach ($b in $list) { $f.Write($b.Data, 0, $b.Data.Length) } } finally { $f.Close() }
"{0}: {1} bytes, {2} block(s), start {3:X6}, memory to {4:X6}{5}" -f $Output, (Get-Item -LiteralPath $Output).Length, $list.Count, $go, ($top - 1),
    $(if ($top -gt 0x100000) { ", ERASES THE RAM DISK" })
