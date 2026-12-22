"""Stream C's checks: the entrances (GM_ENTER, GM_ENTER_COLS, GM_ENTER_ROWS)
and the collapse exit (GM_WIN_COLLAPSE).

    python3 enter_check.py ROM SYM [--frames N] [--win-every N]
                           [--collapse-at F ...] [--png-dir DIR] [--compare]

Runs equiv.py's input script, forcing a win every --win-every frames of
play (equiv.py: 1000) so the entrances take their turns, and at each
--collapse-at frame (if playing) starts GM_WIN_COLLAPSE the way far_start
does (game_mode, mode_timer, board_color). Prints every mode run (frames,
line counts), the least timer left at each wait loop per mode, the lowest
stack pointer, and with --png-dir saves frames of each transition (its
first, then every 8th) and the third play frame after each.

--compare: at the first frame of each GM_ENTER_COLS / GM_ENTER_ROWS, also
runs a copy of the machine with that entrance swapped for GM_ENTER, both
with no input until 3 frames into play, and compares the pixels of play's
frames there."""
import os, sys, copy, hashlib, random, argparse
from collections import defaultdict
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--frames', type=int, default=8000)
ap.add_argument('--win-every', type=int, default=1000)
ap.add_argument('--collapse-at', type=int, action='append', default=[])
ap.add_argument('--png-dir')
ap.add_argument('--compare', action='store_true')
a = ap.parse_args()

sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
def ram(name): return sym[name] - 0x80

GM = {0: 'SHAPE', 1: 'WIN', 2: 'FAIL', 3: 'STARTUP', 4: 'TITLE', 5: 'INTRO',
      6: 'ENTER', 7: 'INSTRUCT', 8: 'BOSS', 9: 'GAMEOVER', 10: 'ENTER_COLS',
      11: 'ENTER_ROWS', 12: 'WIN_COLLAPSE', 13: 'WIN_ERASE'}
TRANSITIONS = (6, 10, 11, 12)
waits = {}
for l in ('waitOnVBlank', 'waitOnOverscan', '0._enter_vblank_wait',
          '0._screen_overscan_wait'):
    if l in sym: waits[sym[l]] = l

m = Machine(open(a.rom, 'rb').read())
m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
low = defaultdict(lambda: 999)      # (label, mode) -> least INTIM left
low_s = [0xFF]
cur = {'m': m, 'track': True}
prev_pc = [0]
ostep = vcs.step
def step(cpu):
    mm = cur['m']
    if cur['track'] and cpu.pc in waits and not (0 <= prev_pc[0] - cpu.pc <= 6):
        v, exp = mm.intim()
        k = (waits[cpu.pc], mm.ram[ram('game_mode')])
        low[k] = min(low[k], -1 if exp else v)
    prev_pc[0] = cpu.pc
    r = ostep(cpu)
    if cur['track'] and frame_no[0] > 2: low_s[0] = min(low_s[0], cpu.s)
    return r
vcs.step = step
frame_no = [0]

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

def frame(mm, stick=0xFF, fire=False):
    mm.swcha = stick; mm.inpt4 = 0 if fire else 0x80
    w = mm.run_frame()
    return w

GREEN = 0xB3   # NTSC; PAL60: 0x72
if 'PAL60' in a.rom: GREEN = 0x72

def play_hashes(mm, n=3, keep=4):
    """run mm with no input until n frames into play; the next keep frames'
    pixel hashes"""
    cur['m'] = mm; cur['track'] = False
    out = []; inplay = 0
    for _ in range(400):
        w = frame(mm)
        if mm.ram[ram('game_mode')] == 0:
            inplay += 1
            if inplay > n:
                out.append(hashlib.sha1(repr(render(w)).encode()).hexdigest()[:12])
                if len(out) == keep: break
    cur['m'] = m; cur['track'] = True
    return out

runs = []          # [mode, first frame, frames, set of line counts]
prev_end = None
after = {}         # frame to save: name
mode_seen = None
for i, (s, f) in zip(range(a.frames), inputs()):
    frame_no[0] = i
    mode = m.ram[ram('game_mode')]
    if mode == 0 and i % a.win_every == a.win_every // 2:
        for k in range(5): m.ram[ram('grid') + k] = m.ram[ram('target_shape') + k]
    if mode == 0 and i in a.collapse_at:
        m.ram[ram('game_mode')] = 12
        m.ram[ram('mode_timer')] = 36
        m.ram[ram('board_color')] = GREEN
        mode = 12
    if a.compare and mode in (10, 11) and (not runs or runs[-1][0] != mode):
        alt = copy.deepcopy(m)
        alt.ram[ram('game_mode')] = 6
        alt.ram[ram('mode_timer')] = 120
        alt.ram[ram('board_color')] = 0x0e if 'PAL60' in a.rom else 0x0f
        mine = play_hashes(copy.deepcopy(m))
        theirs = play_hashes(alt)
        print('compare at %d, %s vs ENTER: %s  %s' % (i, GM[mode],
              'SAME' if mine == theirs else 'DIFFER', ' '.join(mine)))
        if mine != theirs: print('   ENTER: ' + ' '.join(theirs))
    w = frame(m, s, f)
    lines = (w[-1][0] - prev_end) / 76 if prev_end is not None else 262
    prev_end = w[-1][0]
    if not runs or runs[-1][0] != mode:
        if runs and runs[-1][0] in TRANSITIONS:
            after[i + 2] = 'after_%s_f%05d' % (GM[runs[-1][0]], i + 2)
        runs.append([mode, i, 0, set()])
    r = runs[-1]
    if a.png_dir and mode in TRANSITIONS and (r[2] % 8 == 0 or
            m.ram[ram('mode_timer')] in (1, 2, 4, 6)):
        write_png('%s/%s_f%05d_t%03d.png' % (a.png_dir, GM[mode], i, r[2]), render(w), 2)
    if a.png_dir and i in after:
        write_png('%s/%s.png' % (a.png_dir, after[i]), render(w), 2)
    r[2] += 1; r[3].add(lines)

for mode, first, n, ls in runs:
    print('%-13s from %5d  %4d frames  lines %s' % (GM.get(mode, mode), first, n, sorted(ls)))
for (l, mode), v in sorted(low.items()):
    print('%-24s %-13s min INTIM left %3d' % (l, GM.get(mode, mode), v))
print('lowest stack pointer $%02x' % low_s[0])
