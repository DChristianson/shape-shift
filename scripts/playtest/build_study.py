"""Write the playtest page's study file: the RAM fields it reads and the
shapes it serves.

    python3 scripts/playtest/build_study.py SYM SHAPES_ASM OUT_JSON
        [--per-tier 24] [--session-per-tier 6] [--warmups 2] [--rom ROM]

From SYM (the ROM's symbol file): each logged field's offset in the RAM
snapshot ($80 = 0). From SHAPES_ASM (_shapes.asm): the library's shapes
from their comment lines (number, rows, tier, shapes.py's estimate). The
study pool is --per-tier shapes spread evenly over each tier; a session
plays --session-per-tier of each tier's, at random (the page's pick); the
warm-ups the easiest of tier 0 not in the pool. Each shape carries its column bytes (as
target_shape holds them), its blocks to shoot and the fewest turns any
plan needs. From the ROM (SYM's .a26 unless --rom): each shift's board
for the page to play, the first of positions 1-6 that doesn't start with a
block missing, so a study shape is played whole.

The page (site/playtest/) and bot_session.py both log the fields in this
order, so analyze.py reads either.
"""
import argparse
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..'))
import shapes  # noqa: E402

# (name, bytes): logged every frame they change, in this order
FIELDS = [
    ('game_mode', 1), ('level_counter', 1), ('player_input', 1),
    ('player_x', 1), ('player_fire', 1), ('shape_rot', 1), ('shape_rot_dir', 1),
    ('target_col', 1), ('target_row', 1), ('board_x', 1), ('board_y', 1),
    ('tank_dry', 1), ('grid', 5), ('target_shape', 5),
]
# read for control, not logged as changes: the frame counter (gaps), and the
# override's own targets
EXTRA = ['frame', 'grid_test', 'test_rot', 'game_opts', 'tutor_flags']

LINE = re.compile(r';\s+(\d+)\s+((?:[.#]{5} ){4}[.#]{5})\s+(\d+) cells ([\d.]+)s:')


def read_sym(path):
    sym = {}
    for line in open(path):
        p = line.split()
        try:
            sym[p[0]] = int(p[1], 16)
        except (IndexError, ValueError):
            pass
    return sym


def shift_boards(rom_path, sym):
    # per shift, the board the page plays: the first of positions 1-6 (never
    # a shift's first board or its boss) that doesn't start with a block
    # missing, read from the ROM's LEVEL_FLAGS (bank 7, one byte per board)
    rom = open(rom_path, 'rb').read()
    base = 7 * 4096 + (sym['LEVEL_FLAGS'] & 0xfff)
    ls, hole = sym['LEVEL_STEP'], sym['LEVEL_HOLE']
    boards = [None]
    for shift in range(1, sym['NUM_SHIFTS']):
        flags = rom[base + shift * ls:base + shift * ls + ls]
        boards.append(next(p for p in range(1, ls - 1) if not flags[p] & hole))
    return boards


def min_turns(s):
    # shapes.difficulty with only turns weighed: its plan is the fewest turns
    return shapes.difficulty(s, shapes.Weights(0, 1, 0, 0, 0))[2]


def read_library(path):
    lib, tier = [], -1
    for line in open(path):
        if line.startswith('; tier '):
            tier = int(line.split()[2])
            continue
        if line.startswith('; the bosses'):
            break                           # (a --pools library: shapes only)
        m = LINE.match(line)
        if not m:
            continue
        rows = m.group(2).split()
        s = shapes.from_rows([int(r.replace('.', '0').replace('#', '1'), 2) for r in rows])
        lib.append({
            'id': int(m.group(1)), 'tier': tier, 'rows': rows,
            'cols': shapes.column_bytes(s),
            'shots': shapes.N * shapes.N - shapes.popcount(s),
            'min_turns': min_turns(s),
            'estimate_s': float(m.group(4)),
        })
    return lib


def spread(items, k):
    if k >= len(items):
        return list(items)
    return [items[(2 * i + 1) * len(items) // (2 * k)] for i in range(k)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('sym')
    ap.add_argument('shapes_asm')
    ap.add_argument('out')
    ap.add_argument('--per-tier', type=int, default=24, help='the study pool, a tier')
    ap.add_argument('--session-per-tier', type=int, default=6,
                    help="a session's study shapes, a tier (the page's ?shapes= overrides)")
    ap.add_argument('--warmups', type=int, default=2)
    ap.add_argument('--tutorial', type=int, default=3,
                    help="the game's own tutorial boards played first (0 none)")
    ap.add_argument('--rom', help='the ROM the symbols are for (default: SYM with .a26)')
    a = ap.parse_args()

    sym = read_sym(a.sym)
    fields = []
    for name, n in FIELDS:
        fields.append({'name': name, 'offset': sym[name] - 0x80, 'size': n})
    extra = {name: sym[name] - 0x80 for name in EXTRA}

    lib = read_library(a.shapes_asm)
    tiers = sorted({x['tier'] for x in lib})
    study = []
    for t in tiers:
        study += spread([x for x in lib if x['tier'] == t], a.per_tier)
    chosen = {x['id'] for x in study}
    warmups = [x for x in lib if x['tier'] == tiers[0] and x['id'] not in chosen][:a.warmups]

    body = {
        'format': 1,
        'fields': fields,
        'ram': extra,
        'modes': {'shape': 0, 'win': 1, 'fail': 2, 'title': 4, 'gameover': 9,
                  'override': [6, 10, 11, 18], 'win_exit': [1, 12, 13, 19]},
        'opt_shift1': 1,
        'level_step': sym.get('LEVEL_STEP', 16),  # level_counter: shift * level_step + position
        'num_shifts': sym['NUM_SHIFTS'],            # the tutorial and shifts 1 to num_shifts - 1
        'shift_board': shift_boards(a.rom or os.path.splitext(a.sym)[0] + '.a26', sym),
        'regrow_bit': sym['SHIFT_REGROW'],          # tutor_flags: the page clears it in play
        'tutorial': a.tutorial,
        'session_per_tier': a.session_per_tier,      # a session's picks from each tier's pool
        'warmups': warmups,
        'study': study,
    }
    text = json.dumps(body, indent=1)
    body['study_hash'] = hashlib.sha256(text.encode()).hexdigest()[:12]
    with open(a.out, 'w') as f:
        json.dump(body, f, indent=1)
        f.write('\n')
    sys.stderr.write('%s: %d study shapes (%s per tier, %s a tier a session), %d warm-ups, hash %s\n' % (
        a.out, len(study), a.per_tier, a.session_per_tier, len(warmups), body['study_hash']))


if __name__ == '__main__':
    main()
