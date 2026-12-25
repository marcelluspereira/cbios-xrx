#!/usr/bin/env python3
"""Reads the listings of make.bat pasmo xm and finds every place that Extended mode treats differently:
  add    ADD HL/IX/IY,rr      32 bits: the carry goes to bit 16
  step   INC/DEC rr           32 bits: FFFFh + 1 = 10000h, 0 - 1 = FFFFFFFFh
  block  LDIR, OUTI, INI ...  32-bit pointers
  stack  a routine that reads its return address (4 bytes here), or mixes 2-byte and 4-byte items
Each needs a line in verdicts.txt. A place without one, or a line without its place, is an error: so a change
in the BIOS makes somebody look again. --list prints all places in the format of verdicts.txt."""
import collections, os, re, sys
H = os.path.dirname(os.path.abspath(__file__)); LST = os.path.join(H, '../../derived/xm/lst/cbios_%s.sym')
KINDS = (('add', r'add (hl|ix|iy),'), ('step', r'(inc|dec) (hl|bc|de|ix|iy|sp)$'),
         ('block', r'(ld|cp|in|out)[id]r?$|ot[id]r$'))


def listing(rom):                               # [(address, bytes, text)], {address: label}
    code, labels = [], {}
    for l in open(LST % rom, errors='replace'):
        m = re.match(r'([0-9A-F]{4}):\t\tlabel (\S+)', l)
        if m: labels.setdefault(int(m[1], 16), m[2]); continue
        m = re.match(r'([0-9A-F]{4}):([0-9A-F]+)\s+(.*)', l)
        if m: code.append((int(m[1], 16), bytes.fromhex(m[2]), re.sub(r'\s+', ' ', m[3].strip()).lower().replace(', ', ',')))
        elif re.match(r'[0-9A-F]+\s*$', l) and code:            # the rest of a long DEFB
            a, b, t = code[-1]; code[-1] = a, b + bytes.fromhex(l.strip()), t
    return code, labels


def sites(code, labels):
    out, lab, at = collections.OrderedDict(), 'start', sorted(labels)
    for a, b, t in code:
        while at and at[0] <= a: lab = labels[at.pop(0)]
        for kind, pat in KINDS:
            if re.match(pat, t): out.setdefault((lab, kind), collections.Counter())[t] += 1
    return {k: ', '.join(f'{t} *{n}' if n > 1 else t for t, n in c.items()) for k, c in out.items()}


def real(t): return bool(t) and not t.startswith('def')


def stack(code, labels):                        # follows every routine from its entry with an empty stack
    ins, prev = {}, None
    for a, b, t in code:
        if t.startswith('defb') and b[:2] == b'\xFD\xC0': prev = a; continue        # DDIR LW
        if prev is not None: ins[prev] = (a + len(b), t, 4); prev = None
        ins.setdefault(a, (a + len(b), t, 2))
    names = sorted(labels)
    name = lambda a: labels[max(x for x in names if x <= a)]
    entries = {int(t.split(',')[-1].split()[-1], 16) for a, (n, t, w) in ins.items()
               if re.match(r'(call|jp) ([a-z]+,)?[0-9a-f]{4}$', t) and (t[0] == 'c' or a < 0x200)}
    entries |= {a for a in labels if a in ins} | {0}
    found, reached = {}, set()
    called = {int(t[-4:], 16) for a, (n, t, w) in ins.items()       # and the entries in the jump table
              if re.match(r'call .*[0-9a-f]{4}$', t) or a < 0x200 and re.match(r'j[pr] [0-9a-f]{4}$', t)}
    for only_called in (True, False):           # then the labels that no call or jump led to
        for e in sorted(entries):
            if (e in called) != only_called or (not only_called and e in reached): continue
            todo, seen = [(e, ())], set()
            while todo:
                a, st = todo.pop()
                if (a, st) in seen or a not in ins or len(st) > 40: continue
                seen.add((a, st)); reached.add(a)
                n, t, w = ins[a]
                bad = None
                if t.startswith('push'): st += (w,)
                elif t.startswith('pop'):
                    if not st: bad = 'pop of the return address'
                    elif st[-1] != w: bad = f'pop of {w} bytes, the push had {st[-1]}'
                    st = st[:-1]
                elif t.startswith('ex (sp)') and not st: bad = 'ex (sp) on the return address'
                elif t.startswith('ld sp') or re.match(r'(inc|dec) sp|add hl,sp|ld \(.*\),sp', t): bad = t
                elif re.match(r'ret', t) and st: bad = 'ret with %d bytes on the stack' % sum(st)
                if bad: found.setdefault((name(a), 'stack'), set()).add(bad)
                if bad and t.startswith('ld sp') or bad and bad.startswith('pop'): st = ()     # its verdict says why; go on
                elif bad: continue
                m = re.match(r'(jp|jr|djnz) (?:([a-z]+),)?([0-9a-f]{4})$', t)
                if m: todo.append((int(m[3], 16), st))
                if t in ('ret', 'reti', 'retn') or t.startswith('jp (') or m and m[1] != 'djnz' and not m[2]: continue
                todo.append((n, st))
    return {k: ', '.join(sorted(v)) for k, v in found.items()}, sum(real(ins[a][1]) for a in reached), sum(real(t) for n, t, w in ins.values())


got = {}
for rom, short in (('main_msx2+', 'main'), ('sub', 'sub')):
    code, labels = listing(rom)
    s, reached, total = stack(code, labels)
    print(f'     {short}: the stack followed through {reached} of {total} instructions')
    for (lab, kind), what in list(sites(code, labels).items()) + list(s.items()):
        got.setdefault((lab, kind, what), []).append(short)
got = {(('both' if len(r) == 2 else r[0]),) + k: 0 for k, r in got.items()}
if '--list' in sys.argv:
    for k in got: print(' | '.join(k) + ' | ')
    sys.exit()
want = {}
for i, l in enumerate(open(os.path.join(H, 'verdicts.txt'))):
    f = [x.strip() for x in l.split(' | ')]
    if l.strip() and l[0] != '#':
        if len(f) != 5 or not re.match(r'(fixed|safe|limit): .', f[4]): sys.exit(f'verdicts.txt line {i + 1}: not "rom | routine | kind | what | fixed/safe/limit: why"')
        want[tuple(f[:4])] = f[4]
for k in got:
    if k not in want: print('BAD  no verdict:', ' | '.join(k))
for k in want:
    if k not in got: print('BAD  verdict without its place:', ' | '.join(k))
bad = set(got) ^ set(want)
n = collections.Counter(want[k].split(':')[0] for k in got if k in want)
print('BAD ' if bad else 'ok  ', len(got), 'places:', ', '.join(f'{v} {k}' for k, v in sorted(n.items())))
sys.exit(bool(bad))
