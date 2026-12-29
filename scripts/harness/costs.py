"""The power costs: the beam's charge steps, a release and recharge, and a
refused and a taken turn.

    python3 costs.py ROM SYM
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine
rom, symf = sys.argv[1:3]
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
def fresh():
    m = Machine(open(rom, 'rb').read()); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
    R = lambda n: m.ram[sym[n] - 0x80]
    def frame(stick=0xFF, fire=False):
        m.swcha = stick; m.inpt4 = 0 if fire else 0x80; m.run_frame()
    for i in range(3000):
        frame(stick=vcs.title_stick(i), fire=(i % 200) < 3)
        if R('game_mode') == 0: break
    for _ in range(60): frame()
    return m, R, frame
m, R, frame = fresh()
m.ram[sym['player_x'] - 0x80] = 5      # far left: an empty column? no matter, the charge counts
for _ in range(30): frame(fire=True)
a = (R('player_fire'), R('tank_dry'))
frame(); b = (R('player_fire'), R('tank_dry'))
ev = []; t0 = R('tank_dry')
for i in range(20):
    frame(fire=True)
    if R('tank_dry') != t0: ev.append((R('player_fire'), R('tank_dry'))); t0 = R('tank_dry')
print('hold 30 (charge, tank)', a, '; release 1', b, '; hold 20: pays at', ev, 'mode', R('game_mode'))
for case, x in (('refused', 28), ('taken', 0)):
    m, R, frame = fresh()
    m.ram[sym['level_counter'] - 0x80] = sym.get('LEVEL_STEP', 16) + 5   # shift 1: the board still (MOVE_NONE)
    for _ in range(3): m.ram[sym['board_x'] - 0x80] = x; frame()
    t0 = R('tank_dry'); col = R('board_color')
    if x: m.ram[sym['board_color'] - 0x80] = 0x09   # out of range, as move_tint leaves it
    m.ram[sym['board_x'] - 0x80] = x; frame(stick=0xEF)
    m.ram[sym['board_x'] - 0x80] = x; frame()
    print('%-8s board_x %2d colour %s: tank_dry %d -> %d, rail_hue %s, turning %d, mode %d' % (case, x, hex(col), t0, R('tank_dry'), hex(R('rail_hue')), R('shape_rot') | R('shape_rot_dir'), R('game_mode')))
