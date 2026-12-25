; CALLTEST: calls the BIOS entries with known input and takes a snapshot after each (emulator only, OUT (2Ch)).
; The same program runs over the SRAM BIOS in Native and in Extended mode; compare.py compares the snapshots.
        output "calltest.bin"
        include "../xm_test/z380.inc"
RES     equ 0C000h              ; after a call: AF BC DE HL IX IY, 4 bytes each
BUF     equ 0C100h
VARS    equ 0C080h
    MACRO CASE id, addr, a, bc, de, hl          ; a call of the main BIOS
      IF (bc) | (de) | (hl)
        db 1, id
        dw addr, (a) << 8, bc, de, hl
      ELSE                      ; the short form: BC = DE = HL = 0
        db 1 + 7, id
        dw addr, (a) << 8
      ENDIF
    ENDM
    MACRO SUBC id, addr, a, bc, de, hl          ; a call of the Sub-ROM through EXTROM
      IF (bc) | (de) | (hl)
        db 2, id
        dw addr, (a) << 8, bc, de, hl
      ELSE                      ; the short form: BC = DE = HL = 0
        db 2 + 7, id
        dw addr, (a) << 8
      ENDIF
    ENDM
    MACRO SETB var, val
        db 3
        dw var
        db val
    ENDM
    MACRO SETW var, val
        db 4
        dw var, val
    ENDM
    MACRO TEXT id, text                         ; CHPUT each character, then a snapshot
        db 5, id
        db text, 0
    ENDM
    MACRO KEYS text                             ; put these in the keyboard buffer
        db 6
        db text, 0
    ENDM
    MACRO TICK id                               ; three interrupts
        db 7, id
    ENDM
    MACRO MODE id, m
        CASE id, 005Fh, m, 0, 0, 0
    ENDM

        org 8000h
        db "AB"
        dw start, 0, 0, 0, 0, 0, 0
start:  ld hl,BUF               ; a pattern in the buffer
        ld b,0
.f:     ld a,l
        rlca
        xor 5Ah
        ld (hl),a
        inc hl
        djnz .f
        ld hl,table
next:   ld a,(hl)
        inc hl
        ld (op),a
        or a
        jr nz,.go
        out (2Ch),a             ; 0 = the end
        halt
        jr $
.go:    cp 3
        jp z,setb
        cp 4
        jp z,setw
        cp 6
        jp z,keys
        ld a,(hl)
        inc hl
        ld (id),a
        ld a,(op)
        cp 5
        jp z,text
        cp 7
        jp z,tick
        ld de,args + 4          ; 1, 2: a call; 8, 9: the same in the short form
        ld b,6
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        ld a,(op)
        ld bc,10
        cp 8
        jr c,.long
        sub 7
        ld (op),a
        ld c,4
.long:  ld de,args
        ldir
        push hl
        ld ix,(args)
        ld iy,0
        ld hl,(args + 2)
        push hl
        pop af
        ld bc,(args + 4)
        ld de,(args + 6)
        ld hl,(args + 8)
        ei
        push af
        ld a,(op)
        cp 2
        jr z,.sub
        pop af
        call cix
        jr back
.sub:   pop af
        call 015Fh
back:   ld (tmp),hl             ; all registers, 32 bits (DDIR LW; the same in both modes)
        db 0FDh,0C0h
        ld (RES + 12),hl
        db 0FDh,0C0h
        ld (RES + 4),bc
        db 0FDh,0C0h
        ld (RES + 8),de
        db 0FDh,0C0h
        ld (RES + 16),ix
        db 0FDh,0C0h
        ld (RES + 20),iy
        push af
        pop hl
        ld (RES),hl
        call snap
        pop hl
        jp next
cix:    jp (ix)

setb:   ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ldi
        jp next
setw:   ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ldi
        ldi
        jp next
text:   ld a,(hl)
        inc hl
        or a
        jr z,.end
        call 00A2h
        jr text
.end:   call snap
        jp next
keys:   di
        ld de,0FBF0h            ; KEYBUF
        ld (0F3FAh),de          ; GETPNT
.k:     ld a,(hl)
        inc hl
        or a
        jr z,.end
        ld (de),a
        inc de
        jr .k
