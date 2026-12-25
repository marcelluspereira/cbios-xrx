; The calls, in order. The id is only a name for the report: hh = main BIOS entry, or mode and number.
; Not called: CHKRAM, RDSLT, WRSLT, ENASLT (tools/ram_boot tests them), CALBAS (it stops), and what waits for a key.
        CASE 01h, 0020h, 0, 0, 1234h, 1234h     ; DCOMPR
        CASE 02h, 0020h, 0, 0, 1235h, 0FFFFh
        CASE 03h, 0010h, 0, 0, 0, BUF           ; CHRGTR
        CASE 04h, 0028h, 0, 0, 0, 0             ; GETYPR
        CASE 05h, 003Bh, 0, 0, 0, 0             ; INITIO
        CASE 06h, 003Eh, 0, 0, 0, 0             ; INIFNK
        CASE 07h, 0041h, 0, 0, 0, 0             ; DISSCR
        CASE 08h, 0044h, 0, 0, 0, 0             ; ENASCR
        CASE 09h, 0047h, 0, 0F507h, 0, 0FFFFh   ; WRTVDP
        CASE 0Ah, 0047h, 0, 01817h, 0, 0
        CASE 0Bh, 0047h, 0, 0017h, 0, 0
        CASE 0Ch, 0047h, 0, 0019h, 0, 0         ; R#25
        CASE 0Dh, 0099h, 0, 0, 0, 0             ; STRTMS
        CASE 0Eh, 0090h, 0, 0, 0, 0             ; GICINI
        CASE 0Fh, 0093h, 2, 0, 005Ah, 0         ; WRTPSG
        CASE 10h, 0096h, 2, 0, 0, 0             ; RDPSG
; screen 0 and 1: VRAM, characters, escape codes, scrolling
        SETB 0F3AEh, 40
        MODE 11h, 0
        CASE 12h, 004Dh, 41h, 0, 0, 100h        ; WRTVRM
        CASE 13h, 004Ah, 0, 0, 0, 100h          ; RDVRM
        CASE 14h, 0050h, 0, 0, 0, 3FFFh         ; SETRD
        CASE 15h, 0053h, 0, 0, 0, 3FFFh         ; SETWRT
        CASE 16h, 0056h, 2Eh, 1, 0, 200h        ; FILVRM: 1, 100h, 101h, 0 (= 64 KB) bytes
        CASE 17h, 0056h, 2Fh, 100h, 0, 210h
        CASE 18h, 0056h, 30h, 101h, 0, 1000h
        CASE 19h, 0056h, 20h, 0, 0, 0
        MODE 1Ah, 0
        CASE 1Bh, 005Ch, 0, 1, 140h, BUF        ; LDIRVM
        CASE 1Ch, 005Ch, 0, 100h, 180h, BUF
        CASE 1Dh, 005Ch, 0, 0FFh, 280h, BUF
        CASE 1Eh, 0059h, 0, 101h, BUF + 100h, 180h      ; LDIRMV
        CASE 1Fh, 0059h, 0, 1, BUF + 210h, 140h
        TEXT 20h, "Hello, world"
        db 5, 21h, 13, 10, 9, "tab", 8, 8, 28, 29, 30, 31, 11, "home", 0
        db 5, 22h, 27, "Y", 32 + 5, 32 + 10, "at 5,10", 27, "K", 27, "A", "a", 27, "B", "b", 27, "C", 27, "D", 0
        db 5, 23h, 27, "Y", 32 + 9, 32 + 0, 27, "L", "inserted", 0
        db 5, 24h, 27, "Y", 32 + 3, 32 + 0, 27, "M", "deleted", 0
        db 5, 25h, 27, "Y", 32 + 22, 32 + 0, 27, "L", "L23", 27, "M", "M23", 0
        db 5, 26h, 27, "Y", 32 + 23, 32 + 0, 27, "L", "L24", 27, "M", "M24", 0
        db 5, 27h, 13, 10, "scroll", 13, 10, "scroll 2", 13, 10, 0
        db 5, 28h, "a line that is longer than the screen is wide, so that it goes on in the next one", 0
        db 5, 29h, 27, "x4", "block", 27, "y4", 27, "x5", "no cursor", 27, "y5", 1, 41h, 7, 127, 0
        db 5, 2Ah, 27, "Y", 32 + 12, 32 + 5, 27, "J", 0
        CASE 2Bh, 00C6h, 0, 0, 0, 0A05h         ; POSIT
        CASE 2Ch, 0168h, 0, 0, 0, 0205h         ; EOL
        CASE 2Dh, 0018h, 41h, 0, 0, 0           ; OUTDO
        CASE 2Eh, 00ABh, 41h, 0, 0, 0           ; CNVCHR
        CASE 2Fh, 00C3h, 0, 0, 0, 0             ; CLS (Z = 0: nothing) ...
        CASE 30h, 00C9h, 0, 0, 0, 0             ; FNKSB
        CASE 31h, 00CFh, 0, 0, 0, 0             ; DSPFNK
        CASE 32h, 00CCh, 0, 0, 0, 0             ; ERAFNK
        CASE 33h, 00C0h, 0, 0, 0, 0             ; BEEP
        SETB 0F3AEh, 80                         ; 80 columns
        MODE 34h, 0
        db 5, 35h, "80 columns", 13, 10, 27, "Y", 32 + 9, 32 + 40, 27, "L", "x", 27, "M", 27, "K", 0
        SETB 0F3AEh, 40
        MODE 36h, 1
        db 5, 37h, "screen 1", 13, 10, 27, "Y", 32 + 23, 32, "y", 10, 10, 27, "L", 0
        CASE 38h, 0062h, 0, 0, 0, 0             ; CHGCLR
        CASE 39h, 0069h, 0, 0, 0, 0             ; CLRSPR
        CASE 3Ah, 0084h, 0FFh, 0, 0, 0          ; CALPAT
        CASE 3Bh, 0087h, 31, 0, 0, 0            ; CALATR
        CASE 3Ch, 008Ah, 0, 0, 0, 0             ; GSPSIZ
        SETB 0F3E0h, 0E2h                       ; 16x16 sprites
        CASE 3Dh, 0084h, 63, 0, 0, 0
        CASE 3Eh, 006Ch, 0, 0, 0, 0             ; INITXT, INIT32, INIGRP, INIMLT
        CASE 3Fh, 006Fh, 0, 0, 0, 0
        CASE 40h, 0072h, 0, 0, 0, 0
        CASE 41h, 0075h, 0, 0, 0, 0
        CASE 42h, 0078h, 0, 0, 0, 0             ; SETTXT, SETT32, SETGRP, SETMLT
        CASE 43h, 007Bh, 0, 0, 0, 0
        CASE 44h, 007Eh, 0, 0, 0, 0
        CASE 45h, 0081h, 0, 0, 0, 0
        CASE 46h, 00D2h, 0, 0, 0, 0             ; TOTEXT
