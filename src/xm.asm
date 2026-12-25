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

;--------------------------------
; Address 0 is where a reset, a jump to 0 and an undefined instruction (a trap)
; all arrive. After a trap, the start-up shows what stopped the program instead
; of starting it again. The state is kept behind the Sub-ROM, at the linear
; address $03F800: the program's stack and page 3 are not touched before that.
;   $03F800 'T' after a trap     $03F804 SP     $03F808 PC     $03F80C 4 bytes at PC
;   $03F818 SR IY IX BC' DE' HL' AF BC DE HL, 4 bytes each
; $FD,$C1 = DDIR IB,LW: 24-bit address, 32-bit data. $DD,$C3 = DDIR IB.
xm_start:                               ; (no stack here; comes back to chkram)
                ex      af,af'
                db      $ED,$38,$19     ; IN0 A,(TRPBK)
                and     2               ; TF: undefined instruction
                jr      nz,xm_trap
                db      $DD,$C3,$32,0,$F8,3     ; LD ($03F800),A
                jp      chkram_go
xm_trap:
                db      $FD,$C1,$ED,$73,4,$F8,3 ; LD ($03F804),SP
                db      $FD,$C2,$31,$40,$F8,3,0 ; LD SP,$0003F840
                db      $FD,$C0
                push    hl
                db      $FD,$C0
                push    de
                db      $FD,$C0
                push    bc
                ex      af,af'
                db      $FD,$C0
                push    af
                exx
                db      $FD,$C0
                push    hl
                db      $FD,$C0
                push    de
                db      $FD,$C0
                push    bc
                db      $FD,$C0
                push    ix
                db      $FD,$C0
                push    iy
                db      $ED,$C0         ; LDCTL HL,SR
                db      $FD,$C0
                push    hl
                db      $DD,$FF         ; RESC LW

                db      $FD,$C2,$11,8,$F8,3,0   ; LD DE,$0003F808
                db      $DD,$C3,$3A,6,$F8,3     ; LD A,($03F806)
                ld      c,a
                db      $DD,$C3,$3A,7,$F8,3     ; LD A,($03F807)
                db      $FD,$C1,$2A,4,$F8,3     ; LD HL,($03F804)
                call    xm_peek         ; the trap pushed the PC
                db      $DD,$C3,$3A,10,$F8,3    ; LD A,($03F80A)
                ld      c,a
                db      $DD,$C3,$3A,11,$F8,3    ; LD A,($03F80B)
                db      $FD,$C1,$2A,8,$F8,3     ; LD HL,($03F808)
                call    xm_peek

                ld      a,'T'
                db      $DD,$C3,$32,0,$F8,3     ; LD ($03F800),A
                xor     a
                db      $ED,$39,$19     ; OUT0 (TRPBK),A: ready for the next one
                call    xm_zero
                in      a,(VDP_STAT)    ; stop a VDP command, indirect register
                ld      hl,xm_vdp       ; access and scrolling
                ld      bc,256*(xm_vdp_end-xm_vdp)+VDP_ADDR
                otir
                jp      chkram_go

; 4 bytes from (HL) to (DE), if A,C = bits 31-16 of HL are inside the 4 MB.
xm_peek:
                or      a
                jr      nz,xm_peek_no
                ld      a,c
                cp      $40
                jr      nc,xm_peek_no
                ld      bc,4
                ldir
                ret
xm_peek_no:
                ld      b,4
                ld      a,$FF
xm_peek_fill:
                ld      (de),a
                inc     de
                djnz    xm_peek_fill
                ret

xm_vdp:         db      0,$8F, 0,$AE, 0,$91, 0,$97, 0,$92, 0,$99, 0,$9A, 0,$9B
xm_vdp_end:

; Called by the start-up when the screen works: does not return after a trap.
xm_trap_show:
                db      $DD,$C3,$3A,0,$F8,3     ; LD A,($03F800)
                cp      'T'
                ret     nz
                di
                db      $FD,$C2,$21,4,$F8,3,0   ; LD HL,$0003F804
                ld      de,BUF
                ld      bc,$3C
                ldir
                call    xm_zero
                ei
xm_trap_end:                            ; no linear addresses after this
                ld      a,15
                ld      (FORCLR),a
                ld      a,8
                ld      (BAKCLR),a
                ld      (BDRCLR),a
                ld      a,40
                ld      (LINL40),a
                xor     a
                call    chgmod
                ld      ix,$0141        ; INIPLT: the program may have changed
                call    extrom          ; the palette
                ld      hl,xm_str_trap
                call    prn_text
                ld      hl,BUF+4        ; PC
                call    xm_hex32
                ld      hl,xm_str_bytes
                call    prn_text
                ld      hl,BUF+8
                ld      b,4
xm_show_byte:
                ld      a,(hl)
                call    xm_hex8
                ld      a,' '
                call    chput
                inc     hl
                djnz    xm_show_byte
                ld      de,xm_str_regs
                ld      hl,BUF          ; SP
                call    xm_show_reg
                ld      hl,BUF+$14      ; SR and the others
                ld      b,10
xm_show_lp:
                call    xm_show_reg
                djnz    xm_show_lp
                ld      hl,xm_str_reset
                call    prn_text
                jp      hang_up_mode

; Name at DE (5 characters), value at HL; both move on.
xm_show_reg:
                push    bc
                ld      a,$0D
                call    chput
                ld      a,$0A
                call    chput
                ld      b,5
xm_show_name:
                ld      a,(de)
                call    chput
                inc     de
                djnz    xm_show_name
                call    xm_hex32
                pop     bc
                ret

; The 32 bits at (HL); HL = HL + 4.
xm_hex32:
                push    hl
                inc     hl
                inc     hl
                inc     hl
                ld      b,4
xm_hex32_lp:
                ld      a,(hl)
                call    xm_hex8
                dec     hl
                djnz    xm_hex32_lp
                pop     hl
                inc     hl
                inc     hl
                inc     hl
                inc     hl
                ret
xm_hex8:
                push    af
                rrca
                rrca
                rrca
                rrca
                call    xm_hex4
                pop     af
xm_hex4:
                and     15
                cp      10
                jr      c,xm_hex4_digit
                add     a,7
xm_hex4_digit:
                add     a,'0'
                jp      chput

xm_str_trap:
                ;       [0123456789012345678901234567890123456789]
                db      "THE PROGRAM HAS CRASHED",$0D,$0A,$0D,$0A
                db      "Undefined instruction",$0D,$0A
                db      "at   ",0
xm_str_bytes:   db      $0D,$0A,"code ",0
xm_str_regs:    db      "SP   SR   IY   IX   BC'  DE'  HL'  AF   BC   DE   HL   "
xm_str_reset:   db      $0D,$0A,$0D,$0A,"Press RESET to go back to Nextor.",0
xm_str_ended:   db      $0D,$0A,"Program ended."
                db      $0D,$0A,"Press RESET to go back to Nextor.",0
        ENDIF

; vim:ts=8:expandtab:filetype=z8a:syntax=z8a:
