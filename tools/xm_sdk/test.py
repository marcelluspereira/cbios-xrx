#!/usr/bin/env python3
"""Test XMBOOT <file> in the emulator (Linux or WSL), after tools/xmboot/build.ps1, tools/xm_sdk/build.ps1 and
tools/xrxemu/build.sh. Makes good and bad program files, starts each, and compares the memory with the file."""
import os, random, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))) + '/derived/'
W = tempfile.TemporaryDirectory(); random.seed(1)

def blk(at, n):                         # random data, starts with RET, nothing at nnFFFF
    d = bytearray(random.randbytes(n)); d[0] = 0xC9
    for i in range(0xFFFF - (at & 0xFFFF), n, 0x10000): d[i] = 0
    return at, bytes(d)
def xm(blocks, start=None, top=None, count=None, sum_=None, magic=b'XM1\x1a'):
    s = sum(sum(struct.unpack('<%dH' % (len(d) // 2), d[:len(d) & ~1])) for a, d in blocks)
    while s >> 16: s = (s & 0xFFFF) + (s >> 16)
    h = magic + struct.pack('<IHBBI', blocks[0][0] if start is None else start, s if sum_ is None else sum_,
        len(blocks) if count is None else count, 0, max(a + len(d) for a, d in blocks) if top is None else top)
    for a, d in blocks: h += struct.pack('<II', a, len(d))
    return h.ljust(128, b'\0') + b''.join(d for a, d in blocks)
def flip(f, at): return f[:at] + bytes([f[at] ^ 1]) + f[at + 1:]

OK = ['Program ended.']; NO = ['!Program ended.', '!C-BIOS IN']
small = [blk(0x40000, 5000)]; big = [blk(0x40000, 0x3B0000)]; disk = [blk(0x40000, 100), blk(0x100000, 40000)]
eight = [blk(a, n) for a, n in ((0x3E0000, 0x10000), (0x50000, 2), (0x5FFFC, 20), (0x6C000, 0x4000), (0x7BFFE, 0x4004),
    (0x90000, 0x20000), (0x267FFE, 4), (0x40000, 256))]
RD = 'The RAM disk will be erased.'; NEED = "needs the RAM disk's memory"
cases = [   # name, file (None = missing), blocks to find in memory, emulator options, expected (! = must not be there)
    ('small', xm(small), small, '', OK + ['!' + RD]),
    ('small_from_ramdisk', xm(small), small, '--ramdisk', OK + ['!' + RD]),
    ('largest', xm(big), big, '--dirtydisk', OK + [RD, 'Loading 3776 KB']),
    ('eight_blocks', xm(eight), eight, '--dirtydisk', OK + [RD]),
    ('over_ramdisk', xm(disk), disk, '--dirtydisk', OK + [RD]),
    ('over_ramdisk_from_it', xm(disk), None, '--ramdisk', NO + [NEED]),
    ('memory_up_to_ramdisk', xm(small, top=0x268000), None, '--ramdisk', NO + [NEED]),
    ('memory_to_below_ramdisk', xm(small, top=0x100000), small, '--ramdisk', OK + ['!' + RD]),
    ('memory_just_in_ramdisk', xm(small, top=0x100002), None, '--ramdisk', NO + [NEED]),
    ('memory_to_the_end', xm(small, top=0x400000), small, '', OK + [RD]),
    ('damaged', flip(xm(small), 3000), None, '', NO + ['The file is damaged', '!RAM disk']),
    ('damaged_over_ramdisk', flip(xm(disk), 30000), None, '', NO + ['The file is damaged', 'The RAM disk is erased']),
    ('damaged_sum', xm(small, sum_=1), None, '', NO + ['The file is damaged']),
    ('cut', xm(small)[:-1], None, '', NO + ["Can't read the file"]),
    ('missing', None, None, '', NO + ["Can't open the file"]),
    ('empty', b'', None, '', NO + ['Not a program for XMBOOT']),
    ('only_127_bytes', xm(small)[:127], None, '', NO + ['Not a program for XMBOOT']),
    ('other_file', xm(small, magic=b'XM2\x1a'), None, '', NO + ['Not a program for XMBOOT']),
    ('no_blocks', xm(small, count=0), None, '', NO + ['Not a program for XMBOOT']),
    ('nine_blocks', xm(small, count=9), None, '', NO + ['Not a program for XMBOOT']),
] + [('range_%d' % i, f, None, '', NO + ['does not fit']) for i, f in enumerate((
    xm([blk(0x3FFFE, 4)]), xm([blk(0x3EFFFE, 4)]), xm([blk(0x3F0000, 2)]), xm([blk(0x1040000, 2)], top=0x50000),
    xm(small, start=0x100), xm(small, start=0x3F0000), xm(small, start=0x1040000), xm(small, top=0x400002),
    xm(small, top=0x410000), xm(small, top=0x1000000), xm(disk, top=0x50000), xm([blk(0x40000, 5001)]),
    xm([(0x40001, b'\xC9\0')])))]

def run(c):
    name, data, blocks, opt, want = c; d = W.name + '/' + name; os.mkdir(d); bad = []
    if data is not None: open(d + '/T.XMX', 'wb').write(data)
    open(d + '/k', 'w').write('40 y\n' + ('1400 h\n1430 i\n' if name == 'example' else ''))
    try:
        p = subprocess.run([R + 'xrxemu/xrxemu', '--dir', R + 'xm_sdk' if name == 'example' else d, '--ipf', '40000', '--frames',
            '1700', '--keys', d + '/k', '--slot0', R + 'xrx/bin/cbios_main_msx2+.rom', '--slot31', R + 'xrx/bin/cbios_sub.rom',
            '--strict', R + 'xm/lst/cbios_main_msx2+.sym', '--text', d + '/t', '--ram', d + '/ram'] + opt.split()
            + [R + 'xmboot/XMBOOT.COM', 'example.xmx' if name == 'example' else 't.xmx'], capture_output=True, timeout=100)
    except subprocess.TimeoutExpired: return name, ['too slow']
    out = (p.stdout + p.stderr).decode('latin1') + (open(d + '/t', encoding='latin1').read() if os.path.exists(d + '/t') else '')
    if '***' in out: bad.append(out[out.index('***'):][:400])
    for w in want:
        if (w.lstrip('!') in out) == w.startswith('!'): bad.append('expected: ' + w)
    if blocks:
        ram = open(d + '/ram', 'rb').read()
        for a, b in blocks:
            m = bytearray(ram[a:a + len(b)])
            for i in range(0xFFFF - (a & 0xFFFF), len(m), 0x10000): m[i] = 0        # nnFFFF is never written
            if m != b: bad.append('memory differs at %06X' % (a + next(i for i in range(len(b)) if m[i:i + 1] != b[i:i + 1])))
    return name, bad

cases.append(('example', None, None, '', ['ALL GOOD', 'THIS CODE RUNS AT 0C0000H', 'INTERRUPTS 0', '\nhi ']))
sel = [c for c in cases if len(sys.argv) < 2 or c[0] in sys.argv[1:]]; n = 0
with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) - 2)) as ex:
    for name, bad in ex.map(run, sel):
        print('BAD ' if bad else 'ok  ', name, *('\n     ' + b for b in bad)); n += bool(bad)
sys.exit(n > 0)
