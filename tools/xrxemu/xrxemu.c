/* XRX (Z380 MSX2) model for testing on the PC: x80-emulator's Z380 core (corrected copy, see
 * x80_fixes.py), the board's memory and slots, a small MSX-DOS 2/Nextor done in C, V9938, keyboard.
 *
 *   xrxemu [options] program.com [arguments]
 *     --dir <folder>     files the program sees (default .); PROGRAM is A:\<program>, and CHDIR goes
 *                        one folder down into it (enough for the launcher, launcher/sf.asm)
 *     --cpld old|new     old: a linear access to xxFFFFh also hits the sub-slot register (1.0.7)
 *     --frames <n>       stop after n frames (60 per second)
 *     --ipf <n>          instructions per frame (there is no cycle count); default 60000
 *     --keys <file>      "frame key[+key...]" per line, held for 6 frames; names below
 *     --shot <n> <file>  write the picture at frame n (PPM): SCREEN 0, 1, 2 or 5
 *     --movie <n> <pfx>  write the picture every n frames, as <pfx><frame>.ppm
 *     --ram <file>       write the 4 MB RAM at the end
 *     --reset <file>     start with the RAM of an earlier --ram above 64 KB, as after the reset button
 *     --lines <hex>      the address lines that reach the SRAM, e.g. 3FFFFF: 4 MB, 7FFFFF: 8 MB; addresses above
 *                        4 MB are allowed then. --short <n> <m>: An and Am touch each other (OR).
 *     --ramdisk          drive A: is the RAM disk: sector 0, read with RDDRV, is what lies at 100000h
 *     --dirtydisk        DOS holds a RAM disk sector that it writes to 100000h at the first FLUSH
 *     --stuck <hex> <hex> this SRAM byte always reads these bits as 1
 *     --text <file>      write the text screen (40 or 32 x 24) at the end
 *     --strict <sym>     for a BIOS of make.bat pasmo xm (its .sym file), in Extended mode: stop when BIOS code
 *                        (below 8000h) reads or writes linear memory (not the stack, not CALLF's inline
 *                        bytes), writes below 8000h, returns to a program with bits 31-16 set in a register
 *                        pair, or executes a RET whose address no CALL or interrupt has pushed
 *     --snap <file>      OUT (2Ch),A appends A, the VDP registers, the palette, VRAM and 8000h-FFFFh
 *     --slot0 <file>     the flash BIOS in slot 0 (32 KB; its byte 002Dh reads 4, as on the board)
 *     --slot31 <file>    the flash Sub-ROM in slot 3-1 (16 KB)
 *     --cart <file>      a cartridge in slot 1, from 4000h (16 or 32 KB)
 *     --trace            print every instruction's address and registers (slow)
 *     --ktrace <file> <pc> <rp> <hi>  the XRX kernel's dispatch trace (hex addresses from kernel.sym):
 *                        at each pc (trace_pt) one record as refvm's trace.bin: CFA = HL, IP = BC, SP,
 *                        the return stack pointer (the word at rp), [SP], [SP+2], and a hash of the
 *                        two surfaces' contents (328000h and 348000h, 16000 bytes each; order-free,
 *                        so two kernels that leave the same pictures agree; not refvm's EGA hash)
 *                        and a stop unless the upper halves of BC, DE, HL, SP, BC', DE', HL' are hi
 *     --prof <from> <to> <file>  a profile of frames from..to-1: three tables of 65536 32-bit counts,
 *                        instructions per address (PC), instructions per IP (BC at the last dispatch:
 *                        the colon word running), dispatches per CFA (each JP (HL) whose DE - 1 is
 *                        a code field holding HL, as NEXT leaves them); tools/z380/xprof.py
 *     --profd <from> <to> <addr> <file>  the same over dispatches from..to-1 of the validation kernel,
 *                        whose 32-bit dispatch count is at kernel address addr (hex, disp_lo)
 *     --profov <n>       with --prof/--profd: only while the game's OV# (280000h + 55A5h, the loaded
 *                        overlay's first block in STARA) is n (hex). The file ends with a fourth
 *                        table: instructions per OV# value (65536 counts), over the whole range
 *     --fasttest <sym>   check the production kernel's native words (F_res_xxxx and F_<overlay>_xxxx
 *                        labels in kernel.sym, and FD_x: native DOES> parts, whose old version is the
 *                        stub D_x): at each call the colon version runs first from the
 *                        same state, then the native one; SP, the upper halves and the PC memory
 *                        (27E000h-34FFFFh, less the stack space below both stacks and the timer
 *                        tick cells) must agree. The kernel's 48 KB is restored too, and the run goes
 *                        on from the colon version's state: a validation build follows refvm's path
 *     --vidsim <addr>    the board's time, for a validation build (which sends nothing to the VDP): each
 *                        instruction 0.184 us (NEXT measured on the XRX: 29 clocks for 11 at 14.32 MHz);
 *                        every 16.7 ms the production video service (hal.asm) as it would run, on the
 *                        kernel's dirty_lo/dirty_hi at addr (hex): up to 100 rows compared with a copy of
 *                        VRAM, up to 24 of them sent, each only from its first to its last changed byte
 *                        (+4 accesses for the address), 9 us per VDP access, the CPU frozen meanwhile. With --prof/--profd (and --profov) it
 *                        reports, for that range, the time in instructions and in the VDP
 *     --vramcheck <sym>  (production kernel.sym) at each frame in the picture mode, the game rows of
 *                        VRAM must equal surface 0, except the rows still on their way (v_lo..v_hi,
 *                        dirty_lo..dirty_hi); in text mode, at frames where vid_text has just sent
 *                        (v_tcnt 1), the name table must equal the PC's text page (the game may write
 *                        between: a few such frames are normal). At the end, the VDP port writes are
 *                        counted too (data, register)
 *     --joynoise         PSG register 14 returns changing bits, like the XRX's joystick ports with nothing connected (74HCT157 inputs without pull-ups)
 *
 * A program that puts its own BIOS at 0000h (tools/ram_boot) ends DOS: from then on no entry point is
 * done in C, and PC 0 is not the end.
 *
 * Extended mode (XM): the PC has all its bits, DOS and the BIOS are gone (no entry point is done in C,
 * PC 0 is not the end), and an undefined opcode traps to 00000000h as on the CPU.
 *
 * What is strict here and silent on the board: linear addresses at 400000h or more (a wrong upper
 * register half), undefined opcodes, writes to ROM. Each stops or reports with the registers.
 */
#define _GNU_SOURCE
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include "cpu.h"

extern void z380_reset(x80_state_t *);
extern bool z380_step(x80_state_t *, bool);
extern void z380_exception_extint(x80_state_t *, int, int, void *);

#define MB4 0x400000
static uint8_t ram[2 * MB4];                         /* the upper 4 MB only with --lines */
static uint32_t lines, short_a, short_b, stuck_at = ~0u; static uint8_t stuck_or;     /* --lines, --short, --stuck */
static uint8_t segs[4] = {3, 2, 1, 0}, slots = 0xFF, subslots = 0;     /* the board's registers */
static bool cpld_new, trace, done, joynoise;
static uint8_t rom0[0x8000], rom31[0x4000], cart[0x8000];               /* --slot0, --slot31, --cart */
static int exit_code;
static long frame, instr, ipf = 60000, max_frames = 1000000;
static const char *dir = ".";
static const char *prog_name = "SF.COM";   /* PROGRAM (GENV): the file name of program.com */
static char cwd[300] = "";                  /* DOS's current folder: "" or one folder in dir (CHDIR) */
static x80_state_t cpu;
static long n_ffff_w, n_ffff_r, n_bad;
static long n_frd, b_frd, n_fwr, b_fwr;
static long prof_from = -1, prof_to;                /* --prof */
static const char *prof_file;
static uint32_t prof_dvar;
static int prof_ov = -1;                            /* --profov */
static uint32_t prof_ovn[65536], prof_ipd[65536];
static int32_t phys(uint32_t a);
static uint32_t vs_dirty;                           /* --vidsim */
static double vs_wall, vs_next = 16667, vs_cpu, vs_vdp;
static int vs_lo = 1, vs_hi = 0;
static long vs_rows, vs_frames;

