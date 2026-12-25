; BIOSTEST.ROM: a cartridge that tests the slot calls, the screen modes, the interrupt and the keyboard
; of a C-BIOS build. Results at E000h; run.sh reads them. Assemble with pasmo.
OUTB     equ 0E000h
        org 4000h
        db "AB"
        dw init,0,0,0,0,0,0
rec:    ld hl,(OUTB+20h)         ; append A to the results
        ld (hl),a
        inc hl
        ld (OUTB+20h),hl
        ret
init:   ld hl,OUTB
        ld (OUTB+20h),hl
        ld hl,6                 ; 0: RDSLT, main ROM -> 98
        ld a,0
        call 000Ch
        call rec
        ld hl,0                 ; 1,2: RDSLT, expanded slot 3-1 -> 43 44 (Sub-ROM "CD")
        ld a,87h
        call 000Ch
        call rec
        ld hl,1
        ld a,87h
        call 000Ch
        call rec
        ld hl,code              ; code into page 0 of slot 3-0 with WRSLT
        ld de,1000h
        ld b,code_end-code
wr:     push bc
        push de
        push hl
        ld a,(hl)
        ex de,hl
        ld e,a
        ld a,83h
        call 0014h
        pop hl
        pop de
        pop bc
        inc hl
        inc de
        djnz wr
        ld hl,1000h             ; 3: read back -> C6
        ld a,83h
        call 000Ch
        call rec
        ld a,41h                ; 4,5: CALSLT to it -> 46, and B -> 77
        ld ix,1000h
        ld iy,8300h
        call 001Ch
        push bc
        call rec
        pop bc
        ld a,b
        call rec
        ld hl,8000h             ; 6: ENASLT, page 2 = slot 3-0, write and read -> A5
        ld a,83h
        call 0024h
        ld a,0A5h
        ld (8000h),a
        ld a,(8000h)
        call rec
        rst 30h                 ; 7: CALLF -> 15
        db 83h
        dw 1000h
        call rec
        ei
        ld hl,(0FC9Eh)          ; 8: 20 interrupts later JIFFY is 20 higher -> 14
        push hl
        ld b,20
w:      halt
        djnz w
        ld hl,(0FC9Eh)
        pop de
        or a
        sbc hl,de
        ld a,l
        call rec
        in a,(0A8h)             ; 9,10: the slots must be as before
        call rec
        ld a,(0FFFFh)
        cpl
        call rec
        ld a,0EEh
        call rec
        xor a                   ; every screen mode for 30 frames; E030 = mode + 1
modes:  push af
        call 005Fh
        pop af
        push af
        ld c,a
        ld b,0
        ld hl,OUTB+40h
        add hl,bc
        ld a,(0FFE8h)           ; RG9SAV
        ld (hl),a
        ei
        ld b,10
w1:     halt
        djnz w1
        pop af
        push af
        inc a
        ld (OUTB+30h),a
        ld b,30
w2:     halt
        djnz w2
        xor a
        ld (OUTB+30h),a
        pop af
        inc a
        cp 9
        jr nz,modes
        xor a
        call 005Fh
        ld hl,msg
pr:     ld a,(hl)
        or a
        jr z,key
        call 00A2h
        inc hl
        jr pr
key:    ld a,99h
        ld (OUTB+31h),a
loop:   call 009Fh              ; CHGET, echo
        call 00A2h
        ld (OUTB+32h),a
        jr loop
code:   add a,5
        ld b,77h
        ret
code_end:
msg:    db "Slots, modes, interrupt: done.",13,10,"Key: ",0
        ds 8000h-$,0FFh
