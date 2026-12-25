;-------------------------------------
; 000Ch RDSLT
; Reads a value from an address in another slot.
; Input:   A  = slot ID: E000SSPP
;          HL = address to read
; Output:  A  = value read
;          Interrupts disabled.
; Changes: F, C, DE
rdslt:
        IF RAM_BUILD = YES
        IF MODEL_MSX = MODEL_SUBROM
                ; The main BIOS is hidden now: let its RDSLT do it.
                push    ix
                push    iy
                ld      ix,$000C
                ld      iy,BIOS_SLOT*256
                call    calslt
                pop     iy
                pop     ix
                ret
        ELSE
                ; This BIOS runs in page 0 of slot 3-0, so the other subslots
                ; of slot 3 can't be selected there. 3-1 is the Sub-ROM; 3-2
                ; and 3-3 have nothing in page 0.
                ld      d,a
                ld      a,h
                and     $C0
                jr      nz,rdslt_go
                ld      a,d
                and     $8F
                cp      SUB_SLOT
                jr      z,rdslt_sub
                cp      $8B
                jr      z,rdslt_none
                cp      $8F
                jr      nz,rdslt_go
rdslt_none:
                di
                ld      a,$FF
                ret
rdslt_sub:
                push    ix
                push    iy
                ld      ix,$0010        ; the Sub-ROM's LD A,(HL); OR A; RET
                ld      iy,SUB_SLOT*256
                call    calslt
                pop     iy
                pop     ix
                ret
rdslt_go:
                ld      a,d
        ENDIF
        ENDIF
                push    bc
                push    hl
                push    af
                ld      d,a             ; init D in case call is not made
                and     a               ; expanded slot?
                di
                call    m,select_subslot
                pop     af
                pop     hl

                push    hl              ; HL = address
                push    de              ; D = slot ID, E = saved SSL
                push    hl              ; HL = address
                push    af              ; A = slot ID
                ld      a,h
                rlca
                rlca
                and     $03
                ld      l,a             ; L = page number

                ld      b,a
                ld      a,$FC
                call    rdsft
                ld      e,a             ; E = mask (shifted)
                ld      b,l             ; B = page number
                pop     af              ; A = slot ID
                and     $03
                call    rdsft
                ld      b,a             ; B = primary slot (shifted)
                in      a,(PSL_STAT)
                ld      d,a             ; D = primary slot select for restore
                and     e
                or      b               ; A = primary slot select for read
                pop     hl              ; HL = address

                call    rdprim
                ld      a,e
                pop     de              ; D = slot ID, E = saved SSL
                push    af              ; A = value read
                bit     7,d             ; expanded slot?
                call    nz,restore_subslot
                pop     af              ; A = value read
                pop     hl              ; HL = address
                pop     bc
                ret

rdsft:
                inc     b
                dec     b
                ret     z
rdsft_lp:
                rlca
                rlca
                djnz    rdsft_lp
                ret

;-------------------------------------
; $0014 WRSLT
; Writes a value to an address in another slot.
; Input:   A  = slot ID: E000SSPP
;          HL = address to write
;          E  = value to write
; Output:  Interrupts disabled.
; Changes: AF, BC, D
wrslt:
        IF RAM_BUILD = YES
                ; Page 0 of slots 3-1 to 3-3: nothing to write to (see RDSLT).
                ld      d,a
                ld      a,h
                and     $C0
                jr      nz,wrslt_go
                ld      a,d
                and     $8F
                cp      SUB_SLOT
                jr      z,wrslt_none
                cp      $8B
                jr      z,wrslt_none
                cp      $8F
                jr      nz,wrslt_go
wrslt_none:
                di
                ret
wrslt_go:
                ld      a,d
        ENDIF
                push    hl
                ld      d,a             ; D = slot ID
                push    de
                and     a               ; expanded slot?
                di
                call    m,select_subslot
                pop     bc              ; B = slot ID, C = data
                pop     hl
                push    de              ; D = slot ID, E = saved SSL

                push    hl              ; HL = address
                ld      a,h
                rlca
                rlca
                and     $03
                ld      l,a             ; L = page number

                ld      b,a             ; B = page number
                ld      a,$FC
                call    rdsft
                ld      e,a             ; E = mask (shifted)

                ld      b,l             ; B = page number
                ld      a,d
                and     $03             ; A = 000000PP
                call    rdsft
                ld      b,a             ; B = primary slot (shifted)
                in      a,(PSL_STAT)
                ld      d,a             ; D = primary slot select for restore
                and     e
                or      b               ; A = primary slot select for write
                pop     hl              ; HL = address
                ld      e,c             ; E = data
                call    wrprim

                pop     de              ; D = slot ID, E = saved SSL
                push    hl              ; HL = address
                bit     7,d             ; expanded slot?
                call    nz,restore_subslot
                pop     hl
                ret

