"""Turn playtest sessions into tables: attempts, decisions and shapes.

    python3 scripts/playtest/analyze.py STUDY_JSON SESSION.json ... [--out DIR]

SESSION files are the playtest page's downloads (or bot_session.py's, in
the same format). Writes DIR/attempts.csv, DIR/decisions.csv and
DIR/shapes.csv (default: the current directory) and prints a summary.

Times are in snapshots: the RAM frames the page received, one a game frame
unless the display dropped one (the summary counts those).

An attempt is one board from play to its win, fail or dry tank. Its
actions are its melts (a block gone from the grid) and its turns (the
board starting a quarter turn). Each action is a decision, timed from the
end of the one before (the melt, the turn landing, or play starting):

  idle      snapshots with no input before the first stick or fire, after
            letting go of what the last action held (0 for a melt that came
            while fire was still held: continued down the same column)
  move      snapshots with the stick left or right
  total     snapshots to the action itself

For a melt: the column and row on screen, whether the target still fits
afterwards (safe), and at the decision's start the exposed blocks (each
column's lowest) that were safe and unsafe to melt, and the board's angle
to the target image (the fewest quarter turns between any orientation the
board still fits and the image's; 0, 1 or 2). A fail's fatal melt is an
aim slip if the pod changed column while fire was held for it, or the
stick was held as fire was pressed, with a safe block in a neighbouring
column; otherwise a recognition error. A fail with no such melt ran out of
power (dry). A fire press that ends without a
melt is an aborted charge (its power is spent all the same).

Per attempt: outcome, snapshots in play, melts, turns, reversals (a turn
straight back), aborted charges, power used (tank_dry units), the fewest
turns a plan needs, and the rating (on a win).

Per shape, over sessions: plays, first-try wins, fails, mean idle per
decision, mean snapshots to clear, extra turns, aborted charges, rating.
With 2 or more sessions, the split-half reliability (Spearman-Brown) of the
per-shape means, the ceiling any model of them can reach.
"""
import argparse
import csv
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..'))
import shapes  # noqa: E402

N = shapes.N
NEUTRAL = 0x8f      # player_input at rest: fire up (bit 7), stick centred
FIRE = 0x80         # bit clear: pressed
LEFT, RIGHT = 0x04, 0x08


def cols_to_int(cols):
    rows = []
    for r in range(N):
        v = 0
        for c in range(N):
            v = (v << 1) | ((cols[c] >> (7 - r)) & 1)
        rows.append(v)
    return shapes.from_rows(rows)


def bit(r, c):
    return 1 << (N * (N - 1 - r) + (N - 1 - c))


def fits(grid, target):
    """Orientations k (quarter turns) the board can still form."""
    return [k for k in range(4) if shapes.rot_k(target, k) & ~grid == 0]


def exposed(grid):
    """(column, row) of each column's lowest block: what a shot melts."""
    out = []
    for c in range(N):
        for r in range(N - 1, -1, -1):
            if grid & bit(r, c):
                out.append((c, r))
                break
    return out


def angle(ks):
    return min(min(k, 4 - k) for k in ks) if ks else None


class Timeline:
    """A session's logged fields at every snapshot from its log rows."""

    def __init__(self, session):
        self.names = []
        for f in session['fields']:
            if f['size'] == 1:
                self.names.append(f['name'])
            else:
                self.names += ['%s%d' % (f['name'], k) for k in range(f['size'])]
        self.idx = {name: i for i, name in enumerate(self.names)}
        self.rows = session['log']
        last = self.rows[-1][0] if self.rows else 0
        self.state = [None] * (last + 1)
        vals = [0] * len(self.names)
        r = 0
        self.dropped = 0
        prev = None
        for n in range(last + 1):
            if r < len(self.rows) and self.rows[r][0] == n:
                row = self.rows[r]
                for i in range(3, len(row), 2):
                    vals[row[i]] = row[i + 1]
                if prev is not None and row[0] - prev[0] == 1 and (row[2] - prev[2]) % 256 not in (0, 1):
                    self.dropped += (row[2] - prev[2]) % 256 - 1
                prev = row
                r += 1
            self.state[n] = tuple(vals)

    def get(self, n, name):
        return self.state[n][self.idx[name]]

    def grid(self, n):
        return cols_to_int([self.get(n, 'grid%d' % k) for k in range(N)])

    def target(self, n):
        return cols_to_int([self.get(n, 'target_shape%d' % k) for k in range(N)])


