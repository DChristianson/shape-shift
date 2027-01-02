"""Win every board in turn from a level, checking each shift's flow.

    python3 shift_walk.py ROM SYM START END [SEED]   (levels: 0x00, 0x09 ...)

Levels are shift * LEVEL_STEP + position (the ROM's symbols; 16 and a
boss at 8 for a ROM from before the layout change).

Starts play, sets level_counter to START, then wins each board (grid =
target) after 120 frames of play, with the tank set to 30 lines dry (120
units) just before. Per board: its level, the modes since the last, the
shape loaded (checked against the pick, SHAPE_PICK's tables and
game_seed; SHIFT_FIRST and SHIFT_BOSS on an older ROM), its blocks to
shoot and need (shots + 4 turns), the tank at play start and what the pour
before it put back (in lines; 'full' after a boss). Stops at END.
SEED (a ROM with game_seed): set it with level_counter, so the walk's
picks repeat.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vcs
from vcs import Machine
rom, symf = sys.argv[1:3]; START = int(sys.argv[3], 0); START_END = sys.argv[4]
SEED = int(sys.argv[5], 0) if len(sys.argv) > 5 else None
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
data = open(rom, 'rb').read()
LS = sym.get('LEVEL_STEP', 16); SS = sym.get('SHIFT_SHAPES', 8)
def romb(label, i): a = sym[label]; return data[2 * 4096 + (a & 0xfff) + i]
def pick(s, p):
    """the shape load_shape picks for shift s, position p (SHAPE_PICK)"""
    if 'SHIFT_POOL' not in sym:
        return romb('SHIFT_BOSS', s) if p == SS else romb('SHIFT_FIRST', s) + p
    h = R('game_seed') ^ romb('SHIFT_SALT', s)
    if p == SS:
        b = romb('SHIFT_BOSS', s)
        return b if b >= sym['NUM_SHAPES'] else b + ((h >> 6) & (sym.get('BOSS_CHOICES', 4) - 1))
    return romb('SHIFT_POOL', s) + ((h + romb('PICK_STEPS', (h >> 4 & 7) * 8 + p)) & (sym.get('POOL_SIZE', 16) - 1))
m = Machine(data); m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
R = lambda n, k=0: m.ram[sym[n] - 0x80 + k]
low = {}; prev = [0]
ost = vcs.step
watch = {sym['waitOnOverscan']: 'overscan', sym['waitOnVBlank']: 'vblank'}
def step(cpu):
    if cpu.pc in watch and not (0 <= prev[0] - cpu.pc <= 6):
        v, exp = m.intim(); key = (watch[cpu.pc], m.ram[sym['game_mode'] - 0x80])
        left = -1 if exp else v
        if left < low.get(key, 999): low[key] = left
    prev[0] = cpu.pc
    return ost(cpu)
vcs.step = step
last = [None]; bad = []
def frame(fire=False):
    m.swcha = 0xFF; m.inpt4 = 0 if fire else 0x80
    w = m.run_frame()
    if last[0] is not None and w[-1][0] - last[0] != 262 * 76: bad.append(R('game_mode'))
    last[0] = w[-1][0]
for i in range(3000):
    frame(fire=(i % 200) < 3)
    if R('game_mode') == 7: break   # instructions
started = False; seq_won = False; seq = []; cur = None; play_t = 0; xs = set(); ys = set(); shapes_ok = 0; shapes_bad = []; boss_pour = []
modes = []
for i in range(60000):
    frame()
    g = R('game_mode'); lv = R('level_counter')
    if not modes or modes[-1] != g: modes.append(g)
    if g == 0:
        play_t += 1
        xs.add((R('board_x') ^ 0x80) - 0x80); ys.add((R('board_y') ^ 0x80) - 0x80)
        if play_t == 1 and not started:
            started = True; m.ram[sym['level_counter'] - 0x80] = START; lv = START
            if SEED is not None: m.ram[sym['game_seed'] - 0x80] = SEED
        if play_t == 119:
            m.ram[sym['tank_dry'] - 0x80] = 120
        if play_t == 1:
            tank0 = R('tank_dry')
            s, p = lv // LS, lv % LS
            idx = pick(s, p)
            if idx >= sym['NUM_SHAPES']:
                want = [romb('FINAL_%d' % k, idx - sym['NUM_SHAPES']) for k in range(5)]
            else:
                want = [romb('SHAPES_%d' % k, idx) for k in range(5)]
            got = [R('target_shape', k) for k in range(5)]
            (shapes_ok := shapes_ok + 1) if want == got else shapes_bad.append((hex(lv), idx))
        if play_t == 120:
            s_, p_ = lv // LS, lv % LS
            idx_ = pick(s_, p_)
            fin_ = idx_ >= sym['NUM_SHAPES']
            shots_ = 25 - sum(bin((romb('FINAL_%d' % k, idx_ - sym['NUM_SHAPES']) if fin_ else romb('SHAPES_%d' % k, idx_)) >> 3).count('1') for k in range(5))
            seq.append((hex(lv), 'shape', idx_, 'shots', shots_, 'need', shots_ + 4, 'tank dry at start', tank0, 'poured lines', (120 - tank0) / 4 if p_ else ('full' if tank0 == 0 else tank0)))
            modes = []
            for k in range(5): m.ram[sym['grid'] - 0x80 + k] = R('target_shape', k)
    else:
        if play_t: play_t = 0; xs = set(); ys = set()
    if g == 18 and modes[-2:] == [17, 18] and lv % LS == 0 and not boss_pour or (g == 18 and lv % LS == 0 and (not boss_pour or boss_pour[-1][0] != lv)):
        boss_pour.append((lv, R('tank_dry')))
    if len(seq) > 1 and seq[-1][0] == START_END: break
    if g == 20 and not seq_won: seq_won = True; print('won: GM_VICTORY at frame', i, 'after', seq[-1][0])
    if seq_won and g == 4: print('then the title at frame', i); break
for s in seq: print(*s)
print('shapes ok', shapes_ok, 'bad', shapes_bad[:5])
print('tank at each new shift, after the boss pour:', [(hex(a), b) for a, b in boss_pour])
print('non-262 frames', len(bad), set(bad))
print('headroom', sorted(low.items()))
