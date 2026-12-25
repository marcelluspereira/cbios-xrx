#!/bin/bash
# Test XMBOOT.COM in the emulator (Linux or WSL), after build.ps1 and tools/xrxemu/build.sh. Each case is a run of its
# own, all at once: keys, then words that must (or, after !, must not) be on the text screen at the end.
R=$(cd "$(dirname "$0")/../.." && pwd); B=$R/derived/xmboot; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
one() {     # name, frames, keys, expected...
	local n=$1 f=$2 k=$3 bad=0; shift 3; printf '%b' "$k" > "$W/$n.k"
	timeout 50 "$R/derived/xrxemu/xrxemu" --ipf 40000 --frames $f --keys "$W/$n.k" --slot0 "$R/derived/xrx/bin/cbios_main_msx2+.rom" \
		--slot31 "$R/derived/xrx/bin/cbios_sub.rom" $OPT --strict "$R/derived/xm/lst/cbios_main_msx2+.sym" --text "$W/$n.t" "$B/XMBOOT.COM" > "$W/$n.log" 2>&1
	grep -q '^\*\*\*' "$W/$n.log" && bad=1
	for e; do case $e in !*) grep -qF -- "${e#!}" "$W/$n.t" "$W/$n.log" && bad=1;; *) grep -qF -- "$e" "$W/$n.t" "$W/$n.log" || { bad=1; echo "     $n: missing: $e"; };; esac; done
	[ $bad = 0 ] && echo "ok   $n" || { echo "BAD  $n"; grep -A3 '^\*\*\*' "$W/$n.log"; cat "$W/$n.t"; }
}
PAL='[palette: 0000 0000 0611 0733 0117 0327 0151 0627 0171 0470 0661 0664 0411 0265 0555 0777]'     # the BIOS's own, colour 9 = orange
adr() { awk -v l="$1:" '$0 ~ " " l {print $2; exit}' "$B/xmdemo.lst"; }          # address of a label
[ "$1" = show ] && { one show "$3" "$2" '(nothing: show the screen)'; exit; }     # show <keys> <frames>
{
OPT="--lines 3FFFFF --ram $W/before" one mem_not_run 1000 '40 y\n' 'MEMORY TEST' &
one no 200 '40 n\n' 'Nothing was changed' '!C-BIOS IN' &
one typing 1700 '40 y\n700 h\n730 i\n' 'CPU: EXTENDED MODE' 'RUNNING 00:00:' 'hi' &
one modes 2200 '40 y\n700 1\n2000 q\n2030 z\n' 'CPU: EXTENDED MODE' 'qz' &
one crash 1700 '40 y\n700 2\n' 'Penguin Meditation' "#0000$(adr crash_at).ED77" "PC 0000$(adr crash_at)" 'SP  0000F2' 'IX 00004444' 'DE 00002222' 'HL 00003333' &
one crash_high 1700 '40 y\n700 3\n' '#00040010.ED77' 'PC 00040010' 'HL 12345678' 'DE 9ABCDEF0' 'BC 00001111' &
one crash_sub 1700 '40 y\n700 9\n' 'Penguin Meditation' '.ED77' 'IY  00005555' 'HL 00003333' "$PAL" &
one end 1700 '40 y\n700 esc\n' 'Program ended.' 'Press RESET' &
# the memory test on boards with missing lines (OPT: see --lines in xrxemu.c)
K='40 y\n700 4\n'
OPT="--lines 3FFFFF --ram $W/after" one mem_4MB 7000 "$K" 'A0-A15: OK' 'A21 OK' 'A22 NO' 'FOUND: 4096 KB' 'UP TO 3FFFFF' 'ALL TESTED: GOOD' 'ERRORS 0000' &
OPT='--lines 7FFFFF' one mem_8MB 11000 "$K" 'A22 OK' 'A23 NO' 'FOUND: 8192 KB' 'UP TO 7FFFFF' 'ALL TESTED: GOOD' &
OPT='--lines 1FFFFF' one mem_2MB 5000 "$K" 'A20 OK' 'A21 NO' 'FOUND: 2048 KB' 'UP TO 1FFFFF' 'ALL TESTED: GOOD' &
OPT='--lines 6FFFFF' one mem_no_A20 7000 "$K" 'A20 NO' 'A21 OK' 'A22 OK' 'FOUND: 4096 KB' 'UP TO 0FFFFF' 'ALL TESTED: GOOD' &
OPT='--lines 3FFFFF --short 18 19' one mem_short 7000 "$K" 'A19 =A18' 'FOUND: 2048 KB' 'UP TO 07FFFF' &
OPT='--lines 3FFFFF --stuck 2A1234 10' one mem_stuck 7000 "$K" 'TESTED: ERRORS' 'ERRORS 0001' 'FIRST AT 2A1234 WROTE 0C READ 1C' &
wait
cmp -s -i 65536 "$W/before" "$W/after" && echo 'ok   the test puts 010000h-3FFFFFh back' || echo 'BAD  the test changed the memory'
} | tee "$W/all"
! grep -q BAD "$W/all"