static void vs_service(bool count)                  /* hal.asm vid_service, the picture part */
{
	int32_t q = phys(vs_dirty);
	if (q < 0) return;
	if (vs_lo > vs_hi) {
		unsigned lo = ram[q] | ram[q + 1] << 8, hi = ram[q + 2] | ram[q + 3] << 8;
		if (lo > hi) return;
		vs_lo = lo / 40, vs_hi = (hi + 39) / 40;
		if (vs_hi > 199) vs_hi = 199;
		ram[q] = ram[q + 1] = 0xFF, ram[q + 2] = ram[q + 3] = 0;
	}
	static uint8_t copy[200][80];                   /* what VRAM has (hal.asm: SURF_HI:0000h) */
	int sent = 0;
	double t = 0;
	for (int look = 0; look < 100 && sent < 24 && vs_lo <= vs_hi; look++, vs_lo++) {
		uint8_t *row = &ram[0x328000 + 80 * vs_lo], *c = copy[vs_lo];
		int f = 0, l = 79;
		while (f < 80 && row[f] == c[f]) f++;
		t += 80 * 0.184;                            /* (the compare, about 5 instructions a byte) */
		if (f == 80) continue;
		while (row[l] == c[l]) l--;
		memcpy(c + f, row + f, l - f + 1);
		t += (l - f + 1 + 4) * 9.0;                 /* the bytes and the VRAM address */
		sent++;
	}
	vs_wall += t;
	if (count) vs_vdp += t, vs_rows += sent;
}
#define FT_LO 0x27E000
#define FT_N (0x350000 - FT_LO)
static int ft_n;                                    /* --fasttest */
static struct { uint16_t pc, cfa, start, tok_at, tok_orig, tok_end; char name[128]; long calls; long long ic, dc, in, dn; } ft[512];
static long long ft_i, ft_d;                        /* instructions and NEXTs (JP (HL)) of an ft_run */
static uint16_t ft_docol, ft_rp;
static long ft_bad;
static bool ft_log;                                 /* the write log: address, old byte */
static uint32_t *ft_la;
static uint8_t *ft_lv, *ft_mark, *ft_cv;
static size_t ft_ln, ft_lcap;
static long ft_ticked;
static void ft_note(uint32_t p)
{
	if (ft_ln == ft_lcap) {
		ft_lcap = ft_lcap ? 2 * ft_lcap : 1 << 20;
		ft_la = realloc(ft_la, ft_lcap * sizeof *ft_la), ft_lv = realloc(ft_lv, ft_lcap);
		if (!ft_la || !ft_lv) { fprintf(stderr, "fasttest: out of memory\n"); exit(1); }
	}
	ft_la[ft_ln] = p, ft_lv[ft_ln++] = ram[p];
}
                          /* --profd: the dispatch count's address */
static uint32_t prof_pc[65536], prof_ip[65536], prof_cfa[65536];   /* DOS file reads and writes (handles 5 and up) */
static FILE *ktrace;                    /* --ktrace */
static uint32_t k_pc, k_rp, k_hi;
static long long k_n;

/* DOS entry points, in the DOS segment of page 3 (segment 0) */
enum { TPA_TOP = 0xD606, H_BDOS = 0xD606, H_EXTBIO = 0xFFCA, H_INT = 0xF1D0, H_MAP = 0xF200, MAP_VARS = 0xF1F0 };

static void die(const char *f, ...)
{
	va_list a;
	va_start(a, f);
	fflush(stdout);
	fprintf(stderr, "\n*** ");
	vfprintf(stderr, f, a);
	va_end(a);
	fprintf(stderr, "\n    PC=%04X (op at %04X) SP=%08X AF=%04X BC=%08X DE=%08X HL=%08X IX=%08X IY=%08X SR=%08X\n"
	        "    segments %d %d %d %d, slots %02X, sub-slots %02X, frame %ld\n",
	        cpu.pc, cpu.old_pc, cpu.sp, cpu.af, cpu.bc, cpu.de, cpu.hl, cpu.ix, cpu.iy, cpu.z380.sr,
	        segs[0], segs[1], segs[2], segs[3], slots, subslots, frame);
	exit(3);
}

/* ---- memory ------------------------------------------------------------------------------- */
static int page_slot(int page) { return slots >> (page * 2) & 3; }
static int page_sub(int page) { return subslots >> (page * 2) & 3; }

/* --strict */
static bool strict;
static uint8_t st_op;                               /* its opcode, after any DDIR */
static uint32_t st_trap, st_trap_end;               /* the crash screen may read linear memory */
static uint32_t st_pc, st_callf, st_keyint, st_calslt, st_frame[0x10000];     /* return address pushed at each SP */
static long n_strict, n_frames;
static bool own_bios(void) { return ram[3 * 0x4000] != 0xC3; }      /* DOS has a JP at 0000h */
static bool in_bios(uint32_t a) { return a < 0x8000 && (slots & 15) == 15 && (subslots & 15) == 0; }
static void strict_mem(uint32_t a, bool write)
{
	if (!strict || !(cpu.z380.sr & X80_Z380_SR_XM) || !in_bios(st_pc) || !own_bios()) return;
	if (a >= 0x10000 && a - cpu.sp + 64 > 128 && !(st_pc >= st_callf && st_pc < st_callf + 32) && !(st_pc >= st_trap && st_pc < st_trap_end))
		die("strict: BIOS code at %04X %s linear memory at %06X", st_pc, write ? "writes" : "reads", a);
	if (write && a < 0x8000)
		die("strict: BIOS code at %04X writes to the BIOS, %04X", st_pc, a);
}
static FILE *snapf;                                 /* --snap */

/* physical RAM address of a CPU address, or -1 (no RAM there) */
static int32_t phys(uint32_t a)
{
	if (a >= 0x10000)
		return a;
	int p = a >> 14;
	if (page_slot(p) == 3 && page_sub(p) == 0)
		return (uint32_t)segs[p] << 14 | (a & 0x3FFF);
	return -1;
}

/* --lines: the CPLD sees A0-A21, the SRAM only the lines given. -1: no RAM there, use the slots */
static int32_t chip(uint32_t a)
{
	int32_t p = phys(a & 0x3FFFFF);
	if (p < 0) return -1;
	p |= a & 0xC00000;
	if (p & short_a || p & short_b) p |= short_a | short_b;
	return p & (a & 0x3F0000 ? lines : lines | 0xFFFF);     /* (with A0-A15 broken everywhere nothing would start) */
}

static uint8_t rd(x80_state_t *c, address_t a)
{
	if (lines) {
		uint32_t s = a & 0x3FFFFF;
		int32_t p = s == 0xFFFF ? -1 : chip(a);
		if (p >= 0) { strict_mem(a, false); return p == (int32_t)stuck_at ? ram[p] | stuck_or : ram[p]; }
		a = s;
	}
	if (a >= MB4)
		die("read from %08X: beyond the 4 MB (wrong upper half?)", a);
	strict_mem(a, false);
	if ((a & 0xFFFF) == 0xFFFF && page_slot(3) == 3 && (a == 0xFFFF || !cpld_new)) {
		n_ffff_r += a != 0xFFFF;
		return ~subslots;
	}
	int32_t p = phys(a);
	if (p < 0) {
		int g = a >> 14, s = page_slot(g);
		if (s == 0) return a == 0x2D ? 4 : rom0[a & 0x7FFF];    /* slot 0 repeats at 8000h */
		if (s == 1) return g == 1 || g == 2 ? cart[a - 0x4000] : 0xFF;
		if (s == 3 && page_sub(g) == 1 && g == 0) return rom31[a];
		return 0xFF;
	}
	return ram[p];
}

/* the surfaces' content hash (trace field 7): a sum over their bytes, kept up to date on each write */
static uint32_t surf_sum;
static uint32_t surf_g(uint32_t p, uint8_t v)
{
	uint32_t h = (p * 0x9E3779B1u + v) * 0x85EBCA6Bu;
	return h ^ h >> 15;
}
#define SURF_IN(p) (((p) >= 0x328000 && (p) < 0x328000 + 16000) || ((p) >= 0x348000 && (p) < 0x348000 + 16000))
static void surf_rehash(void)           /* after RAM changed behind wr()'s back */
{
	surf_sum = 0;
	for (uint32_t p = 0x328000; p < 0x348000 + 16000; p++)
		if (SURF_IN(p)) surf_sum += surf_g(p, ram[p]);
}

static void wr(x80_state_t *c, address_t a, uint8_t v)
{
	if (lines) {
		uint32_t s = a & 0x3FFFFF;
		int32_t p = s == 0xFFFF ? -1 : chip(a);
		if (p >= 0) { strict_mem(a, true); ram[p] = v; return; }
		a = s;
	}
	if (a >= MB4)
		die("write to %08X: beyond the 4 MB (wrong upper half?)", a);
	strict_mem(a, true);
	if ((a & 0xFFFF) == 0xFFFF && page_slot(3) == 3) {
		if (a == 0xFFFF) {
			subslots = v;
			return;
		}
		if (!cpld_new) {                /* the RAM gets the byte too */
			n_ffff_w++;
			subslots = v;
		}
	}
	int32_t p = phys(a);
	if (p < 0) {
		if (n_bad++ < 10)
			fprintf(stderr, "write of %02X to %04X, no RAM there (PC=%04X)\n", v, a, c->old_pc);
		return;
	}
	if (ft_log) ft_note(p);
	if (SURF_IN(p))
		surf_sum += surf_g(p, v) - surf_g(p, ram[p]);
	ram[p] = v;
}
static void ft_set(uint32_t p, uint8_t v)          /* fasttest: put a byte back (keeps the hash) */
{
	if (SURF_IN(p))
		surf_sum += surf_g(p, v) - surf_g(p, ram[p]);
	ram[p] = v;
}

/* ---- V9938 -------------------------------------------------------------------------------- */
static uint8_t vram[0x20000], vreg[64], vstat[10], vbuf, vlatch, pal[16][2];
static bool vsecond, psecond;
static uint32_t vptr;
static uint8_t vpal;
static struct { int op, lop, x, y, sx, sy, nx, ny, cx, cy, dix, diy; bool busy, rd; } vc;

static int pixel(int x, int y) { int b = vram[((y & 1023) * 128 + (x >> 1 & 127)) & 0x1FFFF]; return x & 1 ? b & 15 : b >> 4; }
static void plot(int x, int y, int c, int lop)
{
	int a = ((y & 1023) * 128 + (x >> 1 & 127)) & 0x1FFFF, d = pixel(x, y);
	if (lop & 8 && !c)
		return;
	switch (lop & 7) {
	case 0: d = c; break;
	case 1: d &= c; break;
	case 2: d |= c; break;
	case 3: d ^= c; break;
	case 4: d = ~c & 15; break;
	}
	vram[a] = x & 1 ? (vram[a] & 0xF0) | d : (vram[a] & 0x0F) | d << 4;
}

