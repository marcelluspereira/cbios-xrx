#!/usr/bin/env python3
"""Copy x80-emulator's CPU core to a build folder and correct its Z380 part.

  x80_fixes.py <x80-emulator/src> <build folder>

The submodule stays untouched. Every correction is checked against the Z380 User's
Manual (DC-8297-03); the count of replacements is checked too, so a new upstream
version can't be patched halfway without notice. kernel_xrx/xrxtest.asm tests the result.
"""
import os
import re
import shutil
import subprocess
import sys

src, out = sys.argv[1:3]
gen = os.path.join(out, 'out')
cpu = os.path.join(out, 'src', 'cpu')
shutil.rmtree(out, ignore_errors=True)
os.makedirs(gen)
os.makedirs(cpu)
for f in os.listdir(os.path.join(src, 'cpu')):
    if f.endswith(('.c', '.h')):
        shutil.copy(os.path.join(src, 'cpu', f), cpu)
for mode, name in (('emu', 'emulator.gen.c'), ('disasm', 'disassembler.gen.c')):
    args = [sys.executable, '-B', os.path.join(src, 'cpu', 'generate.py'), mode,
            os.path.join(src, 'cpu', 'isa.dat')]
    if mode == 'emu':
        subprocess.run(args + [os.path.join(gen, name)], check=True, stdout=subprocess.DEVNULL)
    else:
        with open(os.path.join(gen, name), 'w') as f:
            subprocess.run(args, check=True, stdout=f)


class Text:
    def __init__(self, path):
        self.path = path
        self.s = open(path, encoding='utf-8').read()

    def sub(self, old, new, count=1):
        n = self.s.count(old)
        if n != count:
            sys.exit(f'{self.path}: {n} times, expected {count}: {old!r}')
        self.s = self.s.replace(old, new)

    def sub_in(self, func, old, new, count=1):
        """replace inside one C function (from its name to the closing brace in column 0)"""
        m = re.search(r'^INLINE \w+ ' + func + r'\(.*?^}', self.s, re.S | re.M)
        if not m or m.group(0).count(old) != count:
            sys.exit(f'{self.path}: {func}: {old!r} not found {count} times')
        self.s = self.s[:m.start()] + m.group(0).replace(old, new) + self.s[m.end():]

    def rsub(self, pat, new, at_least):
        self.s, n = re.subn(pat, new, self.s)
        if n < at_least:
            sys.exit(f'{self.path}: {n} times, expected {at_least} or more: {pat}')

    def save(self):
        open(self.path, 'w', encoding='utf-8').write(self.s)


c = Text(os.path.join(cpu, 'cpu.c'))

# 16-bit operations use and change bits 15-0 only; they used the whole 32-bit register,
# so ADD HL,BC also added the upper halves and LDIR never saw BC = 0
i = c.s.index('#if CPU_Z380\n# define GETWORDW')
head, c.s = c.s[:i], c.s[i:]
a = '# define GETWORDW(w) (w)\n# define SETWORDW(w, v) ((w) = (v))\n'
if not c.s.startswith('#if CPU_Z380\n' + a):
    sys.exit('cpu.c: GETWORDW')
c.s = head + c.s.replace(a, '# define GETWORDW(w) GETSHORT(w)\n# define SETWORDW(w, v) SETSHORT(w, v)\n', 1)

# PUSH, CALL and interrupts in Native mode keep SP(31-16) (2.2.6: "SPz can be programmed
# to set Stack frame")
c.sub('address_t sp = GETADDR(cpu->sp - bytes);', 'address_t sp = ADDADDR(cpu->sp, -(address_t)bytes);')

# Measured on the XRX (XRXTEST, 2026-12-20), against the manual's "modulo 2^32": in Native mode
# the bytes of a word, and the pointers of LDIR, stay inside their 64 KB block (28FFFFh + 1 =
# 280000h), like an x86 segment
c.sub('value |= readbyte_access(cpu, address + i, access) << (i << 3);',
      'value |= readbyte_access(cpu, ADDADDR(address, i), access) << (i << 3);')
c.sub('writebyte_access(cpu, address + i, value >> (i << 3), access);',
      'writebyte_access(cpu, ADDADDR(address, i), value >> (i << 3), access);')

# XORW was an OR; S and the undocumented bits of word logic come from bits 15-8
for f in ('andword', 'orword', 'xorword', 'negword'):
    c.sub_in(f, '(c & (AF_COPY | F_S))', '((c >> 8) & (AF_COPY | F_S))')
