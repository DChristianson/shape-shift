"""Target shape enumerator.

    python3 scripts/shapes.py                  # counts per filled-cell total
    python3 scripts/shapes.py --show 20        # print the first 20 shapes
    python3 scripts/shapes.py --emit > out.asm # SHAPES tables, 5 bytes each
    python3 scripts/shapes.py --emit --packed  # 4 bytes each, 25 bits left aligned
    python3 scripts/shapes.py ... --emit-load > _load.asm  # the load screen's mosaic

The tables are striped: SHAPES_k holds byte k of every shape, so the shape
number indexes each table directly (up to 256 shapes, no 16 bit pointer).
SHAPES_PACKED tells load_shape (_board.asm) which layout it is reading.

The output is deterministic: the same options give the same shapes. --seed
only changes which shapes --per-tier picks (random instead of evenly spread),
and the same seed gives the same picks.

A shape is the set of blocks left on the 5x5 board. A shot removes the nearest
block in a line, and the board turns in 90 degree steps, so blocks can be shot
from all four sides. Removing a block only ever exposes more, so a shape can be
built iff every empty cell has a clear straight line to some edge:

    empty & shL & shR & shU & shD == 0

where shX holds the cells with a filled cell somewhere in direction X.

Shapes are kept if they:
  - can be built (above)
  - span the full 5x5 box (a block in row 0, row 4, column 0 and column 4)
  - are the canonical (smallest) of their 4 rotations, since the game matches
    any rotation of the target (test_grid_match in _board.asm)
Mirror images are distinct puzzles and are kept.

Internal layout: 25 bit int, row 0 (top) in the high 5 bits, column 0 (left)
as the high bit of each row, so printing the int in binary reads like the grid.
"""
import sys
import argparse

N = 5
FULL_ROW = (1 << N) - 1


def rows_of(s):
    return [(s >> (N * (N - 1 - r))) & FULL_ROW for r in range(N)]


def from_rows(rows):
    s = 0
    for v in rows:
        s = (s << N) | v
    return s


def cell(s, r, c):
    return (s >> (N * (N - 1 - r) + (N - 1 - c))) & 1


# ---------------------------------------------------------------------------
# enumeration

def row_hclear(v):
    """Empty cells of row v with a clear line to the left or right edge."""
    clear = 0
    for c in range(N):
        bit = 1 << (N - 1 - c)
        if v & bit:
            continue
        left = v >> (N - c)                 # cells left of c
        right = v & (bit - 1)               # cells right of c
        if left == 0 or right == 0:
            clear |= bit
    return clear


HCLEAR = [row_hclear(v) for v in range(1 << N)]


def enumerate_constructible():
    """Every buildable shape, row by row.

    above:   columns with a filled cell in an earlier row
    pending: columns holding an empty cell that is blocked left, right and
             above, so the column must stay empty below it
    """
    out = []

    def rec(r, s, above, pending):
        if r == N:
            out.append(s)
            return
        for v in range(1 << N):
            if v & pending:
                continue
            blocked = ~v & FULL_ROW & ~HCLEAR[v] & above
            rec(r + 1, (s << N) | v, above | v, pending | blocked)

    rec(0, 0, 0, 0)
    return out


def constructible(s):
    """Direct shadow test; used to cross-check the enumeration."""
    rows = rows_of(s)
    for r in range(N):
        for c in range(N):
            if rows[r] >> (N - 1 - c) & 1:
                continue
            if HCLEAR[rows[r]] >> (N - 1 - c) & 1:
                continue
            col = [rows[k] >> (N - 1 - c) & 1 for k in range(N)]
            if not any(col[:r]) or not any(col[r + 1:]):
                continue
            return False
    return True


# ---------------------------------------------------------------------------
# symmetry

