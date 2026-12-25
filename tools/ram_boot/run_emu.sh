#!/bin/bash
# Test RAMBOOT.COM in the emulator (Linux or WSL) [xm], after build.ps1 and tools/xrxemu/build.sh:
# 1. start the BIOS, run the test, press two keys; 2. "reset", run it again: it must write the log.
# The flash is a stand-in: the C-BIOS xrx build in slot 0, its Sub-ROM in slot 3-1.
R=$(cd "$(dirname "$0")/../.." && pwd); W=$R/derived/ram_boot${1:+_$1}; cd "$W" || exit 1
E="$R/derived/xrxemu/xrxemu --ipf 40000 --slot0 $R/derived/xrx/bin/cbios_main_msx2+.rom --slot31 $R/derived/xrx/bin/cbios_sub.rom"
rm -f RAMBOOT.TXT live.txt
printf '40 space\n1800 a\n1850 5\n' > keys.txt
[ "$1" = xm ] && X="--strict $R/derived/xm/lst/cbios_main_msx2+.sym"
$E $X --frames 2000 --keys keys.txt --text live.txt --ram ram.bin RAMBOOT.COM || exit 1
$E --frames 100 --reset ram.bin RAMBOOT.COM > report.txt || exit 1
rm -f ram.bin; cat RAMBOOT.TXT; echo
grep -q "ALL OK" RAMBOOT.TXT && ! grep -q "BAD" RAMBOOT.TXT && grep -q "ERR 0000 KEY 35" RAMBOOT.TXT && echo "ok   RAMBOOT $1 in the emulator" || { echo "BAD  RAMBOOT $1 in the emulator"; exit 1; }
