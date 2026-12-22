"""Every rotation step held (shape_rot = step * 4) at board offset corners:
line counts. python3 sweep_rot.py ROM SYM [PNG_DIR] (PNG_DIR: snapshots of the
(35, 12) and (-32, -12) corners)"""
import os, sys, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render, write_png
rom, symf = sys.argv[1], sys.argv[2]
png = sys.argv[3] if len(sys.argv) > 3 else None
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except: pass
R = lambda n: sym[n] - 0x80
m = Machine(open(rom,'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
for i in range(560):
    m.swcha = vcs.title_stick(i - 40); m.inpt4 = 0 if 240 <= i < 244 else 0x80
    m.run_frame()
snap = copy.deepcopy(m)
bad = []
for step in range(6):
    for x in (-32, -15, 0, 17, 35):
        for y in (-12, 0, 12):
            mm = copy.deepcopy(snap); prev = None
            for k in range(4):
                mm.ram[R('board_x')] = x & 0xFF; mm.ram[R('board_y')] = y & 0xFF
                mm.ram[R('shape_rot')] = step * 4; mm.ram[R('shape_rot_dir')] = 0
                w = mm.run_frame()
                if prev is not None and (w[-1][0] - prev) / 76 != 262.0: bad.append((step, x, y, (w[-1][0] - prev) / 76))
                prev = w[-1][0]
            if png and (x, y) in ((35, 12), (-32, -12)):
                vcs.STATE.clear()
                for k in range(2):
                    mm.ram[R('shape_rot')] = step * 4
                    rows = render(mm.run_frame())
                write_png('%s/step%d_x%d_y%d.png' % (png, step, x, y), rows, 2)
print('bad', len(bad), bad[:10])
