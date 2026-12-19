"""Features of each shape that might explain how hard people find it.

    python3 scripts/playtest/shape_features.py [--study STUDY_JSON] [--out CSV]
                                               [--outcomes SHAPES_CSV]

By default it scores the 100 library shapes in _shapes.asm; with --study,
only the playtest study's shapes (its warm-ups and study set). It writes
one row a shape (default shape_features.csv), keyed by the library id, so
it joins with analyze.py's shapes.csv. With --outcomes SHAPES_CSV it also
prints each feature's rank correlation with each per-shape outcome.

It always prints how the features correlate with each other over the shapes
scored: features that move together can't be told apart by play on these
shapes, and need probe shapes that vary one at a time.

Each shape is solved exactly. A state is the board (in screen coordinates:
a shot melts the lowest block of a column) and the pod's column. The board
starts full; any rotation of the target wins; a melt that leaves no
rotation of the target on the board fails. Costs, measured from the ROM:

  melt    56 frames of charge, about 4 power units
  turn    21 frames a quarter turn, about 4 power units
  travel  9 frames a column (1 pixel a frame, 9 pixel columns)

The plan is the cheapest in power (fewest turns), then in frames; among
equal plans it keeps the board nearest the image's orientation. The pod
starts at the middle column. The board's own movement in a shift (sway,
spin, ...) is left out: that belongs to the shift, not the shape.

Features (columns):

  execution
    shots          blocks to melt
    min_turns      fewest quarter turns of any plan (exact; shapes.py's
                   estimate walks one direction only)
    min_power      4 units a melt and a turn
    plan_frames    the plan's frames: charge, turns and travel
    travel_cols    columns the pod crosses in the plan

  puzzle structure, over the plan's melts
    trap_density   mean share of the exposed blocks (each column's lowest)
                   that would fail the board
    near_miss      melts with a failing block in a neighbouring column:
                   off by one column breaks the board
    stop_risk      melts whose column's next block would fail: holding fire
                   on, as the auto-repeat does, breaks the board
    forced_steps   decisions with two or more safe options but one best

  recognition
    rotations      distinct rotations of the target (1, 2 or 4)
    chiral         1 if its mirror image is a different shape
    rot_distance   fewest cells by which two distinct rotations differ
                   (blank with 1 rotation)
    mirror_distance  fewest cells between the target and any rotation of its
                   mirror image (0 if not chiral)
    boundary       edges between a block and an empty cell inside the box
    parts          separate groups of blocks; notches: separate groups of
                   empty cells
    commit_step    the plan's melts before the board fits only one rotation
                   of the target (how long the player keeps a choice)
    mean_angle     mean quarter turns (0 to 2) between the board and the
                   image at the plan's melts; angle2_share: the share at 2

  order planning
    greedy_extra_turns  mean extra turns over 64 random greedy players: melt
                   any safe exposed block until none is left, then turn the
                   way that offers the most safe melts
    greedy_optimal the share of those that needed no extra turn
    lookahead_max  the deepest lookahead any of the plan's decisions needs:
                   the fewest steps ahead (power cost so far, plus the
                   melts left) for every best-scoring choice to be a best
                   one in fact. 1: the next move's result is enough
    lookahead_mean mean of that over the plan's decisions with a choice
"""
import argparse
import csv
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '..', '..')
sys.path.insert(0, os.path.join(HERE, '..'))
sys.path.insert(0, HERE)
import shapes  # noqa: E402
from build_study import read_library  # noqa: E402

N = shapes.N
FULL = (1 << N * N) - 1
MELT_FRAMES, TURN_FRAMES, COL_FRAMES = 56, 21, 9
POWER_UNITS = 4          # a melt or a quarter turn
START_COL = N // 2
LOOKAHEAD_CAP = N * N  # past the longest plan: every decision resolves
GREEDY_RUNS = 64
INF = float('inf')


def bit(r, c):
    return 1 << (N * (N - 1 - r) + (N - 1 - c))


def lowest(g, c):
    for r in range(N - 1, -1, -1):
        if g & bit(r, c):
            return r
    return None


def popcount(s):
    return bin(s).count('1')


