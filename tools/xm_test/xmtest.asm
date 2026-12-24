; XMTEST.COM: the Z380's Extended mode (XM) on the XRX board. The first test, before the BIOS was converted.
; Runs from Nextor / MSX-DOS 2. Assembled with sjasmplus (build.ps1 in this folder).
;
; XM is one way: only RESET leaves it. So the test runs in two steps:
;   1. XMTEST      warns, waits for a key, enters XM, shows the checks, then a live screen (counters,
;                  keyboard, tone, trap test) whose loop runs above 64 KB. End it with RESET.
;   2. XMTEST      (after RESET, without power off) finds the copy of both screens that step 1 kept in
;                  linear SRAM, writes it to XMTEST.TXT and clears the mark. The next XMTEST is step 1.
;
; Linear SRAM used: 300100h, 308000h.. (code), 310000h, below 318000h (stack), 3F0000h..3F0807h
; (screens). Nothing is written at an xxFFFFh address (CPLD 1.0.7: that hits the sub-slot register).
; It leaves the mapper's segments and the RAM disk alone. R#9 is not touched.
;
; Rule kept everywhere: the upper halves of BC, DE, HL are 0, except where a check needs them.

        output "XMTEST.COM"
        include "z380.inc"

BDOS    equ 0005h
RDSLT   equ 000Ch
CALSLT  equ 001Ch
CHGMOD  equ 005Fh
EXPTBL  equ 0FCC1h
LINL40  equ 0F3AEh

STACK   equ 7F00h
STK_P3  equ 0F000h              ; a stack in page 3
STK_LIN equ 318000h             ; a stack in linear SRAM
HI      equ 308000h             ; the code above 64 KB
SHAD    equ 3F0000h             ; copies of the two screens, 1 KB each
MAGIC   equ SHAD + 800h
BUF     equ 4000h               ; step 2: the copies, 2 KB + 8
OUTB    equ 5000h               ; step 2: the report's text
NINT    equ 30                  ; interrupts to see in each interrupt check

    MACRO SETC_XM               ; (one way)
        db 0FDh,0F7h
    ENDM
    MACRO AT row, col
        ld hl,row * 40 + col
        call setpos
    ENDM
    MACRO SAY text
        ld hl,.t
        call puts
        jr .e
.t:     db text, 0
.e:
    ENDM
    MACRO CHK want, text        ; compare (val) with want and print a line
        ld de,.r
        call check
        jr .e
.r:     dd want
        db text, 0
.e:
    ENDM
    MACRO STV                   ; val = HL, 32 bits; HL = 0
        DDIR_LW
        ld (val),hl
        LDL_HL 0
    ENDM
    MACRO STUB at               ; HL..: put the "CALL nn kept PC31-16" catcher at 300000h + at
        LDL_HL 0
        ld hl,stub
        LDL_DE 300000h + at
        ld bc,stub_end - stub
        ldir
    ENDM
    MACRO WAITI                 ; interrupts on until NINT came or about a second or two passed
        LDL_HL 0
        DDIR_LW
        ld (ints),hl
        LDL_BC 0
        ld d,40
        ei
.l:     ld a,(ints)
        cp NINT
        jr nc,.x
        dec bc
        ld a,b
        or c
        jr nz,.l
        dec d
        jr nz,.l
.x:     di
        LDL_BC 0                ; (DEC BC is 32 bits in XM)
    ENDM

        org 0100h
; ==== Native mode, under DOS =====================================================================
        ld de,m_title
        call dosmsg
        ld a,(EXPTBL)
        ld hl,002Dh
        call RDSLT              ; the BIOS's MSX version byte: 4 only on the XRX
        ei
        cp 4
        ld de,m_noxrx
        jp nz,dosmsg            ; (its RET ends the program)

        LDL_HL MAGIC            ; results of an earlier run?
        ld de,BUF + 800h
        ld bc,8
        ldir
        LDL_HL 0
        ld hl,BUF + 800h
        ld de,magic
        ld b,8
.m:     ld a,(de)
        cp (hl)
        jr nz,.new
        inc hl
        inc de
        djnz .m
        jp report