static void cmd_byte(uint8_t v)                 /* one CPU byte of HMMC or LMMC */
{
	if (vc.op == 0xF)
		vram[((vc.y & 1023) * 128 + (vc.x >> 1 & 127)) & 0x1FFFF] = v;
	else
		plot(vc.x, vc.y, v & 15, vc.lop);
	int step = vc.op == 0xF ? 2 : 1;
	vc.x += vc.dix * step;
	vc.cx += step;
	if (vc.cx >= vc.nx || vc.x < 0 || vc.x > 255) {
		vc.cx = 0;
		vc.x = vc.sx;
		vc.y += vc.diy;
		if (++vc.cy >= vc.ny)
			vc.busy = false;
	}
}

static void vdp_cmd(void)
{
#define W(r, m) ((vreg[r] | vreg[(r) + 1] << 8) & (m))
	int sx = W(32, 511), sy = W(34, 1023), dx = W(36, 511), dy = W(38, 1023), nx = W(40, 1023), ny = W(42, 1023);
	int clr = vreg[44], arg = vreg[45], op = vreg[46] >> 4, lop = vreg[46] & 15;
	int dix = arg & 4 ? -1 : 1, diy = arg & 8 ? -1 : 1, i, j;
	if (arg & 0x30)
		die("VDP command with expansion RAM");
	vc.busy = false;
	if (op != 7 && op != 5 && op != 4) {
		if (!nx) nx = 512;
		if (!ny) ny = 1024;
	}
	switch (op) {
	case 0x0: return;
	case 0x4: vstat[7] = pixel(sx, sy); return;
	case 0x5: plot(dx, dy, clr & 15, lop); return;
	case 0x6:
		for (i = 0; i < 256; i++, sx += dix) {
			if (sx < 0 || sx > 255) { vstat[2] &= ~0x10; return; }
			if ((pixel(sx, sy) == (clr & 15)) != (arg >> 1 & 1)) { vstat[2] |= 0x10; vstat[8] = sx; vstat[9] = 0xFE | sx >> 8; return; }
		}
		return;
	case 0x7: {
		int maj = nx, min = ny, err = (maj - 1) >> 1, x = dx, y = dy;
		for (i = 0; i <= maj; i++) {
			plot(x, y, clr & 15, lop);
			if (arg & 1) y += diy; else x += dix;
			if (err < min) { err += maj; if (arg & 1) x += dix; else y += diy; }
			err -= min;
			if (x < 0 || x > 255) break;
		}
		return; }
	case 0x8: case 0xC:                     /* LMMV, HMMV */
		for (j = 0; j < ny; j++)
			for (i = 0; i < nx; i++) {
				int x = dx + i * dix;
				if (x < 0 || x > 255) break;
				plot(x, dy + j * diy, op == 0xC ? (x & 1 ? clr & 15 : clr >> 4) : clr & 15, op == 0xC ? 0 : lop);
			}
		return;
	case 0x9: case 0xD: case 0xE:           /* LMMM, HMMM, YMMM */
		if (op == 0xE) { sx = dx; nx = dix > 0 ? 256 - dx : dx + 1; }
		for (j = 0; j < ny; j++)
			for (i = 0; i < nx; i++) {
				int x = dx + i * dix, s = sx + i * dix;
				if (x < 0 || x > 255 || s < 0 || s > 255) break;
				plot(x, dy + j * diy, pixel(s, sy + j * diy), op == 0x9 ? lop : 0);
			}
		return;
	case 0xB: case 0xF:                     /* LMMC, HMMC: the first byte is in R#44 */
		vc.op = op; vc.lop = lop; vc.x = vc.sx = dx; vc.y = dy; vc.nx = nx; vc.ny = ny;
		vc.dix = dix; vc.diy = diy; vc.cx = vc.cy = 0; vc.busy = true;
		cmd_byte(clr);
		return;
	default: die("VDP command %Xh not in this model", op);
	}
}

static void vdp_reg(int r, uint8_t v)
{
	if ((r > 27 && r < 32) || r > 46)
		die("write to VDP register %d: not a V9958 register", r);
	if (r >= 25 && r <= 27 && v)
		die("VDP register %d = %02X: the V9958's functions are not in this model", r, v);
	vreg[r] = v;
	if (r == 16) psecond = false;
	if (r == 44 && vc.busy) cmd_byte(v);
	if (r == 46) vdp_cmd();
}

static long long n_vdp[4];              /* VDP port writes, ports 98h..9Bh */
static void vdp_out(int p, uint8_t v)
{
	n_vdp[p & 3]++;
	switch (p) {
	case 0:
		vsecond = false;
		vram[vptr] = vbuf = v;
		vptr = (vptr & 0x1C000) | ((vptr + 1) & 0x3FFF);
		if (!(vptr & 0x3FFF)) vptr = (vptr + 0x4000) & 0x1FFFF, vreg[14] = vptr >> 14;
		break;
	case 1:
		if (!vsecond) { vlatch = v; vsecond = true; break; }
		vsecond = false;
		if (v & 0x80) { vdp_reg(v & 63, vlatch); break; }
		vptr = (vreg[14] & 7) << 14 | (v & 63) << 8 | vlatch;
		if (!(v & 0x40)) { vbuf = vram[vptr]; vptr = (vptr + 1) & 0x1FFFF; }
		break;
	case 2:
		if (!psecond) { vpal = v; psecond = true; break; }
		psecond = false;
		pal[vreg[16] & 15][0] = vpal;
		pal[vreg[16] & 15][1] = v;
		vreg[16] = (vreg[16] + 1) & 15;
		break;
	case 3: {
		int r = vreg[17] & 63;
		if (r != 17) vdp_reg(r, v);
		if (!(vreg[17] & 0x80)) vreg[17] = (r + 1) & 63;
		break; }
	}
}

static uint8_t vdp_in(int p)
{
	uint8_t v = 0xFF;
	if (p == 0) {
		vsecond = false;
		v = vbuf;
		vbuf = vram[vptr];
		vptr = (vptr + 1) & 0x1FFFF;
	} else if (p == 1) {
		int s = vreg[15] & 15;
		vsecond = false;
		v = s < 10 ? vstat[s] : 0xFF;
		if (s == 0) vstat[0] &= 0x7F;
		if (s == 1) v = 4;              /* V9958 */
		if (s == 2) v = (v & 0x10) | 0x0C | (vc.busy ? 0x81 : 0x80) | (instr % ipf < ipf / 5 ? 0x40 : 0);
		if (s == 7 && vc.busy) die("LMCM not in this model");
	}
	return v;
}

/* a dot of SCREEN 0 (40 columns), 1 or 2, without sprites; -1 in other modes */
static int text_pixel(int x, int y)
{
	int m = (vreg[0] >> 1 & 7) << 2 | (vreg[1] >> 3 & 1) << 1 | (vreg[1] >> 4 & 1), bd = vreg[7] & 15, w = m == 1 ? 6 : 8, c, p;
	if (m != 0 && m != 1 && m != 4) return -1;
	y -= 10;
	if (m == 1) x -= 8;
	if (y < 0 || y >= 192 || x < 0 || x >= (m == 1 ? 240 : 256) || !(vreg[1] & 0x40)) return bd;
	int ch = vram[(vreg[2] & 0x7F) << 10 | (y / 8 * (m == 1 ? 40 : 32) + x / w)], a = ch * 8 + y % 8;
	if (m == 4) {
		a |= y / 64 << 11;
		p = vram[(vreg[4] & 0x3C) << 11 | a], c = vram[(vreg[10] & 7) << 14 | (vreg[3] & 0x80) << 6 | a];
	} else {
		p = vram[(vreg[4] & 0x3F) << 11 | a];
		c = m == 1 ? vreg[7] : vram[(vreg[10] & 7) << 14 | vreg[3] << 6 | ch / 8];
	}
	c = p >> (7 - x % w) & 1 ? c >> 4 : c & 15;
	return c ? c : bd;
}

static void shot(const char *f)
{
	FILE *o = fopen(f, "wb");
	if (!o) die("can't write %s", f);
	fprintf(o, "P6\n256 212\n255\n");
	for (int y = 0; y < 212; y++)
		for (int x = 0; x < 256; x++) {
			int c = text_pixel(x, y);
			if (c < 0) c = pixel(x, (y + vreg[23]) % 256 + (vreg[2] >> 5 & 3) * 256);
			uint8_t rgb[3] = {(pal[c][0] >> 4 & 7) * 255 / 7, (pal[c][1] & 7) * 255 / 7, (pal[c][0] & 7) * 255 / 7};
			fwrite(rgb, 1, 3, o);
		}
	fclose(o);
}

/* ---- keyboard, ports ---------------------------------------------------------------------- */
static const char *keynames[11][8] = {
	{"0", "1", "2", "3", "4", "5", "6", "7"}, {"8", "9", "-", "^", "\\", "@", "[", ";"},
	{":", "]", ",", ".", "/", "_", "a", "b"}, {"c", "d", "e", "f", "g", "h", "i", "j"},
	{"k", "l", "m", "n", "o", "p", "q", "r"}, {"s", "t", "u", "v", "w", "x", "y", "z"},
	{"shift", "ctrl", "graph", "caps", "kana", "f1", "f2", "f3"},
	{"f4", "f5", "esc", "tab", "stop", "bs", "select", "ret"},
	{"space", "home", "ins", "del", "left", "up", "down", "right"},
	{"n*", "n+", "n/", "n0", "n1", "n2", "n3", "n4"}, {"n5", "n6", "n7", "n8", "n9", "n-", "n,", "n."}};
