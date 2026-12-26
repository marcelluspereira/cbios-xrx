; Penguin Adrift: a screen saver for the XRX in the Z380's Extended mode. A penguin lives on an ice floe in a warm sea;
; small scenes follow each other, by day and by night. Start: XMBOOT ADRIFT.XMX. Build: build.ps1 here.
;   0-9 a scene   P, U the two rare ones   SPACE the next one   S sound on/off   T timing on/off   ESC end
;
; SCREEN 5, page 0, written by the CPU only: no VDP commands (on the present board those to pages 0-1 also write to
; pages 2-3) and no sprites. Pictures and scenes are ready in memory (art.py). A step, 10 times a second:
;   read the list of actors, compare it with the last one, mark what changed in each row, restore the background of these
;   rows, draw all actors, and send only the changed part of each row to the VDP.
        output "adrift.bin"
        include "xm.inc"
        include "adrift_art.inc"
WRTVDP  equ 0047h
RG8SAV  equ 0FFE7h
BACK    equ 05h                 ; bits 23-16 of the background, 256 bytes a row like the buffer
BUFFER  equ 02h                 ; ... of the buffer: 020000h, free after the start
STEP    equ 6                   ; interrupts in a step
; the first 64 KB: here LD A,(nn) and LD HL,(nn) work
NEW     equ 8200h               ; actors: place (2), address (4)
OLD     equ 8300h
ROWMIN  equ 8400h               ; for each row of the buffer: the first and last byte that changed; FFh = none
ROWMAX  equ 8500h
VARS    equ 8600h
SHOWN   equ 8700h               ; the list on the screen, for test.py; its number of actors is at SHOWN + 255
scene   equ VARS                ; number
left    equ VARS + 2            ; steps left
where   equ VARS + 4            ; linear address of the scene's next step
wwhere  equ VARS + 8            ; the same for clouds and waves
wleft   equ VARS + 12
count   equ VARS + 14           ; actors in NEW, in OLD
ocount  equ VARS + 15
sound   equ VARS + 16
mute    equ VARS + 17
timing  equ VARS + 18
last    equ VARS + 19           ; JIFFY's low byte at the last step
used    equ VARS + 20           ; interrupts from the last step until this one was ready: 6 or more is too long
late    equ VARS + 21           ; steps that took too long
palnow  equ VARS + 22           ; 0-63: 0 day, 16 sunset, 32 night, 48 morning
palto   equ VARS + 23
seed    equ VARS + 24           ; 2
hour    equ VARS + 26           ; scenes shown since the morning
story   equ VARS + 27           ; the last scene that was not idle
steps   equ VARS + 28           ; 2, for test.py
ended   equ VARS + 30           ; 1 = a day has ended: perhaps a rare scene now
draws   equ VARS + 32           ; 2, for test.py: how often that was asked
rare    equ VARS + 34           ; for test.py: how often the answer was the penguinator, the UFO
        ASSERT MOST <= 40

    MACRO BANK lo           ; HL = bits 15-0 as they are, bits 23-16 = lo
        SWAP_HL
        ld hl,lo
        SWAP_HL
    ENDM

        org XM_LOAD
start:  ld a,5
        call CHGMOD
        ld a,(RG8SAV)           ; no sprites
        or 2
        ld b,a
        ld c,8
        call WRTVDP
        ld hl,VARS
        ld de,VARS + 1
        ld bc,63
        ld (hl),0
        ldir
        ld hl,(JIFFY)
        ld a,l
        ld (last),a
        ld de,(XM_SEED)         ; JIFFY alone is about the same at each start
        ADDW_HL_DE
        ld a,h                  ; not 0
        or l
        jr nz,.seed
        inc l
.seed:  ld (seed),hl
        LDL_DE 0
        LDL_HL WORLD
        XCALL setworld
        ld hl,ROWMIN            ; the whole picture the first time
        ld de,ROWMIN + 1
        ld bc,255
        ld (hl),64
        ldir
        ld hl,ROWMAX
        ld de,ROWMAX + 1
        ld bc,255
        ld (hl),191
        ldir
        XCALL palette
        ld a,S_OPENING
        XCALL setscene