class Board:
    """The target's rotations and the moves on a board that must keep one."""

    def __init__(self, target):
        self.target = target
        self.rots = [shapes.rot_k(target, k) for k in range(4)]
        self.wins = set(self.rots)
        self.size = popcount(target)
        self._rot = {}

    def fits(self, g):
        return [k for k in range(4) if self.rots[k] & ~g == 0]

    def won(self, g):
        return g in self.wins

    def turn(self, g, q):
        key = (g, q)
        if key not in self._rot:
            self._rot[key] = shapes.rot_k(g, q)
        return self._rot[key]

    def melts(self, g):
        """(column, row, board after, safe) for each column with a block."""
        out = []
        for c in range(N):
            r = lowest(g, c)
            if r is None:
                continue
            g2 = g & ~bit(r, c)
            out.append((c, r, g2, bool(self.fits(g2))))
        return out


def angle(ks):
    return min(min(k, 4 - k) for k in ks) if ks else None


class Solver:
    """Cheapest cost to win from (board, pod column), turns or melts next.

    A turn is one decision of 1, 2 or 3 quarter turns (q, at min(q, 4 - q)
    quarters' cost); no turn follows a turn, as turning twice is one turn."""

    def __init__(self, board, melt, quarter, col):
        self.b, self.melt, self.quarter, self.col = board, melt, quarter, col
        self.memo = {}

    def options(self, g, pod, turned=False):
        """(kind, arg, cost, next state) for each move that keeps the board."""
        out = []
        for c, r, g2, safe in self.b.melts(g):
            if safe:
                out.append(('melt', c, abs(pod - c) * self.col + self.melt, (g2, c, False)))
        if not turned:
            for q in (1, 3, 2):
                out.append(('turn', q, min(q, 4 - q) * self.quarter, (self.b.turn(g, q), pod, True)))
        return out

    def value(self, g, pod, turned=False):
        if self.b.won(g):
            return 0
        key = (g, pod, turned)
        v = self.memo.get(key)
        if v is None:
            self.memo[key] = INF            # a turn can't reach itself; guard anyway
            v = INF
            for _, _, cost, nxt in self.options(g, pod, turned):
                v = min(v, cost + self.value(*nxt))
            self.memo[key] = v
        return v

    def q(self, g, pod, turned=False):
        return [(o, o[2] + self.value(*o[3])) for o in self.options(g, pod, turned)]


def lookahead_needed(solver, g, pod, turned, best):
    """Fewest steps ahead (cost so far, plus melts left as the estimate) for
    every best-scoring choice to be a best one in fact; None with no choice."""
    opts = solver.q(g, pod, turned)
    good = {id(o) for o, v in opts if v == best}
    if len(opts) < 2 or len(good) == len(opts):
        return None
    memo = {}

    def est(g, pod, turned, depth):
        if solver.b.won(g):
            return 0
        if depth == 0:
            return (popcount(g) - solver.b.size) * solver.melt
        key = (g, pod, turned, depth)
        if key not in memo:
            memo[key] = min((cost + est(*nxt, depth - 1)
                             for _, _, cost, nxt in solver.options(g, pod, turned)), default=INF)
        return memo[key]

    for k in range(1, LOOKAHEAD_CAP + 1):
        scores = [(o, o[2] + est(*o[3], k - 1)) for o, _ in opts]
        top = min(v for _, v in scores)
        if all(id(o) in good for o, v in scores if v == top):
            return k
    return LOOKAHEAD_CAP + 1


