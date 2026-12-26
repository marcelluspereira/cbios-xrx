; XMBOOT.COM: start the Extended mode C-BIOS (make.bat pasmo xm) in the XRX's SRAM, from Nextor, and with it a
; program. Nothing is flashed. One way: RESET brings the flash BIOS and Nextor back.
;   XMBOOT              the demonstration inside this file (xmdemo.asm, at 8000h)
;   XMBOOT GAME.XMX      a program file: made by tools/xm_sdk/xmpack.ps1, see doc/xm-programs.md
; build.ps1 joins this file, the packed BIOS and demonstration, and a sum.
;
; SRAM used: mapper segments 0-3 and 15, linear 3F0000h (the copy), and what the program file asks for.
        output "xmboot.bin"
        include "../xm_test/z380.inc"
        DEFINE PACKED
BDOS    equ 0005h
IMG     equ 0D00h               ; the packed image
BUFR    equ 8000h               ; 16 KB
LOW_    equ 04h                 ; programs load from 040000h ...
TOP_    equ 3Fh                 ; ... to below 3F0000h
RDISK   equ 100000h             ; the RAM disk, to 267FFFh

        org 0100h
        ld de,m_title
        call msg
        call checks
        jp nz,msg
        call args               ; Z = no file
        jr z,.ask
        call open
        jp nz,msg
        ld hl,(hdr + 12)        ; does it reach the RAM disk? (100000h itself is the first address after it)
        ld a,h
        or l
        ld a,(hdr + 14)
        jr nz,.disk
        dec a
.disk:
        cp RDISK >> 16
        jr c,.ask
        call on_rdisk
        ld de,m_onrd
        jp z,msg
        ld a,1
        ld (erase),a
.ask:   ld de,m_warn
        call msg
        ld a,(erase)
        or a
        ld de,m_erase
        call nz,msg
        ld de,m_cont
        call msg
        ld c,08h                ; no echo; only Y goes on
        call BDOS
        and 0DFh
        cp 'Y'
        ld de,m_stop
        jp nz,msg
        ld de,m_yes
        call msg
        ld bc,0FF5Fh            ; write what Nextor still holds, for all drives. Before loading: a RAM disk sector
        ld d,0                  ; written later would go over the program
        call BDOS
        ld a,(isfile)
        or a
        jp z,go
        call load
        jp z,go
        call msg
        ld a,(erase)
        or a
        ld de,m_lost
        jp nz,msg
        ret
msg:    ld c,09h
        jp BDOS

; ---- the file name: the first word of the command line. Z = none ----
args:   ld hl,80h
        ld b,(hl)
        inc b
        ld de,name
.skip:  inc hl
        dec b
        ret z
        ld a,(hl)
        cp ' '
        jr z,.skip
.copy:  ld (de),a
        inc de
        inc hl
        dec b
        jr z,.end
        ld a,(hl)
        cp ' ' + 1
        jr nc,.copy
.end:   xor a
        ld (de),a
        inc a
        ld (isfile),a
        ret                     ; NZ

; ---- open the file and check its header. NZ: DE = the message ----
open:   ld de,name
        ld a,1                  ; read only
        ld c,43h
        call BDOS
        or a
        ld de,m_open
        ret nz
        ld a,b
        ld (handle),a
        ld de,hdr
        ld hl,128
        call read
        ld de,m_kind
        ret nz
        ld hl,hdr
        ld de,m_magic
        ld b,4
.m:     ld a,(de)
        cp (hl)
        jp nz,.kind
        inc de
        inc hl
        djnz .m
        ld hl,hdr + 4           ; the start address
        call inside
        jr c,.range
        ld a,(hdr + 15)         ; the last address used: up to 400000h
        or a
        jr nz,.range
        ld a,(hdr + 14)
        cp 40h
        jr c,.top
        jr nz,.range
        ld hl,(hdr + 12)
        ld a,h
        or l
        jr nz,.range
.top:
        ld a,(hdr + 10)
        or a
        jr z,.kind
        cp 9
        jr nc,.kind
        ld b,a
        ld hl,hdr + 16
.b:     push bc
        call inside
        jr c,.range1
        push hl                 ; end = address + length
        ld de,end_
        ld b,4
        or a