loop:   XCALL keys
        XJP_C finish
        XCALL actors
        XCALL compare
        XCALL restore
        XCALL draw
        ld a,(JIFFY)
        ld hl,last
        sub (hl)
        ld (used),a
.wait:  ld a,(JIFFY)            ; the next step
        ld hl,last
        sub (hl)
        cp STEP
        jr c,.wait
        ld b,a
        ld a,(hl)
        add a,STEP
        ld (hl),a
        ld a,b
        cp STEP + 2
        jr c,.fine
        ld a,(JIFFY)            ; late: go on from now
        ld (hl),a
        ld hl,late
        inc (hl)
.fine:  XCALL fade
        XCALL send
        ld hl,NEW
        ld de,SHOWN
        ld bc,40 * 6
        ldir
        ld a,(count)
        ld (SHOWN + 255),a
        XCALL noise
        ld hl,(steps)
        ADDW_HL 1
        ld (steps),hl
        XCALL advance
        jr loop

finish: call GICINI             ; silence
        call KILBUF
        ret                     ; to the BIOS: "Program ended"

; ---- keys. CF = the end ----
keys:   call CHSNS
        ret z
        call CHGET
        cp 27
        scf
        ret z
        cp ' '
        jr z,.next
        cp '0'
        jr c,.no
        cp '9' + 1
        jr c,.scene
        and 0DFh
        ld b,10
        cp 'P'
        jr z,.key
        inc b
        cp 'U'
        jr z,.key
        ld hl,timing
        cp 'T'
        jr z,.flip
        ld hl,mute
        cp 'S'
        jr nz,.no
.flip:  ld a,(hl)
        xor 1
        ld (hl),a
        call GICINI
        jr .no
.scene: sub '0'
        ld b,a
.key:   ld a,b
        add a,a
        add a,b
        LDL_DE 0
        ld e,a
        LDL_HL digits
        add hl,de
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld c,(hl)
        LDL_HL 0
        ld (story),a
        push af
        ld a,c
        ld (hour),a
        ld a,b
        ld (palto),a
        ld (palnow),a
        XCALL palette
        pop af
        XCALL setscene
        jr .no
.next:  ld a,S_IDLE             ; "this was idle": a story follows
        ld (scene),a
        XCALL choose
.no:    or a
        ret

; keys 0-9, P, U: the scene, its colours, the hour that follows
digits: db S_VISIT,48,0, S_FISHING,0,0, S_MEDITATION,0,0, S_SNOW,0,0, S_WHALES,0,0, S_MAIL,0,0, S_DIVE,0,0
        db S_SLEEP,32,5, S_WISHING,32,6, S_HIDING,0,0
        db S_PENGUINATOR,16,0, S_UFOS,0,0

; ---- which scene now? Idle between two stories. A day: 0-2 day, 3 sunset, 4 sleep, 5 the wish, 6 the visit ----
advance: ld hl,(left)
        ld a,h
        or l
        ret nz
choose: ld a,(scene)
        cp S_IDLE
        ld a,S_IDLE
        XJP_NZ setscene
        ld hl,ended             ; after the visit, once a day: 1 % the penguinator, 5 % the UFO
        ld a,(hl)
        or a
        jr z,.usual
        ld (hl),0
        ld hl,(draws)
        inc hl
        ld (draws),hl
.draw:  XCALL random
        cp 200                  ; 0-199: each number from 0 to 99 twice
        jr nc,.draw
        cp 100
        jr c,.n
        sub 100
.n:     ld hl,rare
        ld bc,16 * 256 + S_PENGUINATOR
        or a
        jr z,.rare
        inc hl
        ld bc,S_UFOS
        cp 6
        jr nc,.usual
.rare:  inc (hl)
        ld a,b
        ld (palto),a
        ld a,c
        XJP .story
.usual: ld hl,hour
        ld a,(hl)
        inc (hl)
        cp 6
        jr c,.h
        ld (hl),0
