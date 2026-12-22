"""Run a ROM headless on a fixed input script and fingerprint every frame.

    python3 equiv.py ROM SYM [--start-bank N] [--frames N] [--seed N] > trace

Each output line is one frame: index, game_mode, lines (VSYNC to VSYNC),
then a hash of the frame's TIA writes as (cycle in frame, register, value).
Two builds that draw and time every frame the same give identical traces.
Also reports the lowest stack pointer seen after power on."""
import os, sys, hashlib, random, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--start-bank', type=int, default=0)
ap.add_argument('--frames', type=int, default=4000)
ap.add_argument('--seed', type=int, default=1)
ap.add_argument('--ramwatch', default='')   # hex range lo-hi: report writes there
# --visible: fingerprint what the frame shows, not when vblank code ran:
# writes from VBLANK off to the frame's last timer write (overscan's, which
# starts it; timed from VBLANK off), and outside them
# only each register's last value, the in-line cycle of each RESxx, and the
# HMxx values at each HMOVE
ap.add_argument('--visible', action='store_true')
a = ap.parse_args()

sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(a.rom, 'rb').read(), bank=a.start_bank)
m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)

low_s = [0xFF]
watch = None
if a.ramwatch:
    lo, hi = (int(x, 16) for x in a.ramwatch.split('-'))
    watch = (lo, hi, [])
    ow = m.write
    def write(addr, v, when):
        ad = addr & 0x1FFF
        if ad & 0x80 and not ad & 0x1200 and lo <= (ad | 0x80) & 0xFF <= hi:
            watch[2].append((frame_no[0], hex(ad & 0xFF), v, hex(m.cpu.pc)))
        ow(addr, v, when)
    m.write = write
frame_no = [0]
ostep = vcs.step
def step(cpu):
    r = ostep(cpu)
    if frame_no[0] > 2: low_s[0] = min(low_s[0], cpu.s)
    return r
vcs.step = step

# input script: power on and wait, then a seeded random walk of stick and
# fire held for runs of frames, with a press on the title. Covers startup,
# title, intro, entrance, play (move, fire, melt, rotate), win and fail.
rng = random.Random(a.seed)
def inputs():
    for _ in range(230): yield 0xFF, False
    for _ in range(2): yield 0x7F, False       # right on the title: FIRST SHIFT
    for _ in range(8): yield 0xFF, False
    for _ in range(4): yield 0xFF, True          # fire on the title
    for _ in range(4): yield 0xFF, False
    while True:
        n = rng.randint(1, 40)
        stick = rng.choice([0xFF, 0xFF, 0x7F, 0xBF, 0xEF, 0xDF])  # none, R, L, up, down
        fire = rng.random() < 0.45
        for _ in range(n): yield stick, fire

gm = sym.get('game_mode')
prev_end = None
for i, (stick, fire) in zip(range(a.frames), inputs()):
    frame_no[0] = i
    # every 1000 frames of play, complete the shape (grid = target) to force a win
    if gm and m.ram[gm - 0x80] == 0 and i % 1000 == 500:
        for k in range(5):
            m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
    m.swcha = stick; m.inpt4 = 0 if fire else 0x80
    w = m.run_frame()
    t0 = w[0][0]
    if a.visible:
        on = [k for k, (t, r, v) in enumerate(w) if r == 0x01 and not v & 2]
        lo_k = on[0] if on else len(w)
        tw = [t for t in m.timer_log if w[0][0] <= t <= w[-1][0]]
        m.timer_log = []
        t_end = tw[-1] if tw and on and tw[-1] > w[lo_k][0] else w[-1][0] + 1
        hi_k = next((k for k in range(lo_k, len(w)) if w[k][0] >= t_end), len(w))
        tv = w[lo_k][0] if on else 0
        vis = [(t - tv, r, v) for t, r, v in w[lo_k:hi_k]]
        last, events, hm = {}, [], {}
        for t, r, v in w[:lo_k] + w[hi_k:]:
            if 0x10 <= r <= 0x14: events.append((r, t % 76))
            elif 0x20 <= r <= 0x24: hm[r] = v
            elif r == 0x2B: hm = {}
            elif r == 0x2A: events.append(('hmove', t % 76, tuple(sorted(hm.items()))))
            elif r != 0x02: last[r] = v
        h = hashlib.sha1(repr((vis, sorted(last.items()), events)).encode()).hexdigest()[:12]
    else:
        h = hashlib.sha1(repr([(t - t0, r, v) for t, r, v in w]).encode()).hexdigest()[:12]
    end = w[-1][0]
    lines = (end - prev_end) / 76 if prev_end is not None else 0
    prev_end = end
    print(i, m.ram[gm - 0x80] if gm else '-', lines, h)
print('# lowest stack pointer', hex(low_s[0]), file=sys.stderr)
if watch:
    print('# writes in', a.ramwatch, len(watch[2]), watch[2][:10], file=sys.stderr)
