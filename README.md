# C-BIOS for XRX

Welcome to the **C-BIOS-XRX** repository. This project is a specialized fork of **[C-BIOS](https://cbios.sourceforge.net/)** 0.29a, an open-source BIOS for MSX computers and emulators.

### 🚀 Project Goal: Kickstarting XRX - eXperimental Research X

The primary objective of this fork is to adapt and utilize C-BIOS as the initial firmware kickstart for the **XRX prototype**, a computer with a Zilog Z380 processor and a Yamaha V9958 video chip.

By leveraging the stable, open-source framework of C-BIOS, we can rapidly bring up the core system architecture of the XRX hardware without relying on proprietary, copyrighted system ROMs. This fork serves as the foundational software bridge, allowing the XRX prototype to boot, initialize hardware, and execute code in a clean, compatible environment.

### 🌐 Learn More About XRX

The XRX (Experimental Research X) is a broader hardware and emulation development journey. To see how this repository fits into the overall hardware architecture, check out the main project page:

👉 **[Follow the XRX Project on Hackaday.io](https://hackaday.io/project/205929-xrx-experimental-research-x)**

---

### ✨ What this fork adds

- **Support for the XRX board**, chosen when the BIOS is built. Without it, the build gives the official C-BIOS 0.29a ROMs, byte for byte.
- **A BIOS for the Z380's Extended mode**, which runs from SRAM. Programs can use the whole 4 MB of memory and still call the BIOS for keyboard, screen and sound.
- **XMBOOT**, which starts such programs from Nextor. It is a one-way trip: only RESET goes back to Nextor.
- **Macros and an example** for writing your own programs, and *Penguin Adrift*, a screen saver that shows what is possible.
- **An emulator of the board** (`tools/xrxemu`) and tests that use it.

### 🛠️ Building

You need [Pasmo](https://pasmo.speccy.org/) 0.5.3 or Zilog's ZDS 3.68. On Windows (for ZDS, write `zds` instead of `pasmo`):

| Command | Result | ROMs in |
|---|---|---|
| `make.bat pasmo` | standard C-BIOS | `derived/bin` |
| `make.bat pasmo xrx` | for the XRX board | `derived/xrx/bin` |
| `make.bat pasmo xrxram` | the same, to run from SRAM | `derived/xrxram/bin` |
| `make.bat pasmo xm` | the same, in Extended mode | `derived/xm/bin` |

The three XRX targets differ in where the BIOS runs and in the CPU mode:

| | `xrx` | `xrxram` | `xm` |
|---|---|---|---|
| Runs from | flash | SRAM, slot 3-0 | SRAM, slot 3-0 |
| CPU mode | Native | Native | Extended |
| Started by | power-on or RESET | `RAMBOOT.COM`, from Nextor | `XMBOOT.COM`, from Nextor |
| Finds RAM by | searching the slots | fixed slots: a search would overwrite the BIOS | fixed slots |
| Sub-ROM | a ROM in slot 3-1 | in SRAM, in its own memory segment | in SRAM, in its own memory segment |
| ROMs built | main BIOS for 4 regions, `sub`, `basic`, `music`, `disk` | main BIOS (international), `sub` | main BIOS (international), `sub` |
| Options | `TARGET_XRX` | `TARGET_XRX`, `RAM_BUILD` | `TARGET_XRX`, `RAM_BUILD`, `XM_BUILD` |

- `xrx` is for a permanent BIOS. It must be flashed, and a bad one can leave the board unable to start until it is flashed again. The present version has not been tested on the board from flash.
- `xrxram` is for trying changes safely: nothing is flashed, and RESET brings back the BIOS in flash, and Nextor with it. To make `RAMBOOT.COM`, which also contains a test program, run this after the build:

      powershell -ExecutionPolicy Bypass -File tools\ram_boot\build.ps1

- `xm` is for programs in Extended mode; see below.

On Linux and other Unix-like systems, use `make`, `make TARGET=xrx` and so on. [doc/building.txt](doc/building.txt) has the details, and how to build XMBOOT and run the tests.

### 🐧 Writing programs for Extended mode

To try it without building anything, get `XMBOOT.COM` and the two example programs from the [releases](https://github.com/marcelluspereira/cbios-xrx/releases).

Start with the guide, **[doc/xm-programs.md](doc/xm-programs.md)**: the memory map, what differs from a normal MSX program, and the file format.

Programs are `.XMX` files. This is this project's own format, made for XMBOOT, and not an MSX standard; [the guide describes it](doc/xm-programs.md#the-xmx-file).

The kit is in [tools/xm_sdk](tools/xm_sdk):

- **[xm.inc](tools/xm_sdk/xm.inc)**: the macros, the BIOS entries and the usual system variables. Include it in your program.
- [example.asm](tools/xm_sdk/example.asm): a small, complete program to start from.
- [build.ps1](tools/xm_sdk/build.ps1) builds a program with [sjasmplus](https://github.com/z00m128/sjasmplus); [xmpack.ps1](tools/xm_sdk/xmpack.ps1) joins several files into one `.XMX` file.
- [adrift](tools/xm_sdk/adrift): the source of *Penguin Adrift*.

The macros you will need most:

| Macro | Use |
|---|---|
| `XCALL`, `XJP`, `XJP_Z`, `XJP_NZ`, `XJP_C`, `XJP_NC` | call or jump to your own code at any address (a plain `CALL` or `JP` always goes to the first 64 KB, where the BIOS is) |
| `LDL_HL` | load a full 32-bit address into HL (also BC, DE) |
| `PUSHL_HL`, `POPL_HL` | save and restore all 32 bits (also BC, DE) |
| `LOW_HL` | clear bits 31-16, as every BIOS call needs (also BC, DE) |
| `XHOOK` | have a BIOS hook, for example the timer interrupt, call your code at any address |

`LDL_HL` and the other macros for single Z380 instructions are in [tools/xm_test/z380.inc](tools/xm_test/z380.inc), which `xm.inc` includes.

### ⚠️ Limitations

**From C-BIOS itself, in all builds**

- **There is no MSX-BASIC.** BASIC programs don't run, and neither do programs that call BASIC routines. C-BIOS is mainly made for cartridge games.
- There is no cassette support, and the disk ROM in the source is unfinished. The XRX uses Nextor for files.
- Some BIOS calls do nothing: function key display, touch pad and paddles, the drawing helpers for BASIC, copying pictures between disk and VRAM, and kanji printing.

**In Extended mode**

- Only programs written for it run; normal MSX and Nextor programs don't.
- There are no files after the start: a program is loaded as a whole, up to 3.7 MB. Only RESET goes back to Nextor.
- BIOS calls use only the first 64 KB of memory and need bits 31-16 of the registers to be 0.
- Undefined instructions, including most undocumented Z80 ones, stop the program.

[doc/xm-programs.md](doc/xm-programs.md) has the full rules.

**On the present XRX prototype**

- VDP commands to video pages 0-1 also write to pages 2-3.
- The last byte of each 64 KB of memory can't be used.
- The C-BIOS logo is not shown at the start.

**Not tested yet**

- On the board: hardware sprites, and the sound by ear.
- In Extended mode: printer output, the NMI, and the BIOS call `BLTMV`.

### 📁 Where things are

| Directory | Contents |
|---|---|
| `src` | the C-BIOS source. Changes for the board are between `IF TARGET_XRX = YES` and `ENDIF` (or `RAM_BUILD`, `XM_BUILD`) |
| `src/xrx` | source files that exist only in this fork |
| `tools` | loaders, the kit for programs, the emulator and the tests |
| `doc` | documentation; the changes are in [CHANGELOG.md](CHANGELOG.md) |
| `configs` | configurations for MSX emulators |
| `derived` | everything that a build makes; not in the repository |

---

### ⚖️ License & Acknowledgments

C-BIOS is originally created and maintained by the [C-BIOS Association](https://cbios.sourceforge.net/). It is distributed under the C-BIOS License (check below), a permissive, open-source license allowing redistribution and modification under specific conditions. All credit for the foundational compatibility layer goes to the original authors.

The processor emulation in `tools/xrxemu/x80-emulator` is a separate work with [its own license](tools/xrxemu/x80-emulator/LICENSE).

```text
Copyright (c) 2002-2005 BouKiCHi.  All rights reserved.
Copyright (c) 2003 Reikan.  All rights reserved.
Copyright (c) 2004-2006,2008-2010 Maarten ter Huurne.  All rights reserved.
Copyright (c) 2004-2006,2008-2011 Albert Beevendorp.  All rights reserved.
Copyright (c) 2004-2005 Patrick van Arkel.  All rights reserved.
Copyright (c) 2004,2010-2011 Manuel Bilderbeek.  All rights reserved.
Copyright (c) 2004-2006 Joost Yervante Damad.  All rights reserved.
Copyright (c) 2004-2006 Jussi Pitkänen.  All rights reserved.
Copyright (c) 2004-2007 Eric Boon.  All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY DIRECT, INDIRECT,
INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
