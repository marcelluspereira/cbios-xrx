; The program XMBOOT.COM starts: C-BIOS at work in the Z380's Extended mode. A clock from the interrupt, the
; keyboard, all screen modes, a memory test (memtest.inc), and two deliberate crashes for the BIOS's crash screen.
        output "xmdemo.bin"
        include "../xm_test/z380.inc"
CHSNS   equ 009Ch
CHGET   equ 009Fh
CHPUT   equ 00A2h
POSIT   equ 00C6h
CHGMOD  equ 005Fh
GRPPRT  equ 008Dh
BIGFIL  equ 016Bh
FORCLR  equ 0F3E9h
LINL40  equ 0F3AEh
RG9SAV  equ 0FFE8h
GRPACX  equ 0FCB7h
JIFFY   equ 0FC9Eh
HIGH_   equ 040000h             ; above the first 64 KB

    MACRO SAY text
        ld hl,.t
        call puts
        jr .e
.t:     db text, 0
.e:
    ENDM
    MACRO AT row, col
        ld hl,col * 256 + row
        call POSIT
    ENDM

        org 8000h
        db "AB"
        dw start, 0, 0, 0, 0, 0, 0

start:  ei
        ld hl,(JIFFY)
        ld (last),hl
        ld hl,0
        ld (time),hl
        ld (time + 1),hl
        ld (n),hl
screen: call text
        ld hl,page
        call puts
        LDCTL_HL_SR             ; the mode, from the CPU itself
        ld a,l
        and 80h
        ld l,a
        ld h,0
        jr z,.native
        AT 3,1
        SAY "CPU: EXTENDED MODE"
        jr .m
.native: AT 3,1
        SAY "CPU: NATIVE MODE (WRONG)"
.m:     ld hl,0110h             ; the typing area: rows 16-23
        ld (cur),hl
        call show

loop:   call clock
        call c,show
        call CHSNS
        jr z,loop
        call CHGET
        cp 27
        ret z                   ; back to the BIOS: "Program ended"
        cp '1'
        jr z,modes
        cp '2'
        jp z,crash
        cp '3'
        jp z,crash_high
        cp '4'
        jp z,memtest
        cp '9'
        jp z,crash_sub
        cp 13
        jr z,.nl
        cp ' '
        jr c,loop
        push af
        ld hl,(cur)
        call POSIT
        pop af
        call CHPUT
        ld hl,cur + 1           ; column
        inc (hl)
        ld a,(hl)
        cp 40
        jr c,loop
.nl:    ld hl,(cur)
        ld h,1
        inc l
        ld a,l
        cp 24
        jr c,.row
        ld l,16
.row:   ld (cur),hl
        call POSIT              ; an empty row
        ld a,27
        call CHPUT
        ld a,'K'
        call CHPUT
        jr loop

; ---- all screen modes, about 2 seconds each ----
modes:  xor a
.m:     ld (mode),a
        cp 2
        jr nc,.set
        ld a,40
        ld (LINL40),a
        ld a,(mode)
.set:   call CHGMOD
        ld a,(mode)
        cp 2
        jr nc,.graph
        SAY "SCREEN "
        ld a,(mode)
        add a,'0'
        call CHPUT
        jr .wait
.graph: ld hl,bars - 8          ; 8 bars with BIGFIL
        ld a,(mode)
        ld de,4
.b:     add hl,de
        add hl,de
        dec a
        cp 1
        jr nz,.b
        ld e,(hl)               ; first address
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)               ; bytes in a bar
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)               ; first value
        ld (value),a
        inc hl
        ld a,(hl)               ; step
        ld (step),a
        ex de,hl
        ld a,8
.bar:   push af
        push hl
        push bc
        ld a,(value)
        call BIGFIL
        ld hl,step
        ld a,(value)
        add a,(hl)
        ld (value),a
        pop bc
        pop hl
        ADDW_HL_BC              ; 16 bits: ADD HL would carry into bit 16
        pop af
        dec a
        jr nz,.bar
        ld hl,8
        ld (GRPACX),hl
        ld (GRPACX + 2),hl
        ld hl,name
.g:     ld a,(hl)
        or a
        jr z,.num
        call GRPPRT
        inc hl
        jr .g
.num:   ld a,(mode)
        add a,'0'
        call GRPPRT
.wait:  ld b,120
.w:     halt
        push bc
        call clock
        pop bc
        djnz .w
        ld a,(mode)
        inc a
        cp 9
        jp c,.m
        call kilbuf
        jp screen

; ---- crashes: the BIOS must show these registers ----
crash:  call regs
crash_at: db 0EDh,077h          ; not an instruction of the Z380
        jr $

