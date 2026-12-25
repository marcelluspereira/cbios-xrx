# openMSX script of run.sh: results of biostest.asm to <TNAME>.txt, and a picture
set mute on
set save_settings_on_exit off
set maxframeskip 0
set throttle off
proc hx {a n} { set r ""; for {set i 0} {$i<$n} {incr i} { append r [format "%02X " [debug read memory [expr {$a+$i}]]] }; return $r }
proc poll {} {
  set m [debug read memory 0xE030]
  if {$m>0 && $m<10} { set ::r9($m) [format %02X [debug read "VDP regs" 9]] }
  after time 0.05 poll
}
proc fin {} {
  set f [open "$::env(TNAME).txt" w]
  set l ""; for {set i 1} {$i<10} {incr i} { if {[info exists ::r9($i)]} {append l "$::r9($i) "} else {append l "-- "} }
  puts $f "calls [hx 0xE000 12]"; puts $f "R#9 $l"; puts $f "key [hx 0xE031 2]"; close $f
  set ::throttle on
  after time 1 {screenshot "[pwd]/$::env(TNAME).png"; after realtime 0.3 exit}
}
poll
after time 38 {keymatrixdown 2 0x40}
after time 38.2 {keymatrixup 2 0x40}
after time 40 fin
