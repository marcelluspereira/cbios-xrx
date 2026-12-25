; The memory test of xmdemo.asm: how much SRAM answers, which address lines work, and is every byte good?
; It puts everything back (the RAM disk too) and works in short steps with the interrupts off.
; The first 64 KB hold the BIOS and this program: reported as in use, not tested.
SAV     equ 0C100h              ; the bytes under the marks
GOT     equ 0C200h
MAP     equ 0C300h              ; which mark each place answered with: its own number = memory of its own
BUF     equ 0C400h

memtest: call text
        SAY "MEMORY TEST - ESC STOPS IT"
        ld hl,0
        ld (errs),hl
        ; ---- 1. address lines: 03A000h, and the same with one line changed ----
        ld hl,adr_line
        ld a,25
        call marks
        AT 3,1
        SAY "ADDRESS LINES A0-A15: "
        ld hl,MAP + 1
        ld b,16
        ld c,0
.low:   ld a,(hl)
        cp l
        jr z,.lowok
        inc c
        push hl
        ld a,'A'
        call CHPUT
        ld a,l
        dec a
        call dec2
        ld a,' '
        call CHPUT
        pop hl
.lowok: inc hl
        djnz .low
        ld a,c
        or a
        ld hl,m_ok
        jr z,.lows
        ld hl,m_bad
.lows:  call puts
        ld a,17                 ; A16-A23, four in a row
.line:  ld (n),a
        sub 17
        ld b,a
        and 3
        ld h,a
        add a,a
        add a,a
        add a,h
        add a,a
        inc a
        ld h,a                  ; column 1, 11, 21, 31
        ld a,b
        rrca
        rrca
        and 1
        add a,4
        ld l,a
        call POSIT
        ld a,'A'
        call CHPUT
        ld a,(n)
        dec a
        call dec2
        ld a,' '
        call CHPUT
        ld hl,(n)
        ld h,MAP >> 8
        ld a,(hl)
        cp l
        ld hl,m_ok
        jr z,.st
        or a
        ld hl,m_no
        jr z,.st
        inc a
        ld hl,m_none
        jr z,.st
        push af                 ; it answers together with another line
        ld a,'='
        call CHPUT
        ld a,'A'
        call CHPUT
        pop af
        sub 2
        call dec2
        jr .st1
.st:    call puts
.st1:   ld a,(n)
        inc a
        cp 25
        jr c,.line

        ; ---- 2. the 128 blocks of 64 KB ----
        ld hl,adr_block
        ld a,128
        call marks
        xor a
        ld (count),a
        ld (n),a
.block: ld hl,(n)
        ld h,MAP >> 8
        ld a,(hl)
        cp l
        jr nz,.other
        ld hl,count
        inc (hl)
        or a
        ld a,'.'
        jr nz,.draw
        ld a,'U'
        jr .draw
.other: inc a
        ld a,'?'
        jr z,.draw
        ld a,'-'
.draw:  call cell
        ld hl,n
        inc (hl)
        jp p,.block
        ld b,4                  ; the addresses at the left
        ld hl,0107h
        xor a
.adr:   push af
        push hl
        call POSIT
        pop hl
        inc l
        pop af
        push af
        call hex8
        ld a,'0'
        call CHPUT
        call CHPUT
        call CHPUT
        call CHPUT
        pop af
        add a,20h
        djnz .adr
        AT 12,1
        SAY "U IN USE   # GOOD   E ERROR"
        AT 13,1
        SAY "- REPEATS ANOTHER BLOCK   ? NOTHING"
        AT 15,1
        SAY "MEMORY FOUND: "
        ld a,(count)
        ld l,a                  ; * 64
        ld h,0
        ld b,6
.x64:   add hl,hl
        djnz .x64
        call dec4
        SAY " KB"
        AT 16,1
        SAY "WITHOUT GAPS UP TO "
        ld hl,MAP
.gap:   ld a,(hl)
        cp l
        jr nz,.gap1
        inc l
        jp p,.gap
