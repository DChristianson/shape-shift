"""Play with random input and trace every frame; optionally force modes.

    python3 trace.py ROM SYM [--frames N] [--force FRAME:MODE:TIMER[:LEVEL]]
        [--png N ...] [--png-dir DIR] [--label NAME ...]

Input: start, then random stick and fire runs; every 700 frames, at 650, the
grid is set to the target (a win). One line per frame on stdout: frame,
game_mode, lines, level & 7, move_t, board_x, board_y, shape_rot,
shape_rot_dir, rail_hue, power_level, power_head, board_color, tank_dry,
SWCHA, fire. On stderr: the lowest stack pointer and, for each --label (a
wait loop: waitOnOverscan, waitOnVBlank, 0._pour_vblank_wait...), the least
INTIM left on reaching it, by mode.
"""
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
        k = rng.randint(1, 30); st = rng.choice([0xFF, 0xFF, 0xFF, 0x7F, 0xBF, 0xEF, 0xDF, 0xEF, 0xDF]); f = rng.random() < 0.45
        for _ in range(k): yield st, f
last = None
for i, (s, f) in zip(range(a.frames), inputs()):
    fn[0] = i
    if i in forces:
        v = forces[i]
        m.ram[gm] = v[0]
        m.ram[sym['mode_timer'] - 0x80] = v[1]
        if len(v) > 2: m.ram[sym['level_counter'] - 0x80] = v[2]
    if m.ram[gm] == 0 and i % 700 == 650:   # force a win: grid = target
        for k in range(5):
            m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    w = m.run_frame()
    rows = render(w) if a.png else None
    lines = (w[-1][0] - last) / 76 if last is not None else 0
    last = w[-1][0]
    h = ''
    r = lambda n: m.ram[sym[n]-0x80]; sg = lambda v: (v ^ 0x80) - 0x80
    print(i, m.ram[gm], lines, r("level_counter") & 7, r("move_t"), sg(r("board_x")), sg(r("board_y")), r("shape_rot"), r("shape_rot_dir"), r("rail_hue"), r("power_level"), r("power_head"), r("board_color"), r("tank_dry"), s, int(f))
    if i in pngs:
        write_png('%s/f%05d.png' % (a.png_dir, i), rows, a.scale)
print('# lowest stack pointer', hex(low_s[0]), file=sys.stderr)
for (l, mode), (v, f) in sorted(low.items()):
    print('# %-24s mode %2d  min INTIM left %3d  (frame %d)' % (l, mode, v, f), file=sys.stderr)
