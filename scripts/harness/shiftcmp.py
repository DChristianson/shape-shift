"""Pixels of build B against build A moved down SHIFT lines (same inputs):
python3 shiftcmp.py A.a26 A.sym B.a26 B.sym SHIFT FRAMES"""
import os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png
def frames(rom, symf, n):
    sym = {}
    for l in open(symf):
        p = l.split()
        try: sym[p[0]] = int(p[1], 16)
        except: pass
    vcs.STATE.clear()
    m = Machine(open(rom,'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
    rng = random.Random(1)
    def inputs():
        for _ in range(230): yield 0xFF, False
        for _ in range(2): yield 0x7F, False       # right on the title: FIRST SHIFT
        for _ in range(8): yield 0xFF, False
        for _ in range(4): yield 0xFF, True
        for _ in range(4): yield 0xFF, False
        while True:
            k = rng.randint(1, 40); st = rng.choice([0xFF, 0xFF, 0x7F, 0xBF, 0xEF, 0xDF]); f = rng.random() < 0.45
            for _ in range(k): yield st, f
    gm = sym['game_mode'] - 0x80
    for i, (s, f) in zip(range(n), inputs()):
        if m.ram[gm] == 0 and i % 1000 == 500:
            for k in range(5): m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
        m.swcha = s; m.inpt4 = 0 if f else 0x80
        rows = render(m.run_frame())
        yield i, m.ram[gm], rows
A, As, B, Bs, SHIFT, N = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5]), int(sys.argv[6])
a = list(frames(A, As, N))
bad = {}
firsts = {}
for (i, mode, ra), (_, _, rb) in zip(a, frames(B, Bs, N)):
    if mode in (3, 4, 5): continue          # GM_STARTUP..GM_INTRO: the screens bank's, not shifted
    diffs = [L for L in range(38, 232) if L + SHIFT < len(rb) and ra[L] != rb[L + SHIFT]]
    if diffs:
        bad[mode] = bad.get(mode, 0) + 1
        if mode not in firsts:
            firsts[mode] = (i, [(L, [(x, ra[L][x], rb[L+SHIFT][x]) for x in range(160) if ra[L][x] != rb[L+SHIFT][x]][:4]) for L in diffs[:3]])
print('frames differing (by mode):', bad)
for k, v in firsts.items(): print(' mode', k, v)