.add:   ld a,(hl)
        push hl
        inc hl
        inc hl
        inc hl
        inc hl
        adc a,(hl)
        pop hl
        ld (de),a
        inc hl
        inc de
        djnz .add
        pop hl
        ld a,(end_ + 3)
        or a
        jr nz,.range1
        ld a,(end_ + 2)
        ld e,a
        ld a,(hdr + 14)         ; not above the last address used, or the warning would be missing
        cp e
        jr c,.range1
        ld a,e
        cp TOP_
        jr c,.fits
        jr nz,.range1
        ld de,(end_)
        ld a,d
        or e
        jr nz,.range1
.fits:  ld a,(hl)               ; even address and length
        ld de,4
        add hl,de
        or (hl)
        rrca
        jr c,.range1
        add hl,de
        pop bc
        djnz .b
        xor a
        ret
.range1: pop bc
.range: ld de,m_range
        or 1
        ret
.kind:  ld de,m_kind
        or 1
        ret

; CF = the address at (HL) is not one a program can load to. Keeps HL.
inside: push hl
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        inc h
        dec h
        pop hl
        scf
        ret nz
        cp LOW_
        ret c
        cp TOP_
        ccf
        ret

; HL bytes of the file to DE; NZ = error or fewer
read:   ld (want),hl
        ld a,(handle)
        ld b,a
        ld c,48h
        call BDOS
        or a
        ret nz
        ld de,(want)
        or a
        sbc hl,de
        ret

; ---- is the file on the RAM disk? Then the first sector of its drive is at 100000h. Z = yes ----
on_rdisk: ld a,(name + 1)
        cp ':'
        jr nz,.cur
        ld a,(name)
        and 0DFh
        sub 'A'
        jr .drv
.cur:   ld c,19h
        call BDOS
.drv:   push af
        ld de,BUFR
        ld c,1Ah
        call BDOS
        pop af
        ld b,1
        ld de,0
        ld hl,0
        ld c,73h                ; _RDDRV
        call BDOS
        or a
        ret nz                  ; (not readable as a drive: the sum protects us)
        di
        LDL_HL RDISK
        ld de,BUFR
        ld bc,512
.c:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.c
.no:    LDL_HL 0
        ei
        ret

; ---- load all blocks. NZ: DE = the message ----
load:   ld hl,hdr + 16
        ld (entry),hl
.block: ld hl,(entry)
        ld de,dst
        ld bc,8
        ldir                    ; dst, left
        ld (entry),hl
.more:  ld hl,(left)
        ld a,(left + 2)
        or h
        or l
        jr z,.next
        ld bc,4000h             ; the smallest of: 16 KB, what is left, what fits below the next 64 KB
        ld a,(left + 2)
        or a
        call z,smaller
        ld hl,0
        ld de,(dst)
        or a
        sbc hl,de               ; 0 = a whole 64 KB
        call nz,smaller
        ld (part),bc
        ld h,b
        ld l,c
        ld de,BUFR
        call read
        ld de,m_read
        ret nz
        call addsum
        call store
        ld hl,(left)
        ld de,(part)
        or a
        sbc hl,de
        ld (left),hl
        jr nc,.l1
        ld hl,left + 2
        dec (hl)
.l1:    ld hl,(dst)
        add hl,de
        ld (dst),hl
        jr nc,.l2
        ld hl,dst + 2
        inc (hl)
.l2:    call progress
        jr .more
.next:  ld hl,hdr + 10
        dec (hl)
        jr nz,.block
        ld a,(handle)
        ld b,a
        ld c,45h
        call BDOS
        ld hl,(sum)
        ld de,(hdr + 8)
        or a
        sbc hl,de
        ld de,m_bad
        ret

smaller: ld a,l                 ; BC = the smaller of BC and HL
        sub c
        ld a,h
        sbc a,b
        ret nc
        ld b,h
        ld c,l
        ret

; the sum: words, the carry goes back in. DI: the stack pointer reads the buffer
addsum: di
        ld (spsave),sp
        ld bc,(part)
        srl b
        rr c                    ; words; B, C = loop counters
        ld a,c
        or a
        jr z,.even
        inc b
