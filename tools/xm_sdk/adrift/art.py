#!/usr/bin/env python3
"""Penguin Adrift: draws all pictures, plans all scenes, and writes derived/xm_sdk/adrift_art.bin (for 050000h) and
adrift_art.inc. Needs numpy and the BIOS of "make.bat pasmo xm" (for its font).  art.py [folder] : also pictures there.

A picture for the player: width in bytes, height, then for each row: 1-3Fh = skip so many bytes; 40h + n = n times a
mask (AND) and data (OR); 80h + n = n bytes to copy; 0 = the end of the row.
Even and odd X need different ones; only those in use are kept. A scene is a list of steps, 10 a second: number of actors, sound, then 6 bytes
for each actor: place in the player's buffer (2), linear address of the picture (3), 0. The buffer has 256 bytes a
row; the screen begins at column 64 of row 16, so an actor may lie outside it. Nothing uses nnFFFFh."""
import math, os, struct, sys, zlib
import numpy as np
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../derived/')
BASE = 0x50000
SKY1, SKY2, SKY3, STAR, DISC, SEA, LIGHT, DEEP, ICE, SHADE, NAVY, ORANGE, BLACK, RED, WHITE, BROWN = range(16)
#        sky1     sky2     sky3     star     disc     sea      light    deep     ice      shade    navy     orange   black    red      white    brown
PAL = ['2,4,7', '3,5,7', '5,6,7', '2,4,7', '7,7,3', '1,4,6', '3,6,7', '0,3,5', '7,7,7', '4,6,7', '1,1,3', '7,4,0', '0,0,0', '6,1,1', '7,7,7', '4,2,1'], \
      ['3,2,5', '6,3,4', '7,5,3', '3,2,5', '7,5,1', '2,2,5', '6,4,4', '1,1,4', '7,6,5', '5,4,5', '1,0,2', '7,3,0', '0,0,0', '5,1,1', '7,6,5', '4,2,1'], \
      ['0,0,2', '0,1,3', '1,1,4', '7,7,6', '7,7,6', '0,1,3', '1,3,5', '0,0,2', '3,4,6', '2,2,5', '0,0,1', '5,3,1', '0,0,0', '4,0,1', '5,6,7', '2,1,2'], \
      ['3,3,6', '5,4,6', '7,5,5', '3,3,6', '7,6,3', '2,4,6', '5,6,6', '1,3,5', '7,6,6', '5,5,6', '1,1,3', '7,4,0', '0,0,0', '6,1,1', '7,7,6', '4,2,1']
PAL = [[tuple(map(int, c.split(','))) for c in p] for p in PAL]
rom = open(R + 'xm/bin/cbios_main_msx2+.rom', 'rb').read(); FONT = rom[4] | rom[5] << 8


class Pic:                                      # (0,0) is in the middle; -1 = transparent
    N = 160
    def __init__(s): s.a = np.full((2 * s.N, 2 * s.N), -1, np.int8); s.tilt = 0; s.sy = 1; s.k = 1; s.at = (0, 0)
    def put(s, c, inside):
        y, x = np.mgrid[-s.N:s.N, -s.N:s.N] + .5
        x, y = (x - s.at[0]) / s.k, (y - s.at[1]) / s.k; k, n = math.cos(math.radians(s.tilt)), math.sin(math.radians(s.tilt))
        s.a[inside(x * k + y * n, (y * k - x * n) / s.sy)] = c; return s
    def ell(s, c, cx, cy, rx, ry, turn=0):
        k, n = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        return s.put(c, lambda x, y: (((x - cx) * k + (y - cy) * n) / rx) ** 2 + (((y - cy) * k - (x - cx) * n) / ry) ** 2 <= 1)
    def line(s, c, pts, r):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            dx, dy = x1 - x0, y1 - y0; l = dx * dx + dy * dy or 1
            def near(x, y):
                t = np.clip(((x - x0) * dx + (y - y0) * dy) / l, 0, 1)
                return (x - x0 - t * dx) ** 2 + (y - y0 - t * dy) ** 2 <= r * r
            s.put(c, near)
        return s
    def poly(s, c, p):
        def inside(x, y):
            r = np.zeros(x.shape, bool)
            for (x0, y0), (x1, y1) in zip(p, p[1:] + p[:1]):
                if y0 != y1: r ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
            return r
        return s.put(c, inside)
    def dia(s, c, cx, cy, rx, ry): return s.put(c, lambda x, y: abs(x - cx) / rx + abs(y - cy) / ry <= 1)
    def text(s, c, x, y, t, z=1):               # x = the middle
        x -= len(t) * 4 * z
        for i, ch in enumerate(t):
            for r in range(8):
                for b in range(8):
                    if rom[FONT + ord(ch) * 8 + r] >> (7 - b) & 1:
                        X, Y = s.N + x + (i * 8 + b) * z, s.N + y + r * z; s.a[Y:Y + z, X:X + z] = c
        return s
    def edge(s, c):                             # a line around everything
        o = s.a >= 0; n = np.zeros_like(o)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)): n |= np.roll(o, (dy, dx), (0, 1))
        s.a[n & ~o] = c; return s
    def cut(s, y): s.a[s.N + y:] = -1; return s  # nothing from row y on
    def mirror(s): s.a = s.a[:, ::-1].copy(); return s


blob = bytearray()
def store(d):                                   # inside one 64 KB, not on its last byte
    assert len(d) < 0xFFFF
    if len(blob) & 1: blob.append(0)
    if (len(blob) & 0xFFFF) + len(d) > 0xFFFF: blob.extend(bytes(0x10000 - (len(blob) & 0xFFFF)))
    a = BASE + len(blob); blob.extend(d); return a
def pack(m, d):                                 # a row
    kind = [2 if v == 0 else 0 if v == 255 else 1 for v in m]; r = b''; i = 0
    while i < len(m) and any(kind[i:]):
        j = i
        while j < len(m) and kind[j] == kind[i]: j += 1
        r += bytes([(0, 0x40, 0x80)[kind[i]] + j - i]) + (b'' if not kind[i] else bytes(d[i:j].tolist()) if kind[i] == 2 else bytes(v for x in zip(m[i:j].tolist(), d[i:j].tolist()) for v in x)); i = j
    return r + b'\0'
class Sprite:
    def __init__(s, p):
        ys, xs = np.nonzero(p.a >= 0); x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        s.ox, s.oy = int(x0) - p.N, int(y0) - p.N; s.a = p.a[y0:y1, x0:x1]; s.h = s.a.shape[0]; s.v = {}
    def get(s, odd):                            # stored at the first use
        a = s.a
        if odd not in s.v:
            b = np.pad(a, ((0, 0), (odd, (a.shape[1] + odd) & 1)), constant_values=-1); l, r = b[:, ::2], b[:, 1::2]
            m = np.where(l < 0, 0xF0, 0) | np.where(r < 0, 15, 0); d = np.where(l < 0, 0, l) * 16 | np.where(r < 0, 0, r)
            s.v[odd] = store(bytes([m.shape[1], s.h]) + b''.join(map(pack, m.astype(np.uint8), d.astype(np.uint8)))), m.shape[1]
        return s.v[odd]
    def actor(s, x, y):
        x, y = round(x) + s.ox, round(y) + s.oy; a, w = s.get(x & 1); col = 64 + (x >> 1)
        assert col >= 0 and col + w <= 256 and y >= -16 and y + s.h <= 240, (x, y, w, s.h)
        return struct.pack('<HI', (y + 16) << 8 | col, a)
cache = {}
def sprite(f):                                  # each picture is made once
    def g(*a, **k):
        key = f.__name__, a, tuple(sorted(k.items()))
        if key not in cache: cache[key] = Sprite(f(Pic(), *a, **k))
        return cache[key]
    return g

# ---- the pictures ----
def body(p, look, eyes, who=''):                # who: '' = our hero, 'her', 'mum'
    p.k = {'': 1, 'her': .93, 'mum': 1.14}[who]
    p.ell(NAVY, 0, -16, 12.5, 16).ell(NAVY, look, -36, 10, 9.5).ell(WHITE, look * 2, -14.5, 8.5, 12.5)
    face(p, look * 3, -37, eyes)
    if who: return dress(p, look, eyes, who)
    p.line(RED, [(-8, -27), (0, -25.5), (8, -27)], 2).line(RED, [(-6 * (look or 1), -26), (-9 * (look or 1), -18)], 1.9)
def dress(p, look, eyes, who):
    if who == 'her':                            # a light scarf, lashes, a bow
        p.line(LIGHT, [(-8, -27), (0, -25.5), (8, -27)], 2)
        for m in -1, 1:
            for i in 0, 1: p.line(BLACK, [(look * 3 + m * 5.5, -39 - i * 2), (look * 3 + m * 8.5, -41 - i * 2.4)], .5)
            p.poly(RED, [(look + 5, -45), (look + 5 + m * 7, -49.5), (look + 5 + m * 7, -41)])
        return p.ell(DISC, look + 5, -45, 1.9, 1.9)
    for i in range(-3, 4): p.ell(WHITE, i * 2.8, -26.5 + (3 - abs(i)) * .7, 1.5, 1.5)               # pearls, glasses, a hat
    for m in -1, 1:
        X = look * 3 + m * 3.6; p.put(BLACK, lambda x, y: abs(((x - X) / 4.6) ** 2 + ((y + 37) / 5) ** 2 - 1) < .22)
        if eyes != 'shut': p.line(BLACK, [(X + m * 4, -44.5), (X - m * 2, -41.5)], .9)
    p.ell(BROWN, look, -45, 14, 2.6).ell(BROWN, look, -48, 8.5, 6).line(RED, [(look - 8, -46.5), (look + 8, -46.5)], 1)
    for i in range(5): p.ell(RED, look + 7 + 2.6 * math.cos(i * 1.26), -51 + 2.6 * math.sin(i * 1.26), 1.7, 1.7)
    return p.ell(DISC, look + 7, -51, 1.5, 1.5)
def face(p, x, y, eyes):
    for m in -1, 1:
        p.ell(WHITE, x + m * 3.4, y, 3.4, 4.6)
        if eyes == 'shut': p.line(BLACK, [(x + m * 3.4 - 2, y), (x + m * 3.4, y + 1.2), (x + m * 3.4 + 2, y)], .7)
        elif eyes == 'wide': p.ell(BLACK, x + m * 3.2, y, 1.9, 2.4)
        elif eyes == 'up': p.ell(BLACK, x + m * 3.2, y - 2.4, 1.4, 1.6)
        else: p.ell(BLACK, x + m * 3.2 + x / 3, y + .5, 1.4, 1.9)
    p.dia(ORANGE, x * 1.5, y + 5, 4.6, 2.8)
@sprite
def peng(p, look=0, eyes='open', al=15, ar=15, tilt=0, sq=1, step=0, who=''):       # (0,0) = between the feet
    p.tilt, p.sy = tilt, sq; p.k = {'': 1, 'her': .93, 'mum': 1.14}[who]
    for m in -1, 1: p.ell(ORANGE, m * 5.5 + look * 2, -1.5 - (3 if step == m else 0), 5, 2.2)
    body(p, look, eyes, who)
    if who == 'mum':                            # her handbag
        a = math.radians(ar); x, y = 10.5 + 14 * math.sin(a), -23 + 14 * math.cos(a); p.line(BLACK, [(x - 3, y + 5), (x, y), (x + 3, y + 5)], .7).put(RED, lambda X, Y: (abs(X - x) < 5.5) & (abs(Y - y - 8) < 4)).ell(DISC, x, y + 5.5, 1.2, 1.2)
    for m, a in (-1, al), (1, ar):
        a = math.radians(a); p.line(NAVY, [(m * 10.5, -25), (m * (10.5 + 14 * math.sin(a)), -25 + 14 * math.cos(a))], 2.5)
    return p
@sprite
def sit(p, eyes='shut', aura=0):                # the pose of the crash screen
    if aura:
        for a in range(20 + aura * 6, 170, 22):
            k, s = math.cos(math.radians(a)), math.sin(math.radians(a)); r = 25 + aura * 2
            p.line(DISC, [(r * k, -25 - r * s), ((r + 5) * k, -25 - (r + 5) * s)], .9)
    for m in -1, 1: p.ell(NAVY, m * 14, -5, 9, 4.5, m * -12)
    body(p, 0, eyes)
    for m in -1, 1:
        p.ell(ORANGE, m * 7, -2, 8, 3, m * 8); p.line(NAVY, [(m * 11, -25), (m * 18, -17), (m * 19, -9)], 2.4); p.ell(ORANGE, m * 19, -8, 1.8, 1.8)
    return p
@sprite
def swim(p, dir, n, who=''):
    p.at = (0, 22 + n); body(p, dir, 'open', who); p.at = (0, 0); p.k = 1; p.cut(0)
    return p.line(WHITE, [(-15 - n * 2, 1), (15 + n * 2, 1)], .9).line(LIGHT, [(-10, 3 + n), (10, 3 + n)], .7)
@sprite
def floe(p, n):
    top = [(-72, 0), (-60, -8), (-30, -12), (10, -13), (48, -10), (70, -3), (66, 5), (34, 11), (-8, 13), (-50, 9)]
    low = [(-72, 0), (-66, 12), (-47, 19), (-30, 17), (-6, 24), (20, 20), (36, 22), (58, 13), (70, -3)]
    p.poly(LIGHT, [(x * 1.06, y + 3 + n) for x, y in low]).poly(SHADE, low).poly(ICE, top)
    p.line(LIGHT, [(-20, 13), (-26, 17)], .8).line(LIGHT, [(28, 12), (24, 19)], .8).line(SHADE, [(8, 2), (20, 4), (28, 2)], .7)
    return p.line(SHADE, [(-34, 6), (-22, 5)], .7).line(WHITE, [(-70, 18 + n), (-54, 21 + n)], .8).line(WHITE, [(30, 25 + n), (60, 18 + n)], .8)
def igloo_(p):
    p.put(WHITE, lambda x, y: ((x / 24) ** 2 + (y / 25) ** 2 <= 1) & (y < 0))
    for y, xs in (-7, (-18, -5, 14)), (-14, (-13, 2, 12)), (-20, (-4, 6)):
        w = 24 * math.sqrt(1 - (y / 25) ** 2) - 1; p.line(SHADE, [(-w, y), (w, y)], .6)
        for x in xs: p.line(SHADE, [(x, y), (x, y + 6)], .6)
    p.put(SHADE, lambda x, y: ((x - 6) / 10) ** 2 + (y / 15) ** 2 <= 1); p.put(BLACK, lambda x, y: ((x - 7) / 7.5) ** 2 + (y / 12) ** 2 <= 1)
    p.cut(0); return p.line(BROWN, [(-10, -23), (-10, -40)], .9).poly(RED, [(-9, -40), (4, -36), (-9, -32)])
@sprite
def igloo(p): return igloo_(p)
@sprite
def cloud(p, k, c=WHITE):
    for x, y, r in ((-16, 0, 7), (-6, -5, 9), (7, -4, 8), (17, 1, 6)): p.ell(SHADE, x * k, y * k + 2, r * k, r * k)
    for x, y, r in ((-16, 0, 7), (-6, -5, 9), (7, -4, 8), (17, 1, 6)): p.ell(c, x * k, y * k, r * k, r * k)
    return p.cut(round(6 * k))
@sprite
def glint(p, n): return p.line(LIGHT, [(-4 - n, 0), (4 + n, 0)], .6).line(LIGHT, [(n * 2, 2), (7, 2)], .6)
@sprite
def rod(p, pull=0):
    tip = (32, -38) if not pull else (22, -46)
    p.line(BROWN, [(0, 0), (tip[0] * .6, tip[1] * .7), tip], .9)
    return p.line(BLACK, [tip, (33, 22)], .5)
@sprite
def bobber(p): return p.ell(WHITE, 0, 0, 3, 3).put(RED, lambda x, y: (x / 3) ** 2 + (y / 3) ** 2 + (y > 0) <= 1)
@sprite
def fish(p, turn=0, c=ORANGE):
    p.tilt = turn; p.poly(c, [(-5, 0), (-12, -5), (-12, 5)]).ell(c, 0, 0, 8, 4.5).ell(WHITE, 4, -1, 1.8, 1.8).ell(BLACK, 4.5, -1, 1, 1)
    return p.line(WHITE, [(-1, -3), (-1, 3)], .7)
@sprite
def disk(p, turn=0):                            # what every MSX user hopes to catch
    p.tilt = turn; sq = lambda c, x0, y0, x1, y1: p.put(c, lambda x, y: (x > x0) & (x < x1) & (y > y0) & (y < y1))
    sq(BLACK, -8, -8, 8, 8); sq(SHADE, -4, -8, 4, -3); sq(BLACK, 1, -7, 3, -4); sq(WHITE, -6, 0, 6, 8); sq(RED, -5, 2, 5, 3); return p
@sprite
def splash(p, n):
    for x, h in ((-10, 7), (-5, 14), (0, 18), (6, 13), (11, 6)):
        y = -h * (n + 1) / 2 + n * n * 1.6; p.ell(WHITE, x * (.5 + n * .3), min(y, 0), 1.9, 2.3)
    return p.line(LIGHT, [(-6 - n * 4, 1), (6 + n * 4, 1)], .9)
@sprite
def sign(p, t): return p.text(BLACK, 0, 0, t, 2).edge(WHITE)
@sprite
def shadow(p, k): return p.ell(SHADE, 0, 0, 20 - k * 4, 3.4 - k * .6)
@sprite
def dizzy(p, n):
    for i in range(3): a = (i * 2 + n * .7) * math.pi / 3; p.dia(DISC, 16 * math.cos(a), 5 * math.sin(a), 3, 3)
    return p
@sprite
def snowfall(p, n):
    r = np.random.RandomState(5)
    for i in range(26):
        x, y, v = r.randint(-32, 32), r.randint(0, 96), 1 + i % 2; y = (y + n * 12 * v) % 96
        p.a[p.N + y:p.N + y + 2, p.N + x:p.N + x + 2] = WHITE
    return p
@sprite
def snowpenguin(p, n, m=0):                     # grows 1-6; m: melts
    if m: p.ell(LIGHT, 0, 0, 8 + m * 2, 2.5)
    p.sy = 1 - m * .13
    if n > 0: p.ell(SHADE, 1, -4 - min(n, 3), 5 + 2 * min(n, 3), 2 + 3 * min(n, 3)).ell(WHITE, 0, -5 - min(n, 3), 5 + 2 * min(n, 3), 2 + 3 * min(n, 3)); p.cut(1)
    if n > 3: p.ell(SHADE, 1, -21, 7, 7).ell(WHITE, 0, -21.5, 7, 7)
    if n > 4: p.ell(BLACK, -2.5, -23, 1.1, 1.3).ell(BLACK, 2.5, -23, 1.1, 1.3).dia(ORANGE, 0, -19.5, 3.4, 2)
    if n > 5: p.line(RED, [(-6, -15), (0, -14), (6, -15)], 1.4).line(BROWN, [(-9, -11), (-16, -17)], .8).line(BROWN, [(9, -11), (16, -17)], .8)
    return p
@sprite
def whale(p, up, eye='open'):                   # up: rows above the water
    p.at = (0, 34 - up); p.ell(DEEP, 0, 0, 44, 34).ell(NAVY, 0, -2, 43, 32).put(SHADE, lambda x, y: ((x + 6) / 37) ** 2 + (y / 26) ** 2 + 2 * (y < 6) <= 1)
    for x in range(-34, 24, 8): p.line(NAVY, [(x, 9), (x + 2, 26)], .6)
    if eye == 'open': p.ell(WHITE, -26, -4, 3.6, 3.6).ell(BLACK, -27, -4, 1.8, 2)
    else: p.line(WHITE, [(-30, -4), (-26, -2), (-22, -4)], .9)
    p.line(BLACK, [(-41, 4), (-30, 8), (-18, 6)], .8); p.at = (0, 0); p.cut(0)
    return p.line(WHITE, [(-46, 1), (44, 1)], .9).line(LIGHT, [(-38, 3), (36, 3)], .7)
@sprite
def spout(p, n):
    h = (10, 20, 30, 34, 32, 34)[n]; p.line(LIGHT, [(0, 0), (0, -h)], 2.2).line(WHITE, [(0, 0), (0, -h)], 1)
    for m in -1, 1:
        for i in range(5):
            t = (i + (n % 2) / 2) / 4.5; p.ell(WHITE if i % 2 else LIGHT, m * (2 + 17 * t), -h - 9 * t + 24 * t * t, 2, 2)
    return p
@sprite
def tail(p, up):
    p.at = (0, 30 - up); p.line(NAVY, [(0, 6), (0, -18)], 4.5)
    for m in -1, 1: p.ell(NAVY, m * 11, -24, 13, 4.6, m * -24)
    p.at = (0, 0); p.cut(0); return p.line(WHITE, [(-12, 1), (12, 1)], .9)
@sprite
def drops(p, n):
    r = np.random.RandomState(n)
    for i in range(9): p.ell(LIGHT, r.randint(-22, 22), r.randint(-44, -6), 1.3, 1.8)
    return p
@sprite
def bottle(p, turn=0, wet=1):
    p.tilt = turn; p.line(SHADE, [(-7, 0), (4, 0)], 4).line(WHITE, [(-6, 0), (3, 0)], 2.4).line(SHADE, [(5, 0), (11, 0)], 1.8).line(BROWN, [(11, 0), (13, 0)], 1.8)
    p.line(RED, [(-5, 0), (1, 0)], .8); p.tilt = 0
    return p.line(WHITE, [(-12, 5), (9, 5)], .8) if wet else p
@sprite
def letter(p):
    p.put(WHITE, lambda x, y: (abs(x) < 92) & (abs(y) < 37)); p.put(SHADE, lambda x, y: (abs(x) < 92) & (abs(abs(y) - 37) < 3))
    for y, t in ((-28, 'DEAR PENGUIN,'), (-12, 'THERE IS NO WAY BACK.'), (0, 'PRESS RESET.'), (18, '- NEXTOR')): p.text(BLACK if y != 0 else RED, 0, y, t)
    return p.edge(BLACK)
def bubble(p, w, h):
    p.ell(WHITE, 0, 0, w, h)
    for m in -1, 1: p.ell(WHITE, m * w * .6, 0, w * .55, h * .75)
    p.ell(WHITE, -w * .75, h + 5, 3.5, 3).ell(WHITE, -w * .95, h + 12, 2, 2)