;-------------------------------------
; $001C CALSLT
; Function : Executes inter-slot call.
; Input    : IY - High byte with input for A in RDSLT
;            IX - The address that will be called
; Remark   : Variables can never be given in alternative registers
;            of the Z-80 or IX and IY

calslt:
                ex      af,af'
                exx
        IF RAM_BUILD = YES
                ; Page 0 of the main BIOS or of the Sub-ROM: swap the segment.
                push    ix
                pop     af              ; A = high byte call address
                and     $C0
                jr      nz,calslt_slot
                push    iy
                pop     af              ; A = slot ID
                ld      b,BIOS_SEG
                cp      BIOS_SLOT
                jr      z,calslt_seg
                ld      b,SUB_SEG
                cp      SUB_SLOT
                jr      nz,calslt_slot
calslt_seg:
                di
                jp      xrx_seg
calslt_slot:
        ENDIF

; Select secondary slot of target:
; Note: This approach fails if target is in page 0 of slot 0.1, 0.2 or 0.3.
; TODO: Put slot 0 specific routine in page 3, on the stack if necessary.
                di
                push    iy
                pop     af              ; A = slot ID: E000SSPP
                push    ix
                pop     hl              ; HL = address to call
                ld      d,a             ; init D in case call is not made
                and     a               ; expanded slot?
                call    m,select_subslot
                push    de              ; D = slot ID, E = saved SSL

; Calculate primary slot select value:
                ld      a,d             ; A = slot ID: E000SSPP
                and     $03
                ld      b,a             ; B = primary slot
                ld      c,$FC           ; C = mask
                ; Calculate page that contains call address.
                push    ix
                pop     af              ; A = high byte call address
                rlca
                rlca
                and     $03             ; A = page
                ; Shift B and C page*2 positions to the left.
                add     a,a
                jr      z,calslt_sh2
calslt_sh1:
                rlc     b
                rlc     c
                dec     a
                jr      nz,calslt_sh1
calslt_sh2:

; Select primary slot of target and perform call:
        IF XM_BUILD = YES
                ld      hl,0            ; a 4-byte return address
                push    hl
        ENDIF
                ld      hl,calslt_restore
                push    hl
                in      a,(PSL_STAT)
                push    af
                and     c               ; C = mask (shifted)
                or      b               ; B = primary slot (shifted)
                exx
                jp      clprim

calslt_restore:
                ex      af,af'
                exx

; Restore secondary slot:
                di
                pop     de              ; D = slot ID, E = saved SSL
                bit     7,d             ; expanded slot?
                call    nz,restore_subslot

; Done:
                ex      af,af'
                exx
                ret

;-------------------------------------
; $0024 ENASLT
; Selects a slot in the page specified by an address.
; Input:   A  = slot ID: ExxxSSPP
;               E  = expanded flag
;               SS = secondary slot number (only if expanded)
;               PP = primary slot number
;          HL = address inside the page to change
; Output:  Interrupts disabled.
; Changes: AF, BC, DE

enaslt:

; A=(A >> 6)&0x3
                di
                push    hl

                ld      l,a             ; L = ExxxSSPP

                and     $03             ; A = 000000PP
                ld      b,a
                ld      a,$AB
psl_dup_lp:
                add     a,$55
                dec     b
                jp      p,psl_dup_lp

                ld      d,a             ; D = PP PP PP PP

                ld      a,h
                rlca
                rlca
                and     $03

                ld      h,a             ; H = page number (0-3)

                ld      b,a

                ld      a,$C0
page_msk_lp:
                rlca
                rlca
                dec     b
                jp      p,page_msk_lp

                ld      e,a             ; E = page mask (00 00 00 11 << page)
                cpl
                ld      c,a             ; C = page mask complement

                ld      a,d
                and     e
                ld      b,a             ; B = 00 00 00 PP << page

                ld      a,l
                and     a
                jp      p,chg_psl