.even:  ld a,b
        ld b,c
        ld c,a
        ld hl,(sum)
        ld sp,BUFR
        or a
.w:     pop de
        adc hl,de
        djnz .w
        dec c                   ; (keeps the carry)
        jr nz,.w
        ld de,0
        adc hl,de
        adc hl,de
        ld (sum),hl
        ld sp,(spsave)
        ei
        ret

; the buffer to dst, but never nnFFFFh (xmpack makes sure that nothing is there)
store:  ld bc,(part)
        ld hl,(dst)
        add hl,bc
        jr nc,.all
        ld a,h
        or l
        jr nz,.all
        dec bc
.all:   di
        ld hl,BUFR
        DDIR_LW
        ld de,(dst)
        ldir
        LDL_DE 0
        ei
        ret

progress: ld hl,(done)          ; in units of 256 bytes
        ld de,(part + 1)
        ld d,0
        add hl,de
        ld (done),hl
        srl h                   ; KB
        rr l
        srl h
        rr l
        ld de,m_kb
        ld bc,-1000
        call .d
        ld bc,-100
        call .d
        ld bc,-10
        call .d
        ld bc,-1
        call .d
        ld de,m_load
        jp msg
.d:     ld a,'0' - 1
.s:     inc a
        add hl,bc
        jr c,.s
        sbc hl,bc               ; (carry is 0)
        ld (de),a
        inc de
        ret

; ---- called by start.inc when the image lies at COPY: put the program's start in place of the demonstration ----
patch:  ld a,(isfile)
        or a
        ret z
        ld hl,(hdr + 4)
        ld (starter.at),hl
        ld a,(hdr + 6)
        ld (starter.at + 2),a
        ld hl,(0FC9Eh)          ; Nextor's JIFFY: it depends on when the user said Y. For random numbers
        ld (starter + 10),hl
        ld hl,starter
        LDL_DE COPY + 0C000h
        ld bc,starter_end - starter
        ldir
        LDL_DE 0
        ret
starter: db "AB"                ; this runs at 8000h
        dw 8010h, 0, 0, 0, 0, 0, 0
        DDIR_IB
        db 0CDh                 ; CALL nnnnnn
.at:    db 0, 0, 0
        RESC_LW                 ; it came back: clean registers for the BIOS
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        LDL_IX 0
        LDL_IY 0
        ret
starter_end:

        include "../ram_boot/start.inc"

m_title: db "XMBOOT 2 - C-BIOS in the Z380's Extended mode", 13, 10, 13, 10, "$"
m_warn: db "This program runs in Extended mode.", 13, 10
        db "Nextor stops now. To return to it, press RESET.", 13, 10, "$"
m_erase: db "The RAM disk will be erased.", 13, 10, "$"
m_cont: db 13, 10, "Continue (Y/N)? $"
m_yes:  db "Y", 13, 10, "$"
m_stop: db "N", 13, 10, "Nothing was changed.", 13, 10, "$"
m_open: db "Can't open the file.", 13, 10, "$"
m_kind: db "Not a program for XMBOOT.", 13, 10, "$"
m_range: db "The program does not fit in the memory.", 13, 10, "$"
m_onrd: db "The program needs the RAM disk's memory.", 13, 10, "Copy it to the SD card and start it there.", 13, 10, "$"
m_load: db 13, "Loading "
m_kb:   db "0000 KB $"
m_read: db 13, 10, "Can't read the file. Stopped.", 13, 10, "$"
m_bad:  db 13, 10, "The file is damaged. Stopped.", 13, 10, "$"
m_lost: db "The RAM disk is erased: press RESET.", 13, 10, "$"
m_magic: db "XM1", 26
erase:  db 0
isfile: db 0
sum:    dw 0
done:   dw 0
CODE_END:
        ASSERT $ <= IMG
        ds IMG - $
        OUTEND
; variables behind the buffer
        org 0C000h
name:   ds 128
hdr:    ds 128                  ; +0 "XM1",26 +4 start +8 sum +10 blocks +12 memory used up to +16 8 x (address, length)
handle: ds 1
want:   ds 2
end_:   ds 4
entry:  ds 2
dst:    ds 4
left:   ds 4
part:   ds 2
spsave: ds 2