.new:   ld de,m_warn
        call dosmsg
        ld c,08h                ; a key, no echo
        call BDOS
        cp 27
        ld de,m_stop
        jp z,dosmsg
        ld bc,0FF5Fh            ; flush all drives: DOS does not come back
        ld d,0
        call BDOS

        ld a,40
        ld (LINL40),a
        xor a
        ld ix,CHGMOD
        ld iy,(EXPTBL - 1)
        call CALSLT             ; SCREEN 0, 40 columns, with the BIOS's font

        di
        im 1
        ld sp,STACK
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        LDL_IX 0
        LDL_IY 0
        exx
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        exx
        LDL_SP STACK
        ld a,0C3h               ; own handlers in page 0 (RAM under DOS)
        ld (0038h),a
        ld hl,isr
        ld (0039h),hl
        ld (0000h),a
        ld hl,trap
        ld (0001h),hl

        ld hl,vdpini            ; TEXT 1, display on, interrupt on
        ld b,(vdpini_end - vdpini) / 2
.v:     ld a,(hl)
        out (99h),a
        inc hl
        ld a,(hl)
        out (99h),a
        inc hl
        djnz .v
        in a,(99h)

        ld a,4                  ; clear both pages, the second one first
        ld (page),a
        call cls
        xor a
        ld (page),a
        call cls
        ld hl,magic
        LDL_DE MAGIC
        ld bc,8
        ldir
        LDL_DE 0

        AT 0,0
        SAY "XMTEST 1 - Z380 EXTENDED MODE, XRX"
        AT 1,0
        SAY "CHECK           GOT      WANTED"
        ld hl,2 * 40
        ld (rowp),hl

        call frame
        CHK 2, "NATIVE CALL"

; ==== Extended mode from here on =================================================================
        SETC_XM

        LDCTL_HL_SR
        ld a,l
        and 80h
        call stva
        CHK 80h, "XM: SR BIT 7"

        call frame
        CHK 4, "CALL FRAME"

        ld (sp_o),sp
        push hl
        ld (sp_i),sp
        pop hl
        call spdiff
        CHK 2, "PUSH, WORD"

        ld (sp_o),sp
        DDIR_LW
        push hl
        ld (sp_i),sp
        DDIR_LW
        pop hl
        call spdiff
        CHK 4, "PUSH, LONG"

        ld hl,0F000h
        ld de,2000h
        add hl,de
        STV
        CHK 11000h, "ADD F000+2000"

        ld hl,0FFFFh
        inc hl
        STV
        CHK 10000h, "INC FFFF"

        ld hl,0
        dec hl
        STV
        CHK 0FFFFFFFFh, "DEC 0"

        LDL_HL 1F000h
        ld de,2000h
        ADDW_HL_DE
        STV
        CHK 11000h, "ADDW 1F000"

        LDL_HL 11112222h
        LDL_DE 33334444h
        ex de,hl
        STV
        LDL_DE 0
        CHK 11114444h, "EX DE,HL WORD"

        LDL_HL 12345678h
        exx
        LDL_HL 0
        exx
        STV
        CHK 12345678h, "EXX KEEPS 32"

        LDL_HL 30FFFFh          ; (only read there)
        LDL_DE 300100h
        ld bc,1
        ldi
        STV
        LDL_DE 0
        CHK 310000h, "LDI 30FFFF+1"

        ld a,5Ah
        LDfar_A 310000h
        LDW_HL_far 30FFFFh      ; L from 30FFFFh, H from 310000h
        ld a,h
        call stva
        CHK 5Ah, "WORD AT 30FFFF"

; ---- code above 64 KB ----
        ld hl,hi_code
        LDL_DE HI
        ld bc,hi_end - hi_code
        ldir
        STUB getret
        STUB live
        LDL_DE HI
        LDL_HL 0
        ld hl,hi_code
        ld bc,((hi_end - hi_code) & 0FFh) << 8      ; B = length (below 256), C = errors
.cmp:   ld a,(de)
        cp (hl)
        jr z,.same
        inc c