.h:     ld hl,palto
        ld (hl),48
        cp 6
        jr nz,.other
        ld a,1
        ld (ended),a
        ld a,S_VISIT            ; the morning after the wish
        jr .story
.other:
        ld a,(hour)
        dec a
        cp 3
        jr c,.day
        jr z,.sunset
        ld (hl),32
        cp 4
        ld a,S_SLEEP
        jr nz,.story
        ld a,S_WISHING
        jr .story
.sunset: ld (hl),16
        ld a,S_MEDITATION
        jr .story
.day:   ld (hl),0
.again: XCALL random
        and 7
        cp S_SLEEP - S_FISHING
        jr nc,.again
        add a,S_FISHING
        cp S_MEDITATION         ; it has the sunset
        jr z,.again
        ld hl,story
        cp (hl)
        jr z,.again
.story: ld (story),a
; fall through: scene A
setscene: ld (scene),a
        LDL_HL SCENES
        add a,a
        add a,a
        add a,a
        LDL_DE 0
        ld e,a
        add hl,de
        DDIR_LW                 ; LD DE,(HL), 32 bits: address, then the number of steps
        LDW_DE_iHL
        DDIR_LW
        ld (where),de
        ld de,4
        add hl,de               ; (upper half of DE: not 0, set again below)
        SWAP_HL
        ld l,SCENES >> 16
        SWAP_HL
        LDW_DE_iHL
        ld (left),de
        LDL_DE 0
        LDL_HL 0
        ret

setworld: DDIR_LW
        ld (wwhere),hl
        LDL_HL 0
        ld hl,WORLD_N
        ld (wleft),hl
        ret

random: ld hl,(seed)            ; a 16-bit shift register
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (seed),hl
        ld a,(JIFFY)
        xor l
        ret

; ---- NEW = clouds and waves, the scene's step, the timing ----
actors: ld de,NEW
        DDIR_LW
        ld hl,(wwhere)
        ld bc,WORLD_LEN * 6
        ldir
        DDIR_LW
        ld (wwhere),hl
        ld hl,(wleft)           ; (bits 31-16: whatever; only 15-0 are used)
        LOW_HL
        dec hl
        ld (wleft),hl
        ld a,h
        or l
        jr nz,.w
        push de
        LDL_HL WORLD
        XCALL setworld
        pop de
.w:     DDIR_LW
        ld hl,(where)
        ld a,(hl)               ; actors
        inc hl
        ld c,(hl)
        inc hl
        push af
        ld a,c
        ld (sound),a
        pop af
        ld c,a
        add a,WORLD_LEN
        ld (count),a
        ld a,c
        add a,a
        add a,c
        add a,a                 ; 6 times
        ld c,a
        ld b,0
        or a                    ; none: LDIR would copy 64 KB
        jr z,.none
        ldir
.none:  DDIR_LW
        ld (where),hl
        LDL_HL 0
        ld hl,(left)
        dec hl
        ld (left),hl
        ld a,(timing)
        or a
        ret z
        ld a,(used)             ; "used" and "late", 1 and 2 digits at the top right
        ld b,178
        XCALL .digit
        ld a,(late)
        rrca
        rrca
        rrca
        rrca
        ld b,184
        XCALL .digit
        ld a,(late)
        ld b,188
.digit: and 15                  ; DE = NEW's end, B = column in the buffer
        add a,a
        add a,a
        LDL_HL DIGITS
        add a,l
        ld l,a
        jr nc,.d
        inc h
.d:     ld a,b
        ld (de),a
        inc de
        ld a,18                 ; row 2
        ld (de),a
        inc de
        push bc
        ld bc,4
        ldir
        pop bc
        LDL_HL 0
        ld hl,count
        inc (hl)
        ret

; ---- mark what differs between NEW and OLD; then OLD = NEW ----
compare: ld ix,NEW
        ld iy,OLD
        ld a,(count)
        ld hl,ocount
        cp (hl)
        jr nc,.most
        ld a,(hl)
.most:  or a
        jr z,.copy
        ld b,a
        ld c,0                  ; number of this actor