.gap1:  ld a,l
        dec a
        call hex8
        SAY "FFFF"

        ; ---- 3. every byte of the blocks found ----
        ld a,1
.test:  ld (n),a
        ld l,a
        ld h,MAP >> 8
        ld a,(hl)
        cp l
        jr nz,.next
        AT 18,1
        SAY "TESTING "
        ld a,(n)
        call hex8
        SAY "0000"
        ld hl,(errs)
        push hl
        call block
        pop de
        ld hl,(errs)
        or a
        sbc hl,de
        ld a,'#'
        jr z,.good
        ld a,'E'
.good:  call cell
        call errors
        call CHSNS
        jr z,.next
        call CHGET
        cp 27
        jr z,.stop
.next:  ld a,(n)
        inc a
        jp p,.test
        AT 18,1
        ld hl,(errs)
        ld a,h
        or l
        ld hl,m_good
        jr z,.end
        ld hl,m_errors
.end:   call puts
        jr .wait
.stop:  AT 18,1
        SAY "STOPPED         "
.wait:  call errors
        AT 22,1
        SAY "ANY KEY: MENU"
        call CHGET
        jp screen

errors: AT 19,1
        SAY "ERRORS "
        ld hl,(errs)
        push hl
        call hex16
        pop hl
        ld a,h
        or l
        ret z
        AT 20,1
        SAY "FIRST AT "
        ld a,(eadr + 2)
        call hex8
        ld hl,(eadr)
        call hex16
        SAY " WROTE "
        ld a,(ewrote)
        call hex8
        SAY " READ "
        ld a,(eread)
        jp hex8

; A in the map, for block (n)
cell:   push af
        ld a,(n)
        ld b,a
        and 31
        add a,8
        ld h,a
        ld a,b
        rlca
        rlca
        rlca
        and 3
        add a,7
        ld l,a
        call POSIT
        pop af
        jp CHPUT

; ---- marks: write 0 .. A - 1 to A places, from the last to the first; HL = routine that gives the address of
; ---- place A. Then MAP + n = the mark that place n answers with, 0FFh = no steady answer.
marks:  ld (fn),hl
        ld (cnt),a
        di
        ld c,0
.save:  call adr
        ld a,(hl)
        LDL_HL SAV
        ld l,c
        ld (hl),a
        call .up
        jr nz,.save
        xor a
        call pass               ; answers to GOT, then the same with all bits turned
        ld a,0FFh
        call pass
        ld c,0
.back:  LDL_HL SAV
        ld l,c
        ld b,(hl)
        push bc                 ; (adr changes B)
        call adr
        pop bc
        ld (hl),b
        call .up
        jr nz,.back
        LDL_HL 0
        ei
        ret
.up:    inc c
        ld a,(cnt)
        cp c
        ret

pass:   ld (inv),a
        ld a,(cnt)
        ld c,a
.w:     dec c
        call adr
        ld a,(inv)
        xor c
        ld (hl),a
        ld a,c
        or a
        jr nz,.w
.r:     call adr
        in a,(0A8h)             ; another value on the bus in between
        ld b,(hl)
        ld a,(inv)
        xor b
        ld b,a
        LDL_HL GOT
        ld l,c
        ld a,(inv)
        or a
        jr nz,.second
        ld (hl),b
        jr .n
.second: ld a,(hl)              ; both times the same?
        inc h                   ; (MAP)
        cp b
        jr nz,.none
        ld hl,cnt
        cp (hl)
        ld h,MAP >> 8
        ld l,c
        jr c,.put
.none:  ld h,MAP >> 8
        ld l,c
        ld a,0FFh
.put:   ld (hl),a
.n:     call marks.up
        jr nz,.r
        ret

adr:    LDL_DE 0                ; place C to HL (32 bits)
        LDL_HL 0
        ld (ptr + 2),hl
        ld hl,(fn)
        jp (hl)