def analyze_attempt(tl, a, shape):
    """The attempt's decisions, and its row for attempts.csv."""
    s0, s1 = a['start_n'], min(a['end_n'], len(tl.state) - 1)
    g = tl.get
    target = cols_to_int(shape['cols'])
    decisions = []
    melts = turns = reversals = aborted = 0
    last_turn_dir = None
    win_start = s0
    press_at = None             # snapshot fire went down, and the column then
    press_col = None
    melted_in_press = False
    prev_grid = tl.grid(s0)
    prev_rot = (g(s0, 'shape_rot'), g(s0, 'shape_rot_dir'))
    turning = False
    fatal = None

    def window(end):
        # skip input still held from the last action (fire after a melt): a
        # melt that comes before it is let go continued down the column, 0 idle
        n = win_start
        while n < end and g(n, 'player_input') != NEUTRAL:
            n += 1
        idle = 0
        while n < end and g(n, 'player_input') == NEUTRAL:
            idle += 1
            n += 1
        move = sum(1 for n in range(win_start, end + 1)
                   if (~g(n, 'player_input')) & (LEFT | RIGHT))
        return {'idle': idle, 'move': move, 'total': end - win_start}

    for n in range(s0 + 1, s1 + 1):
        inp, pinp = g(n, 'player_input'), g(n - 1, 'player_input')
        if not (inp & FIRE) and pinp & FIRE:
            press_at, press_col, melted_in_press = n, g(n, 'target_col'), False
        if inp & FIRE and not (pinp & FIRE) and press_at is not None:
            if not melted_in_press:
                aborted += 1
            press_at = None
        rot, rdir = g(n, 'shape_rot'), g(n, 'shape_rot_dir')
        grid = tl.grid(n)
        if rdir and not prev_rot[1]:
            # a turn starts
            turns += 1
            d = 1 if rdir < 0x80 else -1
            rev = last_turn_dir is not None and d == -last_turn_dir
            reversals += rev
            dec = {'kind': 'turn', 'n': n, 'dir': d, 'reversal': int(rev)}
            dec.update(window(n))
            decisions.append(dec)
            last_turn_dir = d
            turning = True
        elif turning and not rdir and not rot:
            turning = False
            win_start = n
        if not turning and shapes.popcount(grid) < shapes.popcount(prev_grid):
            gone = prev_grid & ~grid
            r = c = None
            for rr in range(N):
                for cc in range(N):
                    if gone & bit(rr, cc):
                        r, c = rr, cc
            before = fits(prev_grid, target)
            after = fits(grid, target)
            safe_n = unsafe_n = 0
            for (cc, rr) in exposed(prev_grid):
                if fits(prev_grid & ~bit(rr, cc), target):
                    safe_n += 1
                else:
                    unsafe_n += 1
            dec = {'kind': 'melt', 'n': n, 'col': c, 'row': r, 'safe': int(bool(after)),
                   'exposed_safe': safe_n, 'exposed_unsafe': unsafe_n,
                   'angle': angle(before), 'continued': int(press_at is not None and melted_in_press)}
            dec.update(window(n))
            if not after and fatal is None:
                neighbour_safe = any(
                    abs(cc - c) == 1 and fits(prev_grid & ~bit(rr, cc), target)
                    for (cc, rr) in exposed(prev_grid))
                drift = press_col is not None and press_col != c
                stick = press_at is not None and (~g(press_at, 'player_input')) & (LEFT | RIGHT)
                fatal = 'aim_slip' if neighbour_safe and (drift or stick) else 'recognition'
                dec['error'] = fatal
            decisions.append(dec)
            melts += 1
            melted_in_press = True
            win_start = n
            last_turn_dir = None
        prev_grid = grid
        prev_rot = (rot, rdir)

    if a['outcome'] == 'fail' and fatal is None:
        fatal = 'dry'               # no block it needed was melted: the power ran out
    row = {
        'kind': a['kind'], 'id': a['id'], 'attempt': a['attempt'], 'shift': a['shift'],
        'outcome': a['outcome'], 'target_ok': int(a.get('target_ok', True)),
        'snapshots': s1 - s0, 'melts': melts, 'shots_needed': shape['shots'],
        'turns': turns, 'min_turns': shape['min_turns'],
        'extra_turns': turns - shape['min_turns'] if a['outcome'] == 'win' else '',
        'reversals': reversals, 'aborted': aborted,
        'power': a['tank_end'] - a['tank_start'],
        'idle_per_decision': round(sum(d['idle'] for d in decisions) / len(decisions), 1) if decisions else '',
        'error': fatal or '', 'rating': a.get('rating', ''),
        'tier': shape['tier'], 'estimate_s': shape['estimate_s'],
    }
    return row, decisions


