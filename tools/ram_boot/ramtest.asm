; RAMTEST: tests C-BIOS (RAM_BUILD) on the XRX. RAMBOOT.COM leaves it at 8000h; the BIOS finds its ROM
; header and starts it. It uses only BIOS calls, except to read ports and Z380 registers and to log.
; Everything it prints also goes to linear SRAM (LOG); after RESET, RAMBOOT writes that to RAMBOOT.TXT.
        output "ramtest.bin"
        include "../xm_test/z380.inc"
        include "log.inc"
RDSLT   equ 000Ch
WRSLT   equ 0014h
CALSLT  equ 001Ch
ENASLT  equ 0024h
LDIRMV  equ 0059h
LDIRVM  equ 005Ch
CHGMOD  equ 005Fh
CHGCLR  equ 0062h
GRPPRT  equ 008Dh
WRTPSG  equ 0093h
RDPSG   equ 0096h
CHSNS   equ 009Ch
CHGET   equ 009Fh
CHPUT   equ 00A2h
POSIT   equ 00C6h
EXTROM  equ 015Fh
LINL40  equ 0F3AEh
BDRCLR  equ 0F3EBh
EXBRSA  equ 0FAF8h
GRPACX  equ 0FCB7h
GRPACY  equ 0FCB9h
JIFFY   equ 0FC9Eh
RG9SAV  equ 0FFE8h
SEGCUR  equ 0F558h              ; slot.asm, xrx_cur
VTEST   equ 3C00h               ; VRAM used by the VRAM test, 1 KB
BUF     equ 0C100h
PASSES  equ 4

    MACRO SAY text
        ld hl,.t
        call puts
        jr .e
.t:     db text, 0
.e:
    ENDM
    MACRO CHK want, text        ; compare HL with want and print a line
        ld de,want
        ld bc,.r
        call check
        jr .e
.r:     db text, 0
.e:
    ENDM

        org 8000h
        db "AB"
        dw start, 0, 0, 0, 0, 0, 0

start:  di
        ld hl,0
        ld (bad),hl
        ld (lcur),hl
        LDL_DE LOG              ; the mark, and an empty log
        ld hl,magic
        ld bc,MAGLEN
        ldir
        LDL_DE 0
        ei

; ==== every screen mode, about a second each, with a VRAM test ===================================
        xor a
modes:  ld (mode),a
        add a,2
        ld (BDRCLR),a
        ld a,(mode)
        call CHGMOD
        ld hl,8
        ld (GRPACX),hl
        ld (GRPACY),hl
        ld hl,t_scr             ; its name, on the screen (not in the log)
.name:  ld a,(hl)
        or a
        jr z,.digit
        call modech
        inc hl
        jr .name
.digit: ld a,(mode)
        add a,'0'
        call modech
        ld hl,(JIFFY)
        ld (jif),hl
        ld hl,0
        ld (errs),hl
        ld a,PASSES
.pass:  ld (pass),a
        call vramt
        ld a,(pass)
        dec a
        jr nz,.pass
        ld a,(mode)             ; keep: errors, R#9
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,res
        add hl,de
        ld de,(errs)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(RG9SAV)
        ld (hl),a
        ei
.wait:  halt                    ; until 60 interrupts since the mode began
        ld hl,(JIFFY)
        ld de,(jif)
        or a
        sbc hl,de
        ld de,60
        sbc hl,de
        jr c,.wait
        ld a,(mode)
        inc a
        cp 9
        jp nz,modes

; ==== the results ================================================================================
        ld a,4
        ld (BDRCLR),a
        ld a,40
        ld (LINL40),a
        xor a
        call CHGMOD
        SAY "C-BIOS IN SRAM, XRX TEST 2"
        call crlf
        SAY "MODE VRAM ERR R9"
        ld hl,res
        xor a
.res:   ld (mode),a
        push hl
        and 3                   ; three modes per line
        cp 0
        ld a,(mode)
.m3:    sub 3
        jr nc,.m3
        add a,3
        call z,crlf
        ld a,(mode)
        add a,'0'
        call putc
        ld a,' '
        call putc
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        inc hl
        push hl
        ld a,d
        or e
        ld hl,bad
        jr z,.r1
        inc (hl)
.r1:    ld a,c
        and 18h
        cp 18h
        jr z,.r2
        inc (hl)
