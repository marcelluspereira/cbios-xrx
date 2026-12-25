#!/bin/bash
# Test the built ROMs in openMSX (Git Bash, Windows): first "make.bat pasmo" and "make.bat pasmo xrx".
#   tools/bios_test/run.sh        work files: derived/bios_test. The user's openMSX settings are not used.
# openMSX has a Z80, so the Z380's OUT0 lines are blanked in its copy; the board must test those.
R=$(cd "$(dirname "$0")/../.." && pwd); W=$R/derived/bios_test; mkdir -p "$W"; cd "$W"
OMSX=${OMSX:-/c/Program Files/openMSX/openmsx.exe}; PASMO=${PASMO:-$HOME/msxtools/pasmo.exe}
rm -f std.* xrx.*
"$PASMO" "$(cygpath -m "$R/tools/bios_test/biostest.asm")" biostest.rom || exit 1
MSYS_NO_PATHCONV=1 wsl.exe -e python3 "$(cygpath -m "$R" | sed 's#^\(.\):#/mnt/\L\1#')/tools/bios_test/setup.py" ../.. . || exit 1
for n in std xrx; do
  TNAME=$n OPENMSX_HOME=$(cygpath -w "$W/home") OPENMSX_USER_DATA=$(cygpath -w "$W/home/share") \
    timeout 60 "$OMSX" -machine T_$n -cart biostest.rom -script "$(cygpath -m "$R/tools/bios_test/run.tcl")" > $n.log 2>&1 &
done; wait
bad=0
want() { if [ "$(grep "^$2" $1.txt 2>/dev/null)" = "$3" ]; then echo "ok   $1 $3"; else echo "BAD  $1: $(grep "^$2" $1.txt 2>&1), wanted $3"; bad=1; fi; }
sed -i 's/ *\r*$//' std.txt xrx.txt
for n in std xrx; do want $n calls "calls 98 43 44 C6 46 77 A5 AA 14 F4 00 EE"; want $n key "key 99 61"; done
want std R#9 "R#9 00 00 00 00 00 80 80 80 80"; want xrx R#9 "R#9 18 18 18 18 18 98 98 98 98"
exit $bad