; keyboard, joystick, queue, interrupt
        KEYS "ab"
        CASE 47h, 009Ch, 0, 0, 0, 0             ; CHSNS
        CASE 48h, 009Fh, 0, 0, 0, 0             ; CHGET
        CASE 49h, 0156h, 0, 0, 0, 0             ; KILBUF
        db 6, "line", 3, 0
        CASE 4Ah, 00B1h, 0, 0, 0, 0             ; INLIN, ended with STOP
        db 6, "line", 14, 0
        CASE 4Bh, 00B4h, 0, 0, 0, 0             ; QINLIN, ended with CTRL-N
        db 6, 3, 0
        CASE 4Ch, 00AEh, 0, 0, 0, 0             ; PINLIN
        CASE 4Dh, 00B7h, 0, 0, 0, 0             ; BREAKX, ISCNTC, CKCNTC
        CASE 4Eh, 00BAh, 0, 0, 0, 0
        CASE 4Fh, 00BDh, 0, 0, 0, 0
        CASE 50h, 00D5h, 0, 0, 0, 0             ; GTSTCK, GTTRIG, GTPAD, GTPDL
        CASE 51h, 00D5h, 1, 0, 0, 0
        CASE 52h, 00D8h, 0, 0, 0, 0
        CASE 53h, 00D8h, 1, 0, 0, 0
        CASE 54h, 00DBh, 0, 0, 0, 0
        CASE 55h, 00DEh, 1, 0, 0, 0
        CASE 56h, 00F6h, 0, 0, 0, 0             ; LFTQ
        CASE 57h, 00F9h, 0, 0, 55h, 0           ; PUTQ
        CASE 58h, 0132h, 0, 0, 0, 0             ; CHGCAP
        CASE 59h, 0135h, 0, 0, 0, 0             ; CHGSND
        CASE 5Ah, 0138h, 0, 0, 0, 0             ; RSLREG
        CASE 5Bh, 0141h, 3, 0, 0, 0             ; SNSMAT
        CASE 5Ch, 0150h, 1, 0, 0, 0             ; GETVCP, GETVC2
        CASE 5Dh, 0153h, 0, 0, 0, 5
        CASE 5Eh, 0165h, 0, 0, 0, 0             ; CHKNEW
        SETW 0FC9Eh, 0FFFFh                     ; JIFFY goes over FFFFh
        TICK 5Fh