;SSL-Change
                rrca
                rrca
                and     $03             ; A = 000000SS

                push    hl
                push    bc

                ld      b,a
                ld      a,$AB
ssl_dup_lp:
                add     a,$55
                dec     b
                jp      p,ssl_dup_lp

                and     e
                ld      b,a             ; B = 00 00 00 SS << page

                ld      a,d
                and     $C0
                ld      h,a

                in      a,(PSL_STAT)
                ld      l,a
        IF TARGET_XRX = YES
                ; Change page 3 only. (With $C0, pages 0-2 become slot 0 for a
                ; moment, and page 3 is wrong unless it is slot 0 or equal.)
                and     $3F
        ELSE
                and     $C0
        ENDIF
                or      h
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF

                ld      a,(SSL_REGS)
                cpl
                and     c               ; preserve other pages
                or      b
                ld      c,a
                ld      (SSL_REGS),a

                ld      a,l
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF

                ; (SLTTBL + PP) <- RegC

                ld      hl,SLTTBL

                ld      a,d
                and     $03             ; A = 000000PP

                add     a,l
                ld      l,a             ; L = L + A

                ld      a,h
                adc     a,0
                ld      h,a             ; H = H + Cy

                ld      a,c
                ld      (hl),a

                pop     bc
                pop     hl

chg_psl:
                in      a,(PSL_STAT)
                and     c
                or      b
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF

                pop     hl
                ret

;--------------------------------
; Select subslot.
; Input:   A  = slot ID: E000SSPP
;          HL = address which specifies page to select
;               (actually, only the highest 2 bits of H are relevant)
; Output:  D  = slot ID (same as input)
;          E  = original value of secondary slot select register
;          SLTTBL[slot] = new value of secondary slot select register
; Changes: AF, HL, BC
; Note:    Interrupts must be disabled before calling this routine.
select_subslot:
                ; Select primary slot of target in page 3.
                ; Note: Stack is unavailable until primary slot is restored.
                ld      d,a             ; D = E000SSPP
                rrca
                rrca
                ld      e,a             ; E = PPE000SS
                and     $C0
                ld      l,a             ; L = PP000000
                in      a,(PSL_STAT)
                ld      c,a             ; C = saved PSL
                and     $3F
                or      l
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF
                ; Shift mask and subslot according to page.
                ld      a,e             ; A = PPE000SS
                and     $03
                ld      l,a             ; L = subslot
                ld      a,h             ; A = high byte of address
                ld      h,$03           ; H = mask
                jr      select_subslot_next
select_subslot_lp:
                add     hl,hl           ; Shift 2 bits to the left.
                add     hl,hl
select_subslot_next:
                sub     $40             ; Subtract 1 page.
                jr      nc,select_subslot_lp
                ld      a,h
                cpl
                ld      h,a
                ; Select secondary slot of target.
                ld      a,(SSL_REGS)
                cpl
                ld      e,a             ; E = saved SSL
                and     h               ; H = mask (shifted)
                or      l               ; L = subslot (shifted)
                ld      (SSL_REGS),a
                ld      l,a             ; L = value written to SSL_REGS
                ; Restore original primary slot in page 3.
                ld      a,c
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF
                ; Update SLTTBL.
                ld      a,d
                and     $03             ; A = 000000SS
                ld      c,a
                ld      b,0
                ld      a,l             ; A = value written to SSL_REGS
                ld      hl,SLTTBL
                add     hl,bc
                ld      (hl),a
                ret

;--------------------------------
; Restore subslot, companion routine to select_subslot.
; Input:   D  = slot ID: E000SSPP
;          E  = original value of secondary slot select register
; Output:  SLTTBL[slot] = original value of secondary slot select register
; Changes: AF, HL, BC
; Note:    Interrupts must be disabled before calling this routine.
restore_subslot:
                ; Select primary slot of target in page 3.
                ; Note: Stack is unavailable until primary slot is restored.
                ld      a,d
                rrca
                rrca
                and     $C0
                ld      b,a             ; B = PP000000
                in      a,(PSL_STAT)
                ld      c,a             ; C = saved PSL
                and     $3F
                or      b
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF
                ; Restore secondary slot.
                ld      a,e
                ld      (SSL_REGS),a
                ; Restore original primary slot in page 3.
                ld      a,c
                out     (PSL_STAT),a
        IF TARGET_XRX = YES
                in      a,(PSL_STAT)    ; XRX: wait for the OUT (see slot.asm)
        ENDIF
                ; Update SLTTBL.
                ld      a,d
                and     $03             ; A = 000000SS
                ld      c,a
                ld      b,0
                ld      hl,SLTTBL
                add     hl,bc
                ld      (hl),e
                ret