.same:  inc hl
        inc de
        djnz .cmp
        LDL_DE 0
        ld a,c
        ld (hibad),a
        call stva
        CHK 0, "COPY TO 308000"
        ld a,(hibad)
        or a
        jp nz,stop

        DDIR_IB                 ; CALL 308000h, 24-bit address
        db 0CDh
        dw HI & 0FFFFh
        db HI >> 16
        STV                     ; the return address its CALL left
        CHK HI + 3, "CALL HIGH, LOW"

; ---- interrupts, with the stack in three places. GOT = SP in the handler (0 = no interrupts) ----
        DDIR_LW
        ld (sp_sv),sp
        LDL_SP STK_P3
        WAITI
        DDIR_LW
        ld sp,(sp_sv)
        call intval
        CHK STK_P3 - 4, "INT, STACK P3"

        LDL_SP STK_LIN
        WAITI
        DDIR_LW
        ld sp,(sp_sv)
        call intval
        CHK STK_LIN - 4, "INT, STACK HIGH"

        LDL_SP STK_LIN
        SETC_LW
        WAITI
        RESC_LW
        DDIR_LW
        ld sp,(sp_sv)
        call intval
        CHK STK_LIN - 4, "INT, LONG MODE"

; ---- PSG and VRAM, written and read back ----
        ld a,2
        out (0A0h),a
        ld a,5Ah
        out (0A1h),a
        in a,(0A2h)
        call stva
        CHK 5Ah, "PSG REGISTER"

        ld hl,2000h + 4000h     ; 256 bytes at VRAM 2000h
        call vaddr
        ld b,0
.vw:    ld a,b
        xor 5Ah
        out (98h),a
        djnz .vw
        ld hl,2000h
        call vaddr
        ld bc,0
.vr:    in a,(98h)
        xor 5Ah
        cp b
        jr z,.vok
        inc c
        jr nz,.vok
        dec c                   ; (256 errors: keep FFh)
.vok:   djnz .vr
        ld a,c
        call stva
        CHK 0, "VRAM ERRORS"

        AT 22,0
        ld a,(bad)
        or a
        jr nz,.bad
        SAY "ALL CHECKS OK"
        jr .page
.bad:   call hex8
        SAY " CHECKS BAD"

; ---- wait for SPACE, or 900 interrupts (15 s) ----
.page:  AT 23,0
        SAY "SPACE (OR 15 S) = GO ON   INTS "
        LDL_HL 0
        DDIR_LW
        ld (ints),hl
.wait:  ei
        ld b,0
        djnz $
        di
        AT 23,31
        ld hl,ints
        call hex32
        ld a,8
        call kbrow
        rrca
        jr nc,.go
        LDL_HL 0
        ld hl,(ints)
        ld de,900
        or a
        sbc hl,de
        jr c,.wait

; ---- the live screen, driven from above 64 KB ----
.go:    LDL_HL 0
        ld a,4
        ld (page),a
        call cls
        AT 0,0
        SAY "XM LIVE - THIS LOOP RUNS ABOVE 64 KB"
        AT 2,0
        SAY "LOOPS"
        AT 3,0
        SAY "INTS"
        AT 4,0
        SAY "INT PC             (WANTED 003080XX)"
        AT 6,0
        SAY "KEYS"
        AT 7,0
        SAY "KEY"
        AT 9,0
        SAY "TRAP   NOT TRIED"
        AT 18,0
        SAY "EACH KEY PLAYS A TONE (PSG)"
        AT 19,0
        SAY "T = TRAP TEST (LAST, IT MAY HANG)"
        AT 21,0
        SAY "TO END: RESET, NO POWER OFF, THEN RUN"
        AT 22,0
        SAY "XMTEST AGAIN: IT WRITES XMTEST.TXT"
        LDL_HL 0
        DDIR_LW
        ld (loops),hl
        DDIR_LW
        ld (ints),hl
        ld hl,psgini
        ld b,(psgini_end - psgini) / 2
.p:     ld a,(hl)
        out (0A0h),a
        inc hl
        ld a,(hl)
        out (0A1h),a
        inc hl
        djnz .p

        DDIR_IB                 ; JP to the live loop, 24-bit address
        db 0C3h
        dw (HI + hi_live - hi_code) & 0FFFFh
        db HI >> 16

