#!/bin/bash
# Linux or WSL, after build.ps1 of this folder and tools/xrxemu/build.sh: the same BIOS calls in both modes.
H=$(cd "$(dirname "$0")" && pwd); R=$(cd "$H/../.." && pwd); B=$R/derived/xm_check; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
printf '40 space\n' > "$W/keys"
run() { timeout 50 "$R/derived/xrxemu/xrxemu" --ipf 40000 --frames 3000 --keys "$W/keys" --slot0 "$R/derived/xrx/bin/cbios_main_msx2+.rom" --snap "$W/$1.snap" "${@:3}" "$B/$2" > "$W/$1.log" 2>&1; grep -A3 '^\*\*\*' "$W/$1.log"; }
run native NATIVE.COM & run xm XM.COM --strict "$R/derived/xm/lst/cbios_main_msx2+.sym" & wait
grep strict: "$W/xm.log"
python3 "$H/compare.py" "$W/native.snap" "$W/xm.snap"