crash_high: ld hl,upper
        LDL_DE HIGH_
        ld bc,upper_end - upper
        ldir
        call regs
        DDIR_IB
        db 0C3h                 ; JP 040000h
        dw HIGH_ & 0FFFFh
        db HIGH_ >> 16
upper:   SETC_LW                 ; in Long Word mode, with 32 bits in the registers
        LDL_HL 12345678h
        LDL_DE 9ABCDEF0h
        db 0EDh,077h
upper_end:

crash_sub: di                   ; not in the menu: with the Sub-ROM in page 0, and
        xor a                   ; a black palette, which the BIOS must repair
        out (99h),a
        ld a,90h
        out (99h),a
        ld b,32
        xor a
.p:     out (9Ah),a
        djnz .p
        call regs
        ld a,15
        out (0FCh),a
        in a,(0A8h)
        db 0EDh,077h
        jr $

regs:   ld bc,1111h
        ld de,2222h
        ld hl,3333h
        ld ix,4444h
        ld iy,5555h
        ret

; ---- the clock: JIFFY, 60 (or 50) interrupts a second ----
; CF = a new second
clock:  ld hl,(JIFFY)
        ld de,(last)
        or a
        sbc hl,de               ; (16 bits in both modes)
        ld a,(RG9SAV)
        and 2
        ld de,60
        jr z,.hz
        ld e,50
.hz:    or a
        sbc hl,de
        ccf
        ret nc
        ld hl,(last)
        ADDW_HL_DE
        ld (last),hl
        ld hl,time + 2          ; seconds, minutes, hours in BCD
        ld b,2
.t:     ld a,(hl)
        add a,1
        daa
        ld (hl),a
        cp 60h
        jr c,.new
        ld (hl),0
        dec hl
        djnz .t
        ld a,(hl)
        add a,1
        daa
        ld (hl),a
.new:   scf
        ret

show:   AT 4,1
        SAY "RUNNING "
        ld a,(time)
        call hex8
        ld a,':'
        call CHPUT
        ld a,(time + 1)
        call hex8
        ld a,':'
        call CHPUT
        ld a,(time + 2)
        call hex8
        SAY "  INTERRUPTS "
        ld hl,(JIFFY)
        ld a,h
        push hl
        call hex8
        pop hl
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
        jp CHPUT

text:   ld a,15
        ld (FORCLR),a
        ld a,4
        ld (FORCLR + 1),a
        ld (FORCLR + 2),a
        ld a,40
        ld (LINL40),a
        xor a
        jp CHGMOD
kilbuf: jp 0156h
puts:   ld a,(hl)
        or a
        ret z
        call CHPUT
        inc hl
        jr puts

page:   db "C-BIOS IN EXTENDED MODE", 13, 10, 13, 10, 13, 10, 13, 10, 13, 10
        db "1   ALL SCREEN MODES (20 SECONDS)", 13, 10
        db "2   CRASH IN THE FIRST 64 KB", 13, 10
        db "3   CRASH ABOVE 64 KB", 13, 10
        db "4   MEMORY TEST (ABOUT A MINUTE)", 13, 10
        db "ESC END THE PROGRAM", 13, 10
        db "AFTER 2, 3 OR ESC: ONLY RESET.", 13, 10, 13, 10
        db "TYPE HERE:", 0
name:   db "SCREEN ", 0
        include "../../tools/xmboot/memtest.inc"
; for SCREEN 2-8: address, length of a bar, first value, step, 2 not used
bars:   dw 2000h + 256 * 4, 256: db 14h, 11h: dw 0      ; colours of the characters
        dw 0, 192: db 12h, 11h: dw 0
        dw 2000h + 256 * 4, 256: db 14h, 11h: dw 0
        dw 128 * 32, 128 * 16: db 22h, 11h: dw 0
        dw 128 * 32, 128 * 16: db 00h, 55h: dw 0
        dw 256 * 32, 256 * 16: db 22h, 11h: dw 0
        dw 256 * 32, 256 * 16: db 03h, 24h: dw 0
        ASSERT $ <= 8C00h
        OUTEND

        org 0C000h
last:   ds 2
time:   ds 3                    ; hours, minutes, seconds
        ds 1
cur:    ds 2
mode:   ds 1
value:  ds 1
step:   ds 1
n:      ds 1                    ; memtest.inc
        ds 1                    ; (0: LD HL,(n))
count:  ds 1
cnt:    ds 1
inv:    ds 1
fn:     ds 2
ptr:    ds 4
len:    ds 2
errs:   ds 2
eadr:   ds 4
eread:  ds 1
ewrote: ds 1