; ==== copied to 308000h: only relative jumps inside, CALLs go to the low code =====================
hi_code:
        call getret             ; HL = 308003h (32 bits)
        ret
hi_live:
.l:     ei                      ; interrupts are on only here, above 64 KB
        ld b,0
        djnz $
        ld b,0
        djnz $
        di
        call live
        ld a,(dotrap)
        or a
        jr z,.l
        xor a
        ld (dotrap),a
hi_trap:
        db 0EDh,077h            ; not in the Z380's opcode list
        jr hi_live
hi_end:

stub:   LDL_HL kept             ; reached only if a CALL nn from above 64 KB keeps PC31-16
        jp (hl)
stub_end:

; ==== handlers ====================================================================================
isr:    DDIR_LW                 ; works in Word and in Long mode
        ld (isr_hl),hl
        DDIR_LW
        ld (int_sp),sp
        DDIR_LW
        pop hl
        DDIR_LW
        push hl
        DDIR_LW
        ld (int_pc),hl
        push af
        in a,(99h)              ; S#0: end of the interrupt
        DDIR_LW
        ld hl,(ints)
        inc hl
        DDIR_LW
        ld (ints),hl
        pop af
        DDIR_LW
        ld hl,(isr_hl)
        ei
        ret

trap:   DDIR_LW                 ; undefined opcode: the frame has its address
        pop hl
        DDIR_LW
        ld (trap_pc),hl
        inc hl
        inc hl
        DDIR_LW
        push hl
        IN0_A 19h
        ld (trap_bk),a
        xor a
        OUT0_A 19h
        ld a,2
        ld (trap_st),a
        LDL_HL 0
        ret                     ; after the opcode

kept:   di
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        AT 23,0
        SAY "BAD: CALL NN KEEPS PC BITS 31-16"
stop:   jr stop

getret: DDIR_LW
        pop hl
        DDIR_LW
        push hl
        ret

; ==== the live screen, one pass (interrupts off) ==================================================
live:   DDIR_LW
        ld hl,(loops)
        inc hl
        DDIR_LW
        ld (loops),hl
        LDL_HL 0
        AT 2,7
        ld hl,loops
        call hex32
        AT 3,7
        ld hl,ints
        call hex32
        AT 4,7
        ld hl,int_pc
        call hex32

        AT 6,5                  ; the keyboard's rows 0..10; D = first key down (row * 8 + bit)
        ld d,0FFh
        ld c,0
.row:   ld a,c
        call kbrow
        ld e,a
        call hex8
        ld a,' '
        call putc
        ld a,d
        inc a
        jr nz,.next             ; one found already
        ld b,0
.bit:   rrc e
        jr nc,.key
        inc b
        ld a,b
        cp 8
        jr nz,.bit
        jr .next
.key:   ld a,c
        add a,a
        add a,a
        add a,a
        add a,b
        ld d,a
.next:  inc c
        ld a,c
        cp 11
        jr nz,.row

        ld a,8                  ; the tone: volume 0 without a key
        out (0A0h),a
        ld a,d
        inc a
        jr nz,.down
        out (0A1h),a
        ld (keyold),a           ; (0 = none)
        jr .trap
.down:  ld a,12
        out (0A1h),a
        xor a
        out (0A0h),a
        ld a,d
        add a,a
        cpl
        out (0A1h),a            ; period 255 - 2 * key: 440 Hz and up
        ld a,d
        inc a
        ld hl,keyold
        cp (hl)
        jr z,.trap              ; still the same key
        ld (hl),a
        ld a,d
        cp 5 * 8 + 1            ; T
        jr nz,.show
        ld a,1
        ld (dotrap),a
        ld (trap_st),a
.show:  AT 7,7
        SAY "ROW "
        ld a,d
        rrca
        rrca
        rrca
        and 15
        call hex8
        SAY "  BIT "
        ld a,d
        and 7
        add a,'0'
        call putc
        SAY "  "
        ld a,d
        cp 48
        ld a,' '
        jr nc,.nochar
        ld hl,keychr
        ld e,d
        ld d,0
        add hl,de
        ld a,(hl)
