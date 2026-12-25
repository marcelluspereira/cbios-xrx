#!/usr/bin/env python3
"""Compare the snapshots of calltest.asm: Native BIOS against Extended mode BIOS. compare.py native.snap xm.snap
A snapshot: id, 64 VDP registers, 32 palette bytes, 128 KB VRAM, RAM 8000h-FFFFh."""
import re, sys
SIZE = 1 + 64 + 32 + 0x20000 + 0x8000
RAM = 1 + 96 + 0x20000
a, b = (open(f, 'rb').read() for f in sys.argv[1:3])
skip = set()
def area(lo, hi): skip.update(range(lo, hi + 1))
area(0xF000, 0xF37F)                            # the stack: 4-byte frames
area(0xF3A8, 0xF3AD); area(0xF380, 0xF39F); area(0xF3FC, 0xF407); area(0xF530, 0xF558)   # copied BIOS code
area(0xFC9E, 0xFC9F); area(0xF3F6, 0xF3F7)      # JIFFY, SCNCNT, REPCNT: when the interrupts fell
area(0xC082, 0xC083); area(0xC08E, 0xC091)      # (tmp, hsp)
area(0xFEE5, 0xFEE6)                            # H.OUTD: the address of chput
area(0xFFFF, 0xFFFF)
REGS = {}                                       # results that need not agree: "id: registers why"
for l in open(sys.argv[0].replace('compare.py', 'undefined.txt')):
    m = re.match(r'([0-9A-F]{2}) +(\S+)', l)
    if m: REGS[int(m[1], 16)] = m[2].split(',')
names = ['AF', 'BC', 'DE', 'HL', 'IX', 'IY']
def hl(s): return int.from_bytes(s[RAM + 0x400C:RAM + 0x4010], 'little')
n = min(len(a), len(b)) // SIZE
bad = 0
if len(a) != len(b) or not n or a[(n - 1) * SIZE] or b[(n - 1) * SIZE]:
    bad = 1; print(f'BAD  {len(a) / SIZE} and {len(b) / SIZE} snapshots, or the last call was not reached')
for i in range(n):
    x, y = a[i * SIZE:(i + 1) * SIZE], b[i * SIZE:(i + 1) * SIZE]
    out = []
    free = REGS.get(x[0], [])
    if y[0] == 0xB4 and hl(y): out.append(f'an interrupt or a call from linear memory changed {hl(y)} register bytes')
    if x[0] != y[0]: out.append(f'id {y[0]:02X}')
    for nm, lo, hi in (('VDP register', 1, 65), ('palette', 65, 97), ('VRAM', 97, RAM)):
        if x[lo:hi] != y[lo:hi]:
            d = [k for k in range(hi - lo) if x[lo + k] != y[lo + k]]
            out.append(f'{nm} {d[0]:X}: {x[lo + d[0]]:02X}/{y[lo + d[0]]:02X} ({len(d)})')
    for k, r in enumerate(names):
        p = RAM + 0x4000 + 4 * k
        p, q = (int.from_bytes(s[p:p + 4], 'little') for s in (x, y))
        if r == 'AF': p, q = p & 0xFFD7, q & 0xFFD7      # flag bits 3 and 5 mean nothing
        if q >> 16 or p >> 16: out.append(f'{r} has a dirty upper half: {p:08X}/{q:08X}')
        elif p != q and r not in free:
            if r == 'AF' and p >> 8 == q >> 8 and 'F' in free: continue
            out.append(f'{r} {p:04X}/{q:04X}')
    # RAM the loader left different (its image and its stack, 8C00h-D605h) and no call has changed does not count
    d = [k for k in range(0x8000) if not (0xC00 <= k < 0x5606 and x[RAM + k] == a[RAM + k] and y[RAM + k] == b[RAM + k]) and x[RAM + k] != y[RAM + k] and 0x8000 + k not in skip and not 0xC000 <= 0x8000 + k < 0xC018]
    if d: out.append('RAM ' + ' '.join(f'{0x8000 + k:04X}:{x[RAM + k]:02X}/{y[RAM + k]:02X}' for k in d[:6]) + (f' ({len(d)})' if len(d) > 6 else ''))
    if out: bad += 1; print(f'BAD  call {x[0]:02X}: ' + '; '.join(out))
print('BAD ' if bad else 'ok  ', f'{n - 1} BIOS calls, Native against Extended mode, {bad} differ')
sys.exit(1 if bad else 0)