.actor: ld a,(ocount)           ; in both lists?
        ld d,a
        ld a,c
        cp d
        jr nc,.diff
        ld a,(count)
        ld d,a
        ld a,c
        cp d
        jr nc,.diff
        ld a,(ix)
        cp (iy)
        jr nz,.diff
        ld a,(ix + 1)
        cp (iy + 1)
        jr nz,.diff
        ld a,(ix + 2)
        cp (iy + 2)
        jr nz,.diff
        ld a,(ix + 3)
        cp (iy + 3)
        jr nz,.diff
        ld a,(ix + 4)
        cp (iy + 4)
        jr z,.same
.diff:  push bc
        ld a,(count)
        ld d,a
        ld a,c
        cp d
        jr nc,.old
        push ix
        pop hl
        XCALL mark
.old:   pop bc
        push bc
        ld a,(ocount)
        ld d,a
        ld a,c
        cp d
        jr nc,.done
        push iy
        pop hl
        XCALL mark
.done:  pop bc
.same:  ld de,6
        add ix,de
        add iy,de
        inc c
        djnz .actor
.copy:  ld a,(count)
        ld (ocount),a
        ld hl,NEW
        ld de,OLD
        ld bc,40 * 6
        ldir
        ret

; the rows of the actor at HL
mark:   ld e,(hl)               ; column
        inc hl
        ld d,(hl)               ; row
        inc hl
        push de
        DDIR_LW
        LDW_DE_iHL
        DDIR_LW                 ; EX DE,HL would swap only bits 15-0
        push de
        DDIR_LW
        pop hl
        ld b,(hl)               ; width
        inc hl
        ld c,(hl)               ; height
        LDL_HL 0
        LDL_DE 0
        pop de
        ld a,e                  ; last column, at most 191
        add a,b
        dec a
        cp 64
        ret c
        cp 192
        jr c,.r
        ld a,191
.r:     ld b,a
        ld a,e                  ; first column, at least 64
        cp 192
        ret nc
        cp 64
        jr nc,.l
        ld a,64
.l:     ld e,a
        ld l,d                  ; L = row, E and B = columns, C = rows
.row:   ld a,l
        sub 16
        cp 212
        jr nc,.next
        ld h,ROWMIN >> 8
        ld a,e
        cp (hl)
        jr nc,.min
        ld (hl),a
.min:   inc h
        ld a,b
        cp (hl)
        jr c,.next
        ld (hl),a
.next:  inc l
        dec c
        jr nz,.row
        ret

; ---- the background of all changed rows to the buffer ----
restore: ld b,212
        ld l,16
.row:   ld h,ROWMIN >> 8
        ld a,(hl)
        inc a
        jr z,.next
        push bc
        push hl
        ld a,l
        LDL_HL BACK << 16 | 64
        LDL_DE BUFFER << 16 | 64
        ld h,a
        ld d,a
        ld bc,128
        ldir
        LDL_HL 0
        pop hl
        pop bc
.next:  inc l
        djnz .row
        LDL_DE 0
        ret

; ---- all actors, in their order ----
draw:   ld hl,NEW
        ld a,(count)
.actor: push af
        LDL_DE BUFFER << 16
        ld e,(hl)               ; the place in the buffer
        inc hl
        ld d,(hl)
        inc hl
        push hl
        DDIR_LW                 ; LD HL,(HL), 32 bits: the picture; see art.py
        LDW_HL_iHL
        inc hl
        ld b,(hl)               ; height
        inc hl
.row:   push bc
        push de
.part:  ld a,(hl)
        inc hl
        or a
        jr z,.end
        cp 80h
        jr nc,.copy
        cp 40h
        jr nc,.mask
        add a,e                 ; skip
        ld e,a
        jr .part
.copy:  and 7Fh
        ld c,a
        ld b,0
        ldir
        jr .part
.mask:  and 3Fh
        ld b,a
.byte:  ld a,(de)
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        inc e
        djnz .byte
        jr .part