static struct { long frame; uint8_t rows[11]; } keys[4096];
static int n_keys;
static uint8_t krow, psgreg, psg[16];

static void load_keys(const char *f)
{
	char line[256], *t;
	FILE *i = fopen(f, "r");
	if (!i) die("can't read %s", f);
	while (fgets(line, sizeof line, i) && n_keys < 4096) {
		if (line[0] == '#' || !(t = strtok(line, " \t\r\n")))
			continue;
		keys[n_keys].frame = atol(t);
		memset(keys[n_keys].rows, 0xFF, 11);
		t = strtok(NULL, " \t\r\n");
		for (t = t ? strtok(t, "+") : NULL; t; t = strtok(NULL, "+")) {
			int r, b, ok = 0;
			for (r = 0; r < 11; r++)
				for (b = 0; b < 8; b++)
					if (!strcmp(t, keynames[r][b])) keys[n_keys].rows[r] &= ~(1 << b), ok = 1;
			if (!ok) die("unknown key %s", t);
		}
		n_keys++;
	}
	fclose(i);
}

static uint8_t keyrow(int r)
{
	uint8_t v = 0xFF;
	for (int i = 0; r < 11 && i < n_keys; i++)
		if (frame >= keys[i].frame && frame < keys[i].frame + 6) v &= keys[i].rows[r];
	return v;
}

static uint8_t in(x80_state_t *c, ioaddress_t p)
{
	p &= 0xFF;
	if (p >= 0x98 && p <= 0x9B) return vdp_in(p & 3);
	if (p == 0xA8) return slots;
	if (p == 0xA9) return keyrow(krow & 15);
	if (p == 0xAA) return krow;
	if (p == 0xA2) return psgreg == 14 ? (joynoise ? 0x40 | (rand() & 0x3F) : 0x7F) : psg[psgreg & 15];
	if (p >= 0xFC)
		die("read of mapper port %02X: not reliable on every mapper", p);
	return 0xFF;
}

static void out(x80_state_t *c, ioaddress_t p, uint8_t v)
{
	p &= 0xFF;
	if (p >= 0x98 && p <= 0x9B) vdp_out(p & 3, v);
	else if (p == 0xA8) slots = v;
	else if (p == 0x2C && snapf) {
		fputc(v, snapf), fwrite(vreg, 1, 64, snapf), fwrite(pal, 1, 32, snapf), fwrite(vram, 1, sizeof vram, snapf);
		fwrite(ram + 0x4000, 1, 0x4000, snapf), fwrite(ram, 1, 0x4000, snapf);
	}
	else if (p == 0xAA) krow = v;
	else if (p == 0xAB) { if (!(v & 0x80)) { int b = 1 << (v >> 1 & 7); krow = v & 1 ? krow | b : krow & ~b; } }
	else if (p == 0xA0) psgreg = v & 15;
	else if (p == 0xA1) psg[psgreg] = v;
	else if (p >= 0xFC) segs[p & 3] = v & 15;       /* 256 KB: segment 16 = 0 */
}

/* ---- MSX-DOS 2 ---------------------------------------------------------------------------- */
static FILE *fh[64];
static uint16_t dta = 0x80; static bool ramdisk, dirtydisk;
static uint8_t segused[16] = {1, 1, 1, 1, [14] = 1, [15] = 1};   /* TPA and DOS itself */
#define A cpu.a
#define IN_XM (cpu.z380.sr & X80_Z380_SR_XM)
#define LOW(r, v) ((r) = ((r) & 0xFFFF0000) | ((v) & 0xFFFF))

static void real_name(char *out, size_t size, const char *folder, const char *s)   /* DOS names have no case */
{
	snprintf(out, size, "%s/%s", folder, s);
	DIR *d = opendir(folder);
	struct dirent *e;
	while (d && (e = readdir(d)))
		if (!strcasecmp(e->d_name, s)) snprintf(out, size, "%s/%s", folder, e->d_name);
	if (d) closedir(d);
}

static char *path_at(uint32_t a)
{
	static char p[600];
	char name[300], folder[600];
	int n = 0;
	uint8_t ch;
	while ((ch = rd(&cpu, a++ & 0xFFFF)) && n < 250) name[n++] = ch;
	name[n] = 0;
	char *s = strrchr(name, '\\');
	s = s ? s + 1 : name;
	if (s[0] && s[1] == ':') s += 2;
	if (cwd[0]) real_name(folder, sizeof folder, dir, cwd); else snprintf(folder, sizeof folder, "%s", dir);
	real_name(p, sizeof p, folder, s);
	return p;
}

static void bdos(void)
{
	int f = cpu.bc & 0xFF, h = cpu.bc >> 8 & 0xFF, n;
	int a_in = cpu.af >> 8 & 0xFF;          /* A on entry (open mode, seek method): A is the result */
	uint32_t de = cpu.de & 0xFFFF, hl = cpu.hl & 0xFFFF;
	long pos;
	A = 0;
	if (page_slot(3) != 3 || page_sub(3) != 0 || segs[3] != 0)
		die("DOS called with page 3 not set up for it");
	switch (f) {
	case 0x00: done = true; break;
	case 0x62: done = true; exit_code = h; break;
	case 0x02: putchar(de & 0xFF); break;
	case 0x06: if ((de & 0xFF) != 0xFF) putchar(de & 0xFF); break;
	case 0x09: while ((n = rd(&cpu, de++ & 0xFFFF)) != '$') putchar(n); break;
	case 0x0B: break;
	case 0x08: case 0x01: case 0x07: {      /* wait for the next key of --keys (single keys only) */
		static int next;
		static const uint8_t code[3] = {27, 13, 32};
		static const int row[3] = {7, 7, 8}, bit[3] = {2, 7, 0};
		while (next < n_keys && keys[next].frame + 6 <= frame) next++;
		if (next == n_keys) die("program waits for a key with function %02Xh, and --keys has no more", f);
		if (keys[next].frame > frame) {     /* the interrupts go on: JIFFY too */
			uint16_t *j = (uint16_t *)&ram[0xFC9E & 0x3FFF];
			*j += keys[next].frame - frame;
			instr += (keys[next].frame - frame) * ipf, frame = keys[next].frame;
		}
		A = '?';
		for (n = 0; n < 3; n++) if (!(keys[next].rows[row[n]] >> bit[n] & 1)) A = code[n];
		for (n = 0; n < 48; n++) if (!(keys[next].rows[n / 8] >> (n % 8) & 1)) A = keynames[n / 8][n % 8][0];
		next++;
		break; }
	case 0x5F: case 0x45: case 0x46: case 0x64:
		if (f == 0x5F && dirtydisk) { memset(ram + 0x100000, 0xE5, 512); dirtydisk = false; }
		if (f == 0x45 && h < 64 && fh[h]) { fclose(fh[h]); fh[h] = NULL; }
		break;
	case 0x43: case 0x44:
		for (n = 5; n < 64 && fh[n]; n++);
		fh[n] = fopen(path_at(de), f == 0x44 ? "w+b" : a_in & 1 ? "rb" : "r+b");
		if (!fh[n] && f == 0x43) fh[n] = fopen(path_at(de), "rb");
		A = fh[n] ? 0 : 0xD7;
		LOW(cpu.bc, n << 8 | f);
		break;
	case 0x48: case 0x49:
		if (h == 1 && f == 0x49) { for (n = 0; n < (int)hl; n++) putchar(rd(&cpu, (de + n) & 0xFFFF)); break; }
		if (h >= 64 || !fh[h]) { A = 0xC3; break; }
		fseek(fh[h], 0, SEEK_CUR);
		for (n = 0; n < (int)hl; n++) {
			if (f == 0x48) { int ch = fgetc(fh[h]); if (ch == EOF) break; wr(&cpu, (de + n) & 0xFFFF, ch); }
			else fputc(rd(&cpu, (de + n) & 0xFFFF), fh[h]);
		}
		if (f == 0x48 && hl && !n) A = 0xC7;
		if (f == 0x48) n_frd++, b_frd += n; else n_fwr++, b_fwr += n;
		LOW(cpu.hl, n);
		break;
	case 0x4A:
		if (h >= 64 || !fh[h]) { A = 0xC3; break; }
		pos = (int32_t)(de << 16 | hl);
		fseek(fh[h], pos, a_in & 3);
		pos = ftell(fh[h]);
		LOW(cpu.hl, pos);
		LOW(cpu.de, pos >> 16);
		break;
	case 0x6F: LOW(cpu.bc, 0x0231); LOW(cpu.de, 0x0231); break;
	case 0x0E: case 0x1A: if (f == 0x1A) dta = de; break;   /* SELDSK: there is only A: */
	case 0x19: break;                       /* CURDRV */
	case 0x73:                              /* RDDRV: sector 0 only; --ramdisk: A: is the RAM disk at 100000h */
		for (n = 0; n < 512; n++) wr(&cpu, (dta + n) & 0xFFFF, ramdisk ? ram[0x100000 + n] : n * 7);
		break;
	case 0x6B: {                            /* GENV: PROGRAM only, others are empty */
		char name[64], val[300] = "";
		for (n = 0; n < 63 && (name[n] = rd(&cpu, (hl + n) & 0xFFFF)); n++);
		name[n] = 0;
		if (!strcasecmp(name, "PROGRAM")) snprintf(val, sizeof val, "A:\\%s", prog_name);
		if ((int)strlen(val) >= h) { A = 0xDC; break; }     /* .ELONG */
		for (n = 0; val[n]; n++) wr(&cpu, (de + n) & 0xFFFF, val[n]);
		wr(&cpu, (de + n) & 0xFFFF, 0);
		break;
	}
	case 0x5A: {                            /* CHDIR: the root, or one folder of dir */
		char name[300], p[600], *s;
		struct stat st;
		for (n = 0; n < 250 && (name[n] = rd(&cpu, (de + n) & 0xFFFF)); n++);
		name[n] = 0;
		s = name[0] && name[1] == ':' ? name + 2 : name;
		if (*s == '\\') s++;
		if (!*s) { cwd[0] = 0; break; }
		if (strchr(s, '\\')) die("CHDIR %s: only one folder level in this model", name);
		real_name(p, sizeof p, dir, s);
		if (stat(p, &st) || !S_ISDIR(st.st_mode)) { A = 0xD6; break; }   /* .NODIR */
		snprintf(cwd, sizeof cwd, "%s", strrchr(p, '/') + 1);
		break;
	}
	default: die("DOS function %02Xh not in this model", f);
	}
	if (f != 0x48 && f != 0x49 && f != 0x4A && f < 0x40)
		LOW(cpu.hl, A | (cpu.hl & 0xFF00));
}

