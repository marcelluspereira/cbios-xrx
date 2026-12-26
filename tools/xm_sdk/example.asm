; An example of a program above 64 KB: 512 KB of code and data. Build: tools\xm_sdk\build.ps1; on the XRX:
; XMBOOT EXAMPLE.XMX. Guide: doc/xm-programs.md
        output "example.bin"
        include "xm.inc"

        org XM_LOAD
start:  di
        XHOOK H_TIMI, XM_LOW, tick
        ei
        ld a,40
        ld (LINL40),a
        xor a
        call CHGMOD
        LDL_HL t_title
        XCALL print

; Every 4 bytes of the data hold their own address. Is all of it there?
        LDL_HL t_data
        XCALL print
        LDL_HL data
.check: ld a,(hl)
        cp l
        jr nz,.bad
        inc hl                  ; INC, DEC and ADD of a pair: 32 bits
        ld a,(hl)
        cp h
        jr nz,.bad
        inc hl
        SWAP_HL                 ; bits 31-16 <-> 15-0
        ld a,l
        SWAP_HL
        cp (hl)
        jr nz,.bad
        ld b,a                  ; = bits 23-16
        inc hl
        inc hl
        ld a,h
        or l
        jr nz,.check
        PUSHL_HL                ; every 64 KB: show how far
        LDL_HL 0
        ld a,b
        XCALL hex8
        ld a,' '
        call CHPUT
        POPL_HL
        SWAP_HL
        ld a,l
        SWAP_HL
        cp data_end >> 16
        jr nz,.check
        LDL_HL t_good
        jr .said
.bad:   PUSHL_HL                ; where
        LDL_HL t_bad
        XCALL print
        POPL_HL
        PUSHL_HL
        SWAP_HL
        ld a,l
        LDL_HL 0
        XCALL hex8
        POPL_HL
        LOW_HL
        XCALL hex16
        LDL_HL t_nl
.said:  XCALL print

        XCALL second            ; a routine 512 KB further

; the counter of the interrupt, and the keyboard
loop:   ld hl,0109h             ; column 1, row 9
        call POSIT
        LDL_HL t_ticks
        XCALL print
        LDW_HL_far ticks
        XCALL hex16
        ld hl,(col)
        call POSIT
.key:   call CHSNS
        jr z,loop
        call CHGET
        cp 27
        jr z,end
        cp ' '
        jr c,.key
        call CHPUT
        ld hl,col + 1
        ld a,(hl)
        inc (hl)
        cp 39
        jr c,loop
        ld (hl),1
        jr loop

end:    ld a,0C9h               ; RET: the hook is empty again
        ld (H_TIMI),a
        ret                     ; to the BIOS: "Program ended"

; 50 or 60 times a second
tick:   LDW_HL_far ticks
        inc hl
        LDW_far_HL ticks
        ret

; text at HL (32 bits), up to a 0. BC, DE: upper halves 0
print:  ld a,(hl)
        or a
        jr z,.end
        PUSHL_HL
        LDL_HL 0                ; clean for the BIOS
        call CHPUT
        POPL_HL
        inc hl
        jr print
.end:   LDL_HL 0
        ret

hex16:  ld a,h
        push hl
        XCALL hex8
        pop hl
        ld a,l
hex8:   push af
        rrca
        rrca
        rrca
        rrca
        XCALL .digit
        pop af
.digit: and 15
        cp 10
        jr c,.d
        add a,7
.d:     add a,'0'
        call CHPUT
        ret

ticks:  dw 0
col     equ XM_LOW + XSTUB_LEN  ; row, column: "LD HL,(nn)" reads the first 64 KB
t_title: db "A PROGRAM ABOVE 64 KB", 13, 10, 13, 10, 0
t_data: db "512 KB OF DATA: ", 0
t_good: db 13, 10, "ALL GOOD", 13, 10, 0
t_bad:  db 13, 10, "BAD AT ", 0
t_nl:   db 13, 10, 0
t_ticks: db "INTERRUPTS ", 0

        ds 041000h - $
data:   DUP (0C0000h - 041000h) / 4
        dd $
        EDUP
data_end:

        ASSERT $ == 0C0000h
second: LDL_HL t_second
        XCALL print
        ld hl,010Ch             ; where typing starts
        ld (col),hl
        ret
t_second: db "THIS CODE RUNS AT 0C0000H", 13, 10, 13, 10, 13, 10
        db 13, 10, "ESC ENDS. TYPE HERE:", 0