.r2:    push bc
        ex de,hl
        call hex16
        ld a,' '
        call putc
        pop bc
        ld a,c
        call hex8
        ld a,' '
        call putc
        call putc
        pop hl
        ld a,(mode)
        inc a
        cp 9
        jr nz,.res
        call crlf
        SAY "CHECK              GOT  WANTED"
        call crlf

        IN0_A 08h               ; the Z380's registers, as chkram set them
        ld h,a
        IN0_A 09h
        ld l,a
        CHK 0000h, "MEMORY WAITS"
        IN0_A 0Eh
        call al
        CHK 00E0h, "I/O WAITS"
        IN0_A 11h
        call al
        CHK 0004h, "I/O CLOCK"
        call cpumode
    IFDEF XM
        CHK 0080h, "EXTENDED MODE"
    ELSE
        CHK 0000h, "EXTENDED MODE"
    ENDIF

        xor a
        ld hl,002Dh
        call RDSLT
        call al
        CHK 0004h, "RDSLT 0 (FLASH)"
        ld a,83h
        ld hl,002Dh
        call RDSLT
        call al
        CHK 0002h, "RDSLT 3-0 (SRAM)"
        ld a,87h
        ld hl,0000h
        call RDSLT
        call al
        CHK 0043h, "RDSLT 3-1 (SUB)"
        ld a,83h
        ld hl,0BF00h
        ld e,0A5h
        call WRSLT
        ld a,(0BF00h)
        call al
        CHK 00A5h, "WRSLT 3-0"

        ld hl,1234h             ; DCOMPR of the flash BIOS: equal, then less
        ld de,1234h
        ld ix,0020h
        ld iy,0
        call CALSLT
        push af
        ld hl,1234h
        ld de,1235h
        ld ix,0020h
        ld iy,0
        call CALSLT
        push af
        pop bc
        pop de
        ld a,e
        and 40h
        ld h,a
        ld a,c
        and 41h
        ld l,a
        CHK 4001h, "CALSLT 0 (FLASH)"
        ld a,41h
        ld ix,callee
        ld iy,8300h
        call CALSLT
        ld h,a
        ld l,b
        CHK 4677h, "CALSLT 3-0"
        ld a,10h
        rst 30h
        db 83h
        dw callee
        ld h,a
        ld l,b
        CHK 1577h, "CALLF 3-0"

        ld hl,4000h             ; page 1 = flash: the same bytes as RDSLT reads?
        xor a
        call ENASLT
        ld bc,4000h             ; B = 64 bytes, C = differences
        ld hl,7000h
.en:    push bc
        xor a
        call RDSLT
        pop bc
        cp (hl)
        jr z,.en1
        inc c
.en1:   inc hl
        djnz .en
        push bc
        ld hl,4000h
        ld a,83h
        call ENASLT
        pop bc
        ld a,c
        call al
        CHK 0000h, "ENASLT 0, PAGE 1"
        in a,(0A8h)
        ld h,a
        ld a,(0FFFFh)
        cpl
        ld l,a
        CHK 0FF00h, "SLOTS AS BEFORE"
        ld a,(0F38Bh)
        ld h,a
        ld a,(0F399h)
        ld l,a
        CHK 0C9E9h, "F38B, F399"

        ld a,1                  ; S#1 through the Sub-ROM: the V9958 says 2
        ld ix,0131h
        call EXTROM
        and 3Eh
        call al
        CHK 0004h, "EXTROM, VDP ID"
        ld a,1
        ld ix,0131h
        ld iy,(EXBRSA - 1)
        call CALSLT
        and 3Eh
        call al
        CHK 0004h, "CALSLT EXBRSA"
        ld a,(SEGCUR)
        call al
        CHK 0003h, "PAGE 0 SEGMENT"

        ei
        halt
        ld hl,(JIFFY)
        push hl
        ld b,60
.h:     halt
        djnz .h
        ld hl,(JIFFY)
        pop de
        or a
        sbc hl,de
        CHK 003Ch, "60 INTERRUPTS"
        ld a,2
        ld e,5Ah
        call WRTPSG
        ld a,2
        call RDPSG
        call al
        CHK 005Ah, "PSG REGISTER"

        ld a,(bad)
        or a
        jr nz,.bad
        SAY "ALL OK"
        jr .live
.bad:   call hex8
        SAY " BAD"

; ==== live: counters, keyboard, tone, VRAM test ===================================================
.live:  SAY " - NOW LIVE. TYPE: KEY + TONE"
        call crlf
        ld hl,(lcur)            ; each pass logs over the one before
        ld (llive),hl
        ld hl,0
        ld (loops),hl
        ld (errs),hl
        ld a,7                  ; tone A only
        ld e,0BEh
        call WRTPSG