;--------------------------------

        IF TARGET_XRX = YES
; XRX: the Z380 goes on before an OUT has reached the I/O bus, so the next
; memory access could still see the old slot. An IN waits for the OUT, and
; $A8 gives back the value just written. The routines keep their addresses:
; RDPRIM $F380, WRPRIM $F385, CLPRIM $F38C, CLPRM1 $F398. Nextor also needs a
; RET at $F38B and $E9 (JP (HL)) at $F399. What does not fit goes to the USR7-9
; vectors and the cassette variables (the XRX has no cassette).
; The jumps are DB, because the code runs at another address.
xrx_tail:       equ     $F386
xrx_cl:         equ     $F3A8           ; USRTAB + 2 * 7
xrx_rw:         equ     $F3FC           ; CS120

m_rdprim:                               ; $F380
                out     (PSL_STAT),a
                db      $18,xrx_rw - $F384
                nop
m_wrprim:                               ; $F385: JR xrx_rw + 5. Its second byte
                db      $18,$7A         ; is also LD A,D: xrx_tail, $F386
                out     (PSL_STAT),a
                in      a,(PSL_STAT)
                ret                     ; $F38B
m_clprim:                               ; $F38C
                out     (PSL_STAT),a
                in      a,(PSL_STAT)
                ex      af,af'
                call    cl_jp
                ex      af,af'
                pop     af
                db      $18,xrx_cl - $F398
m_cl_jp:                                ; $F398
                jp      (ix)
m_prim_end:

m_xrx_cl:                               ; CLPRIM, the end
                out     (PSL_STAT),a
                in      a,(PSL_STAT)
                ex      af,af'
                ret
m_xrx_cl_end:

m_xrx_rw:                               ; RDPRIM, after the OUT
                in      a,(PSL_STAT)
                ld      e,(hl)
m_xrx_rw_jr:
                db      $18,xrx_tail - (xrx_rw + 5)
                out     (PSL_STAT),a    ; WRPRIM: xrx_rw + 5 = $F401
                in      a,(PSL_STAT)
                ld      (hl),e
                jr      m_xrx_rw_jr
m_xrx_rw_end:

        IF RAM_BUILD = YES
; Call IX with segment B in page 0. In page 3, in the BASIC line buffer (KBUF).
; Called with DI and the registers of the call in the alternative set.
xrx_seg:        equ     $F530
xrx_cur:        equ     $F558           ; the segment in page 0 now

m_xrx_seg:
                ld      a,(xrx_cur)
                push    af
                ld      a,b
                ld      (xrx_cur),a
                out     (MAP_REG1),a
                in      a,(PSL_STAT)    ; wait for the OUT
                ex      af,af'
                exx
                call    cl_jp
                ex      af,af'
                exx
                di
                pop     af
                ld      (xrx_cur),a
                out     (MAP_REG1),a
                in      a,(PSL_STAT)
                ex      af,af'
                exx
                ret
m_xrx_seg_end:
        ENDIF
        ELSE
m_rdprim:
                out     (PSL_STAT),a
                ld      e,(hl)
                jr      m_wrprm1
m_wrprim:
                out     (PSL_STAT),a
                ld      (hl),e
m_wrprm1:
                ld      a,d
                out     (PSL_STAT),a
                ret
m_clprim:
                out     (PSL_STAT),a
                ex      af,af'
                call    cl_jp
                ex      af,af'
                pop     af
                out     (PSL_STAT),a
                ex      af,af'
                ret
m_cl_jp:
                jp      (ix)
m_prim_end:
                nop
        ENDIF

rdprim:         equ     $F380
wrprim:         equ     rdprim+(m_wrprim-m_rdprim)
clprim:         equ     rdprim+(m_clprim-m_rdprim)
cl_jp:          equ     rdprim+(m_cl_jp-m_rdprim)

; vim:ts=8:expandtab:filetype=z8a:syntax=z8a:
