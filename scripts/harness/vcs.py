"""Minimal headless Atari 2600 harness: 6502 core (official opcodes), TIA
write log with line/cycle timing, RIOT timer, F6 and F4 bank switching, and
an approximate renderer. A library for the other scripts here (see README).
"""
import struct, sys, zlib

# ---------------------------------------------------------------- 6502 core
class CPU:
    def __init__(self, bus):
        self.bus = bus
        self.a = self.x = self.y = 0
        self.s = 0xFD
        self.c = self.z = self.i = self.d = self.v = self.n = 0
        self.pc = bus.read(0xFFFC) | (bus.read(0xFFFD) << 8)
        self.cyc = 0  # cycles of the current instruction

    def p(self):
        return (self.n << 7) | (self.v << 6) | 0x20 | (self.d << 3) | (self.i << 2) | (self.z << 1) | self.c

    def setp(self, v):
        self.n, self.v, self.d, self.i, self.z, self.c = (v >> 7) & 1, (v >> 6) & 1, (v >> 3) & 1, (v >> 2) & 1, (v >> 1) & 1, v & 1

    def nz(self, v):
        v &= 0xFF
        self.n = v >> 7
        self.z = int(v == 0)
        return v

    def rd(self, a):
        return self.bus.read(a & 0xFFFF)

    def push(self, v):
        self.bus.write(0x100 | self.s, v & 0xFF, 0)
        self.s = (self.s - 1) & 0xFF

    def pull(self):
        self.s = (self.s + 1) & 0xFF
        return self.bus.read(0x100 | self.s)

    def fetch(self):
        v = self.rd(self.pc)
        self.pc = (self.pc + 1) & 0xFFFF
        return v

    def fetch16(self):
        lo = self.fetch()
        return lo | (self.fetch() << 8)

    # addressing: returns address, page-crossed flag
    def addr(self, mode):
        if mode == 'zp':
            return self.fetch(), 0
        if mode == 'zpx':
            return (self.fetch() + self.x) & 0xFF, 0
        if mode == 'zpy':
            return (self.fetch() + self.y) & 0xFF, 0
        if mode == 'abs':
            return self.fetch16(), 0
        if mode == 'abx':
            b = self.fetch16()
            a = (b + self.x) & 0xFFFF
            return a, int((a & 0xFF00) != (b & 0xFF00))
        if mode == 'aby':
            b = self.fetch16()
            a = (b + self.y) & 0xFFFF
            return a, int((a & 0xFF00) != (b & 0xFF00))
        if mode == 'izx':
            z = (self.fetch() + self.x) & 0xFF
            return self.rd(z) | (self.rd((z + 1) & 0xFF) << 8), 0
        if mode == 'izy':
            z = self.fetch()
            b = self.rd(z) | (self.rd((z + 1) & 0xFF) << 8)
            a = (b + self.y) & 0xFFFF
            return a, int((a & 0xFF00) != (b & 0xFF00))
        raise ValueError(mode)


OPS = {}
def op(code, name, mode, cyc, pagepen=False):
    OPS[code] = (name, mode, cyc, pagepen)

for base, name in ((0x00, 'ORA'), (0x20, 'AND'), (0x40, 'EOR'), (0x60, 'ADC'), (0xC0, 'CMP'), (0xE0, 'SBC'), (0xA0, 'LDA')):
    op(base + 0x09, name, 'imm', 2); op(base + 0x05, name, 'zp', 3); op(base + 0x15, name, 'zpx', 4)
    op(base + 0x0D, name, 'abs', 4); op(base + 0x1D, name, 'abx', 4, True); op(base + 0x19, name, 'aby', 4, True)
    op(base + 0x01, name, 'izx', 6); op(base + 0x11, name, 'izy', 5, True)