; the lines: place 0 = 03A000h, place n + 1 = the same with An changed. Whatever lines are missing, this never
; meets this program, its variables or the stack.
adr_line: ld hl,0A000h
        ld (ptr),hl
        ld a,3
        ld (ptr + 2),a
        ld a,c
        or a
        jr z,adr_ptr
        dec a
        ld b,a
        rrca
        rrca
        rrca
        and 3
        ld e,a
        ld d,0
        ld hl,ptr
        add hl,de
        ld a,b
        and 7
        inc a
        ld b,a
        ld a,80h
.r:     rlca
        djnz .r
        xor (hl)
        ld (hl),a
adr_ptr: DDIR_LW
        ld hl,(ptr)
        ret
; the blocks: nn A000h. Blocks 0 and 40h go through the slots (A16-A21 = 0): there 6000h is SRAM A000h.
adr_block: ld hl,0A000h
        ld a,c
        and 3Fh
        jr nz,.o
        ld h,60h
.o:     ld (ptr),hl
        ld a,c
        ld (ptr + 2),a
        jr adr_ptr

; ---- all bytes of block (n), but not nnFFFFh: that write can reach the sub-slot register ----
block:  ld hl,0
        ld (ptr),hl
        ld a,(n)
        ld l,a
        ld (ptr + 2),hl
.page:  di
        ld hl,0100h
        ld a,(ptr + 1)
        inc a
        jr nz,.len
        dec hl
.len:   ld (len),hl
        ld b,h
        ld c,l
        DDIR_LW
        ld hl,(ptr)
        ld de,BUF
        ldir
        xor a
        call pattern
        ld a,0FFh
        call pattern
        ld bc,(len)
        LDL_HL BUF
        DDIR_LW
        ld de,(ptr)
        ldir
        LDL_DE 0
        LDL_HL 0
        ei
        ld hl,ptr + 1
        inc (hl)
        jr nz,.page
        ret

pattern: ld c,a                 ; each byte: its address, bytes 0-2 mixed, or the opposite
        ld a,(ptr + 1)
        xor c
        ld c,a
        ld a,(ptr + 2)
        xor c
        ld c,a
        ld a,(len)
        ld b,a
        DDIR_LW
        ld hl,(ptr)
.f:     ld a,l
        xor c
        ld (hl),a
        inc hl
        djnz .f
        ld a,(len)
        ld b,a
        DDIR_LW
        ld hl,(ptr)
.v:     ld a,l
        xor c
        ld d,a
        ld a,(hl)
        cp d
        jr nz,.bad
.g:     inc hl
        djnz .v
        ret
.bad:   ld e,a
        push hl
        ld hl,(errs)            ; (bits 31-16 stay: only the low half is used)
        ld a,h
        and l
        inc a
        jr z,.full              ; FFFFh errors: enough
        ld a,h
        or l
        inc hl
        jr nz,.more
        ld (errs),hl
        pop hl
        DDIR_LW
        ld (eadr),hl
        ld (eread),de           ; read, wrote
        jr .g
.more:  ld (errs),hl
.full:  pop hl
        jr .g

hex16:  ld a,h
        push hl
        call hex8
        pop hl
        ld a,l
        jp hex8
dec2:   ld b,'0' - 1            ; A < 100, one or two digits
.t:     inc b
        sub 10
        jr nc,.t
        add a,'0' + 10
        ld c,a
        ld a,b
        cp '0'
        call nz,CHPUT
        ld a,c
        jp CHPUT
dec4:   ld bc,1000
        call .d
        ld bc,100
        call .d
        ld bc,10
        call .d
        ld a,l
        add a,'0'
        jp CHPUT
.d:     ld a,'0' - 1
.s:     inc a
        or a
        sbc hl,bc
        jr nc,.s
        ADDW_HL_BC
        jp CHPUT

m_ok:   db "OK", 0
m_bad:  db "BAD", 0
m_no:   db "NO", 0
m_none: db "--", 0
m_good: db "ALL TESTED: GOOD", 0
m_errors: db "TESTED: ERRORS  ", 0
