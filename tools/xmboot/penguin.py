#!/usr/bin/env python3
"""Draws the penguin of the crash screen and writes src/xrx/xm_penguin.asm: SCREEN 2 patterns, then colours.
penguin.py [picture.png]    The picture is a preview. Only needed to change the drawing.
SCREEN 2 has two colours in each 8 x 1 block, so blocks with more get their two most frequent ones."""
import collections, math, os, struct, sys, zlib
W, H = 96, 72                                   # 12 x 9 characters
BLACK, BLUE, ORANGE, YELLOW, WHITE, GREY = 1, 4, 9, 10, 15, 14
RGB = {BLACK: (0, 0, 0), BLUE: (36, 36, 255), ORANGE: (255, 146, 0), YELLOW: (219, 219, 36), WHITE: (255, 255, 255), GREY: (182, 182, 182)}
img = [[BLACK] * W for _ in range(H)]


def put(c, inside):
    for y in range(H):
        for x in range(W):
            if inside(x + .5, y + .5): img[y][x] = c


def ell(c, cx, cy, rx, ry, turn=0):
    s, k = math.sin(math.radians(turn)), math.cos(math.radians(turn))
    put(c, lambda x, y: (((x - cx) * k + (y - cy) * s) / rx) ** 2 + (((y - cy) * k - (x - cx) * s) / ry) ** 2 <= 1)


def both(c, dx, cy, rx, ry, turn=0):            # and its mirror image
    ell(c, 48 - dx, cy, rx, ry, turn); ell(c, 48 + dx, cy, rx, ry, -turn)


def line(c, pts, r):                            # a round brush along the points
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for i in range(41): ell(c, x0 + (x1 - x0) * i / 40, y0 + (y1 - y0) * i / 40, r, r)


for a in (22, 45, 67, 90, 113, 135, 158):                     # the aura
    s, k = math.sin(math.radians(a)), math.cos(math.radians(a))
    line(YELLOW, [(48 + 25 * k, 26 - 21 * s), (48 + 30 * k, 26 - 26 * s)], .8)
both(BLUE, 25, 61, 15, 6, 12)                   # knees
ell(BLUE, 48, 45, 21, 21)                       # body
ell(BLUE, 48, 20, 14, 13)                       # head
for m in (-1, 1): line(BLUE, [(48 + m * 17, 36), (48 + m * 27, 45), (48 + m * 30, 55)], 3.6)     # flippers
ell(WHITE, 48, 46, 14, 16)                      # belly
both(WHITE, 3.7, 20, 4.3, 7)                    # face, inside two blocks
for m in (-1, 1): line(BLUE, [(48 + m * x, 19 + y) for x, y in ((2, 0), (3.2, 1.2), (4.8, 1.2), (6, 0))], .7)     # closed eyes
put(ORANGE, lambda x, y: abs(x - 48) / 5 + abs(y - 25) / 3 <= 1)                                # beak
both(ORANGE, 12, 65, 13, 4.5, -8)               # crossed feet
for m in (-1, 1):
    for i in (0, 4): line(BLACK, [(48 + m * (20 + i), 62.5 + i * .2), (48 + m * (17 + i), 65)], .5)     # toes
line(BLACK, [(44, 62), (52, 68)], .6)
both(ORANGE, 30, 57, 2.6, 2.6)                  # flipper tips on the knees

pat, col = [], []
for ty in range(H // 8):
    for tx in range(W // 8):
        for y in range(ty * 8, ty * 8 + 8):
            row = img[y][tx * 8:tx * 8 + 8]
            two = [c for c, _ in collections.Counter(row).most_common(2)]
            fg, bg = (two + [BLACK])[:2] if len(two) > 1 else (two[0], BLACK)
            near = lambda c: c if c in (fg, bg) else min((fg, bg), key=lambda d: sum((p - q) ** 2 for p, q in zip(RGB[c], RGB[d])))
            row = [near(c) for c in row]
            img[y][tx * 8:tx * 8 + 8] = row
            pat.append(sum((c == fg) << (7 - i) for i, c in enumerate(row))); col.append(fg << 4 | bg)
out = ['; The penguin of the crash screen (xm.asm), written by tools/xmboot/penguin.py: 12 x 9 characters of SCREEN 2.', '']
for name, data in (('xm_penguin', pat), ('xm_penguin_colours', col)):
    out.append(name + ':')
    for i in range(0, len(data), 16): out.append('                db      ' + ','.join('$%02X' % b for b in data[i:i + 16]))
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../src/xrx/xm_penguin.asm'), 'w', newline='').write('\r\n'.join(out) + '\r\n')
if len(sys.argv) > 1:
    Z = 6
    raw = b''.join((b'\0' + b''.join(bytes(RGB[c]) * Z for c in r)) * Z for r in img)
    ch = lambda t, b: struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b))
    open(sys.argv[1], 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', W * Z, H * Z, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw)) + ch(b'IEND', b''))