op(0x85, 'STA', 'zp', 3); op(0x95, 'STA', 'zpx', 4); op(0x8D, 'STA', 'abs', 4); op(0x9D, 'STA', 'abx', 5)
op(0x99, 'STA', 'aby', 5); op(0x81, 'STA', 'izx', 6); op(0x91, 'STA', 'izy', 6)
op(0xA2, 'LDX', 'imm', 2); op(0xA6, 'LDX', 'zp', 3); op(0xB6, 'LDX', 'zpy', 4); op(0xAE, 'LDX', 'abs', 4); op(0xBE, 'LDX', 'aby', 4, True)
op(0xA0, 'LDY', 'imm', 2); op(0xA4, 'LDY', 'zp', 3); op(0xB4, 'LDY', 'zpx', 4); op(0xAC, 'LDY', 'abs', 4); op(0xBC, 'LDY', 'abx', 4, True)
op(0x86, 'STX', 'zp', 3); op(0x96, 'STX', 'zpy', 4); op(0x8E, 'STX', 'abs', 4)
op(0x84, 'STY', 'zp', 3); op(0x94, 'STY', 'zpx', 4); op(0x8C, 'STY', 'abs', 4)
op(0xE0, 'CPX', 'imm', 2); op(0xE4, 'CPX', 'zp', 3); op(0xEC, 'CPX', 'abs', 4)
op(0xC0, 'CPY', 'imm', 2); op(0xC4, 'CPY', 'zp', 3); op(0xCC, 'CPY', 'abs', 4)
op(0x24, 'BIT', 'zp', 3); op(0x2C, 'BIT', 'abs', 4)
for base, name in ((0x00, 'ASL'), (0x20, 'ROL'), (0x40, 'LSR'), (0x60, 'ROR')):
    op(base + 0x0A, name, 'acc', 2); op(base + 0x06, name, 'zp', 5); op(base + 0x16, name, 'zpx', 6)
    op(base + 0x0E, name, 'abs', 6); op(base + 0x1E, name, 'abx', 7)
op(0xE6, 'INC', 'zp', 5); op(0xF6, 'INC', 'zpx', 6); op(0xEE, 'INC', 'abs', 6); op(0xFE, 'INC', 'abx', 7)
op(0xC6, 'DEC', 'zp', 5); op(0xD6, 'DEC', 'zpx', 6); op(0xCE, 'DEC', 'abs', 6); op(0xDE, 'DEC', 'abx', 7)
for code, name in ((0x10, 'BPL'), (0x30, 'BMI'), (0x50, 'BVC'), (0x70, 'BVS'), (0x90, 'BCC'), (0xB0, 'BCS'), (0xD0, 'BNE'), (0xF0, 'BEQ')):
    op(code, name, 'rel', 2)
for code, name in ((0xAA, 'TAX'), (0x8A, 'TXA'), (0xA8, 'TAY'), (0x98, 'TYA'), (0xBA, 'TSX'), (0x9A, 'TXS'), (0xE8, 'INX'), (0xCA, 'DEX'),
                   (0xC8, 'INY'), (0x88, 'DEY'), (0x18, 'CLC'), (0x38, 'SEC'), (0x58, 'CLI'), (0x78, 'SEI'), (0xB8, 'CLV'), (0xD8, 'CLD'),
                   (0xF8, 'SED'), (0xEA, 'NOP')):
    op(code, name, 'imp', 2)
op(0x48, 'PHA', 'imp', 3); op(0x08, 'PHP', 'imp', 3); op(0x68, 'PLA', 'imp', 4); op(0x28, 'PLP', 'imp', 4)
op(0x4C, 'JMP', 'abs', 3); op(0x6C, 'JMP', 'ind', 5); op(0x20, 'JSR', 'abs', 6); op(0x60, 'RTS', 'imp', 6); op(0x40, 'RTI', 'imp', 6)
op(0x00, 'BRK', 'imp', 7)
op(0xAB, 'LXA', 'imm', 2)  # CLEAN_START's lxa #0


