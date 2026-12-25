; the test's log in linear SRAM: mark, length (2 bytes), text. RESET does not clear it.
LOG     equ 3E0000h
MAGLEN  equ 8
    MACRO LOGMAGIC
        db "RAMBOOT1"
    ENDM