def plan(board):
    """The plan's decisions: power first, then frames, then the angle."""
    # power-major cost: a quarter turn outweighs any frames a plan can spend
    big = 10 ** 6
    timed = Solver(board, MELT_FRAMES, big + TURN_FRAMES, COL_FRAMES)
    power = Solver(board, 1, 1, 0)
    g, pod, turned = FULL, START_COL, False
    steps = []
    while not board.won(g):
        opts = timed.q(g, pod, turned)
        best = min(v for _, v in opts)
        if best == INF:
            raise RuntimeError('no plan from %x' % g)
        good = [o for o, v in opts if v == best]

        def pref(o):
            nxt = o[3]
            return (angle(board.fits(nxt[0])) or 0, o[0] != 'melt', abs(pod - o[1]) if o[0] == 'melt' else o[1])

        kind, arg, cost, nxt = min(good, key=pref)
        pv = power.value(g, pod, turned)
        popts = power.q(g, pod, turned)
        step = {
            'kind': kind, 'arg': arg, 'frames': cost % big,
            'turns': cost // big, 'angle': angle(board.fits(g)), 'fits': len(board.fits(g)),
            'options': len(popts),
            'best_options': sum(1 for _, v in popts if v == pv),
            'lookahead': lookahead_needed(power, g, pod, turned, pv),
        }
        if kind == 'melt':
            ms = board.melts(g)
            unsafe = {c for c, _, _, safe in ms if not safe}
            step.update({
                'exposed': len(ms), 'unsafe': len(unsafe),
                'safe': len(ms) - len(unsafe),
                'near_miss': int(bool(unsafe & {arg - 1, arg + 1})),
                'travel': abs(pod - arg),
            })
            g2 = nxt[0]
            r2 = lowest(g2, arg)
            step['stop_risk'] = int(r2 is not None and not board.fits(g2 & ~bit(r2, arg)))
        steps.append(step)
        g, pod, turned = nxt
    # the power solver weighs a melt and a quarter turn alike: the rest are turns
    return steps, power.value(FULL, START_COL) - (N * N - board.size)


def greedy(board, rng):
    """Quarter turns a greedy player takes: melts safe blocks in any order
    until none is left, then turns the way that offers the most."""
    g, pod, turns = FULL, START_COL, 0
    while not board.won(g):
        safe = [(c, g2) for c, _, g2, ok in board.melts(g) if ok]
        if safe:
            pod, g = rng.choice(safe)
            continue
        offers = []
        for q in (1, 3, 2):
            g2 = board.turn(g, q)
            offers.append((sum(ok for *_, ok in board.melts(g2)), -min(q, 4 - q), rng.random(), q, g2))
        n, cost, _, q, g = max(offers)
        if n == 0:
            raise RuntimeError('greedy stuck at %x' % g)
        turns += -cost
    return turns


def components(cells):
    cells = set(cells)
    n = 0
    while cells:
        n += 1
        stack = [cells.pop()]
        while stack:
            r, c = stack.pop()
            for nb in ((r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)):
                if nb in cells:
                    cells.remove(nb)
                    stack.append(nb)
    return n


def hamming(a, b):
    return popcount(a ^ b)


def features(s):
    board = Board(s)
    steps, min_turns = plan(board)
    melts = [st for st in steps if st['kind'] == 'melt']
    rots = sorted(set(board.rots))
    mirrors = [shapes.rot_k(shapes.mirror(s), k) for k in range(4)]
    chiral = s not in mirrors
    cells = [(r, c) for r in range(N) for c in range(N)]
    filled = [rc for rc in cells if s & bit(*rc)]
    empty = [rc for rc in cells if not s & bit(*rc)]
    boundary = sum(1 for r, c in cells for r2, c2 in ((r + 1, c), (r, c + 1))
                   if r2 < N and c2 < N and bool(s & bit(r, c)) != bool(s & bit(r2, c2)))
    commit = next((i for i, st in enumerate(melts) if st['fits'] == 1), len(melts))
    rng = random.Random(s)
    extra = [greedy(board, rng) - min_turns for _ in range(GREEDY_RUNS)]
    looks = [st['lookahead'] for st in steps if st['lookahead'] is not None]
    choice = [st for st in steps if st['options'] >= 2]

    def mean(xs):
        return round(sum(xs) / len(xs), 3) if xs else ''

    return {
        'shots': N * N - board.size,
        'min_turns': min_turns,
        'min_power': POWER_UNITS * (N * N - board.size + min_turns),
        'plan_frames': sum(st['frames'] for st in steps),
        'travel_cols': sum(st['travel'] for st in melts),
        'trap_density': mean([st['unsafe'] / st['exposed'] for st in melts]),
        'near_miss': sum(st['near_miss'] for st in melts),
        'stop_risk': sum(st['stop_risk'] for st in melts),
        'forced_steps': sum(1 for st in choice if st['best_options'] == 1),
        'rotations': len(rots),
        'chiral': int(chiral),
        'rot_distance': min((hamming(a, b) for a in rots for b in rots if a < b), default=''),
        'mirror_distance': min(hamming(s, m) for m in mirrors) if chiral else 0,
        'boundary': boundary,
        'parts': components(filled),
        'notches': components(empty),
        'commit_step': commit,
        'mean_angle': mean([st['angle'] for st in melts]),
        'angle2_share': mean([int(st['angle'] == 2) for st in melts]),
        'greedy_extra_turns': mean(extra),
        'greedy_optimal': mean([int(e == 0) for e in extra]),
        'lookahead_max': max(looks, default=0),
        'lookahead_mean': mean(looks) if looks else 0,
    }