def step(cpu):
    """Execute one instruction. Returns (cycles, write) where write is
    (addr, value) of a bus write made on the instruction's last cycle."""
    pc0 = cpu.pc
    code = cpu.fetch()
    if code not in OPS:
        raise RuntimeError(f'illegal opcode {code:02x} at {pc0:04x}')
    name, mode, cyc, pagepen = OPS[code]
    writes = []
    def wr(a, v):
        writes.append((a, v & 0xFF))
    if mode == 'imm':
        val = cpu.fetch(); a = None
    elif mode in ('imp', 'acc'):
        a = None; val = cpu.a
    elif mode == 'rel':
        off = cpu.fetch(); off = off - 256 if off & 0x80 else off
        cond = {'BPL': not cpu.n, 'BMI': cpu.n, 'BVC': not cpu.v, 'BVS': cpu.v, 'BCC': not cpu.c, 'BCS': cpu.c,
                'BNE': not cpu.z, 'BEQ': cpu.z}[name]
        if cond:
            t = (cpu.pc + off) & 0xFFFF
            cyc += 1 + int((t & 0xFF00) != (cpu.pc & 0xFF00))
            cpu.pc = t
        return cyc, writes
    elif mode == 'ind':
        p = cpu.fetch16()
        cpu.pc = cpu.rd(p) | (cpu.rd((p & 0xFF00) | ((p + 1) & 0xFF)) << 8)
        return cyc, writes
    else:
        a, crossed = cpu.addr(mode)
        if pagepen and crossed:
            cyc += 1
        val = None
        if name not in ('STA', 'STX', 'STY', 'JMP', 'JSR'):
            val = cpu.rd(a)

    if name == 'LDA': cpu.a = cpu.nz(val)
    elif name == 'LDX': cpu.x = cpu.nz(val)
    elif name == 'LDY': cpu.y = cpu.nz(val)
    elif name == 'STA': wr(a, cpu.a)
    elif name == 'STX': wr(a, cpu.x)
    elif name == 'STY': wr(a, cpu.y)
    elif name == 'ORA': cpu.a = cpu.nz(cpu.a | val)
    elif name == 'AND': cpu.a = cpu.nz(cpu.a & val)
    elif name == 'EOR': cpu.a = cpu.nz(cpu.a ^ val)
    elif name == 'ADC':
        assert not cpu.d, 'decimal mode'
        r = cpu.a + val + cpu.c
        cpu.v = int((~(cpu.a ^ val) & (cpu.a ^ r) & 0x80) != 0)
        cpu.c = int(r > 0xFF); cpu.a = cpu.nz(r)
    elif name == 'SBC':
        assert not cpu.d, 'decimal mode'
        r = cpu.a - val - (1 - cpu.c)
        cpu.v = int(((cpu.a ^ val) & (cpu.a ^ r) & 0x80) != 0)
        cpu.c = int(r >= 0); cpu.a = cpu.nz(r)
    elif name in ('CMP', 'CPX', 'CPY'):
        reg = {'CMP': cpu.a, 'CPX': cpu.x, 'CPY': cpu.y}[name]
        r = reg - val; cpu.c = int(r >= 0); cpu.nz(r)
    elif name == 'BIT':
        cpu.z = int((cpu.a & val) == 0); cpu.n = (val >> 7) & 1; cpu.v = (val >> 6) & 1
    elif name in ('ASL', 'ROL', 'LSR', 'ROR', 'INC', 'DEC'):
        if name == 'ASL': cpu.c = val >> 7; r = (val << 1) & 0xFF
        elif name == 'ROL': r = ((val << 1) | cpu.c) & 0xFF; cpu.c = val >> 7
        elif name == 'LSR': cpu.c = val & 1; r = val >> 1
        elif name == 'ROR': r = (val >> 1) | (cpu.c << 7); cpu.c = val & 1
        elif name == 'INC': r = (val + 1) & 0xFF
        else: r = (val - 1) & 0xFF
        cpu.nz(r)
        if mode == 'acc': cpu.a = r
        else: wr(a, r)
    elif name == 'TAX': cpu.x = cpu.nz(cpu.a)
    elif name == 'TXA': cpu.a = cpu.nz(cpu.x)
    elif name == 'TAY': cpu.y = cpu.nz(cpu.a)
    elif name == 'TYA': cpu.a = cpu.nz(cpu.y)
    elif name == 'TSX': cpu.x = cpu.nz(cpu.s)
    elif name == 'TXS': cpu.s = cpu.x
    elif name == 'INX': cpu.x = cpu.nz(cpu.x + 1)
    elif name == 'DEX': cpu.x = cpu.nz(cpu.x - 1)
    elif name == 'INY': cpu.y = cpu.nz(cpu.y + 1)
    elif name == 'DEY': cpu.y = cpu.nz(cpu.y - 1)
    elif name == 'CLC': cpu.c = 0
    elif name == 'SEC': cpu.c = 1
    elif name == 'CLI': cpu.i = 0
    elif name == 'SEI': cpu.i = 1
    elif name == 'CLV': cpu.v = 0
    elif name == 'CLD': cpu.d = 0
    elif name == 'SED': cpu.d = 1
    elif name == 'NOP': pass
    elif name == 'LXA': cpu.a = cpu.x = cpu.nz(val)
    elif name == 'PHA': cpu.push(cpu.a)
    elif name == 'PHP': wr(0x100 | cpu.s, cpu.p() | 0x10); cpu.s = (cpu.s - 1) & 0xFF
    elif name == 'PLA': cpu.a = cpu.nz(cpu.pull())
    elif name == 'PLP': cpu.setp(cpu.pull())
    elif name == 'JMP': cpu.pc = a
    elif name == 'JSR':
        r = (cpu.pc - 1) & 0xFFFF
        cpu.push(r >> 8); cpu.push(r)
        cpu.pc = a
    elif name == 'RTS':
        lo = cpu.pull(); hi = cpu.pull()
        cpu.pc = ((hi << 8) | lo) + 1 & 0xFFFF
    else:
        raise RuntimeError(f'unhandled {name} at {pc0:04x}')
    return cyc, writes