def _rot_tables():
    """ROT[r][v]: bits row r = v contributes after a 90 degree clockwise turn.
    new[r][c] = old[N-1-c][r]"""
    tables = []
    for r in range(N):
        t = []
        for v in range(1 << N):
            s = 0
            for c in range(N):
                if v >> (N - 1 - c) & 1:
                    nr, nc = c, N - 1 - r
                    s |= 1 << (N * (N - 1 - nr) + (N - 1 - nc))
            t.append(s)
        tables.append(t)
    return tables


ROT = _rot_tables()
REV = [int(format(v, '0%db' % N)[::-1], 2) for v in range(1 << N)]


def rot90(s):
    out = 0
    for r in range(N):
        out |= ROT[r][(s >> (N * (N - 1 - r))) & FULL_ROW]
    return out


def rotations(s):
    rs = [s]
    for _ in range(3):
        rs.append(rot90(rs[-1]))
    return rs


def canonical(s):
    return min(rotations(s))


def mirror(s):
    return from_rows([REV[v] for v in rows_of(s)])


# ---------------------------------------------------------------------------
# filters

ROW0 = FULL_ROW << (N * (N - 1))
ROW4 = FULL_ROW
COL0 = from_rows([1 << (N - 1)] * N)
COL4 = from_rows([1] * N)


def full_span(s):
    return bool(s & ROW0 and s & ROW4 and s & COL0 and s & COL4)


def connected(s):
    cells = {(r, c) for r in range(N) for c in range(N) if cell(s, r, c)}
    if not cells:
        return False
    stack = [next(iter(cells))]
    seen = set(stack)
    while stack:
        r, c = stack.pop()
        for nb in ((r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)):
            if nb in cells and nb not in seen:
                seen.add(nb)
                stack.append(nb)
    return len(seen) == len(cells)


# ---------------------------------------------------------------------------
# difficulty: estimated solve time in frames
#
# Shots come from the bottom of the board; turning it by 90 degrees brings
# another side to the bottom. The board starts full, which looks the same in
# every rotation, and any rotation of the target counts, so the player may pick
# which side of the target faces the bottom first.
#
# A plan is a walk around the sides in one turning direction. At each side the
# player shoots every block that side can reach (empty in the target, with a
# clear line to that edge), which is always safe. Cost of the cheapest walk:
#
#   shots     * charge      every block needs a full charge
#   turns     * turn        no charging while the board turns
#   stops     * stop        a line that must stop in front of a target block:
#                           fire auto-repeats, so holding too long breaks it
#   aim_risk  * aim         a shot next to a line that holds target blocks, so
#                           missing by one column can break it (approximate:
#                           ignores whether that line is cleared down yet)
#   + recog * (rotations - 1) / 3   asymmetric targets are harder to match
#
# Movement is left out: crossing the board (36 px at 1 px/frame) is shorter
# than one charge, so it hides under it.

FPS = 60
ASM = 'shape-shift.asm'


def asm_constant(name, default):
    """Read `NAME = value` from the game source so the costs track it."""
    import os
    import re
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', ASM)
    try:
        src = open(path).read()
    except OSError:
        return default
    m = re.search(r'^%s\s*=\s*(\d+)(?:\s*<<\s*(\d+))?' % name, src, re.M)
    if not m:
        return default
    v = int(m.group(1))
    return v << int(m.group(2)) if m.group(2) else v


POP = [bin(v).count('1') for v in range(1 << N)]


def popcount(s):
    n = 0
    while s:
        n += POP[s & FULL_ROW]
        s >>= N
    return n


def rot_k(s, k):
    for _ in range(k % 4):
        s = rot90(s)
    return s


def bottom_cover(t):
    """Empty cells of t that a shot from the bottom can reach in the end."""
    cover = 0
    blocked = 0
    for r in range(N - 1, -1, -1):
        v = (t >> (N * (N - 1 - r))) & FULL_ROW
        cover |= (~v & ~blocked & FULL_ROW) << (N * (N - 1 - r))
        blocked |= v
    return cover


