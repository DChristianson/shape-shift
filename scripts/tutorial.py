#!/usr/bin/env python3
"""The tutorial: shift 0's boards, as data, checked and emitted.

    python3 scripts/tutorial.py > _tutorial.asm     # the tables
    python3 scripts/tutorial.py --check             # each board's lesson only

Each board is a target (the Fhorm), the board it starts from (full, less
any holes), the page of text shown before it, and its flags. The checks
play each board exactly, by the game's rules:

  - a shot melts the lowest block in its column (the pod shoots up)
  - a turn turns the whole board a quarter, either way
  - the board wins when it is some turn of the target, and fails when no
    turn of the target still fits in it (test_grid_match, _board.asm)

and assert the property the board is there to teach (LESSONS below). The
tables (bank by bank, each a macro the bank instantiates):

  TUTOR_BOARDS              the boards: then the first shift
  TUTOR_DESIGN_TABLES       bank 2: TUTOR_SHAPE_k, TUTOR_GRID_k (k 0-4),
                            a byte a column, row 0 in bit 7 (load_shape)
  TUTOR_FLAG_TABLE          bank 7: LEVEL_FLAGS's first, a byte a board:
                              bits 7-5  its page of text (TUTOR_PAGE_*)
                              bit 4     the aids: the tint and the stripes
                              bit 3     the tank flashes
                              bits 2-1  its movement: MOVE_NONE, _SWAY, _BOB
                              bit 0     slow: the movement at half speed
"""
import heapq
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import shapes  # noqa: E402

N = 5
ALL = (1 << N * N) - 1

AIDS, FLASH, SLOW = 0x10, 0x08, 0x01
MOVE = {'none': 0, 'sway': 1, 'bob': 2}     # MOVE_NONE, MOVE_SWAY, MOVE_BOB

# The boards, in order. target / grid: rows top first, '#' a block, as the
# board is solved (any turn of the target wins). grid None: full. upright:
# store the target turned so the tank shows it as written (tank_view),
# the way the board needs it, not a quarter turn round. page: its text (3 lines, scripts/text.py's TUTOR pages; at
# most 17 different lines in all (and the title's TUTORIAL, scripts/text.py),
# not counting '' (a blank line takes no
# rows: _text.asm draws another line black): each column's table shares a
# page with the TEXT table's 165 bytes)
BOARDS = [
    dict(name='melt',  # one way, no turns: one of its two melts done
         page=['PRESS FIRE', 'MELT ONLY', 'STRIPES'],
         target=['#####',
                 '#####',
                 '#####',
                 '#####',
                 '#.#.#'],
         grid=['#####',
               '#####',
               '#####',
               '#####',
               '#.###'],
         flags=AIDS | FLASH, lesson='no_turns', upright=True),
    dict(name='turn',  # the same at every turn, but it needs one
         page=['UP OR DOWN', 'TO TURN', 'THE BOARD'],
         target=['.###.',
                 '#####',
                 '#####',
                 '#####',
                 '.###.'],
         flags=AIDS, lesson='symmetric_turns'),
    dict(name='turn first',  # two turns of the target fit; a hole leaves one,
         page=['TURN', 'THE BOARD', ''],  # and every shot from here fails
         target=['#####',
                 '...##',
                 '#####',
                 '##...',
                 '#####'],
         grid=['#####',
               '#.###',
               '#####',
               '#####',
               '#####'],
         flags=AIDS, lesson='turn_first'),
    dict(name='another',  # bars: a hole leaves them across, so turn
         page=['NOW TRY', 'ANOTHER', ''],
         target=['#####',
                 '.....',
                 '#####',
                 '.....',
                 '#####'],
         grid=['#####',
               '#####',
               '#####',
               '####.',
               '#####'],
         flags=AIDS, lesson='forced_turn'),
    dict(name='choose',  # two turns fit, a turn each: either will do (the
         page=['TWO WAYS', 'PICK ONE', ''],  # hole: the board isn't the same turned)
         target=['###..',
                 '.##..',
                 '.###.',
                 '..##.',
                 '..###'],
         grid=['#####',
               '#####',
               '#####',
               '#####',
               '#.###'],
         flags=AIDS, lesson='choice'),
    dict(name='alone',  # no aids
         page=['NO CLUES', 'THIS TIME', ''],
         target=['#####',  # a hook: every way needs a turn
                 '#####',
                 '##...',
                 '##.##',
                 '##.##'],
         flags=0, lesson='needs_turn'),
    dict(name='bob',  # a boss: up and down, slowly
         page=['TURN', 'WHEN IT IS', 'CENTERED'],
         target=['#...#',  # an H: every way needs a turn
                 '#...#',
                 '#####',
                 '#...#',
                 '#...#'],
         flags=MOVE['bob'] << 1 | SLOW, lesson='needs_turn'),
    dict(name='sway',  # a boss: side to side, slowly
         page=["DON'T", 'OVERSHOOT', ''],
         target=['#####',  # carved from below as it stands: no turn
                 '#####',
                 '#####',
                 '##.##',
                 '#...#'],
         flags=MOVE['sway'] << 1 | SLOW, lesson='no_turns_way', upright=True),
]


