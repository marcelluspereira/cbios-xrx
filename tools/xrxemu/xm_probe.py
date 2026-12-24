#!/usr/bin/env python3
"""Check xrxemu's Extended mode against the Z380 User's Manual: builds a small .COM, runs it, reads the RAM.

  python3 xm_probe.py [path to xrxemu]      (after build.sh; Linux or WSL)

It checks the emulator, not the board: the board's own test is tools/xm_test.
"""
import os
import struct
import subprocess
import sys
import tempfile

here = os.path.dirname(os.path.abspath(__file__))
emu = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '../../derived/xrxemu/xrxemu'))
code, tests, addr = bytearray(), [], 0x8000


def e(h, *words):
    code.extend(bytes.fromhex(h))
    for v in words:
        code.extend(struct.pack('<H', v))


def slot(size):
    global addr
    addr += 4
    return addr - 4


def sp():
    a = slot(2)
    e('ED73', a)                                # LD (a),SP
    return a


# DDIR IW,LW (the first check loads and stores a 32-bit value with it)
def ld32(op, v):
    e('FDC2' + op, v & 0xFFFF, v >> 16)


def check32(name, op, hl, bc, want, carry=None):
    ld32('21', hl)                              # LD HL,hl
    ld32('01', bc)                              # LD BC,bc
    e('B7' + op)                                # OR A (carry off), then the instruction
    a, c = slot(4), slot(1)
    e('FDC022', a)                              # DDIR LW / LD (a),HL
    e('3E00CE0032', c)                          # A = carry; LD (c),A
    tests.append((name, a, 4, want))
    if carry is not None:
        tests.append((name + ' carry', c, 1, carry))


e('F3')                                         # DI
e('FDF7')                                       # SETC XM
e('31', 0xBF00)
s0 = sp()
e('CD', 0)
call = len(code) - 2
s2 = sp()
e('E5')
s3 = sp()
e('E1')
check32('load', '', 0x00123456, 0, 0x00123456)
check32('ADD HL,BC', '09', 0xF000, 0x2000, 0x00011000, 0)
check32('ADD HL,BC, BC = FFFFh', '09', 0x1000, 0xFFFF, 0x00010FFF, 0)
check32('ADD HL,BC over bit 31', '09', 0xFFFF8000, 0x00008000, 0, 1)
check32('ADD HL,HL', '29', 0x8000, 0, 0x00010000, 0)
check32('ADDW HL,BC', 'ED84', 0xF000, 0x2000, 0x1000, 1)
check32('ADDW keeps the upper half', 'ED84', 0x0012F000, 0x2000, 0x00121000, 1)
check32('SBC HL,BC', 'ED42', 0x1000, 0x2000, 0xF000, 1)
check32('INC HL', '23', 0xFFFF, 0, 0x00010000)
check32('DEC HL', '2B', 0, 0, 0xFFFFFFFF)
done = slot(1)
e('FDC021', 0)
e('3EA532', done)
e('18FE')
struct.pack_into('<H', code, call, 0x100 + len(code))
s1 = sp()
e('C9')

with tempfile.TemporaryDirectory() as d:
    open(os.path.join(d, 'XM.COM'), 'wb').write(code)
    subprocess.run([emu, '--dir', d, '--frames', '5', '--ram', os.path.join(d, 'ram'), 'XM.COM'],
                   check=False, cwd=d, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL, timeout=50)
    ram = open(os.path.join(d, 'ram'), 'rb').read()
page2 = ram[0x4000:0x8000]                      # DOS gives page 2 mapper segment 1


def get(a, n):
    return int.from_bytes(page2[a - 0x8000:a - 0x8000 + n], 'little')


if get(done, 1) != 0xA5:
    sys.exit('the probe did not reach its end')
bad = 0
rows = [('CALL frame', get(s0, 2) - get(s1, 2), 4), ('SP after RET', get(s2, 2), get(s0, 2)),
        ('PUSH HL size', get(s2, 2) - get(s3, 2), 2)] + [(n, get(a, z), w) for n, a, z, w in tests]
for name, got, want in rows:
    bad += got != want
    print(f'{"ok " if got == want else "BAD"} {name}: {got:X}' + ('' if got == want else f', expected {want:X}'))
sys.exit(1 if bad else 0)