# ---------------------------------------------------------------- machine
TIA_W = {0x00: 'VSYNC', 0x01: 'VBLANK', 0x02: 'WSYNC', 0x03: 'RSYNC', 0x04: 'NUSIZ0', 0x05: 'NUSIZ1', 0x06: 'COLUP0',
         0x07: 'COLUP1', 0x08: 'COLUPF', 0x09: 'COLUBK', 0x0A: 'CTRLPF', 0x0B: 'REFP0', 0x0C: 'REFP1', 0x0D: 'PF0',
         0x0E: 'PF1', 0x0F: 'PF2', 0x10: 'RESP0', 0x11: 'RESP1', 0x12: 'RESM0', 0x13: 'RESM1', 0x14: 'RESBL',
         0x15: 'AUDC0', 0x16: 'AUDC1', 0x17: 'AUDF0', 0x18: 'AUDF1', 0x19: 'AUDV0', 0x1A: 'AUDV1', 0x1B: 'GRP0',
         0x1C: 'GRP1', 0x1D: 'ENAM0', 0x1E: 'ENAM1', 0x1F: 'ENABL', 0x20: 'HMP0', 0x21: 'HMP1', 0x22: 'HMM0',
         0x23: 'HMM1', 0x24: 'HMBL', 0x25: 'VDELP0', 0x26: 'VDELP1', 0x27: 'VDELBL', 0x28: 'RESMP0', 0x29: 'RESMP1',
         0x2A: 'HMOVE', 0x2B: 'HMCLR', 0x2C: 'CXCLR'}