.nochar: call putc

.trap:  ld a,(trap_st)
        or a
        ret z
        dec a
        jr nz,.trapped
        AT 9,7                  ; (stays so if the opcode did not trap, or if it hung)
        SAY "OPCODE ED 77..."
        ret
.trapped:
        AT 9,7
        SAY "PC "
        ld hl,trap_pc
        call hex32
        SAY "  TRPBK "
        ld a,(trap_bk)
        call hex8
        AT 10,0
        SAY "WANTED    "
        ld hl,trapwant
        call hex32
        SAY "        02"
        ret

; ==== tools, Native and XM ========================================================================
; one keyboard row: A = row -> A = its 8 keys, 0 = down
kbrow:  push bc
        ld b,a
        in a,(0AAh)
        and 0F0h
        or b
        out (0AAh),a
        in a,(0A9h)
        pop bc
        ret

frame:  ld (sp_o),sp            ; val = bytes a CALL pushes
        call .in
        jr spdiff
.in:    ld (sp_i),sp
        ret
spdiff: ld hl,(sp_o)
        ld de,(sp_i)
        or a
        sbc hl,de
        ld a,l
stva:   LDL_HL 0                ; val = A
        ld l,a
        STV
        ret

intval: LDL_DE 0                ; val = the handler's SP, 0 if too few interrupts came
        ld a,(ints)
        cp NINT
        ld a,0
        jr c,stva
        DDIR_LW
        ld hl,(int_sp)
        STV
        ret

; print a check: DE -> wanted value (dd), name
check:  ld hl,(rowp)
        push de
        call setpos
        pop hl
        push hl
        inc hl
        inc hl
        inc hl
        inc hl
        call puts
.pad:   ld hl,(cur)             ; to column 16
        ld de,(rowp)
        or a
        sbc hl,de
        ld a,l
        cp 16
        jr nc,.got
        ld a,' '
        call putc
        jr .pad
.got:   ld hl,val
        call hex32
        ld a,' '
        call putc
        pop hl
        push hl
        call hex32
        ld a,' '
        call putc
        pop hl
        ld de,val
        ld b,4
.c:     ld a,(de)
        cp (hl)
        jr nz,.bad
        inc hl
        inc de
        djnz .c
        ld hl,t_ok
        jr .r
.bad:   ld hl,bad
        inc (hl)
        ld hl,t_bad
.r:     call puts
        ld hl,(rowp)
        ld de,40
        add hl,de
        ld (rowp),hl
        ret

cls:    LDL_HL 0
        call setpos
        ld bc,960
.l:     ld a,' '
        call putc
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

setpos: ld (cur),hl             ; HL = row * 40 + column
        set 6,h                 ; (VRAM write; the name table is at 0000h)
vaddr:  ld a,l
        out (99h),a
        ld a,h
        out (99h),a
        ret

puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts

hex32:  inc hl                  ; the dword at HL
        inc hl
        inc hl
        ld b,4
.l:     ld a,(hl)
        call hex8
        dec hl
        djnz .l
        ret

hex8:   push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and 15
        cp 10
        jr c,.d
        add a,7
.d:     add a,'0'
putc:   out (98h),a             ; to the screen and to its copy in linear SRAM; keeps BC, DE, HL
        push hl
        push bc
        ld c,a
        LDL_HL SHAD
        ld hl,(cur)             ; (changes bits 15-0 only)
        ld a,(page)
        or h
        ld h,a
        ld (hl),c
        LDL_HL 0
        ld hl,(cur)
        inc hl
        ld (cur),hl
        ld a,c
        pop bc
        pop hl
        ret

dosmsg: ld c,09h
        jp BDOS

; ==== step 2 (Native mode, under DOS): the kept screens to XMTEST.TXT =============================
report: LDL_HL SHAD
        ld de,BUF
        ld bc,800h
        ldir
        LDL_HL 0
        ld hl,BUF
        ld de,OUTB
        ld c,2                  ; pages
.pg:    ld b,24
.ln:    push bc
        ld b,40
