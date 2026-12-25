# Intel HEX to a flat binary, gaps filled with 00h. The same as intelhex_to_bin.py, without Python.
param([string]$In, [string]$Out, [int]$Base = 0, [int]$Size = 32768)
$ErrorActionPreference = "Stop"
$image = New-Object byte[] $Size
$upper = 0; $found = $false; $n = 0
foreach ($line in [IO.File]::ReadAllLines((Resolve-Path $In).ProviderPath)) {
    $n++; $line = $line.Trim()
    if ($line -eq "") { continue }
    if ($line[0] -ne ':' -or $line.Length % 2 -ne 1) { throw "${In}:${n}: not an Intel HEX record" }
    $raw = New-Object byte[] (($line.Length - 1) / 2); $sum = 0
    for ($i = 0; $i -lt $raw.Length; $i++) { $raw[$i] = [Convert]::ToByte($line.Substring(1 + 2 * $i, 2), 16); $sum += $raw[$i] }
    if ($raw.Length -ne $raw[0] + 5 -or ($sum -band 255)) { throw "${In}:${n}: bad length or checksum" }
    switch ($raw[3]) {
        0 {
            $at = $upper + $raw[1] * 256 + $raw[2] - $Base
            if ($raw[0] -and ($at -lt 0 -or $at + $raw[0] -gt $Size)) { throw "${In}:${n}: data outside the ROM" }
            [Array]::Copy($raw, 4, $image, $at, $raw[0]); $found = $true
        }
        2 { $upper = ($raw[4] * 256 + $raw[5]) * 16 }
        4 { $upper = ($raw[4] * 256 + $raw[5]) * 65536 }
    }
}
if (-not $found) { throw "${In}: no data" }
[IO.File]::WriteAllBytes($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out), $image)
