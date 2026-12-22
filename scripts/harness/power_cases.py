"""Scripted power cases.

    python3 power_cases.py ROM SYM gain|dry|winfirst

gain:     wins at several tank levels; the tank before and after the pour
dry:      a dry tank in play: the modes it goes through, to the title
winfirst: a dry tank's wait and a matching board on the same frame: wins
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine
rom, symf, case = sys.argv[1:4]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
R = lambda n: m.ram[sym[n] - 0x80]
def W(n, v): m.ram[sym[n] - 0x80] = v
last = [None]; bad = []
def frame(stick=0xFF, fire=False):
    m.swcha = stick; m.inpt4 = 0 if fire else 0x80
    w = m.run_frame()
    if last[0] is not None and (w[-1][0] - last[0]) != 262 * 76: bad.append((R('game_mode'), (w[-1][0] - last[0]) / 76))
    last[0] = w[-1][0]
def until_play(limit=3000):
    for i in range(limit):
        frame(stick=vcs.title_stick(i), fire=(i % 200) < 3)
        if R('game_mode') == 0: return i
    raise SystemExit('no play')
until_play()
for _ in range(30): frame()
if case == 'gain':
    for lvl in (0, 6, 20, 30, 36):
        until_play()
        for _ in range(10): frame()
        W('tank_dry', lvl)
        for k in range(5): m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
        modes = []; before = None; after = None
        for i in range(2000):
            frame()
            g = R('game_mode')
            if not modes or modes[-1] != g: modes.append(g)
            if g == 17 and before is None: before = R('tank_dry')
            if g == 18: after = R('tank_dry')
            if g == 17: before = max(before, R('tank_dry')) if before is not None else R('tank_dry')
            if g == 0 and 18 in modes: break
        print('tank_dry', lvl, 'at pour', before, 'after', after, 'modes', modes)
elif case == 'dry':
    W('tank_dry', 145)   # dry, the wait out
    modes = []
    for i in range(1500):
        frame()
        g = R('game_mode')
        if not modes or modes[-1][0] != g: modes.append((g, i))
        if g == 4: break
    print('modes (mode, frame):', modes)
elif case == 'winfirst':
    W('tank_dry', 145 + 5)   # as an unpaid cost leaves it
    for k in range(5): m.ram[sym['grid'] - 0x80 + k] = m.ram[sym['target_shape'] - 0x80 + k]
    modes = []
    for i in range(700):
        frame()
        g = R('game_mode')
        if not modes or modes[-1][0] != g: modes.append((g, i, R('tank_dry')))
        if g == 0 and i > 50: break
    print('modes (mode, frame, tank_dry):', modes)
print('non-262 frames:', bad[:5], len(bad))
