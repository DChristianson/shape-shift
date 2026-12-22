"""Render every frame and fingerprint its pixels (same input script as
equiv.py): python3 pixtrace.py ROM SYM [--frames N] [--poke name=val@from-to ...]
             [--png-every N --png-dir DIR]"""
import os, sys, hashlib, random, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png
ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--frames', type=int, default=6000)
ap.add_argument('--poke', action='append', default=[])   # name=value (every play frame)
ap.add_argument('--png', action='append', default=[])    # frame numbers to save
ap.add_argument('--png-dir', default='.')
ap.add_argument('--png-auto', action='store_true')       # first play frame per rotation step, and melting
a = ap.parse_args()
sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
pokes = []
for p in a.poke:
    n, v = p.split('=')
    pokes.append((sym[n] - 0x80, int(v, 0) & 0xFF))
pngs = set(int(x) for x in a.png)
m = Machine(open(a.rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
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
prev = None
saved = set()
for i, (s, f) in zip(range(a.frames), inputs()):
    if m.ram[gm] == 0 and i % 1000 == 500:
        for k in range(5): m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
    for addr, v in pokes: m.ram[addr] = v
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    w = m.run_frame()
    rows = render(w)
    lines = (w[-1][0] - prev) / 76 if prev is not None else 0
    prev = w[-1][0]
    h = hashlib.sha1(repr(rows).encode()).hexdigest()[:12]
    print(i, m.ram[gm], m.ram[sym['shape_rot'] - 0x80], lines, h)
    if i in pngs:
        write_png('%s/f%05d.png' % (a.png_dir, i), rows, 2)
    if a.png_auto and m.ram[gm] == 0:
        rot = m.ram[sym['shape_rot'] - 0x80] >> 2
        fire = m.ram[sym['player_fire'] - 0x80]
        key = 'rot%d' % rot if rot else ('melt' if fire > 40 and m.ram[sym['target_row'] - 0x80] < 5 else None)
        if key and key not in saved:
            saved.add(key); write_png('%s/%s_f%05d.png' % (a.png_dir, key, i), rows, 2)