.end:   ld (0F3F8h),de          ; PUTPNT
        ei
        jp next
tick:   ld b,3
        ei
.t:     halt
        djnz .t
        call snap
        jp next
snap:   di
        in a,(99h)
        ld a,(id)
        out (2Ch),a
        ei
        ret

; ---- called by calls.inc like BIOS entries ----
w_calslt: ld ix,callee          ; through a slot change (page 2)
        ld iy,8300h
        jp 001Ch
w_flash: ld ix,0020h            ; DCOMPR of the BIOS in slot 0
        ld iy,0
        jp 001Ch
w_callf: rst 30h
        db 83h
        dw callee
        ret
callee: add a,5
        ld b,77h
        ret
w_jiffy: di                     ; JIFFY goes over FFFFh in an interrupt that also scans the keyboard
        ld hl,0FFFFh
        ld (0FC9Eh),hl
        ld a,1
        ld (0F3F6h),a           ; SCNCNT
        in a,(99h)
        ei
        halt
        di
        ld hl,(0FC9Eh)          ; -> 0
        ei
        ret
; Interrupts in Long Word mode, all registers in use with 32 bits, code and stack in linear memory; then CHPUT and
; CALLF from there. HL = registers changed (0), A and B = from CALLF. In Native mode only the two calls, from here.
w_high: LDCTL_HL_SR
        ld h,0
        ld a,l
        ld l,h
        and 80h
        jr nz,.xm
        ld a,'H'
        call 00A2h
        ld a,10h
        call w_callf
        ld hl,0
        jr w_hz
.xm:    ld hl,hi
        LDL_DE 308000h
        ld bc,hi_end - hi
        ldir
        di
        DDIR_LW
        ld (hsp),sp
        LDL_SP 318000h
        DDIR_IB
        db 0C3h                 ; JP 308000h
        dw 8000h
        db 30h
hback:  DDIR_LW
        ld sp,(hsp)
        ei
        push af
        push bc
        ld hl,hgot
        ld de,hwant
        ld bc,256 * (hwant_end - hwant)
.c:     ld a,(de)
        cp (hl)
        jr z,.s
        inc c
.s:     ld (hl),0
        inc hl
        inc de
        djnz .c
        ld l,c
        ld h,0
        pop bc
        pop af
w_hz:   ld de,0
        ld iy,0                 ; CALLF leaves anything in IYL
        ret
hi:     SETC_LW
        LDL_BC 11112222h
        LDL_DE 33334444h
        LDL_HL 55556666h
        exx
        LDL_BC 77778888h
        LDL_DE 9999AAAAh
        LDL_HL 0BBBBCCCCh
        LDL_IX 0DDDDEEEEh
        LDL_IY 0FFFF1234h
        ld a,20
        ei
.l:     halt
        dec a
        jr nz,.l
        di
        ld (hgot + 12),bc
        ld (hgot + 16),de
        ld (hgot + 20),hl
        ld (hgot + 24),ix
        ld (hgot + 28),iy
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        LDL_IX 0
        LDL_IY 0
        exx
        ld (hgot),bc
        ld (hgot + 4),de
        ld (hgot + 8),hl
        LDL_BC 0
        LDL_DE 0
        LDL_HL 0
        LDCTL_HL_SR             ; still in Long Word mode?
        ld a,l
        and 40h
        ld (hgot + 32),a
        LDL_HL 0
        RESC_LW
        ei
        ld a,'H'
        call 00A2h
        ld a,10h
        rst 30h
        db 83h
        dw callee
        di
        jp hback                ; (JP nn clears bits 31-16 of the PC)
hi_end:
hwant:  dd 11112222h, 33334444h, 55556666h, 77778888h, 9999AAAAh, 0BBBBCCCCh, 0DDDDEEEEh, 0FFFF1234h
        db 40h
hwant_end:

table:  include "calls.inc"
        db 0
        ASSERT $ <= 8C00h
        OUTEND
        org VARS
op:     ds 1
id:     ds 1
tmp:    ds 2
args:   ds 10
hsp:    ds 4
hgot:   ds 33