@sprite
def dream(p, n):
    bubble(p, 27, 16)
    if n < 2:
        for x, y in ((-14, -4), (3, 5), (15, -5)): p.poly(ORANGE, [(x - 4, y), (x - 9, y - 4 + n), (x - 9, y + 4 - n)]).ell(ORANGE, x, y, 5.5, 3.2).ell(BLACK, x + 3, y - 1, .9, .9)
    else:                                       # home
        p.poly(SHADE, [(-24, 8), (-10, -10), (2, 8)]).poly(SKY1, [(-6, 8), (10, -12), (25, 8)]).poly(ICE, [(5, -6), (10, -12), (15, -5), (10, -3)]).poly(ICE, [(-14, -5), (-10, -10), (-7, -5)])
    return p.edge(SHADE)
@sprite
def wish(p):
    bubble(p, 27, 18)
    for m in -1, 1: p.ell(NAVY, m * 10, 3, 6.5, 9).ell(NAVY, m * 9, -7, 5, 5).ell(WHITE, m * 9, 4, 4, 7).ell(WHITE, m * 7.5, -7, 2.4, 3).ell(BLACK, m * 7, -7, .9, 1.1)
    for m in -1, 1: p.ell(RED, m * 2, -11, 2.4, 2.4)
    return p.poly(RED, [(-4.3, -10), (4.3, -10), (0, -5)]).edge(SHADE)
@sprite
def zed(p, k): return p.line(WHITE, [(-k, -k), (k, -k), (-k, k), (k, k)], .7)
@sprite
def heart(p): return p.ell(RED, -2.2, -2, 2.8, 2.8).ell(RED, 2.2, -2, 2.8, 2.8).poly(RED, [(-4.8, -1), (4.8, -1), (0, 5)])
@sprite
def meteor(p):
    for i in range(12): p.ell(STAR, i * 3, -i * 1.4, 1.6 - i * .1, 1.6 - i * .1)
    return p
@sprite
def note(p): return p.ell(BLACK, 0, 0, 2.6, 2).line(BLACK, [(2, 0), (2, -9), (6, -7)], .7)
@sprite
def title(p):
    p.text(RED, 0, -26, 'PENGUIN', 3).text(BLACK, 0, 2, 'ADRIFT', 3).edge(WHITE); return p.edge(NAVY)
@sprite
def help_(p):
    p.put(NAVY, lambda x, y: (abs(x) < 122) & (abs(y - 4) < 6)); return p.text(WHITE, 0, 0, '0-9 SCENE  SPACE NEXT  ESC END')
@sprite
def digit(p, c): p.put(BLACK, lambda x, y: (abs(x) < 4) & (y > 0) & (y < 8)); return p.text(WHITE, 0, 0, c)

@sprite
def box(p, eyes='', step=0, look=0, wet=0):     # cardboard; eyes: in the slot, with somebody inside
    if step:
        for m in -1, 1: p.ell(ORANGE, m * 7, 1 - (2 if m == step else 0), 5, 2.2)
    sq = lambda c, x0, y0, x1, y1: p.put(c, lambda x, y: (x > x0) & (x < x1) & (y > y0) & (y < y1))
    sq(ORANGE, -20, -28, 20, -1); p.poly(DISC, [(-20, -28), (-14, -32), (24, -32), (20, -28)]).poly(BROWN, [(20, -28), (24, -32), (24, -5), (20, -1)])
    sq(DISC, -2, -28, 2, -23); p.line(BROWN, [(-20, -28), (20, -28)], .6); sq(BLACK, -11, -21, 11, -14); p.text(BROWN, 0, -11, 'FISH')
    for m in -1, 1:
        if eyes == 'shut': p.line(WHITE, [(m * 5 - 2, -17), (m * 5 + 2, -17)], .6)
        elif eyes: p.ell(WHITE, m * 5, -17.5, 3, 2.9).ell(BLACK, m * 5 + look * 1.4, -17.5, 1.3, 1.6)
    return p.cut(-6).line(WHITE, [(-26, -6), (28, -6)], .8).line(LIGHT, [(-20, -4), (22, -4)], .7) if wet else p
GWC = '....#..#..#....', '.##.#..#..#.##.', '#...#..#..##...', '#.#..#.#.#.#...', '.##..##.##..##.', '.....#...#.....'
@sprite
def ship(p, glass=0, stern=0):                  # sails to the left; its captain is a walrus
    p.line(BROWN, [(-52, -22), (-76, -34)], 1.3)
    for x, top in (-16, -88), (22, -80): p.line(BROWN, [(x, -18), (x, top)], 1.5)
    for x, y0, y1, w in (-16, -84, -66, 13), (-16, -62, -34, 20), (22, -74, -58, 11), (22, -54, -36, 16):
        p.poly(SHADE, [(x - w, y0), (x + w, y0), (x + w - 2, y1), (x - w - 5, y1)]).poly(WHITE, [(x - w, y0), (x + w - 3, y0), (x + w - 6, y1 - 1), (x - w - 5, y1 - 1)])
        p.line(BROWN, [(x - w - 2, y0), (x + w + 2, y0)], .9)
    p.line(BLACK, [(-28, -48), (-8, -48)], .9).ell(BLACK, -29, -48, 4.2, 3.6).ell(WHITE, -30, -49, 1.1, 1.1).poly(BLACK, [(-10, -48), (-4, -53), (-4, -43)])     # a fish bone
    for x in -23, -19, -15: p.line(BLACK, [(x, -52), (x + 1, -44)], .7)
    p.line(BROWN, [(-16, -88), (-16, -115)], .9)                                                    # the flag of the Dutch West India Company
    for y, c in (-115, RED), (-108, WHITE), (-101, DEEP): p.put(c, lambda X, Y: (X > -15) & (X < 16) & (Y > y) & (Y < y + 7))
    for y, r in enumerate(GWC):
        for x, ch in enumerate(r):
            if ch == '#': p.a[p.N - 107 + y, p.N - 7 + x] = BLACK
    p.poly(BROWN, [(-60, -23), (-44, 3), (46, 3), (56, -31), (34, -31), (31, -19), (-32, -19), (-36, -23)])
    p.line(ORANGE, [(-58, -22), (-36, -22), (-32, -18), (31, -18), (34, -30), (56, -30)], 1).line(BLACK, [(-52, -11), (49, -11)], .6).line(BLACK, [(-47, -4), (47, -4)], .6)
    for x in -26, -10, 6, 22: p.ell(BLACK, x, -8, 3, 3).ell(DISC, x, -8, 1.6, 1.6)
    p.ell(BLACK, -44, -26, 8, 7).ell(BROWN, -44, -36, 8, 8).line(BLACK, [(-52, -30), (-36, -30)], .5)
    for m in -1, 1: p.line(WHITE, [(-46 + m * 2.6, -32), (-46 + m * 3, -26)], 1.1).ell(BLACK, -46 + m * 3, -33, 4.7, 3.6)
    for m in -1, 1: p.ell(WHITE, -46 + m * 3, -33, 3.7, 2.6).ell(WHITE, -45.5 + m * 3.5, -39.5, 1.8, 1.8).ell(BLACK, -46 + m * 3.5, -39.5, .6, 1.1)
    p.ell(BLACK, -46, -35.5, 1.6, 1.2).poly(BLACK, [(-55, -42), (-33, -42), (-37, -47), (-44, -51), (-51, -47)]).ell(WHITE, -44, -45.5, 1.7, 1.7)
    if glass: p.line(DISC, [(-55, -38.5), (-64, -35)], 2.2).line(BLACK, [(-52.5, -41), (-52, -37.5)], .9).line(BLACK, [(-59, -39), (-58, -34.5)], .6).line(BLACK, [(-66, -37), (-65, -32)], .9)
    p.cut(0).line(WHITE, [(-54, 0), (50, 0)], 1).line(LIGHT, [(-46, 2), (44, 2)], .8)
    if stern: p.a[:, :p.N - 40] = -1            # its bow has left the screen
    return p
@sprite
def say(p, t, tail=0):                          # a balloon; tail: where it points
    w = len(t) * 4 + 5; p.put(WHITE, lambda x, y: (np.maximum(abs(x) - w + 4, 0) ** 2 + np.maximum(abs(y) - 3, 0) ** 2 < 16))
    p.poly(WHITE, [(tail - 4, 5), (tail + 4, 5), (tail + 1, 13)]).edge(BLACK); return p.text(BLACK, 0, -4, t)
@sprite
def card(p, t):
    p.put(NAVY, lambda x, y: (abs(x) < len(t) * 8 + 8) & (abs(y) < 14)); return p.text(WHITE, 0, -8, t, 2).edge(WHITE)
@sprite
def luggage(p):
    for x, y, w, h, c in (0, -8, 17, 8, BROWN), (2, -22, 13, 6, RED), (-1, -33, 9, 5, SEA):
        p.put(BLACK, lambda X, Y: (abs(X - x) < w) & (abs(Y - y) < h)); p.put(c, lambda X, Y: (abs(X - x) < w - 1) & (abs(Y - y) < h - 1))
        for m in -1, 1: p.line(DISC, [(x + m * w * .55, y - h + 1.5), (x + m * w * .55, y + h - 1.5)], .8)
    return p.line(BLACK, [(-4, -38), (-3, -41), (2, -41), (3, -38)], .8)
WANTS = 'TO DO:', '1 A BIGGER IGLOO', '2 A GARDEN', '3 LESS FISH', '4 WARMER ICE', '5 MORE FISH', '6 SEE PAGE 2-19'
@sprite
def wants(p, n):                                # (0,0) = the top
    h = n * 11 + 5; p.put(WHITE, lambda x, y: (abs(x) < 70) & (y > 0) & (y < h))
    for y in 0, h: p.put(SHADE, lambda X, Y: (abs(X) < 74) & (abs(Y - y) < 3))
    p.edge(BLACK)
    for i in range(n): p.text(RED if i in (0, 6) else BLACK, 0, 5 + i * 11, WANTS[i])
    return p

# the two rare scenes: the penguinator, and the cow
@sprite
def cyber(p, look=0, sq=1, eye=1, arm='down', deep=0, step=0):      # deep: rows under water
    p.sy = sq; p.at = (0, deep)
    for m in -1, 1: p.ell(SHADE, m * 6 + look * 2, -1.5 - (3 if step == m else 0), 5.5, 2.4)
    p.ell(BLACK, 0, -17, 14, 16.5).ell(NAVY, look, -37, 10.5, 10); L = look * 3
    p.poly(WHITE, [(L - 4, -28), (L + 4, -28), (L + 2.5, -5), (L - 2.5, -5)]).line(SHADE, [(L - 4.5, -28), (L - 3, -5)], .8).line(SHADE, [(L + 4.5, -28), (L + 3, -5)], .8)
    p.line(SHADE, [(-12, -11), (12, -11)], .7).ell(SHADE, L + 4, -36, 6, 7.5).ell(WHITE, L - 4, -36, 4.5, 6)     # half of the face is metal
    p.poly(BLACK, [(L - 9, -42), (L + 10, -42), (L + 9, -36), (L + 2, -36), (L + .5, -39), (L - 1, -36), (L - 8, -36)])
    if eye: p.ell(RED, L + 5, -39, 2.2, 2).ell(WHITE, L + 5, -39.4, .7, .7)
    p.dia(ORANGE, L * 1.5, -32, 4.8, 2.8).poly(BLACK, [(look - 9, -43), (look - 9, -50), (look - 5, -48), (look - 2, -51), (look + 2, -48.5), (look + 5, -51), (look + 9, -48), (look + 9, -43)])
    if arm == 'gun': p.line(BLACK, [(12, -25), (4, -16), (-8, -18)], 2.8).line(BLACK, [(-12, -25), (-17, -19)], 2.8)
    else:
        p.line(BLACK, [(-12, -25), (-16, -12)], 2.8)
        if arm == 'down': p.line(BLACK, [(12, -25), (16, -12)], 2.8)
        else: p.line(BLACK, [(12, -25), (18, -42)], 2.8).line(NAVY, [(18, -44), (19, -55)], 3.4).line(NAVY, [(17, -54), (14.5, -60)], 1.5)         # the fin, with a thumb
    p.at = (0, 0)
    if deep: p.cut(0).line(WHITE, [(-17, 1), (18, 1)], .9).line(LIGHT, [(-11, 3), (12, 3)], .7)
    return p
