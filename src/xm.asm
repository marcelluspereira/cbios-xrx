; C-BIOS for the Z380's Extended mode (XM_BUILD): routines both ROMs or the main
; ROM need. In this mode CALL and interrupts push 4 bytes, and ADD, INC and DEC
; of a register pair work on 32 bits; PUSH and POP still use 2 bytes.
; The rule: whenever BIOS code uses a register pair as an address, and whenever
; it returns, bits 31-16 are 0. Rules for programs: doc/xm-programs.md.
; The Z380 instructions are DB, because not every assembler knows them.

;--------------------------------
; HL = HL(15-0). Changes nothing else, not even the flags.
xm_hl:
                push    hl
                db      $FD,$C2,$21,0,0,0,0     ; DDIR IW,LW; LD HL,0
                pop     hl
                ret

        IF MODEL_MSX != MODEL_SUBROM
;--------------------------------
; BC, DE, HL, their alternatives, IX and IY = 0, all 32 bits.
xm_zero:
                call    xm_zero_set
                exx
                call    xm_zero_set
                exx
                db      $FD,$C2,$DD,$21,0,0,0,0 ; LD IX,0
                db      $FD,$C2,$FD,$21,0,0,0,0 ; LD IY,0
                ret
xm_zero_set:
                db      $FD,$C2,$01,0,0,0,0     ; LD BC,0
                db      $FD,$C2,$11,0,0,0,0     ; LD DE,0
                db      $FD,$C2,$21,0,0,0,0     ; LD HL,0
                ret

;--------------------------------
; $0038 KEYINT. The interrupted program may be anywhere, with any upper halves,
; and in Long Word mode. $FD,$C0 = DDIR LW: the next instruction uses 32 bits.
keyint:
                db      $FD,$C0
                push    hl
                db      $ED,$C0         ; LDCTL HL,SR
                db      $DD,$FF         ; RESC LW: Word mode
                push    af
                push    hl              ; SR
                db      $FD,$C0
                push    de
                db      $FD,$C0
                push    bc
                exx
                ex      af,af'
                push    af
                db      $FD,$C0
                push    hl
                db      $FD,$C0
                push    de
                db      $FD,$C0
                push    bc
                db      $FD,$C0
                push    iy
                db      $FD,$C0
                push    ix
                call    xm_zero

                call    keyint_body

                db      $FD,$C0
                pop     ix
                db      $FD,$C0
                pop     iy
                db      $FD,$C0
                pop     bc
                db      $FD,$C0
                pop     de
                db      $FD,$C0
                pop     hl
                pop     af
                exx
                ex      af,af'
                db      $FD,$C0
                pop     bc
                db      $FD,$C0
                pop     de
                pop     hl              ; SR
                bit     6,l
                jr      z,keyint_word
                pop     af
                db      $FD,$C0
                pop     hl
                db      $DD,$F7         ; SETC LW
                ei
                ret
keyint_word:
                pop     af
                db      $FD,$C0
                pop     hl
                ei
                ret
        ENDIF

; vim:ts=8:expandtab:filetype=z8a:syntax=z8a:
