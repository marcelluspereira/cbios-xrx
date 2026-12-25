#!/bin/bash
# Test XMBOOT.COM in the emulator (Linux or WSL), after build.ps1 and tools/xrxemu/build.sh. Each case is a run of its
# own, all at once: keys, then words that must (or, after !, must not) be on the text screen at the end.
R=$(cd "$(dirname "$0")/../.." && pwd); B=$R/derived/xmboot; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
one() {     # name, frames, keys, expected...
	local n=$1 f=$2 k=$3 bad=0; shift 3; printf '%b' "$k" > "$W/$n.k"
	timeout 50 "$R/derived/xrxemu/xrxemu" --ipf 40000 --frames $f --keys "$W/$n.k" --slot0 "$R/derived/xrx/bin/cbios_main_msx2+.rom" \
		--slot31 "$R/derived/xrx/bin/cbios_sub.rom" --strict "$R/derived/xm/lst/cbios_main_msx2+.sym" --text "$W/$n.t" "$B/XMBOOT.COM" > "$W/$n.log" 2>&1
	grep -q '^\*\*\*' "$W/$n.log" && bad=1
	for e; do case $e in !*) grep -qF -- "${e#!}" "$W/$n.t" "$W/$n.log" && bad=1;; *) grep -qF -- "$e" "$W/$n.t" "$W/$n.log" || { bad=1; echo "     $n: missing: $e"; };; esac; done
	[ $bad = 0 ] && echo "ok   $n" || { echo "BAD  $n"; grep -A3 '^\*\*\*' "$W/$n.log"; cat "$W/$n.t"; }
}
PAL='[palette: 0000 0000 0611 0733 0117 0327 0151 0627 0171 0470 0661 0664 0411 0265 0555 0777]'     # the BIOS's own, colour 9 = orange
adr() { awk -v l="$1:" '$0 ~ " " l {print $2; exit}' "$B/xmdemo.lst"; }          # address of a label
[ "$1" = show ] && { one show "$3" "$2" '(nothing: show the screen)'; exit; }     # show <keys> <frames>
{
one no 200 '40 n\n' 'Nothing was changed' '!C-BIOS IN' &
one typing 1700 '40 y\n700 h\n730 i\n' 'CPU: EXTENDED MODE' 'RUNNING 00:00:' 'hi' &
one modes 2200 '40 y\n700 1\n2000 q\n2030 z\n' 'CPU: EXTENDED MODE' 'qz' &
one crash 1700 '40 y\n700 2\n' 'Penguin Meditation' "#0000$(adr crash_at).ED77" "PC 0000$(adr crash_at)" 'SP  0000F2' 'IX 00004444' 'DE 00002222' 'HL 00003333' &
one crash_high 1700 '40 y\n700 3\n' '#00040010.ED77' 'PC 00040010' 'HL 12345678' 'DE 9ABCDEF0' 'BC 00001111' &
one crash_sub 1700 '40 y\n700 4\n' 'Penguin Meditation' '.ED77' 'IY  00005555' 'HL 00003333' "$PAL" &
one end 1700 '40 y\n700 esc\n' 'Program ended.' 'Press RESET' &
wait
} | tee "$W/all"
! grep -q BAD "$W/all"