@sprite
def zap(p, r, n):                               # the sphere
    q = np.random.RandomState(r * 8 + n); ring = [((r + q.randint(-2, 3)) * math.cos(a * math.pi / 8), (r + q.randint(-2, 3)) * math.sin(a * math.pi / 8)) for a in range(16)]
    for c, w in (SEA, 1.6), (WHITE, .7): p.line(c, ring + ring[:1], w)
    for i in range(5):
        a = (i + q.rand()) * 1.26; bolt = [((r * t + 1) * math.cos(a + q.uniform(-.35, .35)), (r * t + 1) * math.sin(a + q.uniform(-.35, .35))) for t in (.35, .6, .85, 1.1, 1.35)]
        for c, w in (SEA, 1.3), (WHITE, .6): p.line(c, bolt, w)
    return p
@sprite
def gun(p, fire=0):                             # to the left; (0,0) = the grip
    p.line(BLACK, [(3, 0), (12, 2)], 2.6).line(BLACK, [(-14, 0), (4, 0)], 3.6).line(BLACK, [(-6, 2), (-8, 11)], 2.4).line(SHADE, [(-12, -1.5), (2, -1.5)], .7)
    for y in -2, 0, 2: p.line(NAVY if y else SHADE, [(-15, y), (-31, y)], .7)
    p.line(BLACK, [(-24, -3), (-24, 3)], .9)
    if fire:
        k = 7 if fire == 1 else 10
        p.poly(DISC, [(-32 - k * (1.3 if i & 1 else .55) * math.cos((i - 3) * .5), k * (.9 if i & 1 else .4) * math.sin((i - 3) * .5)) for i in range(7)] + [(-31, 0)]).ell(WHITE, -35, 0, 3, 1.8)
    return p
@sprite
def tracer(p, n):
    for i in range(3): x = -i * 15 - n * 5; p.line(DISC, [(x, (i + n) % 3 - 1), (x - 6, (i + n) % 3 - 1)], .8)
    return p
@sprite
def chips(p, n):
    r = np.random.RandomState(n + 3)
    for i in range(9): p.ell(WHITE if i % 3 else SHADE, r.randint(-22, 26), r.randint(-36, -4), 1.6, 1.3)
    for i in range(3): p.ell(ORANGE, 88 + i * 4 + n, -30 - (i * 5 + n * 3) % 14, 1.2, .8)      # the empty cases
    return p
@sprite
def ruin(p, n):                                 # the igloo under fire
    q = igloo_(p); r = np.random.RandomState(4)
    for i in range(n * 4): q.ell(BLACK, r.randint(-19, 20), r.randint(-21, -3), 1.8, 1.8)
    for i, (x, y, k) in enumerate(((12, -24, 11), (-12, -24, 12), (2, -18, 13), (20, -10, 10))):
        if i < n - 1: q.put(-1, lambda X, Y: ((X - x) / k) ** 2 + ((Y - y) / (k * .8)) ** 2 < 1 + .25 * np.sin(X * 1.9 + Y))
    if n > 1: q.a[:q.N - 25] = -1               # the flag
    return q
@sprite
def built(p, h): q = igloo_(p); q.a[:q.N - h] = -1; return q
@sprite
def holed(p, d, n=0):                           # the floe with a hole, d rows deeper; from 12 on only its middle is dry
    top = [(-72, 0), (-60, -8), (-30, -12), (10, -13), (48, -10), (70, -3), (66, 5), (34, 11), (-8, 13), (-50, 9)]
    low = [(-72, 0), (-66, 12), (-47, 19), (-30, 17), (-6, 24), (20, 20), (36, 22), (58, 13), (70, -3)]
    k = 1 - max(d - 12, 0) / 12; e = min(d, 12)
    if d < 12: p.poly(LIGHT, [(x * 1.06, y + 3 + n) for x, y in low]).poly(SHADE, low)
    T = [(x * k, y * k + e) for x, y in top]; p.poly(LIGHT, [(x * 1.07, (y - e) * 1.15 + e + 1) for x, y in T]).poly(ICE, T)
    if d < 18:
        p.ell(SHADE, -43 * k, e - 1, 21 * k, 6.5 * k).ell(DEEP, -43 * k, e, 19 * k, 5 * k)
        for q in ((-24, 0), (-12, 3), (0, -1), (14, 4), (30, 1)), ((-50, 5), (-54, 9)), ((-34, -5), (-24, -9), (-16, -8)), ((0, -1), (4, -8), (12, -10)): p.line(DEEP, [(x * k, y * k + e) for x, y in q], .6)
    return p
@sprite
def bubbles(p, n):
    for i in range(5): y = -(i * 5 + n * 4) % 12; p.ell(WHITE, (-6, 4, -1, 7, -9)[i], -y, 1 + y / 9, 1 + y / 9)
    return p.line(LIGHT, [(-9 - n * 2, 2), (9 + n * 2, 2)], .7)
@sprite
def ufo(p, n):
    p.ell(LIGHT, 0, -7, 13, 11).ell(WHITE, -5, -12, 3, 2.4).ell(SEA, 1, -8, 5, 5.5)
    for m in -1, 1: p.ell(BLACK, 1 + m * 2.2, -8.5, 1.5, 2.2, m * -20)
    p.ell(NAVY, 0, 3, 33, 7.5).ell(SHADE, 0, 0, 33, 6.5).ell(WHITE, 0, -2, 26, 2.2).ell(BLACK, 0, 9, 9, 2)
    for i in range(5): x = (i - 2) * 12; p.ell(DISC if (i + n) % 3 else RED, x, 5 - abs(i - 2) * 1.2, 2.3, 1.8)
    return p
@sprite
def beam(p, h, n=0): return p.put(DISC, lambda x, y: (y > 0) & (y < h) & (abs(x) < 8 + y * .2) & ((np.floor(x) + np.floor(y) + n) % 2 == 0))
@sprite
def cow(p, dir=1, cold=0, tilt=0, k=1, step=0, talk=0, wet=0):      # wet: rows under water
    p.tilt = tilt * dir; p.k = k; p.at = (0, wet); skin = (WHITE, WHITE, LIGHT, LIGHT)[cold]; spot = (BLACK, NAVY, NAVY, SEA)[cold]; nose = (ORANGE, ORANGE, SHADE, SHADE)[cold]
    p.line(spot, [(-18, -26), (-25, -22), (-26, -13)], 1).ell(spot, -26, -11, 2, 3)
    for i, x in enumerate((-15, -8, 9, 15)): y = -2 if step and (i & 1) == (step > 0) else 0; p.line(skin, [(x, -14), (x, -3 + y)], 2.4).line(BLACK, [(x - 1, -1 + y), (x + 1.5, -1 + y)], 1.6)
    p.ell(nose, -5, -10, 5.5, 4).ell(skin, 0, -21, 20, 10.5).ell(spot, -9, -25, 6.5, 5).ell(spot, 5, -18, 5, 4.5).ell(spot, -16, -17, 3, 4)
    p.line(skin, [(15, -24), (22, -34)], 5).ell(skin, 23, -35, 8, 8).ell(spot, 20, -39, 4, 4).line(RED, [(13, -30), (18, -23)], 1.2).ell(DISC, 18, -20, 2.6, 2.8)
    for x, m in (17, -1), (28, 1): p.line(DISC, [(x, -42), (x + m * 2, -47)], 1.2)
    p.ell(spot, 13, -39, 4.5, 2.2, 20).ell(nose, 28, -31, 7, 5).ell(BLACK, 30, -33, .9, 1).ell(BLACK, 26, -33, .9, 1)
    if talk: p.ell(RED, 28, -28, 3, 2.6)
    p.ell(WHITE, 25, -38, 2.8, 3.2).ell(BLACK, 25.6, -37.6, 1.4, 1.8)
    if cold > 1:
        for x, y in (-12, -11), (-1, -10), (6, -11), (24, -27), (30, -26): p.poly(WHITE, [(x - 2, y), (x + 2, y), (x, y + 7)])
    if cold > 2: p.ell(WHITE, -2, -31, 15, 3).ell(WHITE, 22, -43, 6, 2.6)
    p.edge(NAVY if cold > 1 else BLACK)
    if wet: p.at = (0, 0); p.tilt = 0; p.k = 1; p.cut(0).line(WHITE, [(-26, 1), (34, 1)], .9).line(LIGHT, [(-20, 3), (26, 3)], .7)
    return p.mirror() if dir < 0 else p

# ---- the scenes: 10 steps a second. Each lasts a multiple of 32 steps, so that the floe's movement goes on ----
FX, FY, HOME, FLOOR = 128, 160, 140, 163
NONE, SPLASH, PLOP, HUM, THUMP, GULP, ALARM, TWINKLE, WHALE, STEP, GUN, ZAP, MOO, UFO = range(14)
class Scene:
    def __init__(s): s.steps = []; s.x = HOME; s.rock = 0; s.land = None         # land: in place of the floe and the igloo
    def show(s, p=None, dx=0, dy=0, n=1, front=(), back=(), snd=NONE):          # front, back: (picture, x, y, on the floe?)
        for i in range(n):
            t = len(s.steps); b = (t & 31) >= 16
            if s.rock > 0: b = round(3 * math.sin(t * .8) * min(1, s.rock / 16)); s.rock -= 1
            put = lambda l: [a[0].actor(a[1], a[2] + (b if a[3] else 0)) for a in l]
            l = put(back) + ([floe((t >> 4) & 1).actor(FX, FY + b), igloo().actor(FX - 43, FY - 1 + b)] if s.land is None else put(s.land))
            if p: l.append(p.actor(s.x + dx, FLOOR + dy + b))
            s.steps.append((snd if i == 0 else NONE, l + put(front)))
    def walk(s, to, v=2, **k):
        d = 1 if to > s.x else -1; i = 0
        while s.x != to:
            s.x += d * min(v, abs(to - s.x)); m = 1 if i & 2 else -1; i += 1
            s.show(peng(look=d, tilt=m * 5, step=m, al=25, ar=25), snd=STEP if i & 1 and i & 2 else NONE, **k)
    def end(s): s.walk(HOME); s.show(peng(), n=-len(s.steps) % 32); return s
def arc(x0, y0, x1, y1, h, n): return [(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - 4 * h * t * (1 - t)) for t in [(i + 1) / n for i in range(n)]]

def idle():
    s = Scene()
    for a in ({}, dict(eyes='shut'), {}, dict(look=1), dict(look=1, eyes='shut'), dict(look=1), {}, dict(look=-1), {}, dict(eyes='up'), {}, dict(eyes='shut')):
        s.show(peng(**a), n=2 if a.get('eyes') == 'shut' else 7)
    for i in range(4): s.show(peng(step=1), n=2, snd=STEP); s.show(peng(), n=2)
    return s.end()
