# Programs for the Z380's Extended mode on the XRX

For assembly programmers who know the MSX BIOS. In Extended mode (XM) a program can have code and data anywhere in
the 4 MB of SRAM, and still use the C-BIOS keyboard, screen and sound calls. `XMBOOT.COM` loads it from Nextor.

**One way:** Nextor stops when the program starts, and there are no files after that: everything is loaded at the
start. Only RESET brings Nextor back. XMBOOT warns the user and asks first.

## Build and start the example

    powershell -ExecutionPolicy Bypass -File tools\xm_sdk\build.ps1

This makes `derived\xm_sdk\EXAMPLE.XMX` from `tools\xm_sdk\example.asm`, a good file to start from. For your own:
`build.ps1 -Source C:\...\game.asm -Title "My game"`. It needs sjasmplus (`-Sjasmplus <path>`). On the XRX:

    XMBOOT EXAMPLE.XMX

If the program uses 100000h or higher, XMBOOT also warns that the RAM disk will be erased. It must then be
started from the SD card, not from the RAM disk.

## A larger one: Penguin Adrift

[tools/xm_sdk/adrift](../tools/xm_sdk/adrift/README.md) is a screen saver: a penguin on an ice floe, fourteen small scenes, day and night. It shows how to
use the memory: 690 KB of pictures and scenes that `art.py` prepares, and a player of 1.6 KB that puts them
together in a buffer at 020000h and sends only what changed to SCREEN 5. It uses the CPU only, no VDP commands and no sprites.
Build it (`art.py` needs Python 3 with numpy, for example in WSL):

    python3 tools/xm_sdk/adrift/art.py
    powershell -ExecutionPolicy Bypass -File tools\xm_sdk\adrift\build.ps1

`XMBOOT ADRIFT.XMX` starts it. Keys: 0-9 a scene, P and U the two rare ones, SPACE the next one, S sound, T timing, ESC end. The timing shows the
interrupts that the last step needed (6 or more is too long), and how many steps were late.
The rare scenes come by themselves only after a full day of scenes: P with a chance of 1 %, U with 5 %.
`test.py` there compares the screen in the emulator with the pictures; `speed.py` estimates the time on the board.

## Memory

| Address | Use |
|---|---|
| 0000h-7FFFh | the BIOS: do not write |
| 8000h-80FFh | XMBOOT's starter: keep it if the program returns. 800Ah (`XM_SEED`): 2 bytes that differ at each start, for random numbers |
| 8100h-EFFFh | free: hook stubs, buffers and text for the BIOS |
| F000h-FFFFh | stack and system variables, as on any MSX |
| 010000h-03BFFFh | free after the start; files can't be loaded here |
| 03C000h-03FFFFh | the Sub-ROM: do not write |
| 040000h-3EFFFFh | the program: 3.7 MB for files |
| 3F0000h-3FFFFFh | free after the start; files can't be loaded here |

**The last byte of each 64 KB (04FFFFh, 05FFFFh...) can't be used:** on the XRX a write there can change the slots.
The packer refuses data there. Memory that no file fills has random contents.

## What is different from a normal MSX program

Include `xm.inc`; it has the macros named here, the BIOS entries and the usual system variables.

1. **`CALL nn` and `JP nn` always go to the first 64 KB.** This is right for the BIOS: `call CHPUT` works from
   anywhere. For your own routines use `XCALL`, `XJP`, `XJP_Z`, `XJP_NZ`, `XJP_C`, `XJP_NC`. `JR` and `DJNZ` are as always.
2. **`LD A,(nn)` and `LD HL,(nn)` read the first 64 KB.** For variables above it: `LDA_far`, `LDfar_A`, `LDW_HL_far`,
   `LDW_far_HL`, and the same with BC and DE.
3. **Registers have 32 bits.** `LDL_HL 123456h` loads a whole address; then `LD A,(HL)`, `LDIR` and so on
   work anywhere. `LD HL,nn` changes only bits 15-0. `ADD`, `INC` and `DEC` of a pair work on 32 bits;
   `ADC HL`, `SBC HL` and `ADDW` on 16. `LDIR` counts with 16 bits. `SWAP_HL` exchanges bits 31-16 and 15-0.
4. **`CALL` puts 4 bytes on the stack, `PUSH` puts 2.** Tricks that change the return address must know this.
   `PUSHL_HL` and `POPL_HL` (also BC, DE) save all 32 bits.
5. **At every BIOS call, bits 31-16 of BC, DE, HL, IX, IY and the alternate registers must be 0.** They are 0 at the
   start and after each BIOS call. `LDL_HL 0` clears them; `LOW_HL` (also BC, DE) clears them and keeps bits 15-0.
6. **Addresses given to the BIOS are in the first 64 KB.** To send high memory to VRAM with `LDIRVM`, copy it
   to a buffer at 8100h-EFFFh first, or write to port 98h yourself.
7. **After `SETC_LW` use `RESC_LW` before a BIOS call.** Interrupts may come in either mode.
8. Undefined instructions stop the program: the Penguin Meditation shows the address and the registers.
   This includes most undocumented Z80 instructions.

### Interrupts

`XHOOK H_TIMI, stub, routine` makes the BIOS call `routine`, at any address, 50 or 60 times a second. The stub is
34 bytes (`XSTUB_LEN`) at 8100h-EFFFh. Use `DI` before and `EI` after. The routine ends with `RET`. It may use BC, DE and HL
with all bits, but must leave the upper halves of IX, IY and the alternate registers 0.
`tick` in the example shows it.

### Ending

`RET` with the stack as it was at the start shows "Program ended. Press RESET". Empty the hooks first: `C9h` in their first byte.

## Bigger programs: several files

`build.ps1` makes one block at 040000h. `xmpack.ps1` joins up to 8 files, each with its own address:

    tools\xm_sdk\xmpack.ps1 -Output GAME.XMX -Title "My game" -Start 040000 `
        -Blocks "code.bin@040000,pictures.bin@080000,music.bin@140000" -MemoryEnd 300000

`-MemoryEnd` is the first address after all memory the program uses, if it uses more than its files. XMBOOT
needs it for the RAM disk warning. Addresses are hexadecimal and even.

## The .XMX file

This is this project's own format, made for XMBOOT, and not an MSX standard. XMBOOT recognizes a program by the header, not by
the extension. In release 0.1 the extension was `.XM`; those files still work.

A header of 128 bytes, then the data of all blocks. Low byte first.

| Offset | Bytes | Contents |
|---|---|---|
| 0 | 4 | `XM1`, 1Ah |
| 4 | 4 | start address |
| 8 | 2 | sum of all data as 16-bit words; each carry is added back |
| 10 | 1 | number of blocks, 1-8 |
| 11 | 1 | 0 |
| 12 | 4 | first address after the memory the program uses, up to 400000h |
| 16 | 64 | 8 times: address (4), length (4), both even |
| 80 | 32 | title, not shown yet |
| 112 | 16 | 0 |

XMBOOT checks the header before it asks, and the sum before it starts the program.
