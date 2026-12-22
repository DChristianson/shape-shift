"""The tank (sidebar, image and track) at several tank_dry values, 6x.

    python3 tank_png.py ROM SYM OUT.png DRY [DRY ...]   (units: 4 a line)
"""
import os, sys, zlib, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render
rom, symf, out = sys.argv[1:4]; drys = [int(x) for x in sys.argv[4:]]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
R = lambda n: m.ram[sym[n] - 0x80]
def W(n, v): m.ram[sym[n] - 0x80] = v
for i in range(3000):
    m.swcha = vcs.title_stick(i); m.inpt4 = 0 if (i % 200) < 3 else 0x80
    render(m.run_frame())
    if R('game_mode') == 0: break
crops = []
for d in drys:
    for _ in range(3):
        W('tank_dry', d); rows = render(m.run_frame())
    crops.append([r[118:160] for r in rows[178:240]])
S = 6
def rgb(c): return vcs.ntsc_rgb(c)
H = len(crops[0]); Wd = sum(len(c[0]) + 4 for c in crops)
img = []
for y in range(H):
    line = []
    for c in crops:
        line += [rgb(v) for v in c[y]] + [(255, 255, 255)] * 4
    big = b''.join(bytes(p) * S for p in line)
    img += [big] * S
raw = b''.join(b'\0' + r for r in img)
ch = lambda t, b: struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b))
open(out, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', Wd * S, H * S, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw)) + ch(b'IEND', b''))
print('rows from line 170; first sidebar line drawn', [r[140] for r in rows[176:186]])
