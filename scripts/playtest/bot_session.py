"""Play the playtest page's study on the headless harness with a scripted
player, and write a session in the page's format (for analyze.py).

    python3 scripts/playtest/bot_session.py ROM SYM STUDY_JSON OUT_JSON
        [--boards N] [--seed S] [--hesitate MEAN] [--error P] [--abort P]
        [--shift K]

The page's controller, as playtest.js runs it: first the game's own
tutorial boards (study.tutorial: the title held on TUTORIAL, no override,
then the handoff to the shift in the last one's exit), then the same
override (target, grid_test, test_rot, level_counter, a full tank) in the
same modes, the same attempt records (three tries at a shape, then the
next), and the same delta log. The player, with known habits, so analyze.py's measures can be
checked against them:

  --hesitate  mean frames of idle before each decision (exponential)
  --error     chance a melt goes to a block the target needs in every
              orientation the board can still form (a recognition error: the
              pod is steady when fire is pressed)
  --abort     chance a charge is let go early and pressed again
  ratings     1 + the attempt's turns, capped at 5

It plays by the rules a person would: keep to one orientation the board
can still form, melt an exposed block it doesn't need, and turn (up) when
none is left. It reports the habits it actually showed.
"""
import argparse
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'harness'))
sys.path.insert(0, os.path.join(HERE, '..'))
sys.path.insert(0, HERE)
from vcs import Machine  # noqa: E402
import shapes  # noqa: E402
from analyze import cols_to_int, fits, exposed, bit  # noqa: E402

STICK_NONE, STICK_LEFT, STICK_RIGHT, STICK_UP = 0xFF, 0xBF, 0x7F, 0xEF


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('rom')
    ap.add_argument('sym')
    ap.add_argument('study')
    ap.add_argument('out')
    ap.add_argument('--boards', type=int, default=8, help='study boards after the warm-ups')
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--hesitate', type=float, default=30)
    ap.add_argument('--error', type=float, default=0.05)
    ap.add_argument('--abort', type=float, default=0.1)
    ap.add_argument('--shift', type=int, default=1, help='1 to num_shifts - 1 (0 is the tutorial)')
    ap.add_argument('--player', default='bot')
    a = ap.parse_args()

    study = json.load(open(a.study))
    LS = study.get('level_step', 16)  # level_counter: shift * LS + position
    a.shift = max(1, min(study.get('num_shifts', 11) - 1, a.shift))
    BOARD = study['shift_board'][a.shift] if 'shift_board' in study else 1
    sym = {}
    for line in open(a.sym):
        p = line.split()
        try:
            sym[p[0]] = int(p[1], 16)
        except (IndexError, ValueError):
            pass
    m = Machine(open(a.rom, 'rb').read())
    m.cpu.pc = m.read(0xFFFC) | (m.read(0xFFFD) << 8)
    rng = random.Random(a.seed)

    offsets = []
    for f in study['fields']:
        offsets += [f['offset'] + k for k in range(f['size'])]

    def off(name, k=0):
        for f in study['fields']:
            if f['name'] == name:
                return f['offset'] + k
        return study['ram'][name] + k

    def R(name, k=0):
        return m.ram[off(name, k)]

    # as the page picks: round robin over the tiers' shuffled pools
    tiers = {}
    for s in study['study']:
        tiers.setdefault(s['tier'], []).append(s)
    lists = [rng.sample(tiers[t], len(tiers[t])) for t in sorted(tiers)]
    rng.shuffle(lists)
    picks = [l[i] for i in range(max(map(len, lists))) for l in lists if i < len(l)][:a.boards]
    rng.shuffle(picks)
    queue = [{'kind': 'tutorial', 'board': i, 'shape': {'id': 'tutorial-%d' % (i + 1)}}
             for i in range(study.get('tutorial', 0))] + \
            [{'kind': 'warmup', 'shape': s} for s in study['warmups']] + \
            [{'kind': 'study', 'shape': s} for s in picks[:a.boards]]
    session = {
        'format': 1, 'study_hash': study['study_hash'], 'rom': a.rom, 'rom_sha256': None,
        'player': a.player, 'started': '2026-01-01T00:00:00.000Z', 'ended': None, 'complete': False,
        'user_agent': 'bot_session.py', 'shift': a.shift, 'seed': a.seed, 'max_attempts': 3,
        'fields': study['fields'], 'queue': [{'kind': q['kind'], 'id': q['shape']['id']} for q in queue],
        'attempts': [], 'events': [], 'log': [],
        'bot': {'hesitate': a.hesitate, 'error': a.error, 'abort': a.abort},
    }
    M = study['modes']
    st = {'qi': 0, 'here': 0, 'attempt': None, 'prev': None, 'prev_mode': -1, 'n': 0, 'handoff': False}
    shown = {'idle': [], 'errors': 0, 'aborts': 0, 'melts': 0, 'turns': 0}

    # the page's controller, once a frame (after the frame ran)
    def page():
        ram = m.ram
        vals = [ram[o] for o in offsets]
        row = [st['n'], st['n'] * 17, ram[study['ram']['frame']]]
        for k, v in enumerate(vals):
            if st['prev'] is None or st['prev'][k] != v:
                row += [k, v]
        if len(row) > 3:
            session['log'].append(row)
        st['prev'] = vals
        mode = ram[off('game_mode')]
        q = queue[st['qi']] if st['qi'] < len(queue) else None
        if q and q['kind'] == 'tutorial':
            if mode == M['title']:
                ram[study['ram']['game_opts']] &= ~study['opt_shift1'] & 0xff
        elif (st['handoff'] or q) and mode in M['win_exit']:
            ram[off('level_counter')] = a.shift * LS + BOARD - 1
        elif q and mode in M['override']:
            cols = q['shape']['cols']
            for k in range(5):
                ram[off('target_shape', k)] = cols[k]
                ram[study['ram']['grid_test'] + k] = cols[k]
            ram[study['ram']['test_rot']] = 0
            ram[off('level_counter')] = a.shift * LS + BOARD
            ram[off('tank_dry')] = 0
        elif q and mode == M['shape'] and 'tutor_flags' in study['ram']:
            ram[study['ram']['tutor_flags']] &= ~study['regrow_bit'] & 0xff  # no regrowth
        if st['handoff'] and mode in M['override']:
            st['handoff'] = False
        if mode != st['prev_mode']:
            if mode == M['shape'] and not st['attempt'] and q:
                st['here'] += 1
                st['attempt'] = {
                    'kind': q['kind'], 'id': q['shape']['id'], 'index': st['qi'],
                    'attempt': st['here'], 'shift': ram[off('level_counter')] // LS,
                    'start_n': st['n'], 'start_ms': st['n'] * 17,
                    'target_ok': ram[off('level_counter')] == q['board'] if q['kind'] == 'tutorial' else
                    all(ram[off('target_shape', k)] == q['shape']['cols'][k] for k in range(5)),
                    'tank_start': ram[off('tank_dry')]}
            elif st['attempt'] and st['prev_mode'] == M['shape'] and mode in (M['win'], M['fail'], M['gameover']):
                att = st['attempt']
                att['outcome'] = {M['win']: 'win', M['fail']: 'fail'}.get(mode, 'dry')
                att['end_n'] = st['n']
                att['end_ms'] = st['n'] * 17
                att['tank_end'] = ram[off('tank_dry')]
                session['attempts'].append(att)
                st['attempt'] = None
                if att['kind'] == 'tutorial':
                    if att['outcome'] == 'win':
                        nq = queue[st['qi'] + 1] if st['qi'] + 1 < len(queue) else None
                        st['handoff'] = not nq or nq['kind'] != 'tutorial'
                        st['qi'] += 1
                        st['here'] = 0
                elif att['outcome'] == 'win':
                    turns = st.get('turns_here', 0)
                    att['rating'] = min(5, 1 + turns)
                    st['qi'] += 1
                    st['here'] = 0
                elif st['here'] >= 3:
                    st['qi'] += 1
                    st['here'] = 0
        st['prev_mode'] = mode
        st['n'] += 1

    def frame(stick=STICK_NONE, fire=False):
        m.swcha = stick
        m.inpt4 = 0 if fire else 0x80
        m.run_frame()
        page()

    # ---- the player
    def sx(b):
        return b - 256 if b > 127 else b    # board_x: signed pixels from its place

    CHARGED = sym.get('BLOCK_FIRE_THRESHOLD', 56)

    def steer(col):
        # the stick toward the column, or none while on it, or while the
        # board's drift is bringing it here (a person waits for it)
        tc, bx = R('target_col'), sx(R('board_x'))
        drift, st['bx'] = bx - st.get('bx', bx), bx
        if tc == col:
            return STICK_NONE
        if tc == 0xFF:                  # not under the board: walk toward it
            return STICK_LEFT if R('player_x') > 80 + bx else STICK_RIGHT
        if drift and (col < tc) == (drift > 0):
            return STICK_NONE
        return STICK_LEFT if tc > col else STICK_RIGHT

    def plan():
        """The next action: ('melt', col, needed) or ('turn',)."""
        grid = cols_to_int([R('grid', k) for k in range(5)])
        target = cols_to_int([R('target_shape', k) for k in range(5)])
        # an orientation the board can still form, with a block to melt from
        # here: the last one if it still has one, else the first that does
        ks = fits(grid, target)

        def split(k):
            want = shapes.rot_k(target, k)
            free, needed = [], []
            for (c, r) in exposed(grid):
                (needed if want & bit(r, c) else free).append(c)
            return free, needed
        order = ([st['k']] if st.get('k') in ks else []) + [k for k in ks if k != st.get('k')]
        st['k'] = next((k for k in order if split(k)[0]), order[0] if order else 0)
        free, needed = split(st['k'])
        needed = [c for c in needed if not any(split(k)[0].count(c) for k in ks)]
        if needed and rng.random() < a.error:
            return ('melt', rng.choice(needed), True)
        if free:
            return ('melt', rng.choice(free), False)
        return ('turn',)

    for i in range(4000):
        frame(fire=R('game_mode') == M['title'] and i % 20 < 2)
        if R('game_mode') == M['shape']:
            break

    guard = 0
    while st['qi'] < len(queue) and guard < 400000:
        guard += 1
        if R('game_mode') != M['shape']:
            st['turns_here'] = 0 if st['attempt'] is None and R('game_mode') in M['override'] else st.get('turns_here', 0)
            if R('game_mode') == M['title']:
                frame(fire=True)
            frame()
            continue
        idle = int(rng.expovariate(1.0 / a.hesitate)) if a.hesitate > 0 else 0
        shown['idle'].append(idle)
        for _ in range(idle):
            frame()
        act = plan()
        if act[0] == 'turn':
            shown['turns'] += 1
            st['turns_here'] = st.get('turns_here', 0) + 1
            for _ in range(3):
                frame(STICK_UP)
            while R('game_mode') == M['shape'] and (R('shape_rot') or R('shape_rot_dir')):
                frame()
            continue
        col, needed = act[1], act[2]
        walk = 0
        st['bx'] = sx(R('board_x'))
        while R('game_mode') == M['shape'] and R('target_col') != col and walk < 600:
            walk += 1
            frame(steer(col))
        if R('game_mode') != M['shape'] or R('target_col') != col:
            continue                    # (out of reach this time: plan again)
        if rng.random() < a.abort:
            shown['aborts'] += 1
            for _ in range(rng.randint(8, 40)):
                frame(fire=True)
            frame()
        before = [R('grid', k) for k in range(5)]
        for _ in range(300):
            # charge, keeping under the column (a board can drift): a full
            # charge shoots the moment it's under a block, so let go while off it
            on = R('target_col') == col
            frame(steer(col), fire=on or R('player_fire') < CHARGED - 8)
            if [R('grid', k) for k in range(5)] != before or R('game_mode') != M['shape']:
                break
        frame()
        shown['melts'] += 1
        shown['errors'] += needed

    session['complete'] = st['qi'] >= len(queue)
    session['ended'] = '2026-01-01T01:00:00.000Z'
    json.dump(session, open(a.out, 'w'))
    print('%s: %d boards, %d attempts, %d snapshots; habits shown: mean idle %.1f, %d melts (%d at needed blocks), %d aborted charges, %d turns' % (
        a.out, st['qi'], len(session['attempts']), st['n'],
        sum(shown['idle']) / max(1, len(shown['idle'])), shown['melts'], shown['errors'],
        shown['aborts'], shown['turns']))


if __name__ == '__main__':
    main()