static void mapper(int n)                       /* jump table entry n */
{
	int i;
	cpu.af &= ~1;
	if (n == 0) {
		for (i = 0; i < 16 && segused[i]; i++);
		if (i == 16) cpu.af |= 1;
		else segused[i] = 1, A = i;
	} else if (n == 1)
		segused[A & 15] = 0;
	else if (n >= 8 && n <= 15) {           /* PUT_P0, GET_P0 ... PUT_P3, GET_P3 */
		i = (n - 8) / 2;
		if (n & 1) A = segs[i];
		else if (i < 3) segs[i] = A & 15;
	} else
		die("mapper routine %d not in this model", n);
}

static void extbio(void)
{
	int free = 0;
	for (int i = 0; i < 16; i++) free += !segused[i];
	if ((cpu.de & 0xFFFF) == 0x0401) {
		ram[MAP_VARS & 0x3FFF] = 0x83;
		ram[(MAP_VARS + 1) & 0x3FFF] = 16;
		ram[(MAP_VARS + 2) & 0x3FFF] = free;
		LOW(cpu.hl, MAP_VARS);
		A = 0x83;
	} else if ((cpu.de & 0xFFFF) == 0x0402) {
		A = 16;
		LOW(cpu.bc, 0x8300 | free);
		LOW(cpu.hl, H_MAP);
	}
}

/* --vramcheck: at each frame, the game rows of VRAM against surface 0, except rows still on their way
 * (the kernel's v_lo..v_hi, and dirty_lo..dirty_hi not yet taken); only in the picture mode (v_mode 5) */
static uint16_t vc_lo, vc_dlo, vc_mode, vc_tcnt;
static long vc_frames, vc_bad_frames, vc_bad_rows, vc_tframes, vc_tbad;
static void vram_check(void)
{
	if (!vc_lo) return;
	if (rd(&cpu, vc_mode) == 0 && rd(&cpu, vc_tcnt) == 1) {     /* text mode, the frame of a send */
		int bad = 0;
		vc_tframes++;
		for (int k = 0; k < 2000; k++)
			bad += vram[0x7000 + k] != ram[0x27E6E0 + 0xB8000 + 2 * k];
		if (bad && vc_tbad < 1) fprintf(stderr, "vramcheck: frame %ld, %d text characters differ\n", frame, bad);
		vc_tbad += bad != 0;
		return;
	}
	if (rd(&cpu, vc_mode) != 5) return;
	int lo = rd(&cpu, vc_lo), hi = rd(&cpu, vc_lo + 1);
	int dlo = rd(&cpu, vc_dlo) | rd(&cpu, vc_dlo + 1) << 8, dhi = rd(&cpu, vc_dlo + 2) | rd(&cpu, vc_dlo + 3) << 8;
	int bad = 0;
	vc_frames++;
	for (int r = 0; r < 200; r++) {
		if (lo <= hi && r >= lo && r <= hi) continue;
		if (dlo <= dhi && r >= dlo / 40 && r <= (dhi + 39) / 40) continue;
		if (memcmp(&vram[(r + 6) * 128 + 24], &ram[0x328000 + 80 * r], 80)) {
			if (vc_bad_rows < 10) fprintf(stderr, "vramcheck: frame %ld, row %d differs\n", frame, r);
			vc_bad_rows++, bad = 1;
		}
	}
	vc_bad_frames += bad;
}

static void frame_tick(void)
{
	vram_check();
	frame++;
	vstat[0] |= 0x80;
	if (frame >= max_frames) { fflush(stdout); fprintf(stderr, "[%ld frames]\n", frame); done = true; }
}

static void ret(void)
{
	cpu.pc = rd(&cpu, cpu.sp) | rd(&cpu, cpu.sp + 1) << 8;
	LOW(cpu.sp, cpu.sp + 2);
}

/* --ktrace: a record at the kernel's trace_pt, and the upper-half check (docs/xrx-kernel.md) */
static void ktrace_rec(void)
{
	uint32_t s = cpu.sp, blk = s & 0xFFFF0000;
	uint32_t r[7] = {cpu.bc, cpu.de, cpu.hl, cpu.sp, cpu.bc2, cpu.de2, cpu.hl2};
	static const char *nm[7] = {"BC", "DE", "HL", "SP", "BC'", "DE'", "HL'"};
	for (int i = 0; i < 7; i++)
		if (r[i] >> 16 != k_hi)
			die("dispatch %lld: upper half of %s is %04X, not %04X", k_n, nm[i], r[i] >> 16, k_hi);
	uint16_t rec[7] = {cpu.hl, cpu.bc, cpu.sp, rd(&cpu, k_rp) | rd(&cpu, k_rp + 1) << 8,
		rd(&cpu, s) | rd(&cpu, blk | ((s + 1) & 0xFFFF)) << 8,
		rd(&cpu, blk | ((s + 2) & 0xFFFF)) | rd(&cpu, blk | ((s + 3) & 0xFFFF)) << 8,
		(uint16_t)(surf_sum ^ surf_sum >> 16)};
	fwrite(rec, sizeof rec, 1, ktrace);
	k_n++;
}

/* DOS and BIOS entry points done in C; true if one was */
/* --strict, after an instruction in Extended mode that began at st_pc with stack pointer sp0 */
static void strict_step(uint32_t sp0)
{
	uint32_t pc = cpu.pc, sp = cpu.sp;
	n_strict++;
	if (sp != sp0 - 4 && sp != sp0 + 4) return;
	bool call = (st_op & 0xC7) == 0xC4 || (st_op & 0xC7) == 0xC7 || st_op == 0xCD;
	bool ret = (st_op & 0xC7) == 0xC0 || st_op == 0xC9 || st_op == 0xED;
	if (call && sp == sp0 - 4) {
		uint32_t r = 0;
		for (int i = 3; i >= 0; i--) r = r << 8 | ram[phys(sp + i)];
		st_frame[sp & 0xFFFF] = r;
	} else if (ret && sp == sp0 + 4) {
		uint32_t want = st_frame[sp0 & 0xFFFF];
		n_frames++;
		if (pc != want && pc != want + 3 && pc != st_calslt)       /* + 3: CALLF; calslt_restore: CALSLT */
			die("strict: RET at %04X goes to %08X, the CALL was before %08X", st_pc, pc, want);
		bool ints = st_pc >= st_keyint && st_pc < st_keyint + 0x60;
		if (in_bios(st_pc) && !in_bios(pc) && (pc < 0xF380 || pc > 0xF55F) && !ints
		    && (cpu.bc | cpu.de | cpu.hl | cpu.ix | cpu.iy | cpu.bc2 | cpu.de2 | cpu.hl2) >> 16)
			die("strict: the BIOS returns to %08X with a dirty upper half: BC %08X DE %08X HL %08X, BC' %08X DE' %08X HL' %08X", pc, cpu.bc, cpu.de, cpu.hl, cpu.bc2, cpu.de2, cpu.hl2);
	}
}
static void load_strict(const char *f)
{
	char line[256], name[128];
	unsigned a;
	FILE *i = fopen(f, "r");
	if (!i) die("can't read %s", f);
	while (fgets(line, sizeof line, i))
		if (sscanf(line, "%4x: label %127s", &a, name) == 2) {
			if (!strcmp(name, "callf")) st_callf = a;
			if (!strcmp(name, "keyint")) st_keyint = a;
			if (!strcmp(name, "xm_start")) st_trap = a;
			if (!strcmp(name, "xm_trap_end")) st_trap_end = a;
			if (!strcmp(name, "calslt_restore")) st_calslt = a;
		}
	fclose(i);
	if (!st_callf || !st_keyint || !st_calslt) die("%s: callf, keyint or calslt_restore missing", f);
	strict = true;
}

