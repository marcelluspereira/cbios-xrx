#!/usr/bin/env python3
"""Test ADRIFT.XMX in the emulator: each scene, stopped at some moments; the screen must be the picture that art.py composes
from the player's own list of actors. test.py [folder for pictures]"""
import os, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
sys.dont_write_bytecode = True
import art
R = art.R; W = tempfile.TemporaryDirectory(); mem = open(R + 'xm_sdk/adrift_art.bin', 'rb').read()
def run(name, keys, frames):
    for more in 0, 3:                           # the first may have stopped while a step was on its way to the screen
        x = run1(name, keys, frames + more)
        if not x[1] or isinstance(x[1], str): break
    return x
def run1(name, keys, frames):
    d = W.name + '/' + name; open(d + '.k', 'w').write('%d y\n' % (40 + 37 * int(name[5:]) if name.startswith('days') else 40) + keys)       # when Y is pressed gives the random numbers
    p = subprocess.run([R + 'xrxemu/xrxemu', '--dir', R + 'xm_sdk', '--ipf', '20000' if name.startswith('days') else '60000', '--frames', str(frames), '--keys', d + '.k', '--slot0', R + 'xrx/bin/cbios_main_msx2+.rom',
        '--slot31', R + 'xrx/bin/cbios_sub.rom', '--strict', R + 'xm/lst/cbios_main_msx2+.sym', '--shot', str(frames - 1), d + '.ppm', '--ram', d + '.ram', '--text', d + '.t',
        R + 'xmboot/XMBOOT.COM', 'adrift.xmx'], capture_output=True, timeout=100)
    out = (p.stdout + p.stderr).decode('latin1')
    if 'RAM disk' in out: return name, 'it wants the RAM disk', None
    if '***' in out: return name, out[out.index('***'):][:500], None
    ram = open(d + '.ram', 'rb').read(); v = ram[0x4600:0x4640]        # 8000h is segment 1
    if name == 'end': t = open(d + '.t', encoding='latin1').read(); return name, '' if 'Program ended.' in t else t, None
    acts = [ram[0x4700 + i * 6:0x4706 + i * 6] for i in range(ram[0x47FF])]
    p0 = art.PALS_AT + v[22] * 32 - art.BASE; pal = [(mem[p0 + 2 * c] >> 4, mem[p0 + 2 * c + 1], mem[p0 + 2 * c] & 15) for c in range(16)]
    bg = np.frombuffer(mem, np.uint8, 212 * 256, 16 * 256).reshape(212, 256)[:, 64:192]
    want = art.rgb(art.compose(bg, mem, acts), pal); got = np.frombuffer(open(d + '.ppm', 'rb').read()[15:], np.uint8).reshape(212, 256, 3)
    if len(sys.argv) > 1: art.png(sys.argv[1] + '/' + name + '.png', got)
    return name, int((want != got).any(2).sum()), dict(scene=v[0], left=v[2] | v[3] << 8, late=v[21], steps=v[28] | v[29] << 8, hour=v[26], colours=v[22], draws=v[32] | v[33] << 8, rare=(v[34], v[35]))
if __name__ == '__main__':
    for l in open(R + 'xm_sdk/adrift_art.inc'):
        if l.startswith('PALS'): art.PALS_AT = int(l.split()[2][:-1], 16)
    T0 = 500; jobs = [('silent', '%d s\n%d 1\n' % (T0, T0 + 30), T0 + 500), ('opening', '', T0 + 200), ('end', '%d esc\n' % (T0 + 100), T0 + 200), ('timing', '%d t\n' % T0, T0 + 200)]
    for k in range(10):
        for m in (300, 700, 1100) + ((1500, 2000) if k == 9 else tuple(range(1500, 5200, 600)) if k == 0 else ()): jobs.append(('scene%d_%d' % (k, m), '%d %d\n' % (T0, k), T0 + m))
    for k, n in ('p', 4100), ('u', 2900):       # the two rare scenes, and the idle one after them
        for m in range(300, n + 1, 200): jobs.append(('scene_%s_%d' % (k, m), '%d %s\n' % (T0, k), T0 + m))
    DAYS = [('days_%d' % i, ''.join('%d space\n' % (T0 + i * 37 + 7 * j) for j in range(1000)), T0 + i * 37 + 7050) for i in range(12)]; jobs += DAYS; total = [0, 0, 0]
    jobs += [('whole_day_%d' % n, ''.join('%d space\n' % (T0 + 200 * i) for i in range(n)), T0 + 200 * n) for n in (9, 14, 19)] + [('alone_%d' % n, '', n) for n in (3500, 6000)]
    jobs.append(('after_the_wish', '%d 8\n%d space\n' % (T0, T0 + 200), T0 + 500)); bad = 0
    with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) - 2)) as ex:
        for f in [ex.submit(run, *j) for j in sorted(jobs, key=lambda j: -j[2])]:         # the longest first
            n, e, i = f.result()
            if n == 'after_the_wish' and not e and i['scene'] != art.SCENES.index(art.visit): e = 'the visit does not follow'
            if n.startswith('days') and i: total = [a + b for a, b in zip(total, (i['draws'], *i['rare']))]
            print('BAD ' if e else 'ok  ', n, i or '', '%s dots differ' % e if isinstance(e, int) and e else e or ''); bad += bool(e)
    for name, got, p in ('penguinator', total[1], .01), ('UFO', total[2], .05):         # within 4 standard deviations?
        want = total[0] * p; ok = total[0] > 800 and abs(got - want) < 4 * (want * (1 - p)) ** .5; bad += not ok
        print('ok  ' if ok else 'BAD ', '%s: %d times after %d days, %.1f %%; %.0f expected' % (name, got, total[0], 100 * got / max(total[0], 1), want))
    sys.exit(bad > 0)
