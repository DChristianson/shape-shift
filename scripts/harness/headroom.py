"""Min timer left (INTIM, 64-cycle units) when each wait loop is reached:
python3 headroom.py ROM SYM label [label...]  (same input script as equiv.py)"""
import os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine
rom, symf, labels = sys.argv[1], sys.argv[2], sys.argv[3:]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
want = {sym[l]: l for l in labels}
low = {l: (999, None) for l in labels}
gm = sym['game_mode'] - 0x80
fn = [0]
ost = vcs.step
prev = [0]
def step(cpu):
    entering = cpu.pc in want and not (0 <= prev[0] - cpu.pc <= 6)   # not from the loop's own branch
    prev[0] = cpu.pc
    if entering:
        l = want[cpu.pc]; v, exp = m.intim()
        left = -1 if exp else v
        if left < low[l][0]: low[l] = (left, (fn[0], m.ram[gm]))
    return ost(cpu)
vcs.step = step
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
for i, (s, f) in zip(range(int(6000)), inputs()):
    fn[0] = i
    if m.ram[gm] == 0 and i % 1000 == 500:
        for k in range(5): m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    m.run_frame()
for l in labels: print('%-24s min INTIM left %3s  (frame, mode) %s' % (l, low[l][0], low[l][1]))