static bool hook(void)
{
	uint32_t pc = cpu.pc & 0xFFFF;
	if (IN_XM || own_bios()) return false;
	if (pc >= 0xC000) {
		if (segs[3] != 0 || page_slot(3) != 3 || page_sub(3) != 0) return false;
		if (pc == H_BDOS) bdos();
		else if (pc == H_EXTBIO) extbio();
		else if (pc >= H_MAP && pc < H_MAP + 48 && (pc - H_MAP) % 3 == 0) mapper((pc - H_MAP) / 3);
		else if (pc == H_INT) {
			vdp_in(1);
			if (ft_log) ft_note(0xFC9E & 0x3FFF), ft_note(0xFC9F & 0x3FFF);
			uint16_t *j = (uint16_t *)&ram[0xFC9E & 0x3FFF];
			++*j;
			cpu.z380.sr |= X80_Z380_SR_IEF1;
		} else return false;
		ret();
		return true;
	}
	if (pc == 0x000C && segs[0] == 3) {             /* RDSLT: slot A, address HL */
		uint32_t a = cpu.hl & 0xFFFF;
		A = (A & 3) == 3 ? rd(&cpu, a) : a == 0x2D ? 4 : 0xFF;
		cpu.z380.sr &= ~X80_Z380_SR_IEF1;
		ret();
		return true;
	}
	if (pc == 0x001C && segs[0] == 3) {             /* CALSLT */
		if ((cpu.ix & 0xFFFF) == 0x156) {       /* KILBUF: no BIOS key buffer here */
			ret();
			return true;
		}
		if ((cpu.ix & 0xFFFF) != 0x5F)
			die("CALSLT to %04X not in this model", cpu.ix & 0xFFFF);
		static const uint8_t m0[] = {0x00, 0x70, 0x00, 0, 0x01}, m5[] = {0x06, 0x60, 0x1F, 0x80, 0x00};
		static const uint8_t rgb[16][2] = {{0, 0}, {0, 0}, {0x11, 6}, {0x33, 7}, {0x17, 1}, {0x27, 3}, {0x51, 1}, {0x27, 6},
			{0x71, 1}, {0x73, 3}, {0x61, 6}, {0x64, 6}, {0x11, 4}, {0x65, 2}, {0x55, 5}, {0x77, 7}};
		for (int r = 0; r < 5; r++) vreg[r] = A == 5 ? m5[r] : m0[r];
		vreg[8] = 8; vreg[9] = 0x80; vreg[14] = vreg[23] = 0;
		if (A == 5) memset(vram, 0x44, 0x6A00);
		memcpy(pal, rgb, sizeof pal);
		ret();
		return true;
	}
	return false;
}

/* --fasttest */
static void ft_load(const char *symf)
{
	char line[256], name[128];
	unsigned v;
	FILE *f = fopen(symf, "r");
	if (!f) die("can't read %s", symf);
	while (fgets(line, sizeof line, f)) {
		if (sscanf(line, "%127[A-Za-z0-9_]: EQU 0x%x", name, &v) != 2) continue;
		if (!strcmp(name, "X_res_224C")) ft_docol = v;
		else if (!strcmp(name, "rp")) ft_rp = v;
		else if (!strncmp(name, "F_tok_", 6) && ft_n < 512) {      /* a token hook: F_tok_<at>_<token> */
			unsigned at, tok;
			if (sscanf(name + 6, "%4x_%4x", &at, &tok) != 2) die("%s: bad name %s", symf, name);
			ft[ft_n].pc = v, ft[ft_n].cfa = 0, ft[ft_n].start = 0, ft[ft_n].tok_at = at, ft[ft_n].tok_orig = tok;
			snprintf(ft[ft_n].name, sizeof ft[ft_n].name, "%s", name);
			ft_n++;
		}
		else if ((!strncmp(name, "F_", 2) || !strncmp(name, "FD_", 3)) && ft_n < 512) {
			char *u = strrchr(name, '_');
			unsigned cfa;
			if (u && strlen(u + 1) == 4 && sscanf(u + 1, "%x", &cfa) == 1) {
				ft[ft_n].pc = v, ft[ft_n].cfa = cfa, ft[ft_n].start = 0;
				snprintf(ft[ft_n].name, sizeof ft[ft_n].name, "%s", name);
				ft_n++;
			}
		}
	}
	rewind(f);                                      /* FD_x: the old version starts at the DOES> stub D_x */
	while (fgets(line, sizeof line, f)) {
		if (sscanf(line, "%127[A-Za-z0-9_]: EQU 0x%x", name, &v) != 2 || name[0] != 'D' || name[1] != '_') continue;
		for (int k = 0; k < ft_n; k++)
			if (!strncmp(ft[k].name, "FD_", 3) && !strcmp(ft[k].name + 1, name)) ft[k].start = v;
	}
	rewind(f);                                      /* F_tok_<at>_x: FTE_<at> = the IP after it */
	while (fgets(line, sizeof line, f)) {
		unsigned at;
		if (sscanf(line, "FTE_%4x: EQU 0x%x", &at, &v) != 2) continue;
		for (int k = 0; k < ft_n; k++) if (ft[k].tok_at == at) ft[k].tok_end = v;
	}
	for (int k = 0; k < ft_n; k++) {
		if (!strncmp(ft[k].name, "FD_", 3) && !ft[k].start) die("%s: no DOES> stub %s", symf, ft[k].name + 1);
		if (ft[k].tok_at && !ft[k].tok_end) die("%s: no FTE_%04X for %s", symf, ft[k].tok_at, ft[k].name);
	}
	fclose(f);
	if (!ft_docol || !ft_rp) die("%s: no X_res_224C or rp", symf);
	ft_mark = calloc(MB4, 1), ft_cv = malloc(MB4);
	if (!ft_mark || !ft_cv) die("fasttest: out of memory");
	fprintf(stderr, "[fasttest: %d native words]\n", ft_n);
}

static bool ft_tick(uint32_t a)                     /* timer tick cells: BIOS 046Ch, TIME and the INT 1Ch counters */
{
	return (a >= 0x27E6E0 + 0x46C && a < 0x27E6E0 + 0x470) || (a >= 0x280188 && a < 0x280194);
}

static uint16_t ft_rd16(uint16_t a) { return rd(&cpu, a) | rd(&cpu, (a + 1) & 0xFFFF) << 8; }

static void ft_run(uint16_t bc_stop, uint16_t rp0)     /* to the NEXT that fetches the token after the call */
{
	ft_i = ft_d = 0;
	for (long n = 0; n < 100000000; n++) {
		uint32_t old = cpu.pc & 0xFFFF;
		if (hook()) continue;
		st_pc = old;
		uint8_t op = rd(&cpu, old);
		if (op == 0xE9 && (cpu.bc & 0xFFFF) == bc_stop && ft_rd16(ft_rp) == rp0) return;
		ft_i++;
		ft_d += op == 0xE9;
		if (!z380_step(&cpu, false)) { cpu.pc = old; die("fasttest: undefined opcode %02X", op); }
	}
	die("fasttest: the word does not return");
}

