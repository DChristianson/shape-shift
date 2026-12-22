"""Force a mode partway through the usual input script and watch it: for the
text screens (bank 5), which nothing starts yet but which any transition
could. python3 text_force.py ROM SYM [--frames N]
    [--force FRAME:MODE:TIMER[:LEVEL]] ...   set game_mode, mode_timer (and
                                             level_counter) before that frame
    [--png N ...] [--png-dir DIR] [--scale S]
    [--label NAME ...]                       wait loops: least INTIM left on
                                             reaching each, by mode
One line per frame as pixtrace.py's (index, mode, lines, pixel hash), then
the lowest stack pointer and each label's headroom per mode, on stderr."""
import os, sys, hashlib, random, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--frames', type=int, default=1000)
ap.add_argument('--force', action='append', default=[])
ap.add_argument('--png', action='append', default=[])
ap.add_argument('--png-dir', default='.')
ap.add_argument('--scale', type=int, default=2)
ap.add_argument('--label', action='append', default=[])
a = ap.parse_args()
sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
forces = {}
for f in a.force:
    p = [int(x, 0) for x in f.split(':')]
    forces[p[0]] = p[1:]
pngs = set(int(x) for x in a.png)
m = Machine(open(a.rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
gm = sym['game_mode'] - 0x80

want = {sym[l]: l for l in a.label}
low = {}
low_s = [0xFF]
fn = [0]
prev = [0]
ost = vcs.step
def step(cpu):
    if cpu.pc in want and not (0 <= prev[0] - cpu.pc <= 6):
        v, exp = m.intim()
        key = (want[cpu.pc], m.ram[gm])
        left = -1 if exp else v
        if left < low.get(key, (999,))[0]: low[key] = (left, fn[0])
    prev[0] = cpu.pc
    r = ost(cpu)
    if fn[0] > 2: low_s[0] = min(low_s[0], cpu.s)
    return r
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
last = None
for i, (s, f) in zip(range(a.frames), inputs()):
    fn[0] = i
    if i in forces:
        v = forces[i]
        m.ram[gm] = v[0]
        m.ram[sym['mode_timer'] - 0x80] = v[1]
        if len(v) > 2: m.ram[sym['level_counter'] - 0x80] = v[2]
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    w = m.run_frame()
    rows = render(w)
    lines = (w[-1][0] - last) / 76 if last is not None else 0
    last = w[-1][0]
    h = hashlib.sha1(repr(rows).encode()).hexdigest()[:12]
    print(i, m.ram[gm], lines, h)
    if i in pngs:
        write_png('%s/f%05d.png' % (a.png_dir, i), rows, a.scale)
print('# lowest stack pointer', hex(low_s[0]), file=sys.stderr)
for (l, mode), (v, f) in sorted(low.items()):
    print('# %-24s mode %2d  min INTIM left %3d  (frame %d)' % (l, mode, v, f), file=sys.stderr)