# side k: the side that faces the bottom after k clockwise turns.
# LINES[k][i]: cells of the i-th line shot from side k, in shape coordinates.
COLUMN = [from_rows([1 << (N - 1 - c)] * N) for c in range(N)]
LINES = [[rot_k(COLUMN[c], 4 - k) for c in range(N)] for k in range(4)]


class Weights:
    def __init__(self, charge, turn, stop, aim, recog):
        self.charge, self.turn, self.stop = charge, turn, stop
        self.aim, self.recog = aim, recog


def difficulty(s, w):
    """(frames, shots, turns, stops, aim_risk, rotations) of the cheapest plan."""
    empty = ~s & ((1 << N * N) - 1)
    shots = popcount(empty)
    covers = [rot_k(bottom_cover(rot_k(s, k)), 4 - k) for k in range(4)]
    nrot = len(set(rotations(s)))
    base = shots * w.charge + w.recog * (nrot - 1) / 3.0

    best = None
    for start in range(4):
        for step in (1, -1):
            left = empty
            turns = stops = aim = 0
            cost = base
            for n in range(4):
                k = (start + step * n) % 4
                rem = covers[k] & left
                if rem:
                    lines = LINES[k]
                    for i in range(N):
                        hit = popcount(rem & lines[i])
                        if not hit:
                            continue
                        if s & lines[i]:
                            stops += 1
                        if (i > 0 and s & lines[i - 1]) or \
                           (i < N - 1 and s & lines[i + 1]):
                            aim += hit
                    left &= ~rem
                if not left:
                    turns = n
                    break
            cost += turns * w.turn + stops * w.stop + aim * w.aim
            if best is None or cost < best[0]:
                best = (cost, shots, turns, stops, aim, nrot)
    return best


# ---------------------------------------------------------------------------
# output

def grid_text(s):
    return [format(v, '0%db' % N).replace('0', '.').replace('1', '#')
            for v in rows_of(s)]


def column_bytes(s):
    """Game layout: one byte per column, left first, row 0 in bit 7."""
    cols = []
    for c in range(N):
        b = 0
        for r in range(N):
            b |= cell(s, r, c) << (7 - r)
        cols.append(b)
    return cols


def packed_bytes(s):
    """25 bits, column 0 first, row 0 first within a column, left aligned
    in 4 bytes (the low 7 bits of the last byte are 0)."""
    v = 0
    for b in column_bytes(s):
        v = (v << N) | (b >> (8 - N))
    v <<= 32 - N * N
    return [(v >> sh) & 0xff for sh in (24, 16, 8, 0)]


def describe(s, d):
    """One-line summary: cells, estimated time and the plan behind it."""
    if d is None:
        return '%d cells' % popcount(s)
    frames, shots, turns, stops, aim, nrot = d
    return '%d cells %.1fs: %d shots %d turns %d stops %d aim, %d rot' % (
        popcount(s), frames / FPS, shots, turns, stops, aim, nrot)


def emit(shapes, diffs, tiers, packed, argv, out, pools=None):
    if len(shapes) > 256:
        sys.exit('--emit: %d shapes, the striped tables index at most 256'
                 % len(shapes))
    out.write('; generated by scripts/shapes.py %s, do not edit\n' % ' '.join(argv))
    out.write('; %d shapes, striped: SHAPES_k holds byte k of every shape\n\n'
              % len(shapes))
    out.write('NUM_SHAPES = %d\n' % len(shapes))
    out.write('SHAPES_PACKED = %d ; %s\n' % (
        int(packed), '25 bits left aligned in 4 bytes, column 0 first, row 0 first'
        if packed else '5 bytes, one per column, row 0 in bit 7'))
    if pools:
        emit_pools(pools, out)
    if tiers:
        out.write('NUM_TIERS = %d\n' % len(tiers))
        for n, (lo, _) in enumerate(tiers):
            out.write('TIER_%d_START = %d\n' % (n, lo))
        out.write('TIER_%d_START = %d ; end\n' % (len(tiers), len(shapes)))
    out.write('\n')
    for i, s in enumerate(shapes):
        for n, (lo, _) in enumerate(tiers or []):
            if i == lo:
                out.write('; tier %d\n' % n)
        if pools and i == pools['pool_shapes']:
            out.write('; the bosses: BOSS_CHOICES a shift, shift 1 first\n')
        for n, (lo, _) in enumerate(split_tiers(pools['pool_shapes'], 5) if pools else []):
            if i == lo:     # (comments only: the playtest study's groups)
                out.write('; tier %d\n' % n)
        out.write('; %3d  %s  %s\n'
                  % (i, ' '.join(grid_text(s)), describe(s, diffs and diffs[i])))
    rows = [packed_bytes(s) if packed else column_bytes(s) for s in shapes]
    per_line = 10
    for k in range(4 if packed else N):
        out.write('\nSHAPES_%d\n' % k)
        for i in range(0, len(rows), per_line):
            out.write('    byte %s ; %d\n' % (
                ', '.join('$%02x' % r[k] for r in rows[i:i + per_line]), i))


def build_pools(shapes, diffs, n_pools, pool_size, choices, finals, n_pool_shapes, seed):
    """The library for random picks: n_pool_shapes spread evenly over the
    rated list, then `choices` bosses (1: a fixed boss) for each of the
    first n_pools - finals shifts, a step harder: just past the top of the
    next shift's pool (from the shapes between, not in the pools), so
    harder than every shape its shift or the next can pick. Shift s (from 1) draws from the
    pool_size pool shapes from its start; the pools don't overlap, so no
    shape comes up in two shifts of a game."""
    import random
    keep = pick_even(0, len(shapes), n_pool_shapes)
    starts = [round(k * (n_pool_shapes - pool_size) / (n_pools - 1))
              for k in range(n_pools)]
    if any(b - a < pool_size for a, b in zip(starts, starts[1:])):
        sys.exit('--pools: the pools overlap (fewer or smaller pools, or more pool shapes)')
    taken = set(keep)
    bosses = []
    for k in range(n_pools - finals):
        top = starts[min(k + 1, n_pools - 1)] + pool_size - 1
        lo = keep[top] + 1
        hi = keep[min(top + choices, n_pool_shapes - 1)]
        if hi - lo < choices:
            sys.exit('--pools: no room for shift %d\'s bosses' % (k + 1))
        quad = [i for i in pick_even(lo, hi, choices) if i not in taken]
        if len(quad) < choices:
            sys.exit('--pools: shift %d\'s bosses overlap' % (k + 1))
        taken.update(quad)
        bosses.append(quad)
    order = keep + [i for q in bosses for i in q]
    rng = random.Random(seed)
    pools = {
        'pool_shapes': n_pool_shapes, 'pool_size': pool_size,
        'choices': choices, 'finals': finals, 'n_pools': n_pools,
        'starts': starts,
        'boss_starts': [n_pool_shapes + choices * k for k in range(n_pools - finals)],
        'salts': [rng.randrange(256) for _ in range(n_pools)],
    }
    return [shapes[i] for i in order], [diffs[i] for i in order], pools


def emit_pools(p, out):
    out.write('POOL_SHAPES = %d ; the pools\' shapes, easiest first; the bosses after\n'
              % p['pool_shapes'])
    out.write('POOL_SIZE = %d   ; a shift\'s pool: its shapes from SHIFT_POOL\n' % p['pool_size'])
    out.write('BOSS_CHOICES = %d ; a shift\'s bosses, from SHIFT_BOSS\n' % p['choices'])
    out.write('NUM_POOLS = %d   ; game shifts 1 to NUM_POOLS\n' % p['n_pools'])
    out.write('POOL_FINALS = %d ; the last shifts\' bosses are the final bosses\n' % p['finals'])

    def mac(name, note, vals):
        out.write('  MAC %s ; %s\n' % (name, note))
        for i in range(0, len(vals), 12):
            out.write('    byte %s\n' % ', '.join(str(v) for v in vals[i:i + 12]))
        out.write('  ENDM\n')
    mac('POOL_STARTS', 'by shift from 1: its pool\'s first shape', p['starts'])
    mac('POOL_BOSSES', 'by shift from 1 (but the last POOL_FINALS): its first boss',
        p['boss_starts'])
    mac('POOL_SALTS', 'by shift from 1: mixed with the game\'s seed', p['salts'])