.ch:    ld a,(hl)
        inc hl
        cp ' '
        jr c,.dot
        cp 7Fh
        jr c,.put
.dot:   ld a,'.'
.put:   ld (de),a
        inc de
        djnz .ch
.trim:  dec de                  ; the line without its last spaces
        ld a,d
        cp OUTB >> 8
        jr nz,.t1
        ld a,e
        or a
        jr z,.t2
.t1:    ld a,(de)
        cp ' '
        jr z,.trim
        cp 10
        jr z,.t2
.t2:    inc de
        ld a,13
        ld (de),a
        inc de
        ld a,10
        ld (de),a
        inc de
        pop bc
        djnz .ln
        push bc
        ld bc,64                ; 1024 - 960
        add hl,bc
        pop bc
        dec c
        jr nz,.pg
        ld (outend),de

        ld de,OUTB              ; to the console
.con:   ld hl,(outend)
        or a
        sbc hl,de
        jr z,.file
        ld a,(de)
        push de
        ld e,a
        ld c,02h
        call BDOS
        pop de
        inc de
        jr .con

.file:  ld de,fname
        ld bc,0044h             ; create, B = attributes
        xor a
        call BDOS
        or a
        jr nz,.err
        ld a,b
        ld (handle),a
        ld hl,(outend)
        ld de,OUTB
        or a
        sbc hl,de
        ld c,49h
        call BDOS
        ld (werr),a
        ld a,(handle)
        ld b,a
        ld c,45h
        call BDOS
        ld hl,werr
        or (hl)
        jr nz,.err
        xor a                   ; written: the next run tests again
        LDfar_A MAGIC
        ld de,m_saved
        jp dosmsg
.err:   ld de,m_werr
        jp dosmsg

; ==== data ========================================================================================
m_title: db "XMTEST 1 - Z380 Extended mode test for the XRX", 13, 10, "$"
m_noxrx: db "This is not an XRX (its BIOS has a 4 at 002Dh). Nothing done.", 13, 10, "$"
m_warn: db 13, 10
        db "This test puts the CPU in Extended mode, and only RESET leaves it.", 13, 10
        db "DOS does not come back until then.", 13, 10
        db "After the test press RESET (no power off) and run XMTEST again:", 13, 10
        db "it writes the results to XMTEST.TXT.", 13, 10, 13, 10
        db "Any key = start, ESC = stop ", "$"
m_stop: db 13, 10, "Stopped, nothing changed.", 13, 10, "$"
m_saved: db "Written to XMTEST.TXT. Run XMTEST again to repeat the test.", 13, 10, "$"
m_werr: db "Can't write XMTEST.TXT. The results are kept: run XMTEST again.", 13, 10, "$"
fname:  db "XMTEST.TXT", 0
magic:  db "XMTEST01"
t_ok:   db "OK", 0
t_bad:  db "BAD", 0
vdpini: db 0, 80h, 70h, 81h, 0, 82h, 1, 84h, 0, 8Eh, 0, 8Fh     ; value, register: R#0 1 2 4 14 15
vdpini_end:
psgini: db 7, 0BEh, 8, 0, 9, 0, 10, 0, 1, 0                     ; register, value: tone A only
psgini_end:
keychr: db "01234567", "89      ", "      AB", "CDEFGHIJ", "KLMNOPQR", "STUVWXYZ"
trapwant: dd HI + hi_trap - hi_code
bad:    db 0
dotrap: db 0
trap_st: db 0                   ; 0 not tried, 1 tried, 2 trapped
trap_bk: db 0
trap_pc: dd 0
keyold: db 0
hibad:  db 0
page:   db 0                    ; 0 or 4: high byte of the page in the copy
cur:    dw 0
rowp:   dw 0
sp_o:   dw 0
sp_i:   dw 0
sp_sv:  dd 0
val:    dd 0
ints:   dd 0
int_pc: dd 0
int_sp: dd 0
isr_hl: dd 0
loops:  dd 0
outend: dw 0
handle: db 0
werr:   db 0
        assert $ < BUF
        assert hi_end - hi_code < 256
