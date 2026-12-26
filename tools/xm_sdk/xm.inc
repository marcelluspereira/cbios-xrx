; For programs in the Z380's Extended mode on the XRX, started by XMBOOT.COM. Guide: doc/xm-programs.md
; sjasmplus --longptr --inc=tools\xm_sdk --inc=tools\xm_test (build.ps1 does this)
        include "z380.inc"

; ---- calls and jumps. CALL nn and JP nn go to the first 64 KB: to the BIOS. JR and DJNZ stay near the program ----
    MACRO XADR op, to
        DDIR_IB
        db op
        dw (to) & 0FFFFh
        db (to) >> 16
    ENDM
    MACRO XCALL to              ; a routine anywhere
        XADR 0CDh, to
    ENDM
    MACRO XJP to
        XADR 0C3h, to
    ENDM
    MACRO XJP_Z to
        XADR 0CAh, to
    ENDM
    MACRO XJP_NZ to
        XADR 0C2h, to
    ENDM
    MACRO XJP_C to
        XADR 0DAh, to
    ENDM
    MACRO XJP_NC to
        XADR 0D2h, to
    ENDM

; ---- 32 bits on the stack ----
    MACRO PUSHL_BC
        DDIR_LW
        push bc
    ENDM
    MACRO PUSHL_DE
        DDIR_LW
        push de
    ENDM
    MACRO PUSHL_HL
        DDIR_LW
        push hl
    ENDM
    MACRO POPL_BC
        DDIR_LW
        pop bc
    ENDM
    MACRO POPL_DE
        DDIR_LW
        pop de
    ENDM
    MACRO POPL_HL
        DDIR_LW
        pop hl
    ENDM

; ---- bits 31-16 = 0, the rest and the flags stay. Needed in all registers at each BIOS call ----
    MACRO LOW_BC
        push bc
        LDL_BC 0
        pop bc
    ENDM
    MACRO LOW_DE
        push de
        LDL_DE 0
        pop de
    ENDM
    MACRO LOW_HL
        push hl
        LDL_HL 0
        pop hl
    ENDM

; ---- a BIOS hook (5 bytes, for example H_TIMI) calls a routine anywhere. stub: XSTUB_LEN free bytes in the first
; 64 KB. The routine gets A as the BIOS left it, and may change the upper halves of BC, DE and HL, not of others.
; Changes A, BC, DE, HL; interrupts must be off when it is H_TIMI or H_KEYI.
XSTUB_LEN equ 34
    MACRO XHOOK hook, stub, to
        LDL_HL .code
        ld de,stub
        ld bc,XSTUB_LEN
        ldir
        LOW_HL
        ld hl,stub
        ld (hook + 1),hl
        ld a,0C3h
        ld (hook),a
        jr .end
.code:  XCALL to
        LOW_BC
        LOW_DE
        LOW_HL
        ret
        ASSERT $ - .code == XSTUB_LEN
.end:
    ENDM

; ---- memory ----
XM_LOAD equ 040000h             ; programs load from here to 3EFFFFh
XM_LOW  equ 8100h               ; free in the first 64 KB: 8100h-EFFFh
XM_SEED equ 800Ah               ; 2 bytes from XMBOOT, different at each start: for random numbers

; ---- BIOS (all other calls of the MSX2+ BIOS exist too) ----
RDVRM   equ 004Ah
WRTVRM  equ 004Dh
FILVRM  equ 0056h
LDIRMV  equ 0059h
LDIRVM  equ 005Ch
CHGMOD  equ 005Fh
CHGCLR  equ 0062h
GRPPRT  equ 008Dh
GICINI  equ 0090h
WRTPSG  equ 0093h
RDPSG   equ 0096h
CHSNS   equ 009Ch
CHGET   equ 009Fh
CHPUT   equ 00A2h
BEEP    equ 00C0h
POSIT   equ 00C6h
GTSTCK  equ 00D5h
GTTRIG  equ 00D8h
SNSMAT  equ 0141h
KILBUF  equ 0156h
NRDVRM  equ 0174h
NWRVRM  equ 0177h
; ---- system variables and hooks ----
LINL40  equ 0F3AEh
RG9SAV  equ 0FFE8h
FORCLR  equ 0F3E9h
JIFFY   equ 0FC9Eh
H_KEYI  equ 0FD9Ah
H_TIMI  equ 0FD9Fh
