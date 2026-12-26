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
PENGUIN_RAM:    equ     $C000           ; the program there is dead
xm_trap_show:
                db      $DD,$C3,$3A,0,$F8,3     ; LD A,($03F800)
                cp      'T'
                ret     nz
                di
                db      $FD,$C2,$21,4,$F8,3,0   ; LD HL,$0003F804
                ld      de,BUF
                ld      bc,$3C
                ldir
                db      $FD,$C2,$21,0,$F0,3,0   ; LD HL,$0003F000: the penguin, in the
                ld      de,PENGUIN_RAM          ; Sub-ROM's segment
                ld      bc,$06C0
                ldir
                call    xm_zero
                ei
xm_trap_end:                            ; no linear addresses after this
                ; "Penguin Meditation", after the Amiga's screen. SCREEN 2 as
                ; 32 x 24 characters: plain VRAM writes, no VDP commands.
                ld      hl,$010F        ; white on black
                ld      (FORCLR),hl
                ld      a,1
                ld      (BDRCLR),a
                inc     a
                call    chgmod
                call    disscr          ; until all is drawn
                ld      ix,$0141        ; INIPLT: the program may have changed
                call    extrom          ; the palette
                di
                ld      a,9             ; colour 9 = orange
                out     (VDP_ADDR),a
                ld      a,$90
                out     (VDP_ADDR),a
                ld      a,$70
                out     (VDP_PALT),a
                ld      a,4
                out     (VDP_PALT),a
                ei

                ld      hl,$1800        ; spaces everywhere
                ld      bc,$0300
                ld      a,' '
                call    filvrm
                ld      hl,$1B00        ; no sprites
                ld      bc,$0080
                ld      a,$D0
                call    filvrm
                ld      hl,$2000        ; colours: red at the top, then white
                ld      bc,$0800
                ld      a,$81
                call    filvrm
                ld      hl,$2800
                ld      bc,$1000
                ld      a,$F1
                call    filvrm
                ld      de,0            ; the font, once for each third
xm_show_font:
                push    de
                ld      hl,(CGPNT+1)
                ld      bc,$0800
                call    ldirvm
                pop     de
                ld      a,d
                add     a,8
                ld      d,a
                cp      $18
                jr      nz,xm_show_font

                ; The frame: characters 1-8 of the first third
                ld      hl,xm_frame_pat
                ld      de,8
                ld      bc,64
                call    ldirvm
                ld      hl,$1800
                ld      a,1             ; left, middle and right of the top
                call    xm_show_bar
                ld      hl,$1880
                ld      a,4             ; and of the bottom
                call    xm_show_bar
                ld      hl,$1820
xm_show_frame:
                ld      a,7             ; the sides
                call    wrtvrm
                ld      a,l
                add     a,31
                ld      l,a
                ld      a,8
                call    wrtvrm
                inc     l
                ld      a,l
                cp      $80
                jr      nz,xm_show_frame

                ; The penguin: characters $80-$EB, 12 in a row, of all thirds
                ; (it stands in the first two)
                ld      de,$0400
                ld      hl,PENGUIN_RAM
                call    xm_show_two
                ld      de,$2400
                ld      hl,PENGUIN_RAM+$0360
                call    xm_show_two
                ld      hl,$18AA        ; row 5, column 10
                ld      a,$80
xm_show_penguin:
                call    wrtvrm
                inc     hl
                inc     a
                cp      $EC
                jr      z,xm_show_text
                ld      b,a
                ld      a,l
                and     $1F
                cp      22
                ld      a,b
                jr      nz,xm_show_penguin
                ld      bc,20
                add     hl,bc
                jr      xm_show_penguin

xm_show_text:
                ld      hl,xm_str_trap
xm_show_line:
                ld      e,(hl)          ; VRAM address, text, 0; address 0: end
                inc     hl
                ld      d,(hl)
                inc     hl
                ld      a,d
                or      a
                jr      z,xm_show_values
                call    xm_show_string
                jr      xm_show_line
xm_show_values:
                ld      hl,BUF+4        ; the number: PC and code
                ld      de,$1868
                call    xm_hex32
                inc     de              ; (the point)
                ld      hl,BUF+8
                call    xm_show_code
                ld      hl,xm_show_table
xm_show_reg:
                ld      e,(hl)          ; VRAM address, offset in BUF
                inc     hl
                ld      d,(hl)
                inc     hl
                ld      c,(hl)
                inc     hl
                ld      a,d
                or      a
                jr      z,xm_show_done
                push    hl
                ld      hl,BUF
                ld      b,0
                add     hl,bc
                call    xm_hex32
                pop     hl
                jr      xm_show_reg

xm_show_done:
                call    enascr
xm_blink:                               ; the frame, about once a second
                ld      a,$81
                call    xm_blink_half
                ld      a,$11
                call    xm_blink_half
                jr      xm_blink
xm_blink_half:
                ld      hl,$2008
                ld      bc,64
                call    filvrm
                ld      b,32
xm_blink_wait:
                halt
                djnz    xm_blink_wait
                ret

; Row at HL: character A, 30 times A + 1, A + 2. HL ends in its last column.
xm_show_bar:
                call    wrtvrm
                inc     a
                ld      b,30
xm_show_bar_lp:
                inc     l
                call    wrtvrm
                djnz    xm_show_bar_lp
                inc     l
                inc     a
                jp      wrtvrm

; $0360 bytes at HL to DE and DE + $0800.
xm_show_two:
                push    hl
                push    de
                ld      bc,$0360
                call    ldirvm
                pop     de
                pop     hl
                ld      a,d
                add     a,8
                ld      d,a
                ld      bc,$0360
                jp      ldirvm

; The text at HL to VRAM address DE; HL goes behind its 0.
xm_show_string:
                ld      a,(hl)
                inc     hl
                or      a
                ret     z
                call    xm_show_char
                jr      xm_show_string
xm_show_char:
                ex      de,hl
                call    wrtvrm
                inc     hl
                ex      de,hl
                ret

; The 32 bits at (HL) to VRAM address DE.
xm_hex32:
                inc     hl
                inc     hl
                inc     hl
                ld      b,4
xm_hex32_lp:
                ld      a,(hl)
                call    xm_hex8
                dec     hl
                djnz    xm_hex32_lp
                ret
xm_show_code:                           ; 4 bytes in their order
                ld      b,4
xm_show_byte:
                ld      a,(hl)
                call    xm_hex8
                inc     hl
                djnz    xm_show_byte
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
                jr      xm_show_char

xm_frame_pat:   db      0,0,0,0,$3F,$3F,$3F,$3F
                db      0,0,0,0,$FF,$FF,$FF,$FF
                db      0,0,0,0,$FC,$FC,$FC,$FC
                db      $3F,$3F,$3F,$3F,0,0,0,0
                db      $FF,$FF,$FF,$FF,0,0,0,0
                db      $FC,$FC,$FC,$FC,0,0,0,0
                db      $3C,$3C,$3C,$3C,$3C,$3C,$3C,$3C
                db      $3C,$3C,$3C,$3C,$3C,$3C,$3C,$3C
; VRAM address of a character = $1800 + row * 32 + column.
xm_str_trap:
                ;       [01234567890123456789012345678901]
                dw      $1821
                db      "Software failure. Press RESET.",0
                dw      $1847
                db      "Penguin Meditation",0
                dw      $1867
                db      "#        .",0
                dw      $19E5
                db      "Undefined instruction",0
                dw      $1A24
                db      "PC            SP",0
                dw      $1A44
                db      "AF            SR",0
                dw      $1A64
                db      "BC            BC'",0
                dw      $1A84
                db      "DE            DE'",0
                dw      $1AA4
                db      "HL            HL'",0
                dw      $1AC4
                db      "IX            IY",0
                dw      0
xm_show_table:                          ; BUF: SP, PC, code, 0, 0, SR IY IX ...
                dw      $1A27
                db      $04             ; PC
                dw      $1A36
                db      $00             ; SP
                dw      $1A47
                db      $2C             ; AF
                dw      $1A56
                db      $14             ; SR
                dw      $1A67
                db      $30             ; BC
                dw      $1A76
                db      $20             ; BC'
                dw      $1A87
                db      $34             ; DE
                dw      $1A96
                db      $24             ; DE'
                dw      $1AA7
                db      $38             ; HL
                dw      $1AB6
                db      $28             ; HL'
                dw      $1AC7
                db      $1C             ; IX
                dw      $1AD6
                db      $18             ; IY
                dw      0
                db      0
xm_str_ended:   db      $0D,$0A,"Program ended."
                db      $0D,$0A,"Press RESET to go back to Nextor.",0
        ENDIF

; vim:ts=8:expandtab:filetype=z8a:syntax=z8a:
