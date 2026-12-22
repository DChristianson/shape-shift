"""What the two audio channels play, frame by frame.

    python3 audio_trace.py ROM SYM [--frames N] [--win-every N] [--fail-at F ...]
        [--force FRAME:MODE:TIMER ...]

Plays start, then random stick and fire (as trace.py), forcing a win every
--win-every frames and a fail (a target block cleared) at each --fail-at.
For each frame, the last value written to AUDC/AUDF/AUDV of each channel
(as the TIA holds it at the frame's end). Prints runs: from frame, to
frame, game_mode, then channel 0 and 1 as (volume, control, frequency) at
each change, and the count of frames each channel was sounding.
"""
import os, sys, random, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vcs import Machine

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('sym')
ap.add_argument('--frames', type=int, default=3000)
ap.add_argument('--win-every', type=int, default=700)
ap.add_argument('--fail-at', type=int, action='append', default=[])
ap.add_argument('--force', action='append', default=[])
a = ap.parse_args()
sym = {}
for l in open(a.sym):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(a.rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
R = lambda n, k=0: m.ram[sym[n] - 0x80 + k]
REG = {0x15: 'C0', 0x16: 'C1', 0x17: 'F0', 0x18: 'F1', 0x19: 'V0', 0x1A: 'V1'}
state = {k: 0 for k in REG.values()}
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
prev = None; runs = []; sounding = [0, 0]
forces = {}
for x in a.force:
    fr, mo, ti = [int(v, 0) for v in x.split(':')]
    forces[fr] = (mo, ti)
for i, (s, f) in zip(range(a.frames), inputs()):
    if i in forces:
        m.ram[sym['game_mode'] - 0x80], m.ram[sym['mode_timer'] - 0x80] = forces[i]
    if R('game_mode') == 0 and i % a.win_every == a.win_every - 50:
        for k in range(5): m.ram[sym['grid'] - 0x80 + k] = R('target_shape', k)
    if R('game_mode') == 0 and i in a.fail_at:
        for k in range(5): m.ram[sym['grid'] - 0x80 + k] = 0
    m.swcha = s; m.inpt4 = 0 if f else 0x80
    for when, reg, v in m.run_frame():
        if reg in REG: state[REG[reg]] = v
    c0 = (state['V0'] & 15, state['C0'] & 15, state['F0'] & 31) if state['V0'] & 15 else 0
    c1 = (state['V1'] & 15, state['C1'] & 15, state['F1'] & 31) if state['V1'] & 15 else 0
    sounding[0] += bool(c0); sounding[1] += bool(c1)
    cur = (R('game_mode'), c0, c1)
    if cur != prev: runs.append([i, i, cur]); prev = cur
    else: runs[-1][1] = i
for r in runs:
    print('%5d-%5d mode %2d  ch0 %-14s ch1 %s' % (r[0], r[1], r[2][0], r[2][1] or '-', r[2][2] or '-'))
print('frames sounding: ch0 %d, ch1 %d, of %d' % (sounding[0], sounding[1], a.frames))
