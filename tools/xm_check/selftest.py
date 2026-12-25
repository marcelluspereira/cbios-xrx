#!/usr/bin/env python3
"""Do the checks notice broken code? Puts one Native habit back into XM.COM at a time, and runs it: each must be
reported by --strict or by compare.py. After build.ps1; Linux or WSL."""
import concurrent.futures as cf, os, re, subprocess, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(H, '../..'); B = os.path.join(R, 'derived/xm_check')
E = os.path.join(R, 'derived/xrxemu/xrxemu'); SYM = os.path.join(R, 'derived/xm/lst/cbios_%s.sym')
IMG = 0x500                                     # the main BIOS in the .COM; the Sub-ROM is 8000h further
com = open(os.path.join(B, 'XM.COM'), 'rb').read()


def at(rom, label, pattern, skip=0):            # file offset of a byte pattern after a label
    adr = int(re.search(r'^([0-9A-F]{4}):\t\tlabel ' + label + r'\s*$', open(SYM % rom).read(), re.M)[1], 16)
    base = IMG + (0x8000 if rom == 'sub' else 0)
    i = com.index(bytes.fromhex(pattern), base + adr)
    assert i - base - adr < 200, label
    return i + skip


xm_hl = lambda rom: 'CD' + bytes(reversed(bytes.fromhex(
    re.search(r'^([0-9A-F]{4}):\t\tlabel xm_hl\s*$', open(SYM % rom).read(), re.M)[1]))).hex()
M, S = 'main_msx2+', 'sub'
cases = [
    ('nothing broken', IMG, ''),
    ('CALSLT: 2-byte return address', at(M, 'calslt_sh2', '210000E5'), '00000000'),
    ('INLIN: half a return address (STOP)', at(M, 'inlin_break', 'E1E1C9'), 'E100C9'),
    ('INLIN: half a return address (CTRL-N)', at(M, 'inlin_end', 'E1E1C9'), 'E100C9'),
    ('main: ADD HL,HL / ADC A,A for the VDP tables', at(M, 'set_base_address_loop', 'ED87'), '2900'),
    ('sub: the same', at(S, 'set_base_address_loop', 'ED87'), '2900'),
    ('sub SETPAG: the same', at(S, 'setpag_skip_shift', 'ED87'), '2900'),
    ('KEYINT: INC HL of JIFFY', at(M, 'keyint_body', '23' + xm_hl(M), 1), '000000'),
    ('MAPXY: ADD HL,HL', at(M, 'mapxy_mask_ed', xm_hl(M)), '000000'),
    ('GRPPRT: negative position', at(M, 'grpprt_control', xm_hl(M)), '000000'),
    ('FILVRM: DEC BC with BC = 0', at(M, 'filvrm_cont', '0C0D7820013D41'), '0B0C7841000000'),
    ('BIGFIL: the same', at(M, 'bigfil', '0C0D7820013D41'), '0B0C7841000000'),
    ('KEYINT: does not return to Long Word mode', at(M, 'keyint', 'DDF7'), '0000'),
    ('CALLF: 16-bit return address', at(M, 'callf', 'FDC0E1'), '0000E1'),
    ('MULTIPLE: DE = 0', at(M, 'multiple_fin', 'FDC211'), '00' * 7),
    ('KEYINT: does not clear the upper halves', at(M, 'keyint', 'CD'), '000000'),
]


def run(case):
    name, off, new = case
    new = bytes.fromhex(new)
    with tempfile.TemporaryDirectory() as d:
        c = bytearray(com)
        c[off:off + len(new)] = new
        c[-2:] = (sum(c[IMG:-2]) & 0xFFFF).to_bytes(2, 'little')
        open(d + '/X.COM', 'wb').write(c); open(d + '/keys', 'w').write('40 space\n')
        cmd = [E, '--ipf', '40000', '--frames', '3000', '--slot0', R + '/derived/xrx/bin/cbios_main_msx2+.rom', '--keys', d + '/keys']
        p = subprocess.run(cmd + ['--snap', d + '/x', '--strict', SYM % M, d + '/X.COM'], capture_output=True, text=True, timeout=50)
        m = re.search(r'\*\*\* (.*)', p.stderr)
        if m: return name, m[1]
        q = subprocess.run([sys.executable, H + '/compare.py', NATIVE, d + '/x'], capture_output=True, text=True)
        return name, q.stdout.split('\n')[0] if q.returncode else None


with tempfile.TemporaryDirectory() as t:
    NATIVE = t + '/native'
    open(t + '/keys', 'w').write('40 space\n')
    subprocess.run([E, '--ipf', '40000', '--frames', '3000', '--slot0', R + '/derived/xrx/bin/cbios_main_msx2+.rom', '--keys', t + '/keys', '--snap', NATIVE, B + '/NATIVE.COM'], capture_output=True, timeout=50)
    with cf.ThreadPoolExecutor(4) as ex: res = list(ex.map(run, cases))
ok = lambda name, how: bool(how) != (name == 'nothing broken')
for name, how in res: print('ok  ' if ok(name, how) else 'BAD ', 'noticed:    ' if how else 'NOT noticed:', name, '->', (how or '-')[:150])
sys.exit(not all(ok(*r) for r in res))