def opening():
    s = Scene(); T = [(title(), 128, 48, 0), (help_(), 128, 196, 0)]; s.show(peng(), n=6, front=T, snd=TWINKLE)
    for i in range(9): s.show(peng(ar=130 + 25 * (i & 1)), n=4, front=T)
    s.show(peng(eyes='shut'), n=2, front=T); s.show(peng(), n=20, front=T); return s.end()
def fishing():
    s = Scene(); s.walk(172); H = lambda **k: peng(look=1, ar=70, **k); wx, wy = 216, 182
    for catch in fish, disk:
        R1 = [(rod(), 183, 138, 1)]; w = lambda y: R1 + [(bobber(), wx, wy + y, 0)]
        s.show(H(), front=w(0), snd=PLOP)
        for i in range(8): s.show(H(eyes='shut' if i == 5 else 'open'), n=4, front=w(i & 1))
        for i in range(5): s.show(H(eyes='wide'), n=2, front=w(3 + 2 * (i & 1)) + [(sign('!'), 172, 96, 1)], snd=ALARM if i == 0 else NONE)
        A = arc(wx, wy, 184, 128, 46, 12)
        for i, (x, y) in enumerate(A):
            c = catch(int(-60 - i * 20) if catch is fish else i * 30 % 90)
            s.show(H(eyes='up', tilt=-6), front=[(rod(1), 183, 138, 1), (c, x, y, 0)] + ([(splash(i // 2), wx, wy, 0)] if i < 8 else []), snd=SPLASH if i == 0 else NONE)
        if catch is fish:
            s.show(peng(look=1, eyes='shut', sq=.88), n=3, snd=GULP); s.show(peng(eyes='shut', al=60, ar=60), n=3)
            for i in range(10): s.show(peng(eyes='shut'), n=1, front=[(heart(), 172, 116 - i * 2, 1)])
        else:
            D = (disk(), 194, 134, 1)
            s.show(peng(look=1, ar=80), n=12, front=[D]); s.show(peng(look=1, ar=80, eyes='wide'), n=14, front=[D, (sign('?'), 172, 96, 1)], snd=TWINKLE)
            for i in range(4): s.show(peng(look=1, ar=80, tilt=5 * (-1) ** i), n=2, front=[D])
            for i, (x, y) in enumerate(arc(194, 134, 24, 192, 70, 16)): s.show(peng(look=-1, al=110, ar=20), front=[(disk(i * 30 % 90), x, y, 0)])
            for i in range(4): s.show(peng(look=-1), front=[(splash(i), 24, 192, 0)], n=2, snd=SPLASH if i == 0 else NONE)
    s.show(peng(al=65, ar=65, eyes='shut'), n=8); return s.end()
def meditation():
    s = Scene(); s.show(peng(eyes='shut'), n=4); s.show(sit(), n=16)
    def up(y, i, **k):                          # the shadow lies on the ice, behind the penguin
        s.show(None, front=[(shadow(min(y // 10, 3)), HOME, FLOOR - 1, 1), (sit(k.get('e', 'shut'), 1 + (i >> 2) % 3 if k.get('a', 1) else 0), HOME, FLOOR - y, 1)] + k.get('f', []), snd=k.get('snd', NONE))
    for i in range(34): up(i, i, snd=HUM if i % 16 == 0 else NONE)
    for i in range(80):
        F = [(fish(0), HOME + 46 * math.cos(i * .16 + k * 2.1), 112 + 9 * math.sin(i * .16 + k * 2.1), 0) for k in range(3)] if i > 16 else []
        up(34 + round(2 * math.sin(i * .25)), i, snd=HUM if i % 16 == 0 else NONE, f=F)
    for i in range(8): up(34, i, e='wide', a=0, f=[(sign('!'), HOME, 62, 1)], snd=ALARM if i == 0 else NONE)
    for y in 32, 24, 11: up(y, 0, e='wide', a=0)
    s.rock = 24; s.show(peng(eyes='wide', al=100, ar=100, sq=.6), n=2, snd=THUMP); s.show(peng(eyes='shut', al=60, ar=60, sq=.8), n=2)
    for i in range(24): s.show(peng(eyes='shut', tilt=4 * (-1) ** (i >> 2)), front=[(dizzy(i % 3), HOME, 113, 1)])
    return s.end()
def snow():
    s = Scene(); C = lambda x: (cloud(1.7, ICE), x, 34, 0); X = 184; n = 0
    fall = lambda x, i: [(snowfall(i % 8), x & ~1, 46, 0)]
    for i in range(48): s.show(peng(look=-1 if i > 8 else 0, eyes='up' if i > 16 else 'open'), front=[C(-70 + i * 5)] + (fall(-70 + i * 5, i) if i > 20 else []))
    P = lambda i, k: [(snowpenguin(k), X, FLOOR, 1)] if k else []
    for i in range(96):
        k = min(6, i // 14)
        pose = peng(al=120, ar=120, eyes='shut', tilt=6 * (-1) ** (i >> 2), step=(-1) ** (i >> 2)) if i < 40 else peng(look=1, ar=60 + 30 * (i >> 2 & 1), tilt=4)
        s.show(pose, front=P(i, k) + [C(165 + 3 * math.sin(i * .2))] + fall(165, i) + ([(note(), HOME - 20 + (i % 20) , 112 - i % 20, 0)] if i < 40 else []), snd=TWINKLE if i in (0, 20, 84) else NONE)
        if i >= 40 and s.x < 156: s.x += 1
    for i in range(28): s.show(peng(look=1, al=60, ar=60) if i < 20 else peng(look=1), front=P(0, 6) + [C(165 + i * 5)] + (fall(165 + i * 5, i) if i < 8 else []))
    for m in range(1, 6): s.show(peng(look=1, eyes='wide' if m < 3 else 'open'), n=9, front=[(snowpenguin(6 if m < 4 else 4, m), X, FLOOR, 1)] + ([(sign('?'), s.x, 96, 1)] if m == 2 else []), snd=PLOP)
    s.show(peng(look=1, eyes='shut'), n=16, front=[(snowpenguin(0, 5), X, FLOOR, 1)]); s.show(peng(eyes='shut', al=60, ar=60), n=8); return s.end()
def whales():
    s = Scene(); x, y = 206, 136; W = lambda u, e='open': (whale(u, e), x, y, 0)
    for u in range(2, 34, 2): s.show(peng(look=1, eyes='wide' if u > 10 else 'open'), n=2, back=[W(u)], front=[(sign('!'), HOME, 92, 1)] if 10 < u < 24 else [], snd=WHALE if u == 2 else NONE)
    for i in range(24): s.show(peng(look=1, ar=125 + 25 * (i >> 1 & 1)), back=[W(32, 'shut' if i > 14 else 'open')])
    for i in range(30):
        n = min(i // 2, 4 + (i >> 1 & 1)); wet = i > 8
        s.show(peng(look=1 if not wet else 0, eyes='shut' if wet else 'wide', al=70 if wet else 15, ar=70 if wet else 15), back=[(spout(n), x + 6, y - 30, 0), W(32, 'shut')], front=[(drops(i % 4), HOME, FLOOR, 1)] if wet else [], snd=SPLASH if i in (0, 14) else NONE)
    for u in range(32, 0, -2): s.show(peng(look=1), back=[W(u, 'shut')])
    for u in list(range(4, 30, 4)) + [30] * 5 + list(range(28, 0, -4)): s.show(peng(look=1, ar=125), back=[(tail(u), x + 12, y, 0)])
    s.rock = 40
    for i in range(40): s.show(peng(look=0, eyes='wide' if i < 24 else 'open', tilt=round(9 * math.sin(i * .8) * (40 - i) / 40), al=90 if i < 30 else 15, ar=90 if i < 30 else 15), back=[(splash(min(i // 2, 3)), x + 12, y, 0)] if i < 8 else [], snd=SPLASH if i in (0, 12) else NONE)
    for i in range(12): s.show(peng(eyes='shut', tilt=7 * (-1) ** i), front=[(drops(i % 4), HOME, FLOOR, 1)])
    return s.end()
def mail():
    s = Scene(); B = lambda i: (bottle(8 if i & 8 else -8), 280 - i, 184 + (i >> 3 & 1), 0)
    for i in range(0, 76): s.show(peng(look=1, eyes='wide' if i > 46 else 'open'), front=[B(i)] + ([(sign('?'), HOME, 96, 1)] if 46 < i < 62 else []))
    while s.x < 176: s.x += 2; s.show(peng(look=1, tilt=5 * (-1) ** (s.x >> 2), step=(-1) ** (s.x >> 2)), front=[B(75)])
    s.show(peng(look=1, tilt=24, ar=60), n=6, front=[B(75)], snd=PLOP)
    s.show(peng(look=1, ar=100), n=10, front=[(bottle(-60, 0), 201, 134, 1)]); s.show(peng(look=1, ar=100, eyes='wide'), n=8, front=[(bottle(-60, 0), 201, 134, 1)], snd=TWINKLE)
    for i in range(72): s.show(peng(eyes='up' if i % 24 > 2 else 'shut', al=40, ar=40), front=[(letter(), 128, 60, 0)])
    s.show(peng(eyes='wide'), n=14); s.show(peng(eyes='shut', al=75, ar=75, sq=.95), n=12, snd=GULP)
    for i, (x, y) in enumerate(arc(196, 134, 262, 190, 50, 12)): s.show(peng(look=1, ar=120), front=[(bottle(i * 45 % 180, 0), x, y, 0)])
    s.show(peng(look=1), n=8, snd=SPLASH); return s.end()
def dive():
    s = Scene(); s.walk(178); s.show(peng(look=1, sq=.85, al=60, ar=60), n=5)
    for i, (x, y) in enumerate(arc(178, FLOOR, 224, 208, 40, 10)): s.x = x; s.show(peng(look=1, tilt=(i + 1) * 13 // 10 * 10, al=150, ar=150), dy=y - FLOOR) if i < 8 else s.show()
    for i in range(6): s.show(front=[(splash(min(i // 2, 3)), 222, 196, 0)], snd=SPLASH if i == 0 else NONE)
    s.show(n=10)
    for i in range(86): s.show(front=[(swim(-1, i >> 2 & 1), 222 - i * 2, 202, 0)], snd=PLOP if i % 12 == 0 else NONE)
    for i, (x, y) in enumerate(arc(50, 206, 116, FLOOR, 46, 12)): s.x = round(x); s.show(peng(look=1, tilt=-20 + i * 2 if i < 10 else 0, al=100, ar=100), dy=round(y) - FLOOR, front=[(splash(i // 2), 50, 200, 0)] if i < 8 else [], snd=SPLASH if i == 0 else NONE)
    s.rock = 12; s.show(peng(eyes='shut', sq=.8), n=3, snd=THUMP)
    for i in range(14): s.show(peng(eyes='shut', tilt=8 * (-1) ** i, al=50, ar=50), front=[(drops(i % 4), s.x, FLOOR, 1)])
    return s.end()
def hop(s, who, x0, x1, others, up=1):       # a visitor jumps onto the floe, or off it
    a, b = (x0, 206), (x1, FLOOR); a, b = (a, b) if up else (b, a); A = arc(*a, *b, 34, 9)
    for i, (x, y) in enumerate(A): s.show(None, front=others + [(peng(look=-1 if up else 1, al=100, ar=100, tilt=(-10 if up else 10) if i < 8 else 0, who=who), round(x) & ~1, y, 0)] + ([(splash(i // 2), x0, 200, 0)] if up and i < 8 else []), snd=SPLASH if up and i == 0 else NONE)
    if not up:
        for i in range(4): s.show(None, front=others + [(splash(i), x0, 200, 0)], snd=SPLASH if i == 0 else NONE)
def unbox(s):                                   # out of the box, and away with it
    for y in 10, 24, 38: s.show(peng(al=150, ar=150, sq=.8 if y < 20 else .9 if y < 30 else 1), front=[(box(), s.x, FLOOR - y, 1)])
    for k in -1, 1, 0: s.show(peng(look=k, al=150, ar=150), n=7, front=[(box(), s.x, FLOOR - 42, 1)])
    for i, (x, y) in enumerate(arc(s.x, FLOOR - 42, 26, 206, 34, 14)): s.show(peng(look=-1, al=110, ar=30), front=[(box(), round(x) & ~1, y, 0)])
    for i in range(26): s.show(peng(look=-1) if i < 12 else peng(eyes='shut', al=60, ar=60), front=[(box(wet=1), 26 - i * 2, 206 + (i >> 2 & 1), 0)] + ([(splash(i // 2), 26, 200, 0)] if i < 8 else []), snd=SPLASH if i == 0 else NONE)
def hiding():
    s = Scene(); s.walk(172); H = lambda **k: peng(look=1, ar=70, **k); wx, wy = 216, 182; B = 138
    for i in range(20): s.show(H(eyes='shut' if i in (9, 10) else 'open'), front=[(rod(), 183, 138, 1), (bobber(), wx, wy + (i >> 2 & 1), 0)], snd=PLOP if i == 0 else NONE)
    for i in range(8): s.show(H(eyes='wide', tilt=4 * (-1) ** (i >> 1)), front=[(rod(), 183, 138, 1), (bobber(), wx, wy + 3 + 2 * (i >> 1 & 1), 0), (sign('!'), 172, 96, 1)], snd=GULP if i == 0 else NONE)
    for i, (x, y) in enumerate(arc(wx, wy + 14, B, FLOOR, 66, 14)): s.show(peng(look=1 if i < 7 else -1, eyes='up', ar=90, tilt=-6 if i < 9 else 0), front=[(box(), round(x) & ~1, y, 0)] + ([(splash(i // 2), wx, wy + 6, 0)] if i < 8 else []), snd=SPLASH if i == 0 else NONE)
    s.rock = 14; b = [(box(), B, FLOOR, 1)]; s.show(peng(look=-1, eyes='wide'), n=8, front=b, snd=THUMP); s.show(peng(look=-1), n=10, front=b + [(sign('?'), 172, 96, 1)])
    P = lambda x, g=0: (ship(g, int(x < -40)), x, 136 + (len(s.steps) >> 3 & 1), 0)
    for x in range(316, 264, -4): s.show(peng(look=-1, ar=30), back=[P(x)], front=b)
    for x in range(264, 232, -4): s.show(peng(look=1, eyes='wide', al=70, ar=70), back=[P(x)], front=b + [(sign('!'), 172, 96, 1)], snd=GULP if x == 264 else NONE)
    X = 232
    for i, (x, y) in enumerate(arc(172, FLOOR, B, FLOOR, 30, 6)): X -= 4; s.x = round(x) & ~1; s.show(peng(look=-1, al=120, ar=120, tilt=-10), dy=round(y) - FLOOR, back=[P(X)], front=[(box(), B, FLOOR - 6 * min(i, 5), 1)] if i < 5 else [])
    s.x = B; hid = lambda e='open', l=0, st=0, f=(), g=0, **k: s.show(box(e, st, l), back=[P(X, g)], front=list(f), **k)
    hid('open', 1, n=6, snd=THUMP)
    while X > 200: X -= 4; hid('open', 1)
    cap = lambda: (X - 44, 64)                  # over the captain
    hid('shut', g=1, n=22, f=[(sign('?'), *cap(), 0)], snd=TWINKLE)
    for go in 10, 10:                           # he looks away: the box walks
        hid('open', 1, n=4)
        for i in range(go): s.x += 2 if i & 1 else 0; hid('open', 1, 1 if i & 2 else -1, snd=STEP if i & 1 else NONE)
        hid('open', 1, g=1, n=5, f=[(sign('!'), *cap(), 0)], snd=GULP); hid('shut', g=1, n=14, f=[(sign('?'), *cap(), 0)])
    hid('shut', n=20, f=[(say('ONLY A BOX.', -8), 164, 64, 0)]); hid('open', 1, n=4)
    while X > -64: X -= 4; hid('open', 1 if X > 180 else 0 if X > 130 else -1)
    s.show(box('open', 0, 1), n=6); s.show(box('open', 0, -1), n=6); unbox(s); return s.end()
def visit():
    s = Scene(); s.walk(126); G, M, L = 158, 190, 106; her = lambda **k: (peng(who='her', **k), G, FLOOR, 1); mum = lambda **k: (peng(who='mum', **k), M, FLOOR, 1)
    for x in range(272, 222, -2): s.show(peng(look=1, eyes='wide' if x < 250 else 'open'), front=[(swim(-1, x >> 3 & 1, 'her'), x, 202, 0)] + ([(sign('!'), 126, 94, 1)] if x < 250 else []), snd=PLOP if x % 24 == 0 else NONE)
    hero = lambda **k: (peng(**k), 126, FLOOR, 1)
    hop(s, 'her', 222, G, [hero(look=1, eyes='wide')]); s.show(peng(look=1), n=4, front=[her(look=-1)], snd=STEP)
    s.show(peng(look=1), n=12, front=[her(look=-1, al=120), (say('HI!', 4), 150, 96, 1)], snd=TWINKLE)
    for i in range(30): s.show(peng(look=1, eyes='shut' if i & 16 else 'open', ar=50, tilt=3 if i & 8 else 0), front=[her(look=-1, eyes='open' if i & 16 else 'shut', al=50)] + [(heart(), 142 + round(5 * math.sin(i * .4 + k * 2)), 112 - (i + k * 10) % 30, 0) for k in range(3)], snd=TWINKLE if i == 12 else NONE)
    s.show(peng(look=1, eyes='wide'), n=14, front=[her(look=1, eyes='shut'), (say('YOO-HOO!', 14), 206, 172, 0)], snd=WHALE)
    for x in range(272, 226, -2): s.show(peng(look=1, eyes='wide'), front=[her(look=1), (swim(-1, x >> 3 & 1, 'mum'), x, 202, 0)] + ([(sign('?'), 126, 94, 1)] if x < 256 else []), snd=PLOP if x % 24 == 0 else NONE)
    hop(s, 'mum', 226, M, [hero(look=1, eyes='wide', al=40, ar=40), her(look=1)]); s.rock = 16
    s.show(peng(look=1, eyes='wide', al=90, ar=90), n=6, front=[her(look=1, al=60, ar=60), mum(look=-1)], snd=THUMP); s.show(peng(look=1), n=10, front=[her(look=-1), mum(look=-1), (say('MY LUGGAGE!', 30), 158, 88, 1)])
    for i, (x, y) in enumerate(arc(246, 210, L, FLOOR + 3, 120, 14)): s.show(peng(look=1 if i < 9 else -1, eyes='up'), front=[her(look=-1, eyes='up'), mum(look=-1, al=120), (luggage(), round(x) & ~1, y, 0)])
    lug = (luggage(), L, FLOOR + 3, 1); s.rock = 20; s.show(peng(look=-1, eyes='wide', al=100, ar=100, sq=.9), n=8, front=[her(eyes='shut'), mum(look=-1), lug], snd=THUMP)
    for k, (t, w) in enumerate((('IS THIS ALL?', 34), ('SO SMALL!', 20), ('WHERE IS THE GARDEN?', 40), ('IT IS TOO COLD!', 34), ('AND SO ARE YOU!', 34))):
        for i in range(16):                     # he gets smaller with each sentence
            s.show(peng(look=1 if i < 11 else 0, eyes='shut' if i in (6, 7) else 'wide' if k > 2 else 'open', sq=1 - k * .06), front=[her(look=-1 if k & 1 else 0, eyes='shut' if i > 6 else 'up', al=30, ar=30), mum(look=-1, al=95 + 30 * (i >> 1 & 1), tilt=-4 if i & 4 else 0), lug, (say(t, w), 156, 88, 1)], snd=THUMP if i == 0 else NONE)
    for n in range(1, 8): s.show(peng(look=0, eyes='up' if n < 5 else 'wide', sq=.76), n=5 if n < 7 else 34, front=[her(eyes='shut', al=30, ar=30), mum(look=-1, al=130), lug, (wants(n), 128, 8, 0)], snd=STEP)
    s.show(peng(eyes='wide', sq=.76), n=8, front=[her(look=1), mum(look=1), lug], snd=GULP)
    away = [her(look=1), mum(look=1, ar=95), lug, (say('AND THE SEA IS SO WET!', 40), 156, 88, 1)]
    for i in range(10): s.show(peng(look=-1 if i < 6 else 0, eyes='shut' if i > 6 else 'open', sq=.8, al=60, ar=60), front=away)
    for i, (x, y) in enumerate(arc(126, FLOOR, 34, 208, 66, 12)): s.show(None, front=away + ([(peng(look=-1, al=150, ar=150, tilt=-i * 10), round(x) & ~1, y, 0)] if i < 10 else []))
    for i in range(30): s.show(None, front=[her(look=1 if i < 8 else -1, eyes='open' if i < 8 else 'wide'), mum(look=1 if i < 12 else -1), lug] + ([(splash(i // 2), 34, 200, 0)] if i < 8 else [(swim(-1, i >> 1 & 1), 34 - (i - 8) * 4, 202, 0)]) + ([(sign('?'), G, 98, 1)] if i > 12 else []), snd=SPLASH if i == 0 else PLOP if i % 8 == 0 else NONE)
    s.show(None, n=14, front=[her(look=-1), mum(look=-1), lug, (say('HELLO?', 26), 164, 88, 1)])
    s.show(None, n=24, front=[her(eyes='shut'), mum(eyes='shut'), lug, (card('MUCH LATER'), 128, 60, 0)], snd=TWINKLE)
    for i in range(24): s.show(None, front=[her(eyes='shut' if i & 8 else 'up'), mum(look=-1, step=1 if i & 2 else 0), lug], snd=STEP if i & 3 == 2 else NONE)
    s.show(None, n=16, front=[her(look=1), mum(look=0, al=60, ar=60), lug, (say('HE HAS NO MANNERS!', 40), 156, 88, 1)], snd=THUMP)
    s.show(None, n=12, front=[her(look=-1, eyes='shut'), mum(look=1, ar=95), lug, (say('WE ARE LEAVING!', 30), 156, 88, 1)])
    for i, (x, y) in enumerate(arc(L, FLOOR + 3, 246, 210, 120, 12)): s.show(None, front=[her(look=1, eyes='up'), mum(look=1, eyes='up', al=120), (luggage(), round(x) & ~1, y, 0)])
    hop(s, 'mum', 226, M, [her(look=1)], 0); far = lambda i: [(swim(1, i >> 2 & 1, 'mum'), 226 + i * 2, 202, 0)] if i < 38 else []
    for i in range(14): s.show(None, front=[her(look=-1, al=120 + 25 * (i >> 1 & 1), eyes='open')] + far(i) + [(heart(), G - 16, 112 - i * 2, 0)], snd=PLOP if i == 6 else NONE)
    hop(s, 'her', 222, G, [], 0)
    for i in range(36): s.show(None, front=[(swim(1, i >> 2 & 1, 'her'), 222 + i * 2, 202, 0)], snd=PLOP if i % 12 == 0 else NONE)
    s.show(None, n=12)                          # a box comes along...
    for i in range(34): s.show(None, front=[(box('open', 0, 1, 1), -32 + i * 2, 206 + (i >> 2 & 1), 0)], snd=PLOP if i % 12 == 0 else NONE)
    s.show(None, n=6, front=[(box('open', 0, 0, 1), 34, 206, 0)])
    for i, (x, y) in enumerate(arc(34, 206, 134, FLOOR, 50, 10)): s.show(None, front=[(box('shut', 1), round(x) & ~1, y, 0)] + ([(splash(i // 2), 34, 200, 0)] if i < 8 else []), snd=SPLASH if i == 0 else NONE)
    s.x = 134; s.rock = 12
    for l, n in (0, 6), (1, 9), (-1, 9), (0, 5): s.show(box('open', 0, l), n=n, snd=THUMP if n == 6 else NONE)
    unbox(s)
    for i in range(24): s.show(peng(al=120, ar=120, eyes='shut', tilt=6 * (-1) ** (i >> 2), step=(-1) ** (i >> 2)), front=[(note(), 112 + i % 12, 112 - i % 12, 0)], snd=TWINKLE if i == 0 else NONE)
    return s.end()
def sleep():
    s = Scene(); s.show(peng(look=1), n=8); s.show(peng(eyes='shut', al=140, ar=140), n=10); s.show(peng(eyes='shut'), n=4)
    s.show(peng(eyes='shut', tilt=-45), dx=8, n=2); s.show(peng(eyes='shut', tilt=-88), dx=22, dy=-12, n=4, snd=THUMP)
    for i in range(192):
        Z = [(zed(2 + k), 118 - (i + 16 * k) % 48 * .3, 138 - (i + 16 * k) % 48, 0) for k in range(3)]
        D = [(dream(i // 6 % 2 if i < 110 else 2), 150, 84, 0)] if 32 < i < 176 else []
        s.show(peng(eyes='shut', tilt=-88, sq=1 if i & 8 else .97), dx=22, dy=-12, front=Z + D, snd=HUM if i % 32 == 0 else NONE)
    s.show(peng(eyes='open', tilt=-45), dx=8, n=3); s.show(peng(eyes='shut', al=140, ar=140), n=8); return s.end()
def wishing():
    s = Scene(); s.show(peng(eyes='up'), n=30)
    for i in range(22): s.show(peng(eyes='wide' if i > 6 else 'up', look=-1 if i > 12 else 1), back=[(meteor(), 270 - i * 13, 14 + i * 3, 0)], front=[(sign('!'), HOME, 92, 1)] if i > 8 else [], snd=TWINKLE if i in (0, 10) else NONE)
    s.show(peng(eyes='up', look=-1), n=10); s.show(peng(eyes='shut', al=35, ar=35), n=12)
    s.show(peng(eyes='shut', al=35, ar=35), n=56, front=[(wish(), 178, 84, 0)], snd=TWINKLE)
    for i in range(20): s.show(peng(eyes='shut', al=35, ar=35), front=[(heart(), HOME, 112 - i * 2, 0)])
    s.show(peng(eyes='up'), n=12); return s.end()
def penguinator():
    s = Scene(); s.walk(116); X = 182; Y = FLOOR; IG = (FX - 43, FY - 1); s.show(peng(look=-1), n=6); s.show(peng(eyes='shut'), n=2)
    Z = lambda r, i: (zap(r, i % 3), X, Y - 22, 0)
    for i in range(24): s.show(peng(look=1, eyes='wide' if i > 5 else 'open'), front=[Z((6, 12, 20, 28)[min(i // 5, 3)], i)] + ([(sign('!'), 116, 94, 1)] if 8 < i < 20 else []), snd=ZAP if i % 5 == 0 else NONE)
    C = lambda dy=0, **k: (cyber(**k), X, Y + dy, 1)
    for i in range(18): s.show(peng(look=1, eyes='wide', al=50, ar=50), front=[C(sq=.62, eye=0), Z(28, i)], snd=ZAP if i % 5 == 0 else NONE)
    for i in range(5): s.show(peng(look=1, eyes='wide'), front=[C(sq=.62, eye=0)] + ([Z((20, 12, 6)[i], i)] if i < 3 else []), snd=THUMP if i == 3 else NONE)
    s.show(peng(look=1, eyes='wide'), n=6, front=[C(sq=.62, eye=0)]); s.show(peng(look=1), n=5, front=[C(sq=.82, eye=0)]); s.show(peng(look=1), n=8, front=[C(eye=0)])
    for i in range(6): s.show(peng(look=1), n=2, front=[C(eye=i & 1)], snd=PLOP if i & 1 else NONE)
    for l in 1, -1: s.show(peng(look=1), n=6, front=[C(look=l)], snd=STEP)
    for t, w, pose in ('I NEED YOUR IGLOO...', 20, dict(look=1)), ('YOUR SCARF...', 20, dict(look=1, eyes='wide')), ('AND YOUR HOT BIT.', 20, dict(look=1, eyes='wide', al=100, ar=100)):
        s.show(peng(**pose), n=26, front=[C(look=-1), (say(t, w), 162, 92, 1)], snd=HUM); s.show(peng(**pose), n=5, front=[C(look=-1)])
    s.show(peng(look=1, eyes='wide'), n=10, front=[C(look=-1), (sign('?'), 116, 94, 1)])
    G = lambda f=0: [(cyber(look=-1, arm='gun'), X + (f > 0), Y, 1), (gun(f), X - 10 + (f > 0), Y - 18, 1)]
    s.show(peng(look=1, eyes='wide', al=80, ar=80), n=10, front=G() + [(sign('!'), 116, 94, 1)], snd=THUMP)
    igl = lambda n: [(ruin(n), *IG, 1)] if n else [(igloo(), *IG, 1)]; whole = lambda i: [(floe((len(s.steps) >> 4) & 1), FX, FY, 1)]
    shoot = lambda i: G(1 + i % 2) + [(tracer(i % 3), X - 48, Y - 18, 1), (chips(i % 4), *IG, 1)]
    for i in range(16):                         # under the bullets, and away
        s.land = whole(i) + igl(min(i // 7, 1)); s.x = max(116 - 4 * i, 62); s.show(peng(look=-1, eyes='wide', al=80, ar=80, sq=.5, step=(-1) ** i), front=shoot(i), snd=GUN)
    for j, (x, y) in enumerate(arc(62, FLOOR, 30, 208, 40, 10)):
        i += 1; s.land = whole(i) + igl(2); s.show(None, front=shoot(i) + ([(peng(look=-1, al=150, ar=150, tilt=-j * 10), round(x) & ~1, y, 0)] if j < 8 else []), snd=GUN)
    for j in range(36):
        i += 1; s.land = whole(i) + (igl(2 + j // 9) if j < 32 else [(ruin(5), *IG, 1)])
        s.show(None, front=shoot(i) + ([(splash(j // 2), 30, 200, 0)] if j < 8 else [(swim(-1, j >> 1 & 1), 30 - (j - 8) * 4, 202, 0)] if j < 28 else []), snd=GUN)
    ice = lambda d: [(holed(d, len(s.steps) >> 4 & 1 if d < 1 else 0), FX, FY, 1)]
    s.land = ice(0); s.rock = 16; s.show(None, n=8, front=G() + [(chips(1), *IG, 1)], snd=THUMP); s.show(None, n=14, front=G())
    for i in range(24): s.land = ice(0); s.show(None, front=[C(look=-1 if i < 12 else 0), (spout(min(i // 2, 4 + (i >> 1 & 1))), FX - 43, FY, 1)], snd=SPLASH if i in (0, 12) else NONE)
    s.show(None, n=8, front=[C(), (spout(5), FX - 43, FY, 1), (sign('?'), X, 88, 1)], snd=GULP)
    for d in range(1, 12): s.land = ice(d); s.show(None, n=3, front=[C(d, look=-1 if d < 6 else 0)] + ([(spout(4 + (d & 1)), FX - 43, FY + d, 1)] if d < 7 else []), snd=SPLASH if d in (1, 7) else NONE)
    for d in 12, 15, 18, 21: s.land = ice(d); s.show(None, n=3, front=[C(12, deep=d - 8)], snd=GULP if d == 15 else NONE)
    s.land = []; W = lambda q, **k: (cyber(deep=q, **k), X, Y + 12, 0)
    s.show(None, n=6, front=[W(16)]); s.show(None, n=10, front=[W(16, arm='up')], snd=TWINKLE)
    for q in range(20, 48, 4): s.show(None, n=4, front=[W(q, arm='up')], snd=HUM if q % 12 == 8 else NONE)
    s.show(None, n=16, front=[W(48, arm='up', eye=0)])
    for q in 52, 56, 59: s.show(None, n=5, front=[W(q, arm='up', eye=0)])
    for i in range(16): s.show(None, front=[(bubbles(i // 2 % 3), X + 16, Y + 12, 0)], snd=PLOP if i % 5 == 0 else NONE)
    s.show(None, n=8); s.show(None, n=22, front=[(card('MUCH LATER'), 128, 60, 0)], snd=TWINKLE)
    for d in 21, 18, 15, 12, 8, 4: s.land = ice(d); s.show(None, n=1, front=[(splash(1 + (d >> 3 & 1)), 60, 176, 0), (splash(2 - (d >> 3 & 1)), 196, 176, 0)], snd=SPLASH if d == 21 else NONE)         # ice floats
    s.rock = 24
    for i in range(30): s.land = [(floe(len(s.steps) >> 4 & 1), FX, FY, 1)]; s.show(None, front=[(swim(1, i >> 2 & 1), -20 + i * 2, 202, 0)] if i else [], snd=PLOP if i % 10 == 0 else NONE)
    for i, (x, y) in enumerate(arc(40, 206, 128, FLOOR, 46, 12)): s.land = [(floe(len(s.steps) >> 4 & 1), FX, FY, 1)]; s.show(None, front=[(peng(look=1, tilt=-20 if i < 10 else 0, al=100, ar=100), round(x) & ~1, y, 0)] + ([(splash(i // 2), 40, 200, 0)] if i < 8 else []), snd=SPLASH if i == 0 else NONE)
    s.x = 128; new = lambda *h: [(floe(len(s.steps) >> 4 & 1), FX, FY, 1)] + [(built(k), *IG, 1) for k in h]
    for i in range(10): s.land = new(); s.show(peng(look=-1, eyes='wide'), front=[(sign('?'), 128, 94, 1)])
    for h in 7, 14, 20, 25:                     # a new igloo
        for i in range(8): s.land = new(h); s.show(peng(look=-1, al=50 + 50 * (i >> 1 & 1), tilt=-6 * (i >> 1 & 1)), snd=STEP if i & 3 == 0 else NONE)
    s.land = None; s.show(peng(look=-1, eyes='shut', al=60, ar=60), n=10, snd=TWINKLE); s.show(peng(al=60, ar=60), n=6); return s.end()
def ufos():
    s = Scene(); s.walk(104); U = 160; u = lambda x, y=40: (ufo(len(s.steps) >> 1 & 3 if len(s.steps) & 6 != 6 else 0), int(x) & ~1, y, 0); hero = 104
    for i in range(36): s.show(peng(look=1, eyes='open' if i < 10 else 'up'), back=[u(max(U, 300 - i * 5), 40 + round(4 * math.sin(i * .35)))], front=[(sign('?'), hero, 94, 1)] if 14 < i < 30 else [], snd=UFO if i % 12 == 0 else NONE)
    for h in 28, 56, 84, 112: s.show(peng(look=1, eyes='wide'), n=2, back=[u(U)], front=[(beam(h, 0), U, 50, 0)], snd=HUM if h == 28 else NONE)
    B = lambda i: (beam(112, i >> 1 & 1), U, 50, 0)
    for i in range(10): s.show(peng(look=1, eyes='wide'), back=[u(U)], front=[B(i), (sign('!'), hero, 94, 1)])
    for i in range(42):
        y = 70 + (FLOOR + 3 - 70) * i / 41; s.show(peng(look=1, eyes='up' if i < 26 else 'wide'), back=[u(U)], front=[B(i), (cow(-1, k=(.35, .6, .8, 1)[min(i // 4, 3)], tilt=(0, 10, 0, -10)[i // 5 % 4]) if i < 38 else cow(-1), U, y, 0)], snd=UFO if i % 14 == 0 else NONE)
    K = lambda dx=0, dir=-1, **k: (cow(dir, **k), U + dx, FLOOR + 3, 1); s.rock = 14
    s.show(peng(look=1, eyes='wide'), n=6, back=[u(U)], front=[B(0), K()], snd=THUMP)
    for h in 84, 56, 28: s.show(peng(look=1, eyes='wide'), back=[u(U)], front=[(beam(h, 0), U, 50, 0), K()])
    for i in range(24): s.show(peng(look=1, eyes='up' if i < 14 else 'open'), back=[u(U + i * i * .4, max(40 - i, 14))] if i < 22 else [], front=[K()], snd=UFO if i == 0 else NONE)
    s.show(peng(look=1), n=14, front=[K(talk=1), (say('MOO?', -14), 146, 96, 1)], snd=MOO); s.show(peng(look=1, eyes='shut'), n=3, front=[K()]); s.show(peng(look=1), n=10, front=[K(), (sign('?'), hero, 94, 1)])
    s.show(peng(look=1, ar=120), n=10, front=[K()], snd=TWINKLE); s.show(peng(look=1), n=6, front=[K()])
    for c in 1, 2, 3:                           # it gets cold
        for i in range(34):
            m = 14 <= i < 26; s.show(peng(look=1, eyes='shut' if i in (8, 9) else 'wide' if c == 3 else 'open', ar=15 if c < 3 else 60), front=[K(2 * (i & 1) if c > 1 or i & 4 else 0, cold=c, talk=int(m))] + ([(say(('MOO.', 'M-M-MOO.', 'M-M-M-M...')[c - 1], -14), 146, 96, 1)] if m else []), snd=MOO if i == 14 and c < 3 else STEP if i % 4 == 0 else NONE)
    s.show(peng(eyes='open'), n=8, front=[K(cold=3)])
    for i in range(16): s.show(peng(look=-1 if i < 8 else 1, ar=15 + 60 * (i >> 2 & 1)), front=[K(cold=3)])
    s.show(peng(look=1, eyes='wide'), n=8, front=[K(dir=1, cold=3), (sign('!'), 182, 84, 1)], snd=ALARM); s.show(peng(look=1, eyes='wide'), n=4, front=[K(-4, 1, cold=3, step=1)])
    for i, (x, y) in enumerate(arc(U - 4, FLOOR + 3, 222, 210, 54, 14)): s.show(peng(look=1, eyes='wide'), front=[(cow(1, cold=3, tilt=-10 if i < 6 else 10, step=1), round(x) & ~1, y, 0)] if i < 12 else [], snd=MOO if i == 0 else NONE)
    s.rock = 16
    for i in range(12): s.show(peng(look=1, eyes='wide'), front=[(splash(min(i // 2, 3)), 212, 202, 0), (splash(min(i // 3, 3)), 234, 204, 0)] if i < 8 else [], snd=SPLASH if i in (0, 3) else NONE)
    for i in range(70):
        X = 222 + max(i - 14, 0) * 2; c = max(3 - i // 7, 0)       # the sea is warm
        if X < 300: s.show(peng(look=1, ar=15 if i < 24 else 120 + 25 * (i >> 1 & 1)), front=[(cow(1, cold=c, wet=17 + (i >> 2 & 1), talk=int(16 < i < 30)), X, 206, 0)] + ([(say('MOO!', 10), 212, 144, 0)] if 16 < i < 30 else []), snd=MOO if i == 17 else PLOP if i % 12 == 0 else NONE)
    s.show(peng(look=1), n=8); s.show(peng(eyes='shut', al=60, ar=60), n=8); return s.end()
SCENES = [idle, opening, fishing, meditation, snow, whales, mail, dive, hiding, sleep, wishing, visit, penguinator, ufos]

# ---- the background, and what always moves ----
def background():
    a = np.zeros((212, 256), np.uint8); bay = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 + 1 / 32
    r = np.random.RandomState(9)
    for y in range(212):
        for x in range(256):
            if y < 110: v = max(0, (y - 26) / 84) ** 1.2 * 2.2; a[y, x] = min(2, int(v + bay[y & 3, x & 3]))
            else: v = (y - 110) / 102; a[y, x] = DEEP if v * 1.05 - .35 > bay[y & 3, x & 3] else SEA
    yy, xx = np.mgrid[0:212, 0:256] + .5
    for i in range(46):
        x, y = r.randint(0, 255), r.randint(2, 66)
        if a[y, x] == SKY1: a[y, x] = STAR
        if i % 6 == 0 and y < 26: a[y, x + 1] = STAR
    a[(xx - 40) ** 2 + (yy - 30) ** 2 <= 169] = DISC
    a[110, :] = LIGHT
    for i in range(130):                        # waves: longer when nearer
        y = 111 + int(100 * r.rand() ** 1.6); l = 3 + (y - 110) // 7; x = r.randint(-5, 256); a[y, max(x, 0):x + r.randint(l, 2 * l + 1)] = LIGHT
    for y in range(112, 170, 3): w = 5 + (y - 110) // 8; x = 40 + r.randint(-6, 7); a[y, x - w:x + w] = LIGHT
    return a
WORLD = 1152                                    # steps until the clouds are back
def world(t):
    l = [cloud(k).actor((x + t // 3) % 384 - 60, y) for x, y, k in ((60, 34, 1), (252, 56, .75))]
    for i, (x, y) in enumerate(((26, 134), (236, 150), (44, 200), (150, 200), (238, 124))): l.append(glint((t // 8 + i) & 3).actor(x + (t // 16 + i) % 3 * 2, y))
    return l

def png(f, rgb):
    ch = lambda t, b: struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b)); h, w = rgb.shape[:2]
    open(f, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(b''.join(b'\0' + r.tobytes() for r in rgb.astype(np.uint8)))) + ch(b'IEND', b''))
def compose(bg, mem, actors):                   # what the player must show; also used by test.py
    b = np.zeros((256, 256), np.uint8); b[16:228, 64:192] = bg
    for a in actors:
        at, p = struct.unpack('<HI', a); q = p - BASE; h = mem[q + 1]; q += 2
        for y in range(at >> 8, (at >> 8) + h):
            x = at & 255
            while mem[q]:
                n = mem[q] & 63 if mem[q] < 128 else mem[q] & 127; k = mem[q] >> 6; q += 1
                for i in range(n if k else 0):
                    if k == 1: b[y, x + i] = b[y, x + i] & mem[q] | mem[q + 1]; q += 2
                    else: b[y, x + i] = mem[q]; q += 1
                x += n
            q += 1
    return b[16:228, 64:192]
def rgb(b, pal): i = np.stack([b >> 4, b & 15], 2).reshape(212, 256); return (np.array(pal) * 255 // 7)[i]

if __name__ == '__main__':
    bg = background(); pk = (bg[:, ::2] << 4 | bg[:, 1::2]).astype(np.uint8)
    room = np.zeros((228, 256), np.uint8); room[16:, 64:192] = pk; store(room.tobytes())
    step = lambda snd, l: bytes([len(l), snd]) + b''.join(l)
    S = [f() for f in SCENES]; inc = []; pals = b''
    for a in range(4):
        for i in range(16):
            for c in range(16):
                r, g, b = (round(p + (q - p) * i / 16) for p, q in zip(PAL[a][c], PAL[(a + 1) % 4][c])); pals += bytes([r << 4 | b, g])
    inc.append('PALS equ %06Xh' % store(pals)); inc.append('WORLD equ %06Xh\nWORLD_N equ %d\nWORLD_LEN equ %d' % (store(b''.join(b''.join(world(t)) for t in range(WORLD))), WORLD, len(world(0))))
    d = [digit(c).get(0)[0] for c in '0123456789ABCDEF']; inc.append('DIGITS equ %06Xh' % store(struct.pack('<16I', *d)))
    tab = b''; most = 0
    for f, s in zip(SCENES, S):
        n = len(s.steps); assert n % 32 == 0; most = max(most, max(len(l) for _, l in s.steps))
        tab += struct.pack('<IHH', store(b''.join(step(*x) for x in s.steps)), n, 0); inc.append('S_%s equ %d' % (f.__name__.upper(), SCENES.index(f)))
    inc.append('SCENES equ %06Xh\nMOST equ %d' % (store(tab), most + len(world(0)) + 3))
    if BASE + len(blob) > 0x100000: sys.exit('too large: %d KB; %s' % (len(blob) >> 10, sorted(((sum(len(c.a) * w * 2 for _, w in c.v.values()), k) for k, c in cache.items()), key=lambda x: -x[0])[:40]))
    open(R + 'xm_sdk/adrift_art.bin', 'wb').write(blob); open(R + 'xm_sdk/adrift_art.inc', 'w').write('; written by art.py\n' + '\n'.join(inc) + '\n')
    print('%d pictures, %d KB, %s' % (len(cache), len(blob) >> 10, ', '.join('%s %d s' % (f.__name__, len(s.steps) // 10) for f, s in zip(SCENES, S))))
    at = {k: int(v.rstrip('h'), 16 if v[-1] == 'h' else 10) for k, v in (l.split(' equ ') for l in '\n'.join(inc).split('\n'))}
    marks = [(BASE, 'background'), (BASE + room.nbytes, 'pictures'), (at['PALS'], 'palettes'), (at['PALS'] + len(pals), 'pictures of the clouds and waves'), (at['WORLD'], 'movement of the clouds and waves'),
        (at['WORLD'] + WORLD * 6 * at['WORLD_LEN'], 'digits'), (struct.unpack_from('<I', tab)[0], 'scenes'), (at['SCENES'], 'table of the scenes'), (BASE + len(blob), 'free'), (0x100000, '')]
    for (a, n), (b, _) in zip(marks, marks[1:]): print('  %06Xh-%06Xh %6d  %s' % (a, b - 1, b - a, n))
    if len(sys.argv) > 1:
        for f, s, p in zip(SCENES, S, (0, 0, 0, 1, 0, 0, 0, 0, 0, 2, 2, 3, 1, 0)):
            z = 24 if f in (hiding, visit, penguinator, ufos) else 9; k = [int((i + .5) * len(s.steps) / z) for i in range(z)]; pics = [rgb(compose(pk, blob, world(t) + s.steps[t][1]), PAL[p]) for t in k]
            while len(pics) > 12: png('%s/%s_%d.png' % (sys.argv[1], f.__name__, len(pics) // 12), np.vstack([np.hstack(pics[-12:][i:i + 3]) for i in range(0, 12, 3)])); pics = pics[:-12]; z = 12
            png('%s/%s.png' % (sys.argv[1], f.__name__), np.vstack([np.hstack(pics[i:i + 3]) for i in range(0, z, 3)]))
