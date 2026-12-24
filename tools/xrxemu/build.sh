#!/bin/sh
# Build the XRX emulator (Linux or WSL): derived/xrxemu/xrxemu
# Copied from the Starflight port (tools/z380 there); the Z380 core is x80-emulator, LGPL-2.1.
H=$(cd "$(dirname "$0")" && pwd); R=$(cd "$H/../.." && pwd); B=${TMPDIR:-/tmp}/cbios-xrxemu
set -e
mkdir -p "$R/derived/xrxemu"
python3 -B "$H/x80_fixes.py" "$H/x80-emulator/src" "$B"
cd "$B/src/cpu"
gcc -O2 -Wall -DCPU_Z380 -c cpu.c -o "$B/z380.o"
gcc -O2 -Wall -Wno-unused-function -I. "$H/xrxemu.c" "$B/z380.o" -o "$R/derived/xrxemu/xrxemu"
echo "$R/derived/xrxemu/xrxemu"