class Machine:
    def __init__(self, rom, bank=0):
        # 4K, F6 (16K: hotspots $FF6-$FF9) or F4 (32K: $FF4-$FFB)
        self.nbanks = len(rom) // 4096
        assert self.nbanks in (1, 4, 8) and len(rom) == self.nbanks * 4096
        self.hot = {1: None, 4: 0xFF6, 8: 0xFF4}[self.nbanks]
        self.rom = rom
        self.f6 = self.nbanks == 4
        self.bank = bank if self.hot is not None else 0
        self.bank_log = []
        self.ram = bytearray(128)
        self.clk = 0               # CPU cycles since power on
        self.timer = 0
        self.timer_div = 1024
        self.timer_set_clk = 0
        self.timer_expired_reads = []
        self.swcha = 0xFF
        self.swchb = 0xFF
        self.inpt4 = 0x80
        self.writes = []           # (clk, reg, value) this frame
        self.frames = []
        self.cpu = CPU(self)
        self.wsync_pending = False
        self.timer_log = []        # cycle of every timer write

    # timer: INTIM counts down every timer_div cycles from the set value,
    # then every cycle after passing 0
    def intim(self):
        # RIOT: the written value is decremented on the next cycle, then
        # every timer_div cycles; past 0 it counts down every cycle
        el = self.clk - self.timer_set_clk
        if el < 1:
            return self.timer & 0xFF, False
        ticks = (el - 1) // self.timer_div + 1
        if ticks <= self.timer:
            return (self.timer - ticks) & 0xFF, False
        past = el - 1 - self.timer * self.timer_div
        return (0xFF - past) & 0xFF, True

    def read(self, a):
        a &= 0x1FFF
        if a & 0x1000:
            o = a & 0xFFF
            if self.hot is not None and self.hot <= o < self.hot + self.nbanks:
                self.bank = o - self.hot
            return self.rom[self.bank * 4096 + o]
        if a & 0x80 and not a & 0x200:
            return self.ram[a & 0x7F]
        if a & 0x280 == 0x280:
            r = a & 0x7
            if r == 0: return self.swcha
            if r == 2: return self.swchb
            if r in (4, 6):
                v, expired = self.intim()
                return v
            return 0
        if not a & 0x80:
            r = a & 0x0F
            if r == 0x0C: return self.inpt4
            return 0
        return 0

    def write(self, a, v, when):
        a &= 0x1FFF
        if a & 0x1000:
            o = a & 0xFFF
            if self.hot is not None and self.hot <= o < self.hot + self.nbanks:
                self.bank = o - self.hot
            return
        if a & 0x80 and not a & 0x200:
            self.ram[a & 0x7F] = v
            return
        if a & 0x280 == 0x280:
            r = a & 0x1F
            if r in (0x14, 0x15, 0x16, 0x17):
                self.timer = v
                self.timer_div = {0x14: 1, 0x15: 8, 0x16: 64, 0x17: 1024}[r]
                self.timer_set_clk = when
                self.timer_log.append(when)
            return
        if not a & 0x80:
            self.writes.append((when, a & 0x3F, v))

    def run_frame(self, max_cycles=200000):
        """Run until VSYNC turns off after being on. Returns the frame's writes."""
        start = self.clk
        vsync_on = False
        frame_writes = []
        while self.clk - start < max_cycles:
            cyc, writes = step(self.cpu)
            end = self.clk + cyc
            for a, v in writes:
                self.write(a, v, end)
            self.clk = end
            done = False
            for when, reg, v in self.writes:
                frame_writes.append((when, reg, v))
                if reg == 0x02:  # WSYNC: to the start of the next line
                    self.clk = ((when - 1) // 76 + 1) * 76
                elif reg == 0x00:
                    if v & 2:
                        vsync_on = True
                    elif vsync_on:
                        done = True
            self.writes = []
            if done:
                return frame_writes
        raise RuntimeError('frame did not end')


# ---------------------------------------------------------------- render
# Stella-like NTSC hues at luminance 0; brightness added per luminance step
NTSC_BASE = [0x000000, 0x444400, 0x702800, 0x841800, 0x880000, 0x78005c, 0x480078, 0x140084,
             0x000088, 0x00187c, 0x002c5c, 0x003c2c, 0x003c00, 0x143800, 0x2c3000, 0x442800]
def ntsc_rgb(c):
    hue, lum = (c >> 4) & 15, (c >> 1) & 7
    b = NTSC_BASE[hue]
    add = lum * 26 + (0x40 if hue == 0 and lum else 0)
    return tuple(min(255, ((b >> sh) & 255) + add) for sh in (16, 8, 0))


STATE = {}
# The title (up by frame 150) picks where a new game starts: TUTORIAL, the
# default, or FIRST SHIFT with left or right. Scripts that press fire every
# 200 frames take SWCHA from title_stick(i) to press right at frames 190-191
# and start at shift 1 (the tutorial keeps the tank full and its aids on);
# a fire press at 240 uses title_stick(i - 40).
def title_stick(i):
    return 0x7F if 190 <= i < 192 else 0xFF


def render(frame_writes, first_line=None, lines=None):
    """Approximate TIA render; TIA state carries over between calls, so feed
    every frame in order. Returns rows of colour values."""
    regs = STATE.setdefault('regs', {k: 0 for k in TIA_W.values()})
    pos = STATE.setdefault('pos', {'P0': 0, 'P1': 0, 'M0': 0, 'M1': 0, 'BL': 0})
    hm_names = {'P0': 'HMP0', 'P1': 'HMP1', 'M0': 'HMM0', 'M1': 'HMM1', 'BL': 'HMBL'}
    rows = []
    t0 = frame_writes[0][0] // 76 * 76
    # bucket writes by color clock from frame start
    events = sorted(((w - t0) * 3, TIA_W.get(r, '?'), v) for w, r, v in frame_writes)
    vblank_on = True
    vsync_line = None
    ei = 0
    total_lines = (frame_writes[-1][0] - t0) // 76 + 1
    hmove_lines = set()
    for line in range(total_lines):
        row = []
        base = line * 228
        hmove_blank = False
        for cc in range(228):
            t = base + cc
            while ei < len(events) and events[ei][0] <= t:
                _, name, v = events[ei]; ei += 1
                regs[name] = v
                x = cc - 68
                if name.startswith('RES') and name[3:] in pos:
                    o = name[3:]
                    off = 5 if o.startswith('P') else 4
                    pos[o] = (x + off) % 160 if x >= 0 else (3 if o.startswith('P') else 2)
                elif name == 'HMOVE':
                    # real TIA: an extra clock every 4 colour clocks while the
                    # count hasn't reached the object's HMxx ^ 8; an HMxx write
                    # during the move changes the target (past it: all 15)
                    hm_writes = [(et, en, ev) for et, en, ev in events[ei:]
                                 if et <= t + 64 and (en in hm_names.values() or en == 'HMCLR')]
                    for o, h in hm_names.items():
                        val = regs[h]
                        pulses = 0
                        for k in range(15):
                            for et, en, ev in hm_writes:
                                if en == h and et <= t + 4 * k + 4:
                                    val = ev
                                elif en == 'HMCLR' and et <= t + 4 * k + 4:
                                    val = 0
                            if ((val >> 4) ^ 8) == k:
                                break
                            pulses += 1
                        pos[o] = (pos[o] - (pulses - 8)) % 160
                    if cc < 24:
                        hmove_blank = True
                        hmove_lines.add(line)
                elif name == 'HMCLR':
                    for h in hm_names.values():
                        regs[h] = 0
                elif name == 'VBLANK':
                    vblank_on = bool(v & 2)
                if name == 'GRP0':
                    STATE['old1'] = regs.get('_new1', 0); regs['_new0'] = v
                elif name == 'GRP1':
                    STATE['old0'] = regs.get('_new0', 0); regs['_new1'] = v
            if cc < 68:
                continue
            x = cc - 68
            if vblank_on or (hmove_blank and x < 8):
                row.append(0x00); continue
            # playfield
            pi = x // 4
            ref = regs['CTRLPF'] & 1
            if pi >= 20:
                pi = 39 - pi if ref else pi - 20
            if pi < 4: pf = (regs['PF0'] >> (4 + pi)) & 1
            elif pi < 12: pf = (regs['PF1'] >> (11 - pi)) & 1
            else: pf = (regs['PF2'] >> (pi - 12)) & 1
            bl_w = 1 << ((regs['CTRLPF'] >> 4) & 3)
            bl = (regs['ENABL'] & 2) and 0 <= (x - pos['BL']) % 160 < bl_w
            COPIES = {0: (0,), 1: (0, 16), 2: (0, 32), 3: (0, 16, 32), 4: (0, 64),
                      5: (0,), 6: (0, 32, 64), 7: (0,)}
            def player(n):
                ns = regs['NUSIZ%d' % n] & 7
                sz = {5: 2, 7: 4}.get(ns, 1)
                g = STATE.get('old%d' % n, 0) if regs['VDELP%d' % n] & 1 else regs['GRP%d' % n]
                for c in COPIES[ns]:
                    d = (x - pos['P%d' % n] - c) % 160
                    if d < 8 * sz and (g >> (7 - d // sz)) & 1:
                        return True
                return False
            def missile(n):
                w = 1 << ((regs['NUSIZ%d' % n] >> 4) & 3)
                if not regs['ENAM%d' % n] & 2: return False
                return any((x - pos['M%d' % n] - c) % 160 < w for c in COPIES[regs['NUSIZ%d' % n] & 7])
            c = regs['COLUBK']
            if bl: c = regs['COLUPF']
            elif pf: c = (regs['COLUP0'] if x < 80 else regs['COLUP1']) if regs['CTRLPF'] & 2 else regs['COLUPF']
            # CTRLPF bit 2: the playfield and ball over the players and missiles
            if not (regs['CTRLPF'] & 4 and (pf or bl)):
                if player(1) or missile(1): c = regs['COLUP1']
                if player(0) or missile(0): c = regs['COLUP0']
            row.append(c)
        rows.append(row)
        STATE.setdefault('bl', []).append((line, pos['BL'], regs['ENABL'] & 2))
    return rows


def write_png(path, rows, scale=2):
    h = len(rows); w = 160
    raw = bytearray()
    for row in rows:
        line = bytearray([0])
        for c in (row if len(row) == 160 else [0] * 160):
            r, g, b = ntsc_rgb(c)
            line += bytes((r, g, b)) * scale
        for _ in range(1):
            raw += line
    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w * scale, h, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw))) + chunk(b'IEND', b'')
    open(path, 'wb').write(png)
