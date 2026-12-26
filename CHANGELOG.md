# Changelog of C-BIOS for XRX

Changes in this fork since the official C-BIOS 0.29a, newest first. Release 0.1 also contains everything below it.
For the changes in C-BIOS itself, see its [website](https://cbios.sourceforge.net/); [doc/changelog-old.txt](doc/changelog-old.txt) covers it up to 2010.

"Tested on the board" means on the XRX prototype. The rest was tested only in an emulator or by comparing ROMs.

## After release 0.1.2

### Added
- A description of Penguin Adrift: memory map, formats and how to add a scene, in [tools/xm_sdk/adrift](tools/xm_sdk/adrift/README.md). `art.py` prints the map of its data.

## 0.1.2 (2026-12-26)

### Fixed
- Penguin Adrift: the pirate captain keeps both eyes when he uses his spyglass, and his whiskers stand out from the sky.

## 0.1.1 (2026-12-26)

### Changed
- Programs for XMBOOT now have the extension `.XMX`, because `.XM` is also used for music files. The format is the same, and old files still work.

## 0.1 (2026-12-26)

### Added
- Penguin Adrift: two rare scenes, which may follow the last scene of a day: a visitor from the future (1 %, key P) and a visitor from space (5 %, key U).

### Changed
- XMBOOT gives programs a number that differs at each start, for random numbers (`XM_SEED`).
- Penguin Adrift: the pirate ship sails under the flag of the Dutch West India Company.
- The source files that exist only in this fork are now in `src/xrx`. The ROMs are the same as before.
- New README, with the limitations, and this changelog.

## 2026-12-25

### Added
- **Extended mode BIOS** (`make.bat pasmo xm`): C-BIOS running from SRAM in the Z380's Extended mode. Tested on the board.
- **BIOS in SRAM** (`make.bat pasmo xrxram`) and `RAMBOOT.COM`, which starts and tests it from Nextor without flashing anything. Tested on the board.
- **XMBOOT.COM** starts the Extended mode BIOS from Nextor. Without a file name it runs a demonstration with a memory test; with one, it loads a program of up to 3.7 MB. Tested on the board; the memory test found 4096 KB without errors.
- **Penguin Meditation**: a crash screen with the address and the registers, shown when a program in Extended mode runs an undefined instruction.
- **Kit for Extended mode programs** in `tools/xm_sdk`: macros, a packer, an example and a guide, [doc/xm-programs.md](doc/xm-programs.md).
- **Penguin Adrift**, a screen saver with twelve scenes, as a larger example. Tested on the board on 2026-12-26, in its present version.
- Tests: comparison with the official ROMs (`tools/check_build.ps1`), BIOS calls in Native and Extended mode (`tools/xm_check`), and the standard and XRX builds in openMSX (`tools/bios_test`).

### Changed
- All changes for the board are now build options. Without them, the 19 ROMs are the official C-BIOS 0.29a ones, byte for byte.
- `make.bat` takes a target, reports ROMs that failed, and builds with ZDS without administrator rights or Python.
- XRX builds match the present hardware: 7 I/O wait states, I/O clock = CPU clock / 4, and an `IN` after each slot change so that it takes effect before the next memory access.
- XRX builds: `RDPRIM`, `WRPRIM` and `CLPRIM` are at their standard addresses again.

### Fixed
- ZDS builds: numbers inside texts were converted by mistake, and filled areas got zeros instead of their fill value.
- XRX builds: `ENASLT` could briefly put the wrong slot in pages 0-2 when it changed a secondary slot.
- XRX builds: `ESC L` (insert line) wrote to the wrong addresses, and `ESC L` and `ESC M` (delete line) went wrong on the last lines of the screen.

### Removed
- XRX builds: the VDP delays, the late start of the VDP interrupt and the built-in display test. The board's CPLD now times the VDP accesses.

## 2026-12-24

### Added
- `tools/xrxemu`, an emulator of the board, first written for the XRX port of Starflight.
- `XMTEST.COM`, a test of the Z380's Extended mode. Tested on the board: 20 of 20 checks passed.

## 2026-07-04

### Added
- First version for the XRX, based on C-BIOS 0.29a: the board's slot layout, start-up of the Z380, and VDP accesses slow enough for the V9958. Tested on the board: it started reliably.