def mean(xs):
    xs = [x for x in xs if x != '' and x is not None]
    return sum(xs) / len(xs) if xs else None


def pearson(xs, ys):
    pairs = [(x, y) for x, y in zip(xs, ys) if x is not None and y is not None]
    if len(pairs) < 3:
        return None
    mx = sum(p[0] for p in pairs) / len(pairs)
    my = sum(p[1] for p in pairs) / len(pairs)
    sxy = sum((x - mx) * (y - my) for x, y in pairs)
    sxx = sum((x - mx) ** 2 for x, _ in pairs)
    syy = sum((y - my) ** 2 for _, y in pairs)
    return sxy / (sxx * syy) ** 0.5 if sxx and syy else None


def split_half(per_shape_by_session, metric, reps=200, seed=1):
    """Spearman-Brown corrected correlation of per-shape means between random
    halves of the sessions."""
    sessions = sorted({s for v in per_shape_by_session.values() for s in v})
    if len(sessions) < 2:
        return None
    rng = random.Random(seed)
    rs = []
    for _ in range(reps):
        rng.shuffle(sessions)
        h = len(sessions) // 2
        A, B = set(sessions[:h]), set(sessions[h:])
        xs, ys = [], []
        for shape, by in per_shape_by_session.items():
            xs.append(mean([by[s][metric] for s in by if s in A]))
            ys.append(mean([by[s][metric] for s in by if s in B]))
        r = pearson(xs, ys)
        if r is not None:
            rs.append(r)
    if not rs:
        return None
    r = sum(rs) / len(rs)
    return 2 * r / (1 + r) if r > -1 else None


