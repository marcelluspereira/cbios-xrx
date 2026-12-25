; RAMBOOT.COM: start C-BIOS (make.bat pasmo xrxram) in the XRX's SRAM, from Nextor. Nothing is flashed.
; One way: RESET brings the flash BIOS and Nextor back. Run it again then: it writes the test's log to
; RAMBOOT.TXT. build.ps1 joins this file (0100h-05FFh), the main BIOS, the Sub-ROM, the test and a sum.
;
; SRAM used: mapper segments 0-3 and 15, linear 3F0000h (the copy) and 3E0000h (the log). The RAM disk
; (100000h-267FFFh) is left alone.
        output "ramboot.bin"
        include "../xm_test/z380.inc"
        include "log.inc"
BDOS    equ 0005h
TXT     equ 1000h               ; (report: over the image, not needed then)

        org 0100h
        ld de,m_title
        call msg
        call machine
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

.new:   call imgsum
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
        jp go
msg:    ld c,09h
        jp BDOS

        include "start.inc"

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
m_warn: db "This leaves Nextor. To come back: RESET.", 13, 10, "Any key: go on. ESC: stop.", 13, 10, "$"
m_stop: db "Stopped.", 13, 10, "$"
m_saved: db 13, 10, "Written to RAMBOOT.TXT", 13, 10, "$"
m_werr: db 13, 10, "Can't write RAMBOOT.TXT. Try again.", 13, 10, "$"
m_name: db "RAMBOOT.TXT", 0
magic:  LOGMAGIC
buf:    ds 8
        ASSERT $ <= IMG
        ds IMG - $
