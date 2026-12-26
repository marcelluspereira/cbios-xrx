# Penguin Adrift

A screen saver for the XRX in the Z380's Extended mode: a penguin on an ice floe, fourteen scenes, day and night. It is also an example of a larger program for XMBOOT. Read [the guide](../../../doc/xm-programs.md) first; it explains Extended mode and the `.XMX` file.

| File | Contents |
|---|---|
| `art.py` | draws all pictures, plans all scenes, and writes them as one block of data |
| `adrift.asm` | the player: 1.6 KB of code |
| `build.ps1` | makes `derived\xm_sdk\ADRIFT.XMX` |
| `test.py` | compares the emulator's screen with the pictures, in all scenes |
| `speed.py` | estimates how long the steps of each scene take on the board |
| `gif.py` | makes a GIF of a scene |

## Build and test

First `make.bat pasmo xm` (the pictures use the BIOS's font). `art.py` needs Python 3 with numpy, for example in WSL.

    python3 tools/xm_sdk/adrift/art.py
    powershell -ExecutionPolicy Bypass -File tools\xm_sdk\adrift\build.ps1

The other scripts run in Linux or WSL. `test.py` also needs `make.bat pasmo xrx`, `tools\xmboot\build.ps1` and `tools/xrxemu/build.sh`.

    python3 tools/xm_sdk/adrift/test.py
    python3 tools/xm_sdk/adrift/speed.py
    python3 tools/xm_sdk/adrift/gif.py hiding

`art.py <folder>` also writes an overview picture of each scene there.

## Keys

0-9 a scene, P and U the two rare ones, SPACE the next one, S sound, T timing, ESC end. The timing shows the interrupts that the last step needed (6 or more is too long), then two digits for the number of late steps.

## Memory map

Linear addresses, while the program runs:

| Address | Size | Contents |
|---|---|---|
| 000000h-007FFFh | 32 KB | the BIOS |
| 008000h-0080FFh | 256 bytes | XMBOOT's starter; 800Ah (`XM_SEED`) starts the random numbers |
| 008200h-0087FFh | 1.5 KB | the player's variables |
| 00F000h-00FFFFh | 4 KB | stack and system variables |
| 020000h-02FFFFh | 64 KB | the picture buffer |
| 03C000h-03FFFFh | 16 KB | the Sub-ROM |
| 040000h-04068Fh | 1.6 KB | the player, with the sounds |
| 050000h-0FFFFFh | 704 KB | the data from `art.py`, about 691 KB of it used |
| 100000h-3FFFFFh | 3 MB | not used; the RAM disk (100000h-267FFFh) stays as it is |

The data, in this order. The addresses after the background change with every picture, so `art.py` prints them at each run:

| Size | Contents |
|---|---|
| 57 KB | the background, at 050000h |
| 464 KB | the pictures |
| 2 KB | 64 palettes: 0 day, 16 sunset, 32 night, 48 morning, and the steps between them |
| 2 KB | pictures for the clouds and waves |
| 47 KB | the movement of the clouds and waves: 1152 steps |
| 1 KB | digits for the timing |
| 118 KB | the scenes |
| 112 bytes | a table with the address and number of steps of each scene |

There is room for about one more small scene. Data above 0FFFFFh would go over the RAM disk: `art.py` refuses it.

The variables are below 010000h because `LD A,(nn)` reaches only the first 64 KB:

| Address | Contents |
|---|---|
| 8200h (`NEW`) | the actors of this step |
| 8300h (`OLD`) | the actors of the step before |
| 8400h, 8500h (`ROWMIN`, `ROWMAX`) | the first and last changed byte of each row; FFh = none |
| 8600h (`VARS`) | scene, steps left, time of day, random numbers and so on: see `adrift.asm` |
| 8700h (`SHOWN`) | the actors now on the screen, for `test.py` |

## A step, 10 times a second

    list of actors -> 8200h, compared with 8300h -> changed rows
    background ---+
                  +--> buffer ----> video memory, page 0 (SCREEN 5)
    pictures -----+    only the changed part of each row

The player uses the CPU only: no VDP commands (on the present board those to pages 0-1 also write to pages 2-3) and no sprites.

The buffer and the background have 256 bytes a row, two dots a byte. The screen is 128 bytes wide and begins at byte 64 of row 16, so a picture may lie partly outside it.

## Formats

**An actor** is a picture at a place, 6 bytes: the place in the buffer (2: column, row), then the picture's address (4).

**A step of a scene:** the number of actors, the sound (0 = none), then the actors. Later ones are drawn over earlier ones.

**A picture:** its width in bytes, its height, then for each row a list of parts:

| Byte | Meaning |
|---|---|
| 01h-3Fh | skip so many bytes |
| 40h + n | n pairs follow: a mask (AND), then data (OR) |
| 80h + n | n bytes to copy follow |
| 0 | the end of the row |

There are two dots in a byte, so a picture needs one version for even and one for odd X. `art.py` stores only those that are used. Moving in steps of 2 dots saves memory.

Nothing uses the last byte of a 64 KB block (nnFFFFh), which does not work on the XRX.

## Adding a scene

1. In `art.py`, draw new pictures as functions with `@sprite`, and write the scene as a function that returns `s.end()`. This walks the penguin home and makes the number of steps a multiple of 32, so that the floe's movement goes on.
2. Add it to `SCENES`. The scenes from `fishing` to the one before `sleep` are the choice for the day. The player's `.again` in `adrift.asm` can choose from 8 of them, and there are 7 now. A scene anywhere else must be started by code in `choose`.
3. Add its colours to the list of palettes in the last lines of `art.py`, and to `gif.py` if it does not play by day.
4. For a key, add a line to `digits` in `adrift.asm`, and the key to `keys` and `test.py`.
5. Run `art.py`, `build.ps1`, `test.py` and `speed.py`. A step should take less than 100 ms.

The limits: 32 scenes, and 40 actors in a step, with the clouds, waves and timing.
