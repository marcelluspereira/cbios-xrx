#!/usr/bin/env python3
"""How long a step of each scene takes on the board, estimated: 9 us for a byte sent (measured), and for the CPU 45 clocks
for a byte drawn with a mask, 60 for each part of a row, and 8 for a byte copied or restored, at 14.32 MHz (guessed from the instructions). There are 100 ms."""
import sys
sys.dont_write_bytecode = True
import art
from functools import lru_cache
@lru_cache(None)
def clocks(q):                                  # to draw the picture at q
    c = 0; h = art.blob[q + 1]; q += 2
    while h:
        v = art.blob[q]; c += 60; q += 1
        if v == 0: h -= 1
        elif v >= 128: c += (v & 127) * 8; q += v & 127
        elif v >= 64: c += (v & 63) * 45; q += 2 * (v & 63)
    return c
def cost(old, new):
    lo, hi = {}, {}; size = lambda a: (a[1] - 16, a[0] - 64, *art.blob[int.from_bytes(a[2:5], 'little') - art.BASE:][:2])
    n = max(len(old), len(new)); drawn = 0
    for i in range(n):
        o, w = (old[i] if i < len(old) else None), (new[i] if i < len(new) else None)
        for a in (o, w) if o != w else ():
            if a:
                y, x, wd, h = size(a); a0, a1 = max(x, 0), min(x + wd, 128)
                for r in range(max(y, 0), min(y + h, 212)):
                    if a0 < a1: lo[r] = min(lo.get(r, 999), a0); hi[r] = max(hi.get(r, 0), a1)
    for a in new: drawn += clocks(int.from_bytes(a[2:5], 'little') - art.BASE)
    sent = sum(hi[r] - lo[r] + 4 for r in lo); return sent * .009 + (drawn + len(lo) * 128 * 8) / 14320, sent, drawn
for f in art.SCENES:
    s = f().steps; w = [art.world(t) for t in range(len(s))]; c = [cost(w[t - 1] + s[t - 1][1], w[t] + s[t][1]) for t in range(1, len(s))]; ms = sorted(x[0] for x in c)
    print('%-11s normal %3.0f ms, worst %3.0f ms (%5d bytes sent, drawing %6d clocks), %d of %d over 100 ms' % (f.__name__, ms[len(ms) // 2], *max(c), sum(m > 100 for m in ms), len(ms)))