# the load screen (_load.asm, bank 1): a mosaic of LOAD_COLS shapes a row,
# a row a tier (or LOAD_ROWS rows spread over the list), drawn on the
# asymmetric playfield: a cell a playfield pixel, a blank pixel between
# shapes and a blank cell row between rows. Each row its own colour (names
# from shape-shift.asm, set per TV system).
LOAD_COLS = 6
LOAD_ROWS = 5
LOAD_CELL_LINES = 6
LOAD_COLORS = ['ENERGY_COLOR', 'WHITE', 'GREEN', 'SUN_RED + 8', 'RED']


def pf_bytes(row):
    """40 pixels (True: on) -> PF0, PF1, PF2 for each half, as the kernel
    writes them"""
    out = []
    for half in (row[:20], row[20:]):
        pf0 = sum(1 << (4 + i) for i in range(4) if half[i])
        pf1 = sum(1 << (7 - i) for i in range(8) if half[4 + i])
        pf2 = sum(1 << i for i in range(8) if half[12 + i])
        out += [pf0, pf1, pf2]
    return out


def emit_load(shapes, tiers, argv, out):
    groups = tiers or split_tiers(len(shapes), LOAD_ROWS)
    rows = [[shapes[i] for i in pick_even(lo, hi, LOAD_COLS)] for lo, hi in groups[:LOAD_ROWS]]
    width = LOAD_COLS * (N + 1) - 1
    left = (40 - width) // 2
    entries = []                    # (colour, 40 pixels) per cell row
    for k, row in enumerate(rows):
        for r in range(N):
            line = [False] * 40
            for c, s in enumerate(row):
                for x in range(N):
                    line[left + c * (N + 1) + x] = bool(cell(s, r, x))
            entries.append((LOAD_COLORS[k % len(LOAD_COLORS)], line))
        if k + 1 < len(rows):
            entries.append(('0', [False] * 40))
    out.write('; generated by scripts/shapes.py %s, do not edit\n' % ' '.join(argv))
    out.write('; the load screen: %d shapes a row, a row a tier, as the board draws them\n'
              % LOAD_COLS)
    for k, row in enumerate(rows):
        for r in range(N):
            out.write(';   ' + '  '.join(''.join('#' if cell(s, r, x) else '.' for x in range(N))
                                         for s in row) + '\n')
        out.write(';\n')
    out.write('\nLOAD_ENTRIES = %d    ; cell rows, top first\n' % len(entries))
    out.write('LOAD_CELL_LINES = %d ; lines each\n' % LOAD_CELL_LINES)
    names = ['PF0L', 'PF1L', 'PF2L', 'PF0R', 'PF1R', 'PF2R']
    cols = [[] for _ in names]
    for _, line in entries:
        for k, v in enumerate(pf_bytes(line)):
            cols[k].append(v)
    out.write('\n    IN_ONE_PAGE LOAD_ENTRIES\nLOAD_COLOR\n')
    for i in range(0, len(entries), 8):
        out.write('    byte %s\n' % ', '.join(c for c, _ in entries[i:i + 8]))
    for name, vals in zip(names, cols):
        out.write('    IN_ONE_PAGE LOAD_ENTRIES\nLOAD_%s\n' % name)
        for i in range(0, len(vals), 8):
            out.write('    byte %s\n' % ', '.join('$%02x' % v for v in vals[i:i + 8]))