; graphics: screen 2, then 4 to 8
        MODE 60h, 2
        CASE 61h, 0111h, 0, 0FFh, 0BFh, 0       ; MAPXY, corners and far outside
        CASE 62h, 0111h, 0, 0FFF8h, 0FFF8h, 0
        CASE 63h, 0114h, 0, 0, 0, 0             ; FETCHC
        CASE 64h, 010Eh, 0, 100h, 0C0h, 0       ; SCALXY
        SETW 0FCB7h, 10
        SETW 0FCB9h, 10
        CASE 65h, 008Dh, 41h, 0, 0, 0           ; GRPPRT
        CASE 66h, 008Dh, 42h, 0, 0, 0
        CASE 67h, 008Dh, 13, 0, 0, 0
        SETW 0FCB7h, 0FFFCh                     ; negative positions
        SETW 0FCB9h, 0FFFCh
        CASE 68h, 008Dh, 43h, 0, 0, 0
        SETW 0FCB9h, 0FFFCh
        CASE 69h, 008Dh, 13, 0, 0, 0
        CASE 6Ah, 0117h, 0, 0, 0, 0             ; STOREC .. SCANL
        CASE 6Bh, 011Ah, 5, 0, 0, 0
        CASE 6Ch, 011Dh, 0, 0, 0, 0
        CASE 6Dh, 0120h, 0, 0, 0, 0
        CASE 6Eh, 00FCh, 0, 0, 0, 0
        CASE 6Fh, 00FFh, 0, 0, 0, 0
        CASE 70h, 0102h, 0, 0, 0, 0
        CASE 71h, 0108h, 0, 0, 0, 0
        MODE 72h, 3
        MODE 73h, 4
        MODE 74h, 5
        CASE 75h, 016Bh, 12h, 100h, 0, 7F80h    ; BIGFIL: across 32 KB, and 64 KB
        CASE 76h, 016Bh, 34h, 0, 0, 0
        CASE 77h, 0177h, 56h, 0, 0, 0FFFFh      ; NWRVRM, NRDVRM, NSETRD, NSETWR
        CASE 78h, 0174h, 0, 0, 0, 0FFFFh
        CASE 79h, 016Eh, 0, 0, 0, 8000h
        CASE 7Ah, 0171h, 0, 0, 0, 0C000h
        CASE 7Bh, 005Ch, 0, 100h, 0FF80h, BUF   ; LDIRVM over the end of 64 KB of VRAM
        SETW 0FCB7h, 20
        SETW 0FCB9h, 20
        CASE 7Ch, 008Dh, 41h, 0, 0, 0           ; GRPPRT in screen 5
        SETW 0FCB7h, 0FFFCh
        CASE 7Dh, 008Dh, 42h, 0, 0, 0
        SUBC 7Eh, 00D1h, 5, 0, 0, 0             ; Sub-ROM: CHGMOD, the text and graphics modes
        SUBC 7Fh, 00D5h, 0, 0, 0, 0
        SUBC 80h, 00D9h, 0, 0, 0, 0
        SUBC 81h, 00DDh, 0, 0, 0, 0
        SUBC 82h, 00E1h, 0, 0, 0, 0
        SUBC 83h, 00F5h, 0, 0, 0, 0             ; CLRSPR, CALPAT, CALATR, GSPSIZ, GETPAT
        SUBC 84h, 00F9h, 5, 0, 0, 0
        SUBC 85h, 00FDh, 5, 0, 0, 0
        SUBC 86h, 0101h, 0, 0, 0, 0
        SUBC 87h, 0105h, 41h, 0, 0, 0
        SUBC 88h, 0109h, 77h, 0, 0, 1234h       ; WRTVRM, RDVRM, CHGCLR, CLS, CLRTXT
        SUBC 89h, 010Dh, 0, 0, 0, 1234h
        SUBC 8Ah, 0111h, 0, 0, 0, 0
        SUBC 8Bh, 0115h, 0, 0, 0, 0
        SUBC 8Ch, 0119h, 0, 0, 0, 0
        SUBC 8Dh, 012Dh, 0, 0F407h, 0, 0        ; WRTVDP, VDPSTA
        SUBC 8Eh, 0131h, 1, 0, 0, 0
        MODE 8Fh, 5
        SUBC 90h, 0141h, 0, 0, 0, 0             ; INIPLT, RSTPLT, GETPLT, SETPLT
        SUBC 91h, 0145h, 0, 0, 0, 0
        SUBC 92h, 0149h, 0, 0, 0700h, 0         ; (colour in D and in A)
        SUBC 93h, 0149h, 7, 0, 0, 0
        SUBC 94h, 014Dh, 23h, 0, 0504h, 0
        SETB 0FAF5h, 1                          ; DPPAGE, ACPAGE
        SETB 0FAF6h, 1
        SUBC 95h, 013Dh, 0, 0, 0, 0             ; SETPAG
        SETB 0FAF5h, 0
        SETB 0FAF6h, 0
        SUBC 96h, 013Dh, 0, 0, 0, 0
        SUBC 97h, 0091h, 0, 20, 30, 0           ; MAPXYC, READC, SETATR, SETC, SCALXY
        SUBC 98h, 0095h, 0, 0, 0, 0
        SUBC 99h, 0099h, 7, 0, 0, 0
        SUBC 9Ah, 009Dh, 0, 0, 0, 0
        SUBC 9Bh, 008Dh, 0, 300h, 300h, 0
        SETW 0FCB3h, 10                         ; GXPOS, GYPOS
        SETW 0FCB5h, 20
        SUBC 9Ch, 00CDh, 0, 60, 70, 0           ; NVBXFL (BC, DE)-(GXPOS, GYPOS), both orders, NVBXLN
        SUBC 9Dh, 00CDh, 0, 2, 3, 0
        SUBC 9Eh, 00C9h, 0, 60, 70, 0
        SUBC 9Fh, 0085h, 0, 100, 50, 0          ; DOGRPH
        SETW 0F562h, 0                          ; SX SY DX DY NX NY, ARG, LOGOP
        SETW 0F564h, 0
        SETW 0F566h, 100
        SETW 0F568h, 100
        SETW 0F56Ah, 16
        SETW 0F56Ch, 16
        SETB 0F56Fh, 0
        SETB 0F570h, 0
        SUBC 0A0h, 0191h, 0, 0, 0, 0F562h       ; BLTVV
        SETW BUF + 300h, 8                      ; BLTVM: size, then the picture
        SETW BUF + 302h, 4
        SETW 0F562h, BUF + 300h
        SUBC 0A1h, 0195h, 0, 0, 0, 0F562h
        MODE 0A2h, 6
        SETW 0FCB7h, 20
        SETW 0FCB9h, 20
        CASE 0A3h, 008Dh, 41h, 0, 0, 0
        MODE 0A4h, 7
        CASE 0A5h, 008Dh, 41h, 0, 0, 0
        SUBC 0A6h, 013Dh, 0, 0, 0, 0
        MODE 0A7h, 8
        CASE 0A8h, 008Dh, 41h, 0, 0, 0
        CASE 0A9h, 0062h, 0, 0, 0, 0
        SUBC 0AAh, 01B5h, 1, 0, 0, 0            ; CHGMDP
        SUBC 0ABh, 017Dh, 0, 0, 0, 0            ; BEEP
        SUBC 0ACh, 01F9h, 5, 700h, 0, 0         ; WRTCLK, REDCLK
        SUBC 0ADh, 01F5h, 0, 700h, 0, 0
        CASE 0AEh, 00C3h, 0, 0, 0, 0
        MODE 0AFh, 0
        CASE 0B0h, w_calslt, 41h, 0, 0, 0
        CASE 0B1h, w_flash, 0, 0, 1235h, 1234h
        CASE 0B2h, w_callf, 41h, 0, 0, 0
        CASE 0B3h, w_jiffy, 0, 0, 0, 0
        CASE 0B4h, w_high, 0, 0, 0, 0           ; HL must be 0
        CASE 0B6h, 3193h, 0, 0, 7, 0C000h       ; MULTIPLE of the BASIC part
        CASE 0B7h, 3193h, 0, 0, 0, 3
        SUBC 0B8h, 00E9h, 0, 0, 0, 0            ; SETT32, SETGRP, SETMLT, SETTXT
        SUBC 0B9h, 00EDh, 0, 0, 0, 0
        SUBC 0BAh, 00F1h, 0, 0, 0, 0
        SUBC 0BBh, 00E5h, 0, 0, 0, 0
        ; not here: BLTMV, because the emulator has no VDP command LMCM
        CASE 0BEh, 014Ah, 0, 0, 0, 0            ; ISFLIO
        CASE 0BFh, 0162h, 0, 0, 0, 0            ; CHKSLZ
        CASE 0C0h, 017Ah, 0, 0, 0, 0            ; RDRES
        CASE 0C1h, 00F3h, 1, 0, 0, 0            ; STMOTR
        CASE 0C2h, 0144h, 0, 0, 0, 0            ; PHYDIO, only its hook here
        MODE 0C3h, 0
        TEXT 0B5h, "end"