static void ft_test(int i)
{
	/* Both versions run from the same state, with every byte they write logged (old value): the
	 * colon one first, then its writes are undone, then the native one. ft_mark: 1 = the colon
	 * version wrote it (ft_cv: its final value), 2 = the native one did, 4 = compared. */
	x80_state_t c0 = cpu, c1;
	uint16_t bc_stop = (cpu.bc + 2) & 0xFFFF, rp0 = ft_rd16(ft_rp);
	uint32_t tat = 0x280000 + ft[i].tok_at;
	uint8_t tsave[2] = {0, 0};
	if (ft[i].tok_at) bc_stop = ft[i].tok_end + 2;  /* a token hook: up to the token after its end */
	uint32_t sp0 = cpu.sp, args[4];
	for (int k = 0; k < 4; k++) args[k] = rd(&cpu, sp0 + 2 * k) | rd(&cpu, sp0 + 2 * k + 1) << 8;
	ft_ln = 0;
	ft_log = true;
	cpu.pc = ft[i].start ? ft[i].start : ft_docol;  /* the colon version: DOCOL (or the DOES> stub) with DE = CFA + 1 */
	if (ft[i].tok_at) {                             /* the token hook: the original token, through its code field */
		uint32_t cf = 0x280000 + ft[i].tok_orig;
		tsave[0] = ram[tat], tsave[1] = ram[tat + 1];
		ram[tat] = ft[i].tok_orig & 0xFF, ram[tat + 1] = ft[i].tok_orig >> 8;
		cpu.pc = ram[cf] | ram[cf + 1] << 8;
		cpu.de = (cpu.de & 0xFFFF0000) | ((ft[i].tok_orig + 1) & 0xFFFF);
		cpu.hl = (cpu.hl & 0xFFFF0000) | cpu.pc;
	}
	ft_run(bc_stop, rp0);
	if (ft[i].tok_at) ram[tat] = tsave[0], ram[tat + 1] = tsave[1];
	ft[i].ic += ft_i, ft[i].dc += ft_d;
	c1 = cpu;
	size_t n1 = ft_ln;
	for (size_t k = 0; k < n1; k++) {
		uint32_t a = ft_la[k];
		if (!(ft_mark[a] & 1)) ft_mark[a] |= 1, ft_cv[a] = ram[a];
	}
	uint16_t ctop[2] = {rd(&cpu, c1.sp) | rd(&cpu, c1.sp + 1) << 8, rd(&cpu, c1.sp + 2) | rd(&cpu, c1.sp + 3) << 8};
	for (size_t k = n1; k-- > 0;) ft_set(ft_la[k], ft_lv[k]);
	cpu = c0;
	ft_run(bc_stop, rp0);                           /* the native one */
	ft_log = false;
	size_t n2 = ft_ln;
	ft[i].in += ft_i, ft[i].dn += ft_d;
	ft[i].calls++;
	for (size_t k = n1; k < n2; k++) {
		uint32_t a = ft_la[k];
		if (!(ft_mark[a] & 2)) {
			ft_mark[a] |= 2;
			if (!(ft_mark[a] & 1)) ft_mark[a] |= 1, ft_cv[a] = ft_lv[k];       /* the colon one left it as it was */
		}
	}
	uint32_t lo = sp0 < c1.sp ? sp0 : c1.sp;
	if (cpu.sp < lo) lo = cpu.sp;
	uint32_t s_lo = lo - 0x400, s_hi = lo, r_lo = 0x280000 + rp0 - 0x200, r_hi = 0x280000 + rp0;
	bool ticked = ft_mark[0x27E6E0 + 0x46C] || ft_mark[0x27E6E0 + 0x46D];   /* a timer tick in either run */
	long nd = 0, first = -1;
	for (size_t k = 0; k < n2; k++) {
		uint32_t a = ft_la[k];
		if (ft_mark[a] & 4) continue;
		ft_mark[a] |= 4;
		if (a < FT_LO || a >= FT_LO + FT_N || (a >= s_lo && a < s_hi) || (a >= r_lo && a < r_hi) || ft_tick(a)) continue;
		if (ft_cv[a] != ram[a]) { if (first < 0 || a < (uint32_t)first) first = a; nd++; }
	}
	if (ticked && nd) ft_ticked++, nd = 0;          /* tick-driven cells (music) may differ then */
	bool up = cpu.bc >> 16 == 0x28 && cpu.de >> 16 == 0x28 && cpu.hl >> 16 == 0x28 && cpu.sp >> 16 == 0x28;
	if (c1.sp != cpu.sp || nd || !up) {
		if (ft_bad++ < 20) {
			fprintf(stderr, "fasttest %s call %ld, args %04X %04X %04X %04X: SP %08X/%08X, %ld bytes differ",
				ft[i].name, ft[i].calls, args[0], args[1], args[2], args[3], c1.sp, cpu.sp, nd);
			if (first >= 0) fprintf(stderr, " (first %06lX: colon %02X, native %02X)", first, ft_cv[first], ram[first]);
			if (!up) fprintf(stderr, ", upper halves BC %04X DE %04X HL %04X SP %04X", cpu.bc >> 16, cpu.de >> 16, cpu.hl >> 16, cpu.sp >> 16);
			fprintf(stderr, "; top: colon %04X %04X, native %04X %04X\n", ctop[0], ctop[1],
				rd(&cpu, cpu.sp) | rd(&cpu, cpu.sp + 1) << 8, rd(&cpu, cpu.sp + 2) | rd(&cpu, cpu.sp + 3) << 8);
		}
	}
	for (size_t k = n2; k-- > n1;) ft_set(ft_la[k], ft_lv[k]);     /* on from the colon version's state */
	for (size_t k = 0; k < n1; k++) ft_set(ft_la[k], ft_cv[ft_la[k]]);
	for (size_t k = 0; k < n2; k++) ft_mark[ft_la[k]] = 0;
	cpu = c1;
}

static void load_rom(const char *f, uint8_t *to, size_t size)
{
	FILE *i = fopen(f, "rb");
	if (!i || !fread(to, 1, size, i)) die("can't read %s", f);
	fclose(i);
}

