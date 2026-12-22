"""Force a board transition from a play frame and watch it (stream D's
exits, but any GM_ works):

    python3 exit_force.py ROM SYM --mode 13 --frames 96 [--at 900]
        [--color 0xb3] [--poke name=value ...] [--png 0,10,20 --png-dir DIR]
        [--run 400] [--quiet]

Runs equiv.py's input script up to the first play frame (game_mode 0) at or
after --at, then pokes game_mode, mode_timer (--frames: the mode's
FAR_FRAMES) and board_color, and any --poke (once), and runs --run frames
more. One line per frame from the poke: index from it, game_mode,
mode_timer, lines (VSYNC to VSYNC), board_x, board_y, board_color,
tank_dry, timer left at waitOnVBlank and waitOnOverscan (64-cycle units,
-1: ran long), the pixel hash. --png saves frames (counted from the poke).
Ends with the lowest stack pointer, the least timer left per mode, and
frames not 262 lines."""
import os, sys, hashlib, random, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--mode', type=int, required=True)
ap.add_argument('--frames', type=int, required=True)
ap.add_argument('--at', type=int, default=900)
ap.add_argument('--color', type=lambda x: int(x, 0), default=None)
ap.add_argument('--poke', action='append', default=[])
ap.add_argument('--run', type=int, default=400)
ap.add_argument('--png', default='')
ap.add_argument('--png-dir', default='.')
ap.add_argument('--quiet', action='store_true')
ap.add_argument('--sheet', default='')   # also all --png frames side by side, in one PNG
a = ap.parse_args()

sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
def ram(n):   # a name, name+offset, or an address
    b, _, o = n.partition('+')
    return (sym[b] if b in sym else int(b, 0)) + (int(o, 0) if o else 0) - 0x80
m = Machine(open(a.rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
pngs = set(int(x) for x in a.png.split(',') if x)

waits = {sym['waitOnVBlank']: 'vb', sym['waitOnOverscan']: 'os'}
left = {}
low_s = [0xFF]
counting = [False]
prev = [0]
ost = vcs.step
def step(cpu):
    if cpu.pc in waits and not (0 <= prev[0] - cpu.pc <= 6):
        v, exp = m.intim()
        left[waits[cpu.pc]] = -1 if exp else v
    prev[0] = cpu.pc
    if counting[0]: low_s[0] = min(low_s[0], cpu.s)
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

gm = ram('game_mode')
poked = None
prev_end = None
least = {}
sheet = []
long_frames = []
for i, (s, f) in enumerate(inputs()):
    if poked is None and i >= a.at and m.ram[gm] == 0:
        poked = i
        m.ram[gm] = a.mode
        m.ram[ram('mode_timer')] = a.frames
        if a.color is not None: m.ram[ram('board_color')] = a.color
        for p in a.poke:
            n, v = p.split('=')
            m.ram[ram(n)] = int(v, 0) & 0xFF
        counting[0] = True
    if poked is not None and i - poked >= a.run: break
    mode = m.ram[gm]
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    left.clear()
    w = m.run_frame()
    end = w[-1][0]
    lines = (end - prev_end) / 76 if prev_end is not None else 0
    prev_end = end
    if poked is None: continue
    k = i - poked
    if lines != 262: long_frames.append((k, mode, lines))
    for key, v in left.items():
        lm = least.setdefault((mode, key), (999, None))
        if v < lm[0]: least[(mode, key)] = (v, k)
    rows = render(w)
    h = hashlib.sha1(repr(rows).encode()).hexdigest()[:12]
    if not a.quiet:
        sb = lambda n: (m.ram[ram(n)] ^ 0x80) - 0x80
        print(k, mode, m.ram[ram('mode_timer')], lines, sb('board_x'), sb('board_y'),
              hex(m.ram[ram('board_color')]), m.ram[ram('tank_dry')],
              left.get('vb'), left.get('os'), h)
    if k in pngs:
        write_png('%s/f%04d_m%d.png' % (a.png_dir, k, mode), rows, 2)
        sheet.append(rows)
print('# poked at frame', poked, 'lowest stack pointer', hex(low_s[0]))
for (mode, key), (v, k) in sorted(least.items()):
    print('# mode %2d %s least timer left %3s (frame %s)' % (mode, key, v, k))
print('# frames not 262 lines:', long_frames[:20], len(long_frames))
if a.sheet and sheet:
    import struct, zlib
    h = max(len(r) for r in sheet); cols = 6
    grid = [sheet[i:i + cols] for i in range(0, len(sheet), cols)]
    raw = bytearray()
    for band in grid:
        for y in range(h):
            line = bytearray([0])
            for j in range(cols):
                rows = band[j] if j < len(band) else []
                row = rows[y] if y < len(rows) and len(rows[y]) == 160 else [0] * 160
                for c in row: line += bytes(vcs.ntsc_rgb(c))
                line += bytes((255, 0, 255)) * 2
            raw += line
    W = cols * 162
    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)
    open(a.sheet, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, h * len(grid), 8, 2, 0, 0, 0))
        + chunk(b'IDAT', zlib.compress(bytes(raw))) + chunk(b'IEND', b''))