def write_csv(path, rows):
    if not rows:
        return
    keys = []
    for r in rows:
        for k in r:
            if k not in keys:
                keys.append(k)
    with open(path, 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=keys)
        w.writeheader()
        w.writerows(rows)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('study')
    ap.add_argument('sessions', nargs='+')
    ap.add_argument('--out', default='.')
    a = ap.parse_args()
    study = json.load(open(a.study))
    by_id = {s['id']: s for s in study['warmups'] + study['study']}

    attempts, decisions = [], []
    per_shape = {}          # id -> session -> per-shape metrics
    sids = set()
    for path in a.sessions:
        sess = json.load(open(path))
        sid = '%s %s' % (sess.get('player') or 'anon', sess['started'])
        if sid in sids:     # (bot sessions share a start time): the file's name too
            sid += ' ' + os.path.basename(path)
        sids.add(sid)
        if sess.get('study_hash') != study['study_hash']:
            print('%s: study %s, not %s: shapes are matched by id' % (
                path, sess.get('study_hash'), study['study_hash']))
        tl = Timeline(sess)
        rows = []
        for att in sess['attempts']:
            shape = by_id.get(att['id'])
            if shape is None or 'end_n' not in att:
                continue
            row, decs = analyze_attempt(tl, att, shape)
            row['session'] = sid
            rows.append(row)
            for d in decs:
                d.update({'session': sid, 'id': att['id'], 'attempt': att['attempt']})
            decisions += decs
        attempts += rows
        for row in rows:
            if row['kind'] != 'study' or not row['target_ok']:
                continue
            m = per_shape.setdefault(row['id'], {}).setdefault(sid, {
                'attempts': 0, 'fails': 0, 'win': 0, 'idle': [], 'snapshots': None,
                'extra_turns': None, 'aborted': 0, 'rating': None, 'power': 0})
            m['attempts'] += 1
            m['fails'] += row['outcome'] == 'fail'
            m['aborted'] += row['aborted']
            m['power'] += row['power']
            if row['idle_per_decision'] != '':
                m['idle'].append(row['idle_per_decision'])
            if row['outcome'] == 'win':
                m['win'] = 1
                m['snapshots'] = row['snapshots']
                m['extra_turns'] = row['extra_turns']
                m['rating'] = row['rating'] or None
        print('%s: %d attempts, %d snapshots, %d dropped frames%s' % (
            sid, len(rows), len(tl.state), tl.dropped, '' if sess.get('complete') else ' (incomplete)'))
        tut = [x for x in sess['attempts'] if x['kind'] == 'tutorial' and 'end_n' in x]
        if tut:
            print('  tutorial: %d boards won, %d fails, %.0f s' % (
                sum(x['outcome'] == 'win' for x in tut), sum(x['outcome'] == 'fail' for x in tut),
                sum(x['end_ms'] - x['start_ms'] for x in tut) / 1000))

    for by in per_shape.values():
        for m in by.values():
            m['idle'] = mean(m['idle'])
            m['first_try'] = int(m['win'] and m['attempts'] == 1)

    shape_rows = []
    for sid_, s in sorted(by_id.items()):
        by = per_shape.get(sid_)
        if not by:
            continue
        ms = list(by.values())
        shape_rows.append({
            'id': sid_, 'tier': s['tier'], 'shots': s['shots'], 'min_turns': s['min_turns'],
            'estimate_s': s['estimate_s'], 'plays': len(ms),
            'first_try_rate': round(mean([m['first_try'] for m in ms]), 2),
            'fails_per_play': round(mean([m['fails'] for m in ms]), 2),
            'idle_per_decision': round(mean([m['idle'] for m in ms]) or 0, 1),
            'snapshots_to_clear': round(mean([m['snapshots'] for m in ms]) or 0),
            'extra_turns': round(mean([m['extra_turns'] for m in ms]) or 0, 2),
            'aborted': round(mean([m['aborted'] for m in ms]), 2),
            'power': round(mean([m['power'] for m in ms]), 1),
            'rating': round(mean([m['rating'] for m in ms]) or 0, 2),
            'rows': ' '.join(s['rows']),
        })

    os.makedirs(a.out, exist_ok=True)
    write_csv(os.path.join(a.out, 'attempts.csv'), attempts)
    write_csv(os.path.join(a.out, 'decisions.csv'), decisions)
    write_csv(os.path.join(a.out, 'shapes.csv'), shape_rows)

    melts = [d for d in decisions if d['kind'] == 'melt']
    errs = [d.get('error') for d in melts if d.get('error')]
    print('\n%d attempts, %d decisions (%d melts, %d turns), %d fatal melts: %d recognition, %d aim slips' % (
        len(attempts), len(decisions), len(melts), len(decisions) - len(melts), len(errs),
        errs.count('recognition'), errs.count('aim_slip')))
    print('aborted charges: %d; turn reversals: %d' % (
        sum(r['aborted'] for r in attempts), sum(r['reversals'] for r in attempts)))
    for ang in (0, 1, 2):
        ds = [d for d in melts if d['angle'] == ang and not d['continued']]
        if ds:
            print('melts at %d quarter turns from the image: %3d, mean idle %.1f, unsafe %d' % (
                ang, len(ds), mean([d['idle'] for d in ds]), sum(1 for d in ds if not d['safe'])))
    if shape_rows:
        plays = [r['plays'] for r in shape_rows]
        print('\nstudy pool: %d of %d shapes played, %d by 2+ sessions, %d by 4+' % (
            len(shape_rows), len(study['study']), sum(p >= 2 for p in plays), sum(p >= 4 for p in plays)))
        print('per shape: correlation with shapes.py\'s estimate (r)')
        est = [r['estimate_s'] for r in shape_rows]
        for k in ('snapshots_to_clear', 'idle_per_decision', 'fails_per_play', 'rating'):
            r = pearson(est, [r[k] for r in shape_rows])
            print('  %-20s %s' % (k, 'n/a' if r is None else '%.2f' % r))
        print('split-half reliability over sessions (the ceiling for any model):')
        for k in ('snapshots', 'idle', 'fails', 'rating'):
            r = split_half(per_shape, k)
            print('  %-20s %s' % (k, 'n/a (needs 2+ sessions)' if r is None else '%.2f' % r))
    print('\nwrote attempts.csv, decisions.csv, shapes.csv to %s' % os.path.abspath(a.out))


if __name__ == '__main__':
    main()
