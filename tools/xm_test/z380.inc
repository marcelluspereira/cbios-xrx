; Z380 instructions as sjasmplus macros. Written by tools/z380/gen_inc.py from z380ops.txt:
; the bytes are what ZDS 3.68 gives. Word forms (LDW) change bits 15-0 of a register only.
    MACRO DDIR_LW                  ; DDIR LW
        db 0FDh,0C0h
    ENDM
    MACRO DDIR_IB                  ; DDIR IB
        db 0DDh,0C3h
    ENDM
    MACRO DDIR_IW                  ; DDIR IW
        db 0FDh,0C3h
    ENDM
    MACRO DDIR_IBLW                  ; DDIR IB,LW
        db 0FDh,0C1h
    ENDM
    MACRO DDIR_IWLW                  ; DDIR IW,LW
        db 0FDh,0C2h
    ENDM
    MACRO SETC_LW                  ; SETC LW
        db 0DDh,0F7h
    ENDM
    MACRO RESC_LW                  ; RESC LW
        db 0DDh,0FFh
    ENDM
    MACRO SWAP_BC                  ; SWAP BC
        db 0EDh,00Eh
    ENDM
    MACRO SWAP_DE                  ; SWAP DE
        db 0EDh,01Eh
    ENDM
    MACRO SWAP_HL                  ; SWAP HL
        db 0EDh,03Eh
    ENDM
    MACRO SWAP_IX                  ; SWAP IX
        db 0DDh,03Eh
    ENDM
    MACRO SWAP_IY                  ; SWAP IY
        db 0FDh,03Eh
    ENDM
    MACRO LDIW                  ; LDIW
        db 0EDh,0E0h
    ENDM
    MACRO LDIRW                  ; LDIRW
        db 0EDh,0F0h
    ENDM
    MACRO LDDRW                  ; LDDRW
        db 0EDh,0F8h
    ENDM
    MACRO LDW_BC_iBC                  ; LD BC,(BC)
        db 0DDh,00Ch
    ENDM
    MACRO LDW_BC_iDE                  ; LD BC,(DE)
        db 0DDh,00Dh
    ENDM
    MACRO LDW_BC_iHL                  ; LD BC,(HL)
        db 0DDh,00Fh
    ENDM
    MACRO LDW_DE_iBC                  ; LD DE,(BC)
        db 0DDh,01Ch
    ENDM
    MACRO LDW_DE_iDE                  ; LD DE,(DE)
        db 0DDh,01Dh
    ENDM
    MACRO LDW_DE_iHL                  ; LD DE,(HL)
        db 0DDh,01Fh
    ENDM
    MACRO LDW_HL_iBC                  ; LD HL,(BC)
        db 0DDh,03Ch
    ENDM
    MACRO LDW_HL_iDE                  ; LD HL,(DE)
        db 0DDh,03Dh
    ENDM
    MACRO LDW_HL_iHL                  ; LD HL,(HL)
        db 0DDh,03Fh
    ENDM
    MACRO LDW_iBC_DE                  ; LD (BC),DE
        db 0FDh,01Ch
    ENDM
    MACRO LDW_iBC_HL                  ; LD (BC),HL
        db 0FDh,03Ch
    ENDM
    MACRO LDW_iDE_BC                  ; LD (DE),BC
        db 0FDh,00Dh
    ENDM
    MACRO LDW_iDE_HL                  ; LD (DE),HL
        db 0FDh,03Dh
    ENDM
    MACRO LDW_iHL_BC                  ; LD (HL),BC
        db 0FDh,00Fh
    ENDM
    MACRO LDW_iHL_DE                  ; LD (HL),DE
        db 0FDh,01Fh
    ENDM
    MACRO LDW_iHL_HL                  ; LD (HL),HL
        db 0FDh,03Fh
    ENDM
    MACRO LDW_BC_DE                  ; LD BC,DE
        db 0DDh,002h
    ENDM
    MACRO LDW_BC_HL                  ; LD BC,HL
        db 0FDh,002h
    ENDM
    MACRO LDW_DE_BC                  ; LD DE,BC
        db 0EDh,012h
    ENDM
    MACRO LDW_DE_HL                  ; LD DE,HL
        db 0FDh,012h
    ENDM
    MACRO LDW_HL_BC                  ; LD HL,BC
        db 0EDh,032h
    ENDM
    MACRO LDW_HL_DE                  ; LD HL,DE
        db 0DDh,032h
    ENDM
    MACRO LDW_IX_HL                  ; LD IX,HL
        db 0DDh,037h
    ENDM
    MACRO LDW_IY_HL                  ; LD IY,HL
        db 0FDh,037h
    ENDM
    MACRO LDW_HL_IX                  ; LD HL,IX
        db 0DDh,03Bh
    ENDM
    MACRO LDW_HL_IY                  ; LD HL,IY
        db 0FDh,03Bh
    ENDM
    MACRO EX_BC_DE                  ; EX BC,DE
        db 0EDh,005h
    ENDM
    MACRO EX_BC_HL                  ; EX BC,HL
        db 0EDh,00Dh
    ENDM
    MACRO EX_HL_IX                  ; EX HL,IX
        db 0EDh,033h
    ENDM
    MACRO EX_HL_IY                  ; EX HL,IY
        db 0EDh,03Bh
    ENDM
    MACRO ADDW_HL_BC                  ; ADDW HL,BC
        db 0EDh,084h
    ENDM
    MACRO ADDW_HL_DE                  ; ADDW HL,DE
        db 0EDh,085h
    ENDM
    MACRO SUBW_HL_BC                  ; SUBW HL,BC
        db 0EDh,094h
    ENDM
    MACRO SUBW_HL_DE                  ; SUBW HL,DE
        db 0EDh,095h
    ENDM
    MACRO CPW_HL_BC                  ; CPW HL,BC
        db 0EDh,0BCh
    ENDM
    MACRO CPW_HL_DE                  ; CPW HL,DE
        db 0EDh,0BDh
    ENDM
    MACRO ANDW_HL_BC                  ; ANDW HL,BC
        db 0EDh,0A4h
    ENDM
    MACRO ANDW_HL_DE                  ; ANDW HL,DE
        db 0EDh,0A5h
    ENDM
    MACRO ORW_HL_BC                  ; ORW HL,BC
        db 0EDh,0B4h
    ENDM
    MACRO ORW_HL_DE                  ; ORW HL,DE
        db 0EDh,0B5h
    ENDM
    MACRO ORW_HL_HL                  ; ORW HL,HL
        db 0EDh,0B7h
    ENDM
    MACRO XORW_HL_BC                  ; XORW HL,BC
        db 0EDh,0ACh
    ENDM
    MACRO XORW_HL_DE                  ; XORW HL,DE
        db 0EDh,0ADh
    ENDM
    MACRO NEGW_HL                  ; NEGW HL
        db 0EDh,054h
    ENDM
    MACRO CPLW_HL                  ; CPLW HL
        db 0DDh,02Fh
    ENDM
    MACRO EXTS_A                  ; EXTS A
        db 0EDh,065h
    ENDM
    MACRO EXTSW_HL                  ; EXTSW HL
        db 0EDh,075h
    ENDM
    MACRO MULTW_HL_BC                  ; MULTW HL,BC
        db 0EDh,0CBh,090h
    ENDM
    MACRO MULTW_HL_DE                  ; MULTW HL,DE
        db 0EDh,0CBh,091h
    ENDM
    MACRO MULTUW_HL_BC                  ; MULTUW HL,BC
        db 0EDh,0CBh,098h
    ENDM
    MACRO MULTUW_HL_DE                  ; MULTUW HL,DE
        db 0EDh,0CBh,099h
    ENDM
    MACRO DIVUW_HL_BC                  ; DIVUW HL,BC
        db 0EDh,0CBh,0B8h
    ENDM
    MACRO DIVUW_HL_DE                  ; DIVUW HL,DE
        db 0EDh,0CBh,0B9h
    ENDM
    MACRO SLAW_HL                  ; SLAW HL
        db 0EDh,0CBh,023h
    ENDM
    MACRO SRAW_HL                  ; SRAW HL
        db 0EDh,0CBh,02Bh
    ENDM
    MACRO SRLW_HL                  ; SRLW HL
        db 0EDh,0CBh,03Bh
    ENDM
    MACRO RLW_HL                  ; RLW HL
        db 0EDh,0CBh,013h
    ENDM
    MACRO RRW_HL                  ; RRW HL
        db 0EDh,0CBh,01Bh
    ENDM
    MACRO SRLW_DE                  ; SRLW DE
        db 0EDh,0CBh,039h
    ENDM
    MACRO RRW_DE                  ; RRW DE
        db 0EDh,0CBh,019h
    ENDM
    MACRO LDCTL_HL_SR                  ; LDCTL HL,SR
        db 0EDh,0C0h
    ENDM
    MACRO LDL_BC n
        DDIR_IWLW
        db 01h
        dd n
    ENDM
    MACRO LDL_DE n
        DDIR_IWLW
        db 11h
        dd n
    ENDM
    MACRO LDL_HL n
        DDIR_IWLW
        db 21h
        dd n
    ENDM
    MACRO LDL_SP n
        DDIR_IWLW
        db 31h
        dd n
    ENDM
    MACRO LDL_IX n
        DDIR_IWLW
        db 0DDh,21h
        dd n
    ENDM
    MACRO LDL_IY n
        DDIR_IWLW
        db 0FDh,21h
        dd n
    ENDM
    MACRO LDA_far n
        DDIR_IW
        db 3Ah
        dd n
    ENDM
    MACRO LDfar_A n
        DDIR_IW
        db 32h
        dd n
    ENDM
    MACRO LDW_HL_far n
        DDIR_IW
        db 2Ah
        dd n
    ENDM
    MACRO LDW_far_HL n
        DDIR_IW
        db 22h
        dd n
    ENDM
    MACRO LDW_DE_far n
        DDIR_IW
        db 0EDh,5Bh
        dd n
    ENDM
    MACRO LDW_far_DE n
        DDIR_IW
        db 0EDh,53h
        dd n
    ENDM
    MACRO LDW_BC_far n
        DDIR_IW
        db 0EDh,4Bh
        dd n
    ENDM
    MACRO LDW_far_BC n
        DDIR_IW
        db 0EDh,43h
        dd n
    ENDM
    MACRO LDW_SP_far n
        DDIR_IW
        db 0EDh,7Bh
        dd n
    ENDM
    MACRO LDW_far_SP n
        DDIR_IW
        db 0EDh,73h
        dd n
    ENDM
    MACRO LDW_HL_SP d
        db 0DDh,0CBh,d,31h
    ENDM
    MACRO LDW_SP_HL d
        db 0DDh,0CBh,d,39h
    ENDM
    MACRO LDW_DE_SP d
        db 0DDh,0CBh,d,11h
    ENDM
    MACRO LDW_SP_DE d
        db 0DDh,0CBh,d,19h
    ENDM
    MACRO LDW_iHL n
        db 0EDh,36h
        dw n
    ENDM
    MACRO ADD_SP n
        db 0EDh,82h
        dw n
    ENDM
    MACRO ADDW_HL n
        db 0EDh,86h
        dw n
    ENDM
    MACRO SUBW_HL n
        db 0EDh,96h
        dw n
    ENDM
    MACRO ANDW_HL n
        db 0EDh,0A6h
        dw n
    ENDM
    MACRO XORW_HL n
        db 0EDh,0AEh
        dw n
    ENDM
    MACRO CPW_HL n
        db 0EDh,0BEh
        dw n
    ENDM
    MACRO OUT0_A p
        db 0EDh,39h,p
    ENDM
    MACRO IN0_A p
        db 0EDh,38h,p
    ENDM
