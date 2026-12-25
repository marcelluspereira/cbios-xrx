; XMBOOT.COM: start the Extended mode C-BIOS (make.bat pasmo xm) in the XRX's SRAM, from Nextor, and with it the
; program at 8000h (xmdemo.asm for now). Nothing is flashed. One way: RESET brings the flash BIOS and Nextor back.
; build.ps1 joins this file (0100h-05FFh), the main BIOS, the Sub-ROM, the program and a sum.
;
; SRAM used: mapper segments 0-3 and 15, linear 3D0000h (the copy). The RAM disk (100000h-267FFFh) is left alone.
        output "xmboot.bin"
        include "../xm_test/z380.inc"
BDOS    equ 0005h

        org 0100h
        ld de,m_title
        call msg
        call checks
        jp nz,msg
        ld de,m_warn
        call msg
.key:   ld c,08h                ; no echo; only Y goes on
        call BDOS
        and 0DFh
        cp 'Y'
        ld de,m_stop
        jp nz,msg
        ld de,m_yes
        call msg
        ld bc,0FF5Fh            ; flush all drives: DOS does not come back
        ld d,0
        call BDOS
        jp go
msg:    ld c,09h
        jp BDOS

        include "../ram_boot/start.inc"

m_title: db "XMBOOT 1 - C-BIOS in the Z380's Extended mode", 13, 10, 13, 10, "$"
m_warn: db "This program runs in Extended mode.", 13, 10
        db "Nextor stops now. To return to it, press RESET.", 13, 10, 13, 10
        db "Continue (Y/N)? $"
m_yes:  db "Y", 13, 10, "$"
m_stop: db "N", 13, 10, "Nothing was changed.", 13, 10, "$"
        ASSERT $ <= IMG
        ds IMG - $