def parse(rows):
    return shapes.from_rows([int(r.replace('.', '0').replace('#', '1'), 2) for r in rows])


def rot(s, k):
    return shapes.rot_k(s, k)


def rotations(s):
    return set(shapes.rotations(s))


def fits(grid, target):
    """The turns of the target that still fit in the grid."""
    return {t for t in rotations(target) if t & ~grid == 0}


def lowest(grid, c):
    """The cell a shot up column c melts: its lowest block, or None."""
    for r in range(N - 1, -1, -1):
        bit = 1 << (N * (N - 1 - r) + (N - 1 - c))
        if grid & bit:
            return bit
    return None


def moves(grid):
    """(turns, next grid) for each shot and turn."""
    for c in range(N):
        b = lowest(grid, c)
        if b is not None:
            yield 0, grid & ~b
    yield 1, rot(grid, 1)
    yield 1, rot(grid, 3)


def solve(grid, target):
    """The fewest turns to a win from grid, and the turns of the target it
    can end as (in the target's own frame: k quarter turns of it)."""
    wins = rotations(target)
    best = {grid: 0}
    heap = [(0, grid)]
    ends = {}
    while heap:
        t, g = heapq.heappop(heap)
        if t > best.get(g, 99):
            continue
        if g in wins:
            ends.setdefault(g, t)
            continue
        for dt, h in moves(g):
            if not fits(h, target):
                continue  # fails
            if t + dt < best.get(h, 99):
                best[h] = t + dt
                heapq.heappush(heap, (t + dt, h))
    return (min(ends.values()) if ends else None), ends


def solutions(grid, target):
    """The board's own solutions: the turns of the target that fit it as it
    starts (in its frame), each with the fewest turns to end as it. Tracks
    the board's turn, since a turned board is the same blocks: carving one
    turn of the target and carving another can look alike (a full board)."""
    wins = rotations(target)
    best = {(grid, 0): 0}
    heap = [(0, grid, 0)]
    ends = {}
    while heap:
        t, g, r = heapq.heappop(heap)
        if t > best.get((g, r), 99):
            continue
        if g in wins:
            ends.setdefault(g, t)
            continue
        view = rot(g, r)
        nxt = [(1, g, (r + 1) % 4), (1, g, (r + 3) % 4)]
        for c in range(N):
            b = lowest(view, c)
            if b is not None:
                nxt.append((0, rot(view & ~b, (4 - r) % 4), r))
        for dt, h, rr in nxt:
            if not fits(h, target):
                continue  # fails
            if t + dt < best.get((h, rr), 99):
                best[(h, rr)] = t + dt
                heapq.heappush(heap, (t + dt, h, rr))
    return ends


def tank_view(s):
    """The target image as the tank draws target_shape (TANK_TAIL, _chrome.asm):
    a column byte a row, column 4 at the top, bit 7 (row 0) at the left, so
    the cell at (r, c) shows at (4 - c, r): a quarter turn anticlockwise."""
    rows = [0] * N
    for r in range(N):
        for c in range(N):
            if s >> (N * (N - 1 - r) + (N - 1 - c)) & 1:
                i, j = N - 1 - c, r
                rows[i] |= 1 << (N - 1 - j)
    return shapes.from_rows(rows)


def stored(b):
    """The target as load_shape gets it: turned for the tank if upright."""
    t = parse(b['target'])
    if b.get('upright'):
        t = next(rot(t, k) for k in range(4) if tank_view(rot(t, k)) == t)
    return t


