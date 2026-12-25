; RAMBOOT.COM: start C-BIOS (make.bat pasmo xrxram) in the XRX's SRAM, from Nextor. Nothing is flashed.
; One way: RESET brings the flash BIOS and Nextor back. Run it again then: it writes the test's log to
; RAMBOOT.TXT. build.ps1 joins this file (0100h-05FFh), the main BIOS, the Sub-ROM, the test and a sum.
;
; SRAM used: mapper segments 0-3 and 15, linear 3D0000h (the copy) and 3E0000h (the log). The RAM disk
; (100000h-267FFFh) is left alone.
        output "ramboot.bin"
        include "../xm_test/z380.inc"
        include "log.inc"
BDOS    equ 0005h
RDSLT   equ 000Ch
EXPTBL  equ 0FCC1h
IMG     equ 0600h               ; main 8000h, sub 4000h, test 0C00h, sum 2
IMGLEN  equ 0CC00h
COPY    equ 3D0000h
STUB    equ 0D300h              ; the last step runs in page 3
TXT     equ 1000h               ; (report: over the image, not needed then)

        org 0100h
        ld de,m_title
        call msg
        ld a,(EXPTBL)
        ld hl,002Dh
        call RDSLT              ; 4 only on the XRX's flash BIOS
        ei
        cp 4
        ld de,m_noxrx
        jp nz,msg

        LDL_HL LOG              ; a log of an earlier run?
        ld de,TXT
        ld bc,8
        di
        push de
        ld de,buf
        ldir
        pop de
        LDL_HL 0
        ei
        ld hl,buf
        ld de,magic
        ld b,MAGLEN
.m:     ld a,(de)
        cp (hl)
        jr nz,.new
        inc hl
        inc de
        djnz .m
        jp report

.new:   ld hl,IMG               ; the sum of the image, as read from the card
        ld bc,IMGLEN
        ld de,0
.s:     ld a,(hl)
        add a,e
        ld e,a
        jr nc,.s1
        inc d
.s1:    inc hl
        dec bc
        ld a,b
        or c
        jr nz,.s
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        sbc hl,de               ; (carry is 0)
        ld de,m_sum
        jp nz,msg

        ld de,m_warn
        call msg
        ld c,08h
        call BDOS
        cp 27
        ld de,m_stop
        jp z,msg
        ld bc,0FF5Fh            ; flush all drives: DOS does not come back
        ld d,0
        call BDOS
        jr go
msg:    ld c,09h
        jp BDOS

; ---- from here on Nextor is gone ----
go:     di
        im 1
        ld hl,IMG
        LDL_DE COPY
        ld bc,IMGLEN
        ldir
        LDL_DE 0
        ld hl,stub
        ld de,STUB
        ld bc,stub_end - stub
        ldir
        in a,(99h)              ; the VDP as after a reset (R#9 stays: it holds the video timing)
        ld hl,vdpini
        ld b,(vdpini_end - vdpini) / 2
.v:     ld a,(hl)
        out (99h),a
        inc hl
        ld a,(hl)
        out (99h),a
        inc hl
        djnz .v
        jp STUB

vdpini: db 0,8Fh, 0,80h, 0,81h, 0,0AEh, 0,8Ah, 0,8Bh, 0,8Dh, 0,8Eh, 0,90h, 0,91h, 0,92h, 0,97h
        db 0,99h, 0,9Ah, 0,9Bh
vdpini_end:

; ---- copied to STUB, only relative jumps inside; no stack ----
stub:   ld a,0FFh               ; all pages: slot 3-0
        out (0A8h),a
        in a,(0A8h)
        xor a
        ld (0FFFFh),a
        ld a,3                  ; the segments of the BIOS
        out (0FCh),a
        ld a,15                 ; the Sub-ROM's, in page 1 for the copy
        out (0FDh),a
        ld a,1
        out (0FEh),a
        in a,(0A8h)
        LDL_HL COPY + 8000h
        ld de,4000h
        ld bc,4000h
        ldir
        LDL_HL COPY + 8000h     ; read back
        ld de,4000h
        ld bc,4000h
.c1:    ld a,(de)
        cp (hl)
        jr nz,.bad
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.c1
        jr .main
.bad:   ld a,8                  ; the copy is wrong: a red screen
        out (99h),a
        ld a,87h
        out (99h),a
.stop:  jr .stop
.main:
        ld a,2
        out (0FDh),a
        in a,(0A8h)
        LDL_HL COPY + 0C000h    ; the test, to 8000h
        ld de,8000h
        ld bc,0C00h
        ldir
        LDL_HL COPY             ; the main BIOS, to 0000h
        ld de,0
        ld bc,8000h
        ldir
        LDL_HL COPY
        ld de,0
        ld bc,8000h
.c2:    ld a,(de)
        cp (hl)
        jr nz,.bad
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.c2
        LDL_BC 0                ; clean upper halves for the BIOS
        LDL_DE 0
        LDL_HL 0
        LDL_IX 0
        LDL_IY 0
        exx
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        LDL_SP 0F300h
        jp 0
stub_end:

; ---- after RESET: the log to RAMBOOT.TXT and to the screen ----
report: di
        LDL_HL LOG + MAGLEN
        ld de,buf
        ld bc,2
        ldir
        ld bc,(buf)
        ld a,b
        cp 10h                  ; not above 4 KB
        jr c,.len
        ld bc,1000h
        ld (buf),bc
.len:   ld a,b
        or c
        ld de,TXT
        jr z,.none
        ldir
.none:  LDL_HL 0
        ei
        ld de,TXT
        ld hl,(buf)
        ld bc,0149h             ; to the console
        call BDOS
        ld de,m_name
        ld bc,0044h
        xor a
        call BDOS
        or a
        jr nz,.err
        push bc
        ld de,TXT
        ld hl,(buf)
        ld c,49h
        call BDOS
        pop bc
        push af
        ld c,45h
        call BDOS
        pop hl
        or h
        jr nz,.err
        di
        LDL_HL LOG              ; written: the next run starts the BIOS again
        ld (hl),0
        LDL_HL 0
        ei
        ld de,m_saved
        jp msg
.err:   ld de,m_werr
        jp msg

m_title: db "RAMBOOT 1 - C-BIOS in the XRX's SRAM", 13, 10, "$"
m_noxrx: db "Not an XRX (no 4 at 002Dh). Stopped.", 13, 10, "$"
m_sum:  db "The file was read wrong. Stopped.", 13, 10, "$"
m_warn: db "This leaves Nextor. To come back: RESET.", 13, 10, "Any key: go on. ESC: stop.", 13, 10, "$"
m_stop: db "Stopped.", 13, 10, "$"
m_saved: db 13, 10, "Written to RAMBOOT.TXT", 13, 10, "$"
m_werr: db 13, 10, "Can't write RAMBOOT.TXT. Try again.", 13, 10, "$"
m_name: db "RAMBOOT.TXT", 0
magic:  LOGMAGIC
buf:    ds 8
        ASSERT $ <= IMG
        ds IMG - $
