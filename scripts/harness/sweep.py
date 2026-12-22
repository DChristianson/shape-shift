"""Line counts over board offsets: from a play snapshot, each offset runs a
quarter turn each way, then fire held (melt, beam, drips): python3 sweep.py ROM SYM"""
import os, sys, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine
rom, symf = sys.argv[1], sys.argv[2]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except: pass
R = lambda n: sym[n] - 0x80
m = Machine(open(rom,'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
for i in range(3000):                       # start, then on to play
    m.swcha = vcs.title_stick(i - 40); m.inpt4 = 0 if 240 <= i < 244 else 0x80
    m.run_frame()
    if i > 244 and m.ram[R('game_mode')] == 0: break
for i in range(10): m.run_frame()
assert m.ram[R('game_mode')] == 0
snap = copy.deepcopy(m)
# frames: (stick, fire)
script = [(0xEF, False)] * 2 + [(0xFF, False)] * 14 + [(0xDF, False)] * 2 + [(0xFF, False)] * 14 \
       + [(0xFF, True)] * 70 + [(0xBF, False)] * 6 + [(0x7F, True)] * 30
bad = []
configs = [(x, y) for x in range(-32, 36) for y in (-12, 0, 12)] + [(x, y) for y in range(-12, 13) for x in (-32, -1, 0, 35)]
for x, y in configs:
    mm = copy.deepcopy(snap)
    prev = None; rots = set(); counts = {}
    for k, (st, f) in enumerate(script):
        mm.ram[R('board_x')] = x & 0xFF; mm.ram[R('board_y')] = y & 0xFF
        mm.swcha = st; mm.inpt4 = 0 if f else 0x80
        # vary the column: walk the ship
        if k % 9 == 0: mm.ram[R('player_x')] = 8 + (k * 7) % 104
        w = mm.run_frame()
        rots.add(mm.ram[R('shape_rot')] >> 2)
        if prev is not None:
            ln = (w[-1][0] - prev) / 76; counts[ln] = counts.get(ln, 0) + 1
            if ln != 262.0: bad.append((x, y, k, ln, mm.ram[R('shape_rot')], mm.ram[R('game_mode')]))
        prev = w[-1][0]
print('configs', len(configs), 'rotation steps seen', sorted(rots), 'bad frames', len(bad))
print(bad[:20])