int main(int argc, char **argv)
{
	memset(rom0, 0xFF, sizeof rom0), memset(rom31, 0xFF, sizeof rom31), memset(cart, 0xFF, sizeof cart);
	int i, n_shot = 0;
	long movie_every = 0;
	const char *movie_pfx = "";
	struct { long f; const char *name; } shots[64];
	const char *com = NULL, *ramfile = NULL, *textfile = NULL, *resetfile = NULL;
	char tail[128] = "";
	for (i = 1; i < argc && !com; i++) {
		if (!strcmp(argv[i], "--dir")) dir = argv[++i];
		else if (!strcmp(argv[i], "--cpld")) cpld_new = !strcmp(argv[++i], "new");
		else if (!strcmp(argv[i], "--frames")) max_frames = atol(argv[++i]);
		else if (!strcmp(argv[i], "--ipf")) ipf = atol(argv[++i]);
		else if (!strcmp(argv[i], "--keys")) load_keys(argv[++i]);
		else if (!strcmp(argv[i], "--ram")) ramfile = argv[++i];
		else if (!strcmp(argv[i], "--movie")) { movie_every = atol(argv[++i]); movie_pfx = argv[++i]; }
		else if (!strcmp(argv[i], "--shot")) { shots[n_shot].f = atol(argv[++i]); shots[n_shot++].name = argv[++i]; }
		else if (!strcmp(argv[i], "--reset")) resetfile = argv[++i];
		else if (!strcmp(argv[i], "--ramdisk")) ramdisk = true;
		else if (!strcmp(argv[i], "--dirtydisk")) dirtydisk = true;
		else if (!strcmp(argv[i], "--text")) textfile = argv[++i];
		else if (!strcmp(argv[i], "--lines")) lines = strtoul(argv[++i], NULL, 16);
		else if (!strcmp(argv[i], "--short")) { short_a = 1u << atoi(argv[++i]); short_b = 1u << atoi(argv[++i]); }
		else if (!strcmp(argv[i], "--stuck")) { stuck_at = strtoul(argv[++i], NULL, 16); stuck_or = strtoul(argv[++i], NULL, 16); }
		else if (!strcmp(argv[i], "--strict")) load_strict(argv[++i]);
		else if (!strcmp(argv[i], "--snap")) { if (!(snapf = fopen(argv[++i], "wb"))) die("can't write %s", argv[i]); }
		else if (!strcmp(argv[i], "--slot0")) load_rom(argv[++i], rom0, sizeof rom0);
		else if (!strcmp(argv[i], "--slot31")) load_rom(argv[++i], rom31, sizeof rom31);
		else if (!strcmp(argv[i], "--cart")) load_rom(argv[++i], cart, sizeof cart);
		else if (!strcmp(argv[i], "--trace")) trace = true;
		else if (!strcmp(argv[i], "--joynoise")) joynoise = true;
		else if (!strcmp(argv[i], "--vidsim")) vs_dirty = strtoul(argv[++i], NULL, 16);
		else if (!strcmp(argv[i], "--fasttest")) ft_load(argv[++i]);
		else if (!strcmp(argv[i], "--profov")) prof_ov = strtol(argv[++i], NULL, 16);
		else if (!strcmp(argv[i], "--profd")) { prof_from = atol(argv[++i]); prof_to = atol(argv[++i]); prof_dvar = strtoul(argv[++i], NULL, 16); prof_file = argv[++i]; }
		else if (!strcmp(argv[i], "--prof")) { prof_from = atol(argv[++i]); prof_to = atol(argv[++i]); prof_file = argv[++i]; }
		else if (!strcmp(argv[i], "--vramcheck")) {
			char line[256], name[128];
			unsigned v;
			FILE *f = fopen(argv[++i], "r");
			if (!f) die("can't read %s", argv[i]);
			while (fgets(line, sizeof line, f))
				if (sscanf(line, "%127[A-Za-z0-9_]: EQU 0x%x", name, &v) == 2) {
					if (!strcmp(name, "v_lo")) vc_lo = v;
					if (!strcmp(name, "dirty_lo")) vc_dlo = v;
					if (!strcmp(name, "v_mode")) vc_mode = v;
					if (!strcmp(name, "v_tcnt")) vc_tcnt = v;
				}
			fclose(f);
			if (!vc_lo || !vc_dlo || !vc_mode || !vc_tcnt) die("%s: v_lo, dirty_lo, v_mode or v_tcnt missing", argv[i]);
		}
		else if (!strcmp(argv[i], "--ktrace")) {
			if (!(ktrace = fopen(argv[++i], "wb"))) die("can't write %s", argv[i]);
			k_pc = strtoul(argv[++i], NULL, 16);
			k_rp = strtoul(argv[++i], NULL, 16);
			k_hi = strtoul(argv[++i], NULL, 16);
		}
		else com = argv[i];
	}
	if (!com) { fprintf(stderr, "xrxemu [options] program.com [arguments]: see xrxemu.c\n"); return 2; }
	prog_name = strrchr(com, '/') ? strrchr(com, '/') + 1 : com;
	for (; i < argc; i++) { strcat(tail, " "); strcat(tail, argv[i]); }

	for (i = 0; i < 2 * MB4; i++) ram[i] = (i * 167 >> 3) ^ 0x5A;       /* junk, as after power-on */
	if (resetfile) {
		FILE *o = fopen(resetfile, "rb");
		if (!o || fseek(o, 0x10000, SEEK_SET) || fread(ram + 0x10000, 1, MB4 - 0x10000, o) != MB4 - 0x10000)
			die("can't read %s", resetfile);
		fclose(o);
	}
	surf_rehash();
	memset(vram, 0x77, sizeof vram);
	uint8_t *p0 = ram + 3 * 0x4000;
	memset(p0, 0, 256);
	p0[0] = 0xC3; p0[1] = 0x03; p0[2] = TPA_TOP >> 8;
	p0[5] = 0xC3; p0[6] = H_BDOS & 255; p0[7] = H_BDOS >> 8;
	p0[0x38] = 0xC3; p0[0x39] = H_INT & 255; p0[0x3A] = H_INT >> 8;
	p0[0x80] = strlen(tail);
	strcpy((char *)p0 + 0x81, tail);
	strcat((char *)p0 + 0x81, "\r");
	ram[0xFB20 & 0x3FFF] = 1;                       /* HOKVLD: EXTBIO is there */
	ram[0xFCC1 & 0x3FFF] = 0;                       /* EXPTBL: slot 3 is expanded */
	ram[0xFCC2 & 0x3FFF] = ram[0xFCC3 & 0x3FFF] = 0;
	ram[0xFCC4 & 0x3FFF] = 0x80;

	cpu.read_byte = rd;
	cpu.write_byte = wr;
	cpu.input_byte = in;
	cpu.output_byte = out;
	cpu.cpu_type = X80_CPU_Z380;
	z380_reset(&cpu);
	FILE *f = fopen(com, "rb");
	if (!f) die("can't read %s", com);
	for (i = 0x100; i < TPA_TOP; i++) { int ch = fgetc(f); if (ch == EOF) break; ram[phys(i)] = ch; }
	fclose(f);
	cpu.pc = 0x100;
	cpu.sp = TPA_TOP - 2;
	wr(&cpu, cpu.sp, 0);
	wr(&cpu, cpu.sp + 1, 0);
	cpu.z380.sr = X80_Z380_SR_IEF1 | 1 << X80_Z380_SR_IM_SHIFT;
	vreg[1] = 0x60;

	while (!done) {
		if (++instr % ipf == 0) {
			frame_tick();
			for (i = 0; i < n_shot; i++) if (shots[i].f == frame) shot(shots[i].name);
			if (movie_every > 0 && frame % movie_every == 0) {
				char mn[512];
				snprintf(mn, sizeof mn, "%s%06ld.ppm", movie_pfx, frame);
				shot(mn);
			}
		}
		uint32_t old = IN_XM ? cpu.pc : cpu.pc & 0xFFFF;
		if (old == 0 && !IN_XM && !own_bios()) { done = true; break; }
		if (hook()) continue;
		for (i = 0; i < ft_n; i++)
			if (old == ft[i].pc && (ft[i].start || ft[i].tok_at || (cpu.de & 0xFFFF) == ((ft[i].cfa + 1) & 0xFFFF))) break;
		if (i < ft_n) { ft_test(i); continue; }
		if (ktrace && cpu.pc == k_pc) ktrace_rec();
		st_pc = old;
		uint8_t op = rd(&cpu, old);
		long prof_at = frame;
		if (prof_dvar) {
			int32_t q = phys(prof_dvar);
			prof_at = q < 0 ? -1 : (long)(ram[q] | ram[q + 1] << 8 | ram[q + 2] << 16 | (uint32_t)ram[q + 3] << 24);
		}
		int ov_now = ram[0x280000 + 0x55A5] | ram[0x280000 + 0x55A6] << 8;
		if (prof_at >= prof_from && prof_at < prof_to) prof_ovn[ov_now]++;
		if (vs_dirty) {
			bool in = prof_at >= prof_from && prof_at < prof_to && (prof_ov < 0 || ov_now == prof_ov);
			vs_wall += 0.184;
			if (in) vs_cpu += 0.184;
			if (vs_wall >= vs_next) { vs_next += 16667; if (in) vs_frames++; vs_service(in); }
		}
		if (prof_at >= prof_from && prof_at < prof_to && (prof_ov < 0 || ov_now == prof_ov)) {
			static uint16_t cur_ip;
			prof_pc[old & 0xFFFF]++;
			if (op == 0xE9 && (cpu.de >> 16) == 0x28 && (cpu.bc >> 16) == 0x28) {
				uint32_t a = (cpu.de & 0xFFFF0000) | ((cpu.de - 1) & 0xFFFF);   /* DE = CFA + 1 */
				if ((ram[a] | ram[(a & 0xFFFF0000) | ((a + 1) & 0xFFFF)] << 8) == (cpu.hl & 0xFFFF))
					prof_cfa[a & 0xFFFF]++, cur_ip = cpu.bc, prof_ipd[cur_ip]++;
			}
			prof_ip[cur_ip]++;
		}
		if (trace) fprintf(stderr, "%04X %02X SP=%08X AF=%04X BC=%08X DE=%08X HL=%08X IX=%08X IY=%08X\n", old, op, cpu.sp, cpu.af, cpu.bc, cpu.de, cpu.hl, cpu.ix, cpu.iy);
		uint32_t sp0 = cpu.sp;
		st_op = op;
		for (uint32_t q = old; strict && (st_op & 0xDF) == 0xDD && (rd(&cpu, q + 1) & 0xFC) == 0xC0; ) st_op = rd(&cpu, q += 2);
		bool good = z380_step(&cpu, false);
		if (!good && strict && IN_XM && in_bios(old)) die("strict: undefined opcode in the BIOS at %06X", old);
		if (strict && IN_XM) strict_step(sp0);
		if (!good && !IN_XM) {
			cpu.pc = old;
			die("undefined opcode %02X %02X %02X %02X", op, rd(&cpu, (old + 1) & 0xFFFF), rd(&cpu, (old + 2) & 0xFFFF), rd(&cpu, (old + 3) & 0xFFFF));
		}
		if (op == 0x76 && !(cpu.z380.sr & X80_Z380_SR_IEF1)) die("HALT with interrupts off");
		if (op == 0x76 && !(vstat[0] & 0x80 && vreg[1] & 0x20)) instr += ipf - instr % ipf - 1;     /* to the next frame, unless the interrupt waits already */
		if (vstat[0] & 0x80 && vreg[1] & 0x20 && cpu.z380.sr & X80_Z380_SR_IEF1 && op != 0xFB) {
			if (op == 0x76) cpu.pc++;       /* leave the HALT */
			uint32_t back = cpu.pc;
			z380_exception_extint(&cpu, 0, 0, NULL);
			st_frame[cpu.sp & 0xFFFF] = back;
		}
	}
	fflush(stdout);
	if (snapf) fclose(snapf);
	if (strict) fprintf(stderr, "[strict: %ld instructions in Extended mode, %ld returns checked]\n", n_strict, n_frames);
	if (textfile) {
		fprintf(stderr, "[palette:");
		for (int c = 0; c < 16; c++) fprintf(stderr, " %02X%02X", pal[c][1], pal[c][0]);
		fprintf(stderr, "]\n");
		FILE *o = fopen(textfile, "w");
		if (!o) die("can't write %s", textfile);
		int width = vreg[1] & 0x10 ? 40 : 32;
		for (int k = 0; k < 24 * width; k++) {
			int ch = vram[(vreg[2] & 0x7F) << 10 | k];
			fputc(ch < 32 || ch > 126 ? '~' : ch, o);
			if (k % width == width - 1) fputc('\n', o);
		}
		fclose(o);
	}
	if (n_ffff_r || n_ffff_w)
		fprintf(stderr, "[linear xxFFFFh with page 3 in slot 3: %ld reads, %ld writes hit the sub-slot register]\n", n_ffff_r, n_ffff_w);
	fprintf(stderr, "[DOS files: %ld reads (%ld bytes), %ld writes (%ld bytes)]\n", n_frd, b_frd, n_fwr, b_fwr);
	if (vs_dirty)
		fprintf(stderr, "[vidsim: in the range %.2f s of instructions + %.2f s of VDP (%ld rows) over %ld frames]\n",
			vs_cpu / 1e6, vs_vdp / 1e6, vs_rows, vs_frames);
	if (prof_file) {
		if (!(f = fopen(prof_file, "wb"))) die("can't write %s", prof_file);
		fwrite(prof_pc, 4, 65536, f); fwrite(prof_ip, 4, 65536, f); fwrite(prof_cfa, 4, 65536, f);
		fwrite(prof_ovn, 4, 65536, f); fwrite(prof_ipd, 4, 65536, f);
		fclose(f);
	}
	if (ft_n) {
		long n = 0;
		for (i = 0; i < ft_n; i++) n += ft[i].calls;
		fprintf(stderr, "[fasttest: %ld calls checked, %ld differ, %ld memory differences skipped at timer ticks]\n", n, ft_bad, ft_ticked);
		fprintf(stderr, "  %-24s %8s %14s %10s %14s %10s\n", "word", "calls", "colon instr", "JP (HL)", "native instr", "JP (HL)");
		for (i = 0; i < ft_n; i++)
			if (ft[i].calls)
				fprintf(stderr, "  %-24s %8ld %14lld %10lld %14lld %10lld\n", ft[i].name, ft[i].calls, ft[i].ic, ft[i].dc, ft[i].in, ft[i].dn);
	}
	if (ktrace) { fclose(ktrace); fprintf(stderr, "[%lld dispatches traced]\n", k_n); }
	fprintf(stderr, "[VDP port writes: %lld data, %lld register (%.2f s at 9 us)]\n", n_vdp[0], n_vdp[1], (n_vdp[0] + n_vdp[1]) * 9e-6);
	if (vc_lo) fprintf(stderr, "[vramcheck: %ld picture frames checked, %ld with rows that differ, %ld rows; %ld text sends checked, %ld differ]\n",
		vc_frames, vc_bad_frames, vc_bad_rows, vc_tframes, vc_tbad);
	if (ramfile) { f = fopen(ramfile, "wb"); fwrite(ram, 1, MB4, f); fclose(f); }
	return exit_code;
}