c.sub_in('xorword', 'uint16_t c = a | b;', 'uint16_t c = a ^ b;')
# NEGW: C is set for every value but 0
c.sub_in('negword', 'if(((~a & ~c) & 0x8000))', 'if(a != 0)')

# Z of 16-bit results: ~0 is signed, so the mask was always all ones and a carry hid the zero
for f in ('addcword', 'subcword'):
    c.sub_in(f, '(~0 >> ', '(~0u >> ')
# SUBW and CPW added ~b without the +1, and did not set N
i = c.s.index('#if CPU_Z280 || CPU_Z380\n/* z280/z380 */\nINLINE address_t subword')
c.s = c.s[:i] + c.s[i:].replace('return addcword(cpu, bytes, a, ~b, 0);',
                                'return subcword(cpu, bytes, a, b, 0);', 1)
# SUB HL,(nn) / SUB SP,nn: C means borrow, N is set
c.sub_in('subaddress', 'if((((a & ~b) | (a & ~c) | (~b & ~c)) & (0x80 << ((bytes - 1) << 3))))',
         'cpu->af |= F_N;\n\tif(!(((a & ~b) | (a & ~c) | (~b & ~c)) & (0x80 << ((bytes - 1) << 3))))')
# DIVUW: the registers are unchanged on overflow (they became 0)
c.sub_in('udivword', 'return 0;', 'return a;', 2)
# MULTUW: C is set when the product needs the upper half (it was the other way round)
c.sub_in('umulword', 'if(c <= 0xFFFF)', 'if(c > 0xFFFF)')
c.save()

g = Text(os.path.join(gen, 'emulator.z380.c'))
# block operations: pointers keep their upper half in Native mode (measured, see above; the
# manual says modulo 2^32), the whole register in Extended mode; BC counts 16 bits
g.rsub(r'SETWORDL\(cpu->(hl|de), cpu->\1 ([+-]) (1|2|OPNDSIZE)\);', r'cpu->\1 = ADDADDR(cpu->\1, \2(address_t)\3);', 40)
g.rsub(r'SETWORDL\(cpu->bc, cpu->bc - (1|2)\);', r'SETSHORT(cpu->bc, cpu->bc - \1);', 4)
g.rsub(r'if\(GETWORDL\(cpu->bc\) != 0\)', 'if(GETSHORT(cpu->bc) != 0)', 12)
# a repeated instruction restarts at its prefix (DDIR LW / LDIRW)
g.rsub(r'SETADDR\(cpu->pc, cpu->pc - 2\);', 'cpu->pc = cpu->old_pc;', 4)
# LDIRW, LDDRW, OTIRW... ran once only
for m in ('LDIRW', 'LDDRW', 'INIRW', 'INDRW', 'OTIRW', 'OTDRW'):
    g.s, n = re.subn(r'(/\* ' + m + r' \*/.*?)(\n\t+break;)',
                     r'\1\n\t\t\tif(GETSHORT(cpu->bc) != 0)\n\t\t\t\tcpu->pc = cpu->old_pc;\2', g.s, flags=re.S)
    if n != 1:
        sys.exit(f'{m}: {n}')
# LD IY,nn took a sign-extended 16-bit immediate whatever the DDIR (LD IX,nn and the rest use
# IMMSIZE): DDIR IW,LW + LD IY,nnnn ran its last two bytes as instructions (XRXTEST "PUSH/POP IY/LW")
g.sub('/* LD IY, ##~ */\n\t\t\ti = (int16_t)fetchword(cpu, 2);', '/* LD IY, ##~ */\n\t\t\ti = fetchword(cpu, IMMSIZE);')
# ADD/SUB HL, IX, IY and SP (the "X" instructions of table D-1) work on 32 bits in Extended mode, carry from
# bit 31; they always worked on 16. ADDW, ADCW, SUBW and SBCW stay 16-bit. xm_probe.py tests it.
def address_op(m):
    return (m.group(0).replace('GETWORDW(', 'GETADDR(').replace('SETWORDW(', 'SETADDR(')
            .replace('WORDSIZE', 'ADDRSIZE'))
g.s, n = re.subn(r'\t+x = GETWORDW\([^\n]*\n\t+y = [^\n]*\n\t+z = (?:add|sub)address\(cpu, WORDSIZE, x, y\);'
                 r'\n\t+SETWORDW\([^\n]*', address_op, g.s)
if n != 16:
    sys.exit(f'ADD/SUB address: {n} times, expected 16')
g.save()
