#!/usr/bin/env python3
"""A GIF of a scene, from the same data as the player's: gif.py <scene, as in art.py> [size, default 2]
Writes derived/xm_sdk/adrift-<scene>.gif, 10 pictures a second as on the XRX."""
import struct, sys
import numpy as np
sys.dont_write_bytecode = True
import art

def lzw(px):                                    # 16 colours
    out = bytearray(); acc = n = 0; size = 5; nxt = 18
    def put(c):
        nonlocal acc, n
        acc |= c << n; n += size
        while n >= 8: out.append(acc & 255); acc >>= 8; n -= 8
    put(16)
    codes = {}; w = None                        # codes: (code so far, next dot) -> code
    for p in px:
        if w is None: w = p; continue
        k = w << 4 | p
        if k in codes: w = codes[k]; continue
        put(w); codes[k] = nxt; nxt += 1; w = p
        if nxt > 1 << size:
            if size < 12: size += 1
        if nxt == 4095: put(16); codes = {}; nxt = 18; size = 5
    put(w); put(17)
    if n: out.append(acc & 255)
    return b'\x04' + b''.join(bytes([len(out[i:i + 255])]) + bytes(out[i:i + 255]) for i in range(0, len(out), 255)) + b'\0'

name = sys.argv[1]; Z = int(sys.argv[2]) if len(sys.argv) > 2 else 2
pal = art.PAL[{'meditation': 1, 'penguinator': 1, 'sleep': 2, 'wishing': 2, 'visit': 3}.get(name, 0)]
steps = getattr(art, name)().steps; world = [art.world(t) for t in range(len(steps))]
bg = art.background(); bg = (bg[:, ::2] << 4 | bg[:, 1::2]).astype(np.uint8); mem = bytes(art.blob)
f = b'GIF89a' + struct.pack('<HHBBB', 256 * Z, 212 * Z, 0xB3, 0, 0) + bytes(v * 255 // 7 for c in pal for v in c) + b'!\xFF\x0BNETSCAPE2.0\x03\x01\0\0\0'
old = None
for (_, l), w in zip(steps, world):
    b = art.compose(bg, mem, w + l); a = np.stack([b >> 4, b & 15], 2).reshape(212, 256)
    ys, xs = np.nonzero(a != old) if old is not None else (np.array([0, 211]), np.array([0, 255]))
    y0, y1, x0, x1 = (ys.min(), ys.max() + 1, xs.min(), xs.max() + 1) if len(ys) else (0, 1, 0, 1)
    part = a[y0:y1, x0:x1].repeat(Z, 0).repeat(Z, 1); old = a
    f += b'!\xF9\x04\x04' + struct.pack('<H', 10) + b'\0\0,' + struct.pack('<HHHHB', x0 * Z, y0 * Z, part.shape[1], part.shape[0], 0) + lzw(part.ravel().tolist())
open(art.R + 'xm_sdk/adrift-%s.gif' % name, 'wb').write(f + b';'); print(name, len(steps), 'pictures', len(f) >> 10, 'KB')
