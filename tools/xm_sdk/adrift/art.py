#!/usr/bin/env python3
"""Penguin Adrift: draws all pictures, plans all scenes, and writes derived/xm_sdk/adrift_art.bin (for 050000h) and
adrift_art.inc. Needs numpy and the BIOS of "make.bat pasmo xm" (for its font).  art.py [folder] : also pictures there.

A picture for the player: width in bytes, height, then for each byte of the screen a mask (AND) and data (OR).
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
    def __init__(s): s.a = np.full((2 * s.N, 2 * s.N), -1, np.int8); s.tilt = 0; s.sy = 1; s.at = (0, 0)
    def put(s, c, inside):
        y, x = np.mgrid[-s.N:s.N, -s.N:s.N] + .5
        x, y = x - s.at[0], y - s.at[1]; k, n = math.cos(math.radians(s.tilt)), math.sin(math.radians(s.tilt))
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
class Sprite:
    def __init__(s, p):
        ys, xs = np.nonzero(p.a >= 0); x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        s.ox, s.oy = int(x0) - p.N, int(y0) - p.N; s.a = p.a[y0:y1, x0:x1]; s.h = s.a.shape[0]; s.v = {}
    def get(s, odd):                            # stored at the first use
        a = s.a
        if odd not in s.v:
            b = np.pad(a, ((0, 0), (odd, (a.shape[1] + odd) & 1)), constant_values=-1); l, r = b[:, ::2], b[:, 1::2]
            m = np.where(l < 0, 0xF0, 0) | np.where(r < 0, 15, 0); d = np.where(l < 0, 0, l) * 16 | np.where(r < 0, 0, r)
            s.v[odd] = store(bytes([m.shape[1], s.h]) + np.stack([m, d], 2).astype(np.uint8).tobytes()), m.shape[1]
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
def body(p, look, eyes):
    p.ell(NAVY, 0, -16, 12.5, 16).ell(NAVY, look, -36, 10, 9.5).ell(WHITE, look * 2, -14.5, 8.5, 12.5)
    face(p, look * 3, -37, eyes)
    p.line(RED, [(-8, -27), (0, -25.5), (8, -27)], 2).line(RED, [(-6 * (look or 1), -26), (-9 * (look or 1), -18)], 1.9)
def face(p, x, y, eyes):
    for m in -1, 1:
        p.ell(WHITE, x + m * 3.4, y, 3.4, 4.6)
        if eyes == 'shut': p.line(BLACK, [(x + m * 3.4 - 2, y), (x + m * 3.4, y + 1.2), (x + m * 3.4 + 2, y)], .7)
        elif eyes == 'wide': p.ell(BLACK, x + m * 3.2, y, 1.9, 2.4)
        elif eyes == 'up': p.ell(BLACK, x + m * 3.2, y - 2.4, 1.4, 1.6)
        else: p.ell(BLACK, x + m * 3.2 + x / 3, y + .5, 1.4, 1.9)
    p.dia(ORANGE, x * 1.5, y + 5, 4.6, 2.8)
@sprite
def peng(p, look=0, eyes='open', al=15, ar=15, tilt=0, sq=1, step=0):        # (0,0) = between the feet
    p.tilt, p.sy = tilt, sq
    for m in -1, 1: p.ell(ORANGE, m * 5.5 + look * 2, -1.5 - (3 if step == m else 0), 5, 2.2)
    body(p, look, eyes)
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
def swim(p, dir, n):
    p.at = (0, 22 + n); body(p, dir, 'open'); p.at = (0, 0); p.cut(0)
    return p.line(WHITE, [(-15 - n * 2, 1), (15 + n * 2, 1)], .9).line(LIGHT, [(-10, 3 + n), (10, 3 + n)], .7)
@sprite
def floe(p, n):
    top = [(-72, 0), (-60, -8), (-30, -12), (10, -13), (48, -10), (70, -3), (66, 5), (34, 11), (-8, 13), (-50, 9)]
    low = [(-72, 0), (-66, 12), (-47, 19), (-30, 17), (-6, 24), (20, 20), (36, 22), (58, 13), (70, -3)]
    p.poly(LIGHT, [(x * 1.06, y + 3 + n) for x, y in low]).poly(SHADE, low).poly(ICE, top)
    p.line(LIGHT, [(-20, 13), (-26, 17)], .8).line(LIGHT, [(28, 12), (24, 19)], .8).line(SHADE, [(8, 2), (20, 4), (28, 2)], .7)
    return p.line(SHADE, [(-34, 6), (-22, 5)], .7).line(WHITE, [(-70, 18 + n), (-54, 21 + n)], .8).line(WHITE, [(30, 25 + n), (60, 18 + n)], .8)
@sprite
def igloo(p):
    p.put(WHITE, lambda x, y: ((x / 24) ** 2 + (y / 25) ** 2 <= 1) & (y < 0))
    for y, xs in (-7, (-18, -5, 14)), (-14, (-13, 2, 12)), (-20, (-4, 6)):
        w = 24 * math.sqrt(1 - (y / 25) ** 2) - 1; p.line(SHADE, [(-w, y), (w, y)], .6)
        for x in xs: p.line(SHADE, [(x, y), (x, y + 6)], .6)
    p.put(SHADE, lambda x, y: ((x - 6) / 10) ** 2 + (y / 15) ** 2 <= 1); p.put(BLACK, lambda x, y: ((x - 7) / 7.5) ** 2 + (y / 12) ** 2 <= 1)
    p.cut(0); return p.line(BROWN, [(-10, -23), (-10, -40)], .9).poly(RED, [(-9, -40), (4, -36), (-9, -32)])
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
    p.put(NAVY, lambda x, y: (abs(x) < 122) & (abs(y - 4) < 6)); return p.text(WHITE, 0, 0, '1-8 SCENE  SPACE NEXT  ESC END')
@sprite
def digit(p, c): p.put(BLACK, lambda x, y: (abs(x) < 4) & (y > 0) & (y < 8)); return p.text(WHITE, 0, 0, c)

# ---- the scenes: 10 steps a second. Each lasts a multiple of 32 steps, so that the floe's movement goes on ----
FX, FY, HOME, FLOOR = 128, 160, 140, 163
NONE, SPLASH, PLOP, HUM, THUMP, GULP, ALARM, TWINKLE, WHALE, STEP = range(10)
class Scene:
    def __init__(s): s.steps = []; s.x = HOME; s.rock = 0
    def show(s, p=None, dx=0, dy=0, n=1, front=(), back=(), snd=NONE):          # front, back: (picture, x, y, on the floe?)
        for i in range(n):
            t = len(s.steps); b = (t & 31) >= 16
            if s.rock > 0: b = round(3 * math.sin(t * .8) * min(1, s.rock / 16)); s.rock -= 1
            put = lambda l: [a[0].actor(a[1], a[2] + (b if a[3] else 0)) for a in l]
            l = put(back) + [floe((t >> 4) & 1).actor(FX, FY + b), igloo().actor(FX - 43, FY - 1 + b)]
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
SCENES = [idle, opening, fishing, meditation, snow, whales, mail, dive, sleep, wishing]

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
        at, p = struct.unpack('<HI', a); q = p - BASE; w, h = mem[q], mem[q + 1]; d = np.frombuffer(mem, np.uint8, w * h * 2, q + 2).reshape(h, w, 2)
        y, x = at >> 8, at & 255; b[y:y + h, x:x + w] = b[y:y + h, x:x + w] & d[..., 0] | d[..., 1]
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
    if BASE + len(blob) > 0xF0000: sys.exit('too large: %d KB; %s' % (len(blob) >> 10, sorted(((sum(len(c.a) * w * 2 for _, w in c.v.values()), k) for k, c in cache.items()), key=lambda x: -x[0])[:40]))
    open(R + 'xm_sdk/adrift_art.bin', 'wb').write(blob); open(R + 'xm_sdk/adrift_art.inc', 'w').write('; written by art.py\n' + '\n'.join(inc) + '\n')
    print('%d pictures, %d KB, %s' % (len(cache), len(blob) >> 10, ', '.join('%s %d s' % (f.__name__, len(s.steps) // 10) for f, s in zip(SCENES, S))))
    if len(sys.argv) > 1:
        for f, s, p in zip(SCENES, S, (0, 0, 0, 1, 0, 0, 0, 0, 2, 2)):
            k = [int((i + .5) * len(s.steps) / 9) for i in range(9)]; pics = [rgb(compose(pk, blob, world(t) + s.steps[t][1]), PAL[p]) for t in k]
            png('%s/%s.png' % (sys.argv[1], f.__name__), np.vstack([np.hstack(pics[i:i + 3]) for i in (0, 3, 6)]))
