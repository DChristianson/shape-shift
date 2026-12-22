"""A pixel hash per frame, for comparing two builds frame for frame.

    python3 pixhash.py ROM SYM FRAMES STICKSCRIPT PNGFRAMES OUTDIR > out.txt

Fire is pressed at frames 240, 500 and 900 (start, then play); STICKSCRIPT
is a comma list of start:len:swcha stick presses. Prints frame, game_mode,
hash. diff two builds' outputs: no lines differ, no pixels did.
"""
import os, sys, hashlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png
rom, symf, n, script, pngs, out = sys.argv[1:7]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
press = {}
for s in filter(None, script.split(',')):
    a, b, c = [int(x, 0) for x in s.split(':')]
    for k in range(a, a + b): press[k] = c
pngs = set(int(x) for x in pngs.split(',') if x)
m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
for i in range(int(n)):
    f = (240 <= i < 244) or (500 <= i < 504) or (900 <= i < 904)
    m.swcha = press.get(i, vcs.title_stick(i - 40)); m.inpt4 = 0 if f else 0x80
    w = m.run_frame()
    rows = render(w)
    print(i, m.ram[sym['game_mode']-0x80], hashlib.md5(repr(rows).encode()).hexdigest()[:10])
    if i in pngs: write_png('%s/f%05d.png' % (out, i), rows, 2)