def show(shapes, diffs, count, out):
    per_line = 6
    width = 14
    count = min(count, len(shapes))

    def row(items):
        out.write('  '.join('%-*s' % (width, x) for x in items).rstrip() + '\n')

    for i in range(0, count, per_line):
        idx = range(i, min(i + per_line, count))
        row(['#%d %dc' % (j, popcount(shapes[j])) for j in idx])
        if diffs:
            row(['%.1fs r%d' % (diffs[j][0] / FPS, diffs[j][2]) for j in idx])
            row(['s%d a%d' % (diffs[j][3], diffs[j][4]) for j in idx])
        texts = [grid_text(shapes[j]) for j in idx]
        for r in range(N):
            row([t[r] for t in texts])
        out.write('\n')


def split_tiers(n_items, n_tiers):
    """Equal-count [lo, hi) ranges."""
    return [(n_items * k // n_tiers, n_items * (k + 1) // n_tiers)
            for k in range(n_tiers)]


def pick_random(lo, hi, k, rng):
    """k indices drawn from [lo, hi), kept in order."""
    if k >= hi - lo:
        return list(range(lo, hi))
    return sorted(rng.sample(range(lo, hi), k))


def pick_even(lo, hi, k):
    """k indices spread evenly over [lo, hi): the middle of k equal slices,
    so neighbouring tiers don't both pick shapes at their shared boundary."""
    n = hi - lo
    if k >= n:
        return list(range(lo, hi))
    return [lo + (2 * j + 1) * n // (2 * k) for j in range(k)]


def main():
    charge = asm_constant('BLOCK_FIRE_THRESHOLD', 60)
    turn = asm_constant('SHAPE_ROT_MAX', 20) + 1

    ap = argparse.ArgumentParser(
        description=__doc__.split('\n')[0],
        formatter_class=argparse.ArgumentDefaultsHelpFormatter)
    ap.add_argument('--emit', action='store_true', help='write an asm SHAPES table')
    ap.add_argument('--packed', action='store_true', help='with --emit: 4 bytes per shape')
    ap.add_argument('--emit-load', action='store_true',
                    help="write the load screen's mosaic (_load.asm), from the kept shapes")
    ap.add_argument('--show', type=int, metavar='N', help='print the first N shapes')
    ap.add_argument('--connected', action='store_true', help='only 4-connected shapes')
    ap.add_argument('--min-cells', type=int, default=0)
    ap.add_argument('--max-cells', type=int, default=N * N)
    ap.add_argument('--max-time', type=float, metavar='SEC',
                    help='drop shapes estimated slower than this')
    ap.add_argument('--sort', choices=('cells', 'time'), default='cells')
    ap.add_argument('--tiers', type=int, metavar='N',
                    help='split by estimated time into N equal-count tiers')
    ap.add_argument('--per-tier', type=int, metavar='K',
                    help='with --tiers: keep K shapes spread evenly over each tier')
    ap.add_argument('--seed', type=int,
                    help='with --per-tier: pick at random, repeatably, with this seed')
    ap.add_argument('--limit', type=int, help='keep at most this many (after sorting)')
    ap.add_argument('--pools', type=int, metavar='N',
                    help='a library for N shifts\' random picks (see build_pools)')
    ap.add_argument('--pool-shapes', type=int, default=232)
    ap.add_argument('--pool-size', type=int, default=8)
    ap.add_argument('--boss-choices', type=int, default=1)
    ap.add_argument('--pool-finals', type=int, default=2,
                    help="the last shifts, whose bosses are the final bosses")
    g = ap.add_argument_group('difficulty weights, in frames')
    g.add_argument('--charge', type=float, default=charge,
                   help='per shot (BLOCK_FIRE_THRESHOLD)')
    g.add_argument('--turn', type=float, default=turn,
                   help='per 90 degree turn (SHAPE_ROT_MAX + 1)')
    g.add_argument('--stop', type=float, default=30, help='per line that stops at a target block')
    g.add_argument('--aim', type=float, default=10, help='per shot beside a target line')
    g.add_argument('--recog', type=float, default=60, help='for a fully asymmetric target')
    args = ap.parse_args()
    w = Weights(args.charge, args.turn, args.stop, args.aim, args.recog)

    log = sys.stderr
    allshapes = enumerate_constructible()
    log.write('constructible:         %d\n' % len(allshapes))
    spanning = [s for s in allshapes if full_span(s)]
    del allshapes
    log.write('full 5x5 span:         %d\n' % len(spanning))
    shapes = [s for s in spanning if canonical(s) == s]
    del spanning
    log.write('unique under rotation: %d\n' % len(shapes))
    if args.connected:
        shapes = [s for s in shapes if connected(s)]
        log.write('connected:             %d\n' % len(shapes))
    shapes = [s for s in shapes
              if args.min_cells <= popcount(s) <= args.max_cells]
    log.write('cell range:            %d\n' % len(shapes))

    timed = (args.sort == 'time' or args.tiers or args.pools or args.max_time is not None)
    diffs = None
    if timed:
        log.write('rating %d shapes...\n' % len(shapes))
        rated = [(difficulty(s, w), s) for s in shapes]
        if args.max_time is not None:
            rated = [x for x in rated if x[0][0] <= args.max_time * FPS]
        rated.sort(key=lambda x: (x[0][0], popcount(x[1]), x[1]))
        shapes = [s for _, s in rated]
        diffs = [d for d, _ in rated]
        del rated
    else:
        shapes.sort(key=lambda s: (popcount(s), s))

    tiers = None
    if args.tiers:
        tiers = split_tiers(len(shapes), args.tiers)
        if args.per_tier:
            import random
            rng = random.Random(args.seed)
            keep = []
            new_tiers = []
            for lo, hi in tiers:
                if args.seed is None:
                    picked = pick_even(lo, hi, args.per_tier)
                else:
                    picked = pick_random(lo, hi, args.per_tier, rng)
                new_tiers.append((len(keep), len(keep) + len(picked)))
                keep.extend(picked)
            shapes = [shapes[i] for i in keep]
            diffs = [diffs[i] for i in keep]
            tiers = new_tiers
    pools = None
    if args.pools:
        shapes, diffs, pools = build_pools(
            shapes, diffs, args.pools, args.pool_size, args.boss_choices,
            args.pool_finals, args.pool_shapes,
            args.seed if args.seed is not None else 1)
    if args.limit is not None:
        shapes = shapes[:args.limit]
        diffs = diffs and diffs[:args.limit]
        if tiers:
            tiers = [(lo, min(hi, args.limit)) for lo, hi in tiers if lo < args.limit]
    log.write('kept:                  %d\n' % len(shapes))

    if args.emit:
        emit(shapes, diffs, tiers, args.packed, sys.argv[1:], sys.stdout, pools)
        return
    if args.emit_load:
        emit_load(shapes, tiers, sys.argv[1:], sys.stdout)
        return

    if tiers:
        print('tier  shapes   fastest  median  slowest  (seconds)')
        for n, (lo, hi) in enumerate(tiers):
            if hi <= lo:
                continue
            secs = [diffs[i][0] / FPS for i in range(lo, hi)]
            print('%4d  %6d   %7.1f  %6.1f  %7.1f'
                  % (n, hi - lo, secs[0], secs[(len(secs) - 1) // 2], secs[-1]))
    else:
        hist = {}
        for s in shapes:
            k = popcount(s)
            hist[k] = hist.get(k, 0) + 1
        print('cells  shapes')
        for k in sorted(hist):
            print('%5d  %6d' % (k, hist[k]))
    if args.show:
        print()
        show(shapes, diffs, args.show, sys.stdout)


if __name__ == '__main__':
    main()
