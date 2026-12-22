"""Where things are on the screen, in lines from the end of VSYNC.

    python3 lines.py ROM SYM

The tank's first line; the RESP and HMOVE writes that place the tank
sprite and the ship; the board's lines at rest by board_y; and its lowest
line at each turning step (shape_rot held) for board_y 0, 3 and 4.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine, render
rom, symf = sys.argv[1:3]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
R = lambda n: m.ram[sym[n] - 0x80]
def W(n, v): m.ram[sym[n] - 0x80] = v & 0xff
def frame():
    w = m.run_frame(); return w, render(w)
for i in range(3000):
    m.swcha = vcs.title_stick(i); m.inpt4 = 0 if (i % 200) < 3 else 0x80
    frame()
    if R('game_mode') == 0: break
for _ in range(5): frame()
SIDEBAR = None
def measure(rows):
    # rows: list of lists of colour values, one per line from VSYNC end
    global SIDEBAR
    if SIDEBAR is None: SIDEBAR = rows[100][150]
    board = [y for y, r in enumerate(rows) if any(c not in (0, SIDEBAR) for c in r[8:120])]
    side = [y for y, r in enumerate(rows) if r[140] not in (0, SIDEBAR)]
    return board, side
w, rows = frame()
board, side = measure(rows)
print('lines rendered', len(rows), 'sidebar colour', hex(SIDEBAR))
# where the image starts (first non-sidebar line in the sidebar column), and the track
print('first sidebar-column line that is not slate (tank top):', side[0] if side else None)
# resp_obj writes to RESP1 (0x11) and HMOVE lines near the image
t0 = w[0][0]
for when, reg, v in w:
    line = (when - t0) // 76
    if reg in (0x11, 0x10, 0x2a) and 150 < line < 200:
        print('  line %3d cycle %2d  %s' % (line, (when - t0) % 76, {0x10:'RESP0 (ship)',0x11:'RESP1 (tank sprite)',0x2a:'HMOVE'}[reg]))
# play board at rest, lowest board_y
for by in (0, 10, 12):
    W('board_y', by); W('board_x', 0); W('move_t', 0)
    for _ in range(2): w, rows = frame()
    W('board_y', by)
    w, rows = frame()
    b, s = measure(rows)
    print('0 deg  board_y %3d: board lines %d..%d' % (by, b[0], [y for y in b if y < s[0]][-1]))
# turning: hold each rotation step, board_y at the turn gate's max (3) and the window's max (4)
for by in (0, 3, 4):
    res = []
    for step in range(1, 20):
        W('shape_rot', step); W('shape_rot_dir', 0); W('board_y', by); W('board_x', 0)
        frame(); W('shape_rot', step); W('shape_rot_dir', 0); W('board_y', by)
        w, rows = frame()
        b, s = measure(rows)
        low = [y for y in b if y < s[0]]
        res.append((step, low[-1] if low else None))
    print('turning, board_y %d: lowest board line per step' % by, res, 'max', max(r[1] for r in res))