.end:   pop de
        inc d
        pop bc
        djnz .row
        LDL_HL 0
        pop hl
        ld de,4
        add hl,de               ; (DE's upper half is not 0)
        LOW_HL
        pop af
        dec a
        jr nz,.actor
        LDL_DE 0
        ret

; ---- the changed part of each row to the VDP ----
send:   ld l,16
.row:   ld h,ROWMIN >> 8
        ld a,(hl)
        cp 0FFh
        jr z,.next
        ld e,a
        ld (hl),0FFh
        inc h
        ld a,(hl)
        ld (hl),0
        sub e
        inc a
        ld b,a                  ; bytes
        ld a,l
        sub 16
        ld d,a                  ; row on the screen; the address is 128 * row + column
        push hl
        ld h,l
        ld l,e
        BANK BUFFER
        ld a,d
        rlca                    ; bit 14 = row bit 7
        and 1
        di
        out (99h),a
        ld a,80h + 14
        out (99h),a
        ld a,d
        rrca
        and 80h
        add a,e
        sub 64
        out (99h),a
        ld a,d
        rrca
        and 3Fh
        or 40h
        out (99h),a
        ei
        ld c,98h
        otir
        LDL_HL 0
        pop hl
.next:  inc l
        ld a,l
        cp 16 + 212
        jr nz,.row
        ret

; ---- colours: one step nearer to the time of day ----
fade:   ld a,(steps)
        and 3
        ret nz
        ld a,(palto)
        ld b,a
        ld a,(palnow)
        cp b
        ret z
        inc a
        and 63
        ld (palnow),a
palette: ld a,(palnow)
        LDL_DE 0
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        LDL_HL PALS
        add hl,de
        xor a
        di
        out (99h),a
        ld a,80h + 16
        out (99h),a
        ei
        ld bc,32 * 256 + 9Ah
        otir
        LDL_HL 0
        LDL_DE 0
        ret

; ---- sounds: 14 registers of the PSG ----
noise:  ld a,(sound)
        or a
        ret z
        ld b,a
        ld a,(mute)
        or a
        ret nz
        LDL_HL sounds - 14
        LDL_DE 0
        ld de,14
.s:     add hl,de
        djnz .s
        xor a
.r:     ld e,(hl)
        inc hl
        push af
        PUSHL_HL
        LDL_HL 0
        call WRTPSG
        POPL_HL
        pop af
        inc a
        cp 14
        jr nz,.r
        LDL_HL 0
        LDL_DE 0
        ret
;            tone A   tone B   tone C  noise mixer volumes    length    shape
sounds: db   0,0,     0,0,     0,0,    20,  0B7h, 16,0,0,     0,18,     0       ; splash
        db   128,0,   0,0,     0,0,    0,   0BEh, 16,0,0,     0,2,      0       ; plop
        db   0,4,     4,4,     0,2,    0,   0B8h, 16,16,16,   0,42,     0       ; hum
        db   0,12,    0,0,     0,0,    31,  0B6h, 16,0,0,     0,8,      0       ; thump
        db   0,3,     0,0,     0,0,    0,   0BEh, 16,0,0,     0,4,      0       ; gulp
        db   90,0,    120,0,   0,0,    0,   0BCh, 16,16,0,    0,10,     0       ; alarm
        db   53,0,    42,0,    36,0,   0,   0B8h, 16,16,16,   0,24,     0       ; twinkle
        db   0,5,     20,5,    0,0,    0,   0BCh, 16,16,0,    0,96,     0       ; whale
        db   0,0,     0,0,     0,0,    8,   0B7h, 16,0,0,     120,0,    0       ; a step
        db   0,6,     0,0,     0,0,    7,   0B6h, 16,0,0,     0,2,      0       ; a shot
        db   40,0,    0,0,     0,0,    2,   0B6h, 16,0,0,     0,8,      0       ; lightning
        db   249,3,   249,2,   0,0,    0,   0BCh, 16,16,0,    0,60,     0       ; moo
        db   186,0,   183,0,   190,0,  0,   0B8h, 16,16,16,   0,84,     0       ; UFO