# ---------------------------------------------------------------------------
# reporting

def ranks(xs):
    order = sorted(range(len(xs)), key=lambda i: xs[i])
    r = [0.0] * len(xs)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and xs[order[j + 1]] == xs[order[i]]:
            j += 1
        for k in range(i, j + 1):
            r[order[k]] = (i + j) / 2.0
        i = j + 1
    return r


def spearman(a, b):
    pairs = [(x, y) for x, y in zip(a, b) if x != '' and y != '' and x is not None and y is not None]
    if len(pairs) < 3:
        return None
    ra, rb = ranks([float(x) for x, _ in pairs]), ranks([float(y) for _, y in pairs])
    n = len(pairs)
    ma, mb = sum(ra) / n, sum(rb) / n
    sab = sum((x - ma) * (y - mb) for x, y in zip(ra, rb))
    saa = sum((x - ma) ** 2 for x in ra)
    sbb = sum((y - mb) ** 2 for y in rb)
    if saa == 0 or sbb == 0:
        return None
    return sab / (saa * sbb) ** 0.5


def fmt(r):
    return '  .  ' if r is None else '%+.2f' % r


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--library', default=os.path.join(ROOT, '_shapes.asm'))
    ap.add_argument('--study', help="score only this study.json's shapes")
    ap.add_argument('--out', default='shape_features.csv')
    ap.add_argument('--outcomes', help="analyze.py's shapes.csv: correlate with it")
    a = ap.parse_args()

    lib = read_library(a.library)
    if a.study:
        study = json.load(open(a.study))
        keep = {s['id'] for s in study['warmups'] + study['study']}
        lib = [s for s in lib if s['id'] in keep]

    rows = []
    for s in lib:
        target = shapes.from_rows([int(r.replace('.', '0').replace('#', '1'), 2) for r in s['rows']])
        row = {'id': s['id'], 'tier': s['tier'], 'estimate_s': s['estimate_s']}
        row.update(features(target))
        row['rows'] = ' '.join(s['rows'])
        rows.append(row)
        print('\rscored %d/%d' % (len(rows), len(lib)), end='', file=sys.stderr)
    print(file=sys.stderr)

    with open(a.out, 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    names = [k for k in rows[0] if k not in ('id', 'rows')]
    col = {k: [r[k] for r in rows] for k in names}
    varies = [k for k in names if len(set(col[k]) - {''}) > 1]
    flat = [k for k in names if k not in varies]
    print('%d shapes scored; wrote %s' % (len(rows), os.path.abspath(a.out)))
    if flat:
        print('the same for every shape (no use on these shapes): %s' % ', '.join(
            '%s=%s' % (k, col[k][0]) for k in flat))

    print('\nfeature pairs that move together (|rank r| >= 0.7): hard to tell apart on these shapes')
    for i, x in enumerate(varies):
        for y in varies[i + 1:]:
            r = spearman(col[x], col[y])
            if r is not None and abs(r) >= 0.7:
                print('  %-20s %-20s %s' % (x, y, fmt(r)))

    if a.outcomes:
        out = {}
        with open(a.outcomes) as f:
            for r in csv.DictReader(f):
                out[int(r['id'])] = r
        keys = ['first_try_rate', 'fails_per_play', 'idle_per_decision',
                'snapshots_to_clear', 'extra_turns', 'aborted', 'power', 'rating']
        keys = [k for k in keys if out and k in next(iter(out.values()))]
        both = [r for r in rows if r['id'] in out]
        print('\nrank correlation with the play outcomes (%d shapes played)' % len(both))
        print('  %-20s ' % '' + ' '.join('%8s' % k[:8] for k in keys))
        for k in varies:
            xs = [r[k] for r in both]
            print('  %-20s ' % k + ' '.join(
                '%8s' % fmt(spearman(xs, [out[r['id']][key] for r in both])) for key in keys))


if __name__ == '__main__':
    main()
