; For RAMBOOT and XMBOOT: check the machine and the file, then replace Nextor by the BIOS in the .COM.
RDSLT   equ 000Ch
EXPTBL  equ 0FCC1h
IMGLEN  equ 0CC00h              ; the image: main 8000h, sub 4000h, program 0C00h
COPY    equ 3F0000h
    IFNDEF PACKED
IMG     equ 0600h               ; the image, then its sum (2)
    ELSE
; Packed (build.ps1 -Pack), at IMG: length of all this (2); 204 flags, 1 = a page of 256 equal bytes; 204 values of these;
; the other pages; then the sum (2).
PAGES   equ IMGLEN / 256
    ENDIF
STUB    equ 0D300h              ; the last step runs in page 3

; Z = fine; else DE = the message
checks: call machine
        ret nz
        jr imgsum

machine: ld a,(EXPTBL)
        ld hl,002Dh
        call RDSLT              ; 4 only on the XRX's flash BIOS
        ei
        cp 4
        ld de,m_noxrx
        ret

imgsum: ld hl,IMG               ; the sum of the image, as read from the card
    IFNDEF PACKED
        ld bc,IMGLEN
    ELSE
        ld bc,(IMG)
    ENDIF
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
        ret

m_noxrx: db "Not an XRX (no 4 at 002Dh). Stopped.", 13, 10, "$"
m_sum:  db "The file was read wrong. Stopped.", 13, 10, "$"

; ---- from here on Nextor is gone ----
go:     di
        im 1
    IFNDEF PACKED
        ld hl,IMG
        LDL_DE COPY
        ld bc,IMGLEN
        ldir
        LDL_DE 0
    ELSE
        LDL_DE COPY
        ld hl,IMG + 2 + 2 * PAGES
        exx
        LDL_HL IMG + 2          ; (the alternate upper halves can hold anything)
        LDL_DE PAGES
        ld b,PAGES
.page:  ld a,(hl)
        or a
        push hl
        add hl,de               ; (keeps Z)
        ld a,(hl)
        pop hl
        inc hl                  ; (keeps Z)
        exx
        ld bc,256
        jr nz,.fill
        ldir
        jr .next
.fill:  ld b,c                  ; 0 = 256 times
.f:     ld (de),a
        inc de
        djnz .f
.next:  exx
        djnz .page
        exx
        LDL_DE 0
        call patch
    ENDIF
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