def fit_classes(grid, target):
    """Which of the target's turns (up to the board's own turns) the grid
    still allows: the target turns k with rot(target, k) fitting some turn
    of the grid. Distinct as shapes."""
    out = set()
    for k in range(4):
        t = rot(target, k)
        if any(t & ~rot(grid, j) == 0 for j in range(4)):
            out.add(t)
    return out


def check(b):
    """The board's lesson: asserts it, returns a line describing it."""
    target = parse(b['target'])
    grid = parse(b['grid']) if b.get('grid') else ALL
    nrot = len(rotations(target))
    first, ends = solve(grid, target)
    assert first is not None, (b['name'], 'no win')
    shots = shapes.popcount(grid & ~target)
    lesson = b['lesson']
    fit0 = fits(grid, target)
    if lesson == 'no_turns':
        assert first == 0, (b['name'], 'needs turns', first)
        assert len(solutions(grid, target)) == 1, (b['name'], 'more than one way')
    elif lesson == 'symmetric_turns':
        assert nrot == 1, (b['name'], 'not the same at every turn')
        assert first >= 1, (b['name'], 'needs no turn')
    elif lesson in ('turn_first', 'forced_turn'):
        assert nrot == 2, (b['name'], 'not two turns', nrot)
        assert len(fit0) == 1, (b['name'], 'a hole should leave one turn', len(fit0))
        assert first >= 1, (b['name'], 'needs no turn')
        if lesson == 'turn_first':
            for _, h in moves(grid):
                if h != rot(grid, 1) and h != rot(grid, 3):
                    assert not fits(h, target), (b['name'], 'a first shot is safe')
    elif lesson == 'needs_turn':
        assert min(solutions(grid, target).values()) >= 1, (b['name'], 'a way needs no turn')
    elif lesson == 'no_turns_way':
        assert solutions(grid, target).get(target) == 0, (b['name'], 'not carved as written without a turn')
    elif lesson == 'choice':
        assert nrot == 2, (b['name'], 'not two turns', nrot)
        assert len(fit0) == 2, (b['name'], 'both turns should fit', len(fit0))
        assert grid not in {rot(grid, k) for k in (1, 2, 3)}, \
            (b['name'], 'the board is the same turned: one way, not two')
        assert len(solutions(grid, target)) == 2, (b['name'], 'not both reachable')
    sol = sorted(solutions(grid, target).values())
    return f'{b["name"]:10s} {lesson:15s} turns of the target {nrot}, fitting {len(fit0)}, ' \
           f'shots {shots}, fewest turns {first}, solutions (turns each) {sol}'


def emit_table(name, values):
    print(name)
    for i in range(0, len(values), 8):
        print('    byte ' + ', '.join('$%02x' % v for v in values[i:i + 8]))


def emit():
    print('; generated by scripts/tutorial.py, do not edit')
    print()
    print(f'TUTOR_BOARDS = {len(BOARDS)}')
    print('TUTOR_AIDS   = $%02x' % AIDS)
    print('TUTOR_FLASH  = $%02x' % FLASH)
    print('TUTOR_SLOW   = $%02x' % SLOW)
    print('TUTOR_MOVE   = $06 ; MOVE_* << 1')
    print()
    print('; bank 2: the targets and the boards they start from (load_shape)')
    print('  MAC TUTOR_DESIGN_TABLES')
    shp = [shapes.column_bytes(stored(b)) for b in BOARDS]
    grd = [shapes.column_bytes(parse(b['grid']) if b.get('grid') else ALL) for b in BOARDS]
    for k in range(N):
        emit_table(f'TUTOR_SHAPE_{k}', [s[k] for s in shp])
    for k in range(N):
        emit_table(f'TUTOR_GRID_{k}', [g[k] for g in grd])
    print('  ENDM')
    print()
    print('; bank 7: each board\'s flags (its page << 5 | TUTOR_AIDS | ...)')
    print('  MAC TUTOR_FLAG_TABLE')
    for i, b in enumerate(BOARDS):
        assert b['flags'] < 0x20
        print(f'    byte ${i << 5 | b["flags"]:02x} ; {i + 1} {b["name"]}')
    print('  ENDM')


def main():
    lines = [check(b) for b in BOARDS]
    if '--check' in sys.argv:
        for i, l in enumerate(lines):
            print(i + 1, l)
        return
    emit()


if __name__ == '__main__':
    main()