live:   ld hl,(llive)
        ld (lcur),hl
        ld hl,0118h             ; column 1, row 24 (H, L)
        call POSIT
        SAY "T "
        ld hl,(JIFFY)
        call hex16
        SAY " LOOP "
        ld hl,(loops)
        inc hl
        ld (loops),hl
        call hex16
        SAY " ERR "
        ld hl,(errs)
        call hex16
        SAY " KEY "
        ld a,(key)
        call hex8
        call cpumode            ; read again in each pass
        ld a,l
        or a
        jr z,.native
        SAY " XM"
        jr .mode
.native: SAY " NATIVE"
.mode:  call vramt
        ei
        ld hl,(JIFFY)           ; the tone ends after 10 interrupts
        ld de,(jif)
        or a
        sbc hl,de
        ld de,10
        sbc hl,de
        ld e,0
        ld a,8
        call nc,WRTPSG
        call CHSNS
        jp z,live
        call CHGET
        ld (key),a
        cpl
        ld e,a
        xor a
        call WRTPSG
        ld a,1
        ld e,0
        call WRTPSG
        ld a,8
        ld e,12
        call WRTPSG
        ld hl,(JIFFY)
        ld (jif),hl
        jp live

; ==== tools =======================================================================================
callee: add a,5
        ld b,77h
        ret

cpumode: LDCTL_HL_SR             ; HL = 80h in Extended mode, 0 in Native mode
        ld a,l
        and 80h
        ld l,a
        ld h,0
        ret

al:     ld l,a
        ld h,0
        ret

; 1 KB of the BIOS plus the pass count to VRAM and back; errs += bytes that differ
vramt:  ld hl,seed
        inc (hl)
        ld a,(hl)
        ld hl,1000h
        ld de,BUF
        ld bc,400h
.f:     push af
        xor (hl)
        ld (de),a
        pop af
        inc hl
        inc de
        dec c
        jr nz,.f
        djnz .f
        ld hl,BUF
        ld de,VTEST
        ld bc,400h
        call LDIRVM
        ld hl,VTEST
        ld de,BUF + 400h
        ld bc,400h
        call LDIRMV
        ld hl,BUF
        ld de,BUF + 400h
        ld bc,400h
.c:     ld a,(de)
        cp (hl)
        jr z,.ok
        push hl
        ld hl,(errs)
        inc hl
        ld (errs),hl
        pop hl
.ok:    inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.c
        ret

modech: push hl                 ; a character in the mode's own way
        ld b,a
        ld a,(mode)
        cp 2
        ld a,b
        jr c,.txt
        call GRPPRT
        pop hl
        ret
.txt:   call CHPUT
        pop hl
        ret

; HL = got, DE = wanted, BC = name
check:  push hl
        push de
        ld h,b
        ld l,c
        ld b,19
.n:     ld a,(hl)               ; the name, 19 columns
        or a
        jr z,.sp
        inc hl
        jr .out
.sp:    ld a,' '
.out:   push bc
        call putc
        pop bc
        djnz .n
        pop de
        pop hl
        push hl
        push de
        call hex16
        ld a,' '
        call putc
        pop hl
        push hl
        call hex16
        ld a,' '
        call putc
        pop de
        pop hl
        or a
        sbc hl,de
        ld hl,t_ok
        jr z,.r
        ld hl,bad
        inc (hl)
        ld hl,t_bad
.r:     call puts
crlf:   ld a,13
        call putc
        ld a,10
        jr putc

puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts
hex16:  ld a,h
        call hex8
        ld a,l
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
; to the screen and to the log. Keeps HL, DE, BC. The BIOS's interrupt routine must never see a
; register with a dirty upper half (it would reach linear memory), so it stays off meanwhile.
putc:   push hl
        push de
        push bc
        call CHPUT
        ld c,a
        di
        LDL_HL LOG + MAGLEN + 2
        LDL_DE 0
        ld de,(lcur)
        add hl,de               ; Native: 16 bits, the upper half stays
        ld (hl),c
        inc de
        ld (lcur),de
        LDL_HL LOG + MAGLEN
        ld (hl),e
        inc hl
        ld (hl),d
        LDL_HL 0
        ei
        ld a,c
        pop bc
        pop de
        pop hl
        ret

magic:  LOGMAGIC
t_scr:  db "SCREEN ", 0
t_ok:   db "OK", 0
t_bad:  db "BAD", 0
end_:
        ASSERT $ <= 8C00h
        OUTEND

; variables, page 3
        org 0C000h
lcur:   ds 2
llive:  ds 2
bad:    ds 2
errs:   ds 2
loops:  ds 2
jif:    ds 2
mode:   ds 1
pass:   ds 1
seed:   ds 1
key:    ds 1
res:    ds 36
