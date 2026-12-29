"""Check the playtest page's shape override on the headless harness.

    python3 scripts/playtest/poke_check.py ROM SYM

The playtest page (site/playtest/) picks each board's shape and shift
without a ROM change: whenever it sees a target forming or a board
entering (GM_FORM, GM_ENTER, GM_ENTER_COLS, GM_ENTER_ROWS) it writes
the shape into target_shape and grid_test, clears test_rot, sets
level_counter to shift * LEVEL_STEP + 1 (never a shift's first board or its
boss, so no instructions or boss screens) and fills the tank. The writes
are idempotent, so it doesn't matter when in the frame they land.

This plays a few cases through it, as the page would, and checks:
  - in play, target_shape is the chosen shape and level_counter its shift
  - a board formed as the target at any of its 4 rotations wins
  - a board missing a block the target needs fails, and the retry
    (which reloads level_counter's own shape) is overridden again
  - no instruction, boss or game over screen comes between boards
Exits 1 on a failed check.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'harness'))
sys.path.insert(0, os.path.join(HERE, '..'))
from vcs import Machine  # noqa: E402
import shapes  # noqa: E402

GM_SHAPE, GM_WIN, GM_FAIL, GM_TITLE = 0, 1, 2, 4
GM_INSTRUCT, GM_BOSS, GM_GAMEOVER = 7, 8, 9
OVERRIDE_MODES = {6, 10, 11, 18}          # GM_ENTER, _COLS, _ROWS, GM_FORM
WIN_EXIT_MODES = {1, 12, 13, 19}          # GM_WIN, _COLLAPSE, _ERASE, GM_SINK
NAMES = {0: 'SHAPE', 1: 'WIN', 2: 'FAIL', 3: 'STARTUP', 4: 'TITLE', 5: 'INTRO',
         6: 'ENTER', 7: 'INSTRUCT', 8: 'BOSS', 9: 'GAMEOVER', 10: 'ENTER_COLS',
         11: 'ENTER_ROWS', 12: 'WIN_COLLAPSE', 13: 'WIN_ERASE', 14: 'FAIL_SHAKE',
         15: 'FAIL_ROWS', 16: 'FAIL_COLS', 17: 'POUR', 18: 'FORM', 19: 'SINK',
         20: 'VICTORY'}


def grid_from_rows(rows):
    return shapes.from_rows([int(r.replace('.', '0').replace('#', '1'), 2) for r in rows])


# (shape, shift (1-10: 0 is the tutorial), outcome, rotation the board is formed at)
CASES = [
    (grid_from_rows(['#...#', '.###.', '.#.#.', '.###.', '#...#']), 1, 'win', 0),
    (grid_from_rows(['##...', '.##..', '..##.', '...##', '....#']), 4, 'win', 1),
    (grid_from_rows(['#####', '#....', '###..', '#....', '#....']), 6, 'fail', 0),
    (grid_from_rows(['..#..', '.###.', '#####', '.###.', '..#..']), 8, 'win', 2),
    (grid_from_rows(['#.#.#', '#####', '..#..', '#####', '#.#.#']), 10, 'win', 3),
]


def main():
    rom, symf = sys.argv[1:3]
    sym = {}
    for line in open(symf):
        p = line.split()
        try:
            sym[p[0]] = int(p[1], 16)
        except (IndexError, ValueError):
            pass
    LS = sym.get('LEVEL_STEP', 16)  # level_counter: shift * LS + position
    m = Machine(open(rom, 'rb').read())
    m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)

    def addr(name, k=0):
        return sym[name] - 0x80 + k

    def R(name, k=0):
        return m.ram[addr(name, k)]

    def W(name, v, k=0):
        m.ram[addr(name, k)] = v & 0xFF

    def frame(fire=False):
        m.swcha = 0xFF
        m.inpt4 = 0 if fire else 0x80
        m.run_frame()

    def override(shape, shift):
        cols = shapes.column_bytes(shape)
        for k in range(5):
            W('target_shape', cols[k], k)
            W('grid_test', cols[k], k)
        W('test_rot', 0)
        W('level_counter', shift * LS + 1)
        W('tank_dry', 0)

    failures = []

    def check(ok, what):
        print(('  ok   ' if ok else '  FAIL ') + what)
        if not ok:
            failures.append(what)

    # power on, then press fire on the title
    for i in range(4000):
        frame(fire=R('game_mode') == GM_TITLE and i % 20 < 2)
        if R('game_mode') == GM_SHAPE:
            break
    check(R('game_mode') == GM_SHAPE, 'reached play from power on (frame %d)' % i)

    # the first board was the ROM's own (the tutorial's first, the title's
    # default): win it, and as the page does after the tutorial, move the
    # level to the first case's shift in its exit, to reach the first override
    handoff = [CASES[0][1] * LS]
    cols0 = [R('target_shape', k) for k in range(5)]
    for k in range(5):
        W('grid', cols0[k], k)

    for n, (shape, shift, outcome, rot) in enumerate(CASES):
        want = shapes.column_bytes(shape)
        print('case %d: shift %d, %s at %d quarter turns' % (n, shift, outcome, rot))
        for line in shapes.grid_text(shape):
            print('    ' + line)
        attempts = 2 if outcome == 'fail' else 1
        for attempt in range(attempts):
            modes = []
            for i in range(3000):
                frame()
                g = R('game_mode')
                if not modes or modes[-1] != g:
                    modes.append(g)
                if handoff and g in WIN_EXIT_MODES:
                    W('level_counter', handoff[0])
                if g in OVERRIDE_MODES:
                    handoff.clear()
                    override(shape, shift)
                if g == GM_SHAPE:
                    break
            seen = ' '.join(NAMES.get(x, str(x)) for x in modes)
            check(R('game_mode') == GM_SHAPE, 'back in play: ' + seen)
            check(not ({GM_INSTRUCT, GM_BOSS, GM_GAMEOVER} & set(modes)),
                  'no instructions, boss or game over between boards')
            check(any(x in OVERRIDE_MODES for x in modes), 'an override mode came before play')
            for _ in range(30):
                frame()
            got = [R('target_shape', k) for k in range(5)]
            check(got == want, 'target_shape is the chosen shape (%s)' % ' '.join('%02x' % b for b in got))
            check(R('level_counter') // LS == shift, 'level_counter is shift %d ($%02x)' % (shift, R('level_counter')))
            check(R('tank_dry') < 8, 'the tank is full (tank_dry %d)' % R('tank_dry'))

            if outcome == 'fail' and attempt == 0:
                # take away a block the target needs, in every rotation's view
                board = shape & ~(1 << (shapes.N * shapes.N - 1 - 0))  # row 0, col 0
                cols = shapes.column_bytes(board)
                expect = GM_FAIL
            else:
                cols = shapes.column_bytes(shapes.rot_k(shape, rot))
                expect = GM_WIN
            for k in range(5):
                W('grid', cols[k], k)
            result = None
            for _ in range(30):
                frame()
                if R('game_mode') in (GM_WIN, GM_FAIL):
                    result = R('game_mode')
                    break
            check(result == expect, 'board %s gives %s' % (
                'missing a needed block' if expect == GM_FAIL else 'formed',
                NAMES.get(result, str(result))))

    print('%d failed checks' % len(failures))
    sys.exit(1 if failures else 0)


if __name__ == '__main__':
    main()
