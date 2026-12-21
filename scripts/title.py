"""Title sequence tables (_screens.asm, bank 1): the field of shapes, the
SHAPE / SHIFT words and PRESS START.

    python3 scripts/title.py > _title.asm

The field: FIELD_ROWS rows of shapes, each a ring of RING pixels (3 shapes
and their gaps) that the playfield repeats on the right half. A row is 5
cell rows of CELL_LINES lines; its ring is copied into RAM as PF0, PF1, PF2
when it slides in, then turned a pixel at a time.

The words: SHAPE over field row 1, SHIFT over row 2, in refhraktor's band
lettering (BANDS lines a band: one field row), drawn by quad-width players
and missiles: P0 the first 8 columns, P1 the next 8, M0 and M1 one each.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


FIELD_ROWS = 5
RING = 20
CELL_LINES = 6
ROW_LINES = 5 * CELL_LINES
ROW_PITCH = 32       # FIDX entries a row (ROW_LINES, then the blank cell)
RING_STARTS = [0, 7, 14]
# the load screen's old mosaic shapes (scripts/shapes.py, by tier)
SHAPES = [
    ['.#.##', '#####', '#####', '###..', '.####'],
    ['....#', '##.##', '#####', '####.', '####.'],
    ['#.#.#', '#.###', '#.##.', '#.###', '###.#'],
    ['#..##', '#..##', '####.', '#####', '##..#'],
    ['.####', '..#..', '.##..', '#####', '#####'],
    ['..##.', '..###', '#.###', '#####', '##..#'],
    ['....#', '#..##', '#..##', '#####', '.####'],
    ['...#.', '##.#.', '####.', '##.##', '##.##'],
    ['..#..', '..##.', '..###', '#.###', '#####'],
    ['..#.#', '#####', '..##.', '####.', '###..'],
    ['...##', '#.###', '###..', '.####', '.##.#'],
    ['..###', '..##.', '#####', '##.##', '.#..#'],
    ['....#', '..###', '.####', '##.##', '#..##'],
    ['..###', '####.', '.#...', '#####', '...##'],
    ['..##.', '.####', '.###.', '##...', '.####'],
    ['..#..', '#####', '.###.', '##.##', '#..#.'],
    ['#...#', '#...#', '#...#', '#####', '#.#.#'],
    ['.#..#', '#####', '.#...', '##...', '.####'],
]
ROW_SHAPES = [[0, 4, 2], [6, 8, 10], [11, 13, 14], [15, 16, 17], [1, 3, 12]]

WORDS = ['SHAPE', 'SHIFT']
BANDS = [5, 3, 6, 6, 5, 5]
GLYPHS = {
    'S': ['###', '...', '#..', '###', '..#', '###'],
    'H': ['#.#', '..#', '#.#', '###', '#.#', '#.#'],
    'A': ['###', '..#', '#.#', '###', '#.#', '#.#'],
    'P': ['###', '..#', '#.#', '###', '#..', '#..'],
    'E': ['##', '..', '#.', '##', '#.', '##'],
    'I': ['#', '.', '#', '#', '#', '#'],
    'F': ['###', '...', '#..', '##.', '#..', '#..'],
    'T': ['###', '...', '.#.', '.#.', '.#.', '.#.'],
}

# the words' colours, rolling down them: STRIPE lines a hue
STRIPE = 4
HUES_NTSC = [0x1c, 0x2c, 0x3c, 0x5c, 0x6c, 0x8c, 0x9c, 0xcc]
HUES_PAL = [0x2c, 0x4c, 0x6c, 0x8c, 0xac, 0xcc, 0x9c, 0x7c]

# the strip's messages, each PRESS_LINES lines: PRESS START, then under it
# the start the stick picks on the title (PRESS_MSG_*, _screens.asm). '_' is
# a narrow space, I is 1 wide: FIRST SHIFT fits in 48
PRESS = ["PRESS START", "<TUTORIAL>", "<FIRST_SHIFT>"]
FONT = {  # 3 x 5 (M 5 wide, N 4)
    'P': ["###", "#.#", "###", "#..", "#.."],
    'R': ["##.", "#.#", "##.", "#.#", "#.#"],
    'E': ["###", "#..", "##.", "#..", "###"],
    'S': ["###", "#..", "###", "..#", "###"],
    'T': ["###", ".#.", ".#.", ".#.", ".#."],
    'A': [".#.", "#.#", "###", "#.#", "#.#"],
    'N': ["#..#", "##.#", "#.##", "#..#", "#..#"],
    'O': ["###", "#.#", "#.#", "#.#", "###"],
    'M': ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
    'L': ["#..", "#..", "#..", "#..", "###"],
    'Y': ["#.#", "#.#", ".#.", ".#.", ".#."],
    '<': ["..#", ".#.", "#..", ".#.", "..#"],
    '>': ["#..", ".#.", "..#", ".#.", "#.."],
    ' ': ["...", "...", "...", "...", "..."],
    'F': ["###", "#..", "##.", "#..", "#.."],
    'H': ["#.#", "#.#", "###", "#.#", "#.#"],
    'U': ["#.#", "#.#", "#.#", "#.#", "###"],
    'I': ["#", "#", "#", "#", "#"],
    '_': [".", ".", ".", ".", "."],
}
PRESS_ROW_LINES = 2


def emit_table(name, values, comment=None):
    if comment:
        print(f"; {comment}")
    if name:
        print(name)
    for i in range(0, len(values), 16):
        print("    byte " + ",".join(f"${v & 0xff:02x}" for v in values[i:i + 16]))


def pf_bytes(px):
    """20 pixels -> PF0, PF1, PF2"""
    pf0 = sum(1 << (4 + i) for i in range(4) if px[i])
    pf1 = sum(1 << (7 - i) for i in range(8) if px[4 + i])
    pf2 = sum(1 << i for i in range(8) if px[12 + i])
    return pf0, pf1, pf2


def field():
    rings = [[], [], []]
    print(f"FIELD_ROWS = {FIELD_ROWS}")
    print(f"FIELD_CELLS = {FIELD_ROWS * 5}  ; and one blank after: the rows' end")
    print(f"ROW_LINES = {ROW_LINES}")
    print(f"ROW_PITCH = {ROW_PITCH}  ; FIDX entries a row")
    print("; the rows' rings (the playfield repeats each on the right):")
    for picks in ROW_SHAPES:
        shapes = [SHAPES[i] for i in picks]
        for k in range(5):
            px = [0] * RING
            for s, x in zip(shapes, RING_STARTS):
                for i, ch in enumerate(s[k]):
                    if ch == '#':
                        px[(x + i) % RING] = 1
            print(";   " + "".join(".#"[b] for b in px))
            for t, v in zip(rings, pf_bytes(px)):
                t.append(v)
        print(";")
    for name, t in zip(["RING_F0", "RING_F1", "RING_F2"], rings):
        emit_table(name, t)
    # per line of a row (row * ROW_PITCH + line): its cell row's place in
    # the field's RAM; past the row: the blank cell
    idx = []
    for r in range(FIELD_ROWS):
        for line in range(ROW_PITCH):
            idx.append(r * 5 + line // CELL_LINES if line < ROW_LINES else FIELD_ROWS * 5)
    print(f"    IN_ONE_PAGE {len(idx)}")
    emit_table("FIDX", idx, "per row and line: its cell row (past the row: the blank one)")
    first = ([0x00, 0x10, 0x30, 0x70, 0xf0]
             + [(0xff00 >> n) & 0xff for n in range(9)]
             + [(1 << n) - 1 for n in range(9)])
    emit_table("FIRSTN", first, "the first n pixels lit: PF0 (n 0-4), PF1 (0-8), PF2 (0-8)")
    print("; a line's six playfield writes: first pixel, width, FIRSTN base")
    emit_table("REG_X", [0, 4, 12, 20, 24, 32])
    emit_table("REG_W", [4, 8, 8, 4, 8, 8])
    emit_table("REG_BASE", [0, 5, 14, 0, 5, 14])
    print()


def words():
    print("; the words, a line at a time: P0, P1, and M0 (bit 1) | M1 (bit 0)")
    for wd in WORDS:
        rows = [""] * len(BANDS)
        for i, ch in enumerate(wd):
            for k in range(len(BANDS)):
                rows[k] += ("." if i else "") + GLYPHS[ch][k]
        assert len(rows[0]) <= 18
        rows = [r.ljust(18, ".") for r in rows]
        for k, r in enumerate(rows):
            print(f";   {r}  x{BANDS[k]}")
        g0, g1, m = [], [], []
        for k, r in enumerate(rows):
            for _ in range(BANDS[k]):
                g0.append(int(r[0:8].replace('#', '1').replace('.', '0'), 2))
                g1.append(int(r[8:16].replace('#', '1').replace('.', '0'), 2))
                m.append((2 if r[16] == '#' else 0) | (1 if r[17] == '#' else 0))
        assert len(g0) == ROW_LINES
        print(f"    IN_ONE_PAGE {3 * ROW_LINES}")
        emit_table(f"{wd}_G0", g0)
        emit_table(f"{wd}_G1", g1)
        emit_table(f"{wd}_M", m)
    # the colour ramp: ROW_LINES of white (a word's stamp), then the hues
    # STRIPE lines each, round and on for a word's lines (a pointer into it
    # moved back a line at a time rolls them down)
    period = STRIPE * len(HUES_NTSC)
    print(f"RAMP_PERIOD = {period}")
    print(f"    IN_ONE_PAGE {ROW_LINES + period + ROW_LINES}")
    print("RAMP_WHITE")
    print(f"    ds {ROW_LINES}, WHITE")
    print("RAMP")
    print("#if SYSTEM = NTSC")
    emit_table("", [HUES_NTSC[(j // STRIPE) % len(HUES_NTSC)] for j in range(period + ROW_LINES)])
    print("#else")
    emit_table("", [HUES_PAL[(j // STRIPE) % len(HUES_PAL)] for j in range(period + ROW_LINES)])
    print("#endif")
    print()


def press():
    lines = []
    for msg in PRESS:
        text = [""] * 5
        for i, ch in enumerate(msg):
            for r in range(5):
                text[r] += ("." if i else "") + FONT[ch][r]
        width = len(text[0])
        assert width <= 48, (msg, width)
        pad = (48 - width) // 2
        text = [("." * pad + t).ljust(48, ".") for t in text]
        lines += [t for t in text for _ in range(PRESS_ROW_LINES)][::-1]
    print(f"PRESS_LINES = {5 * PRESS_ROW_LINES}")
    for m, msg in enumerate(PRESS):
        name = "".join(c for c in msg if c.isalpha() or c in " _").strip().replace(" ", "_")
        print(f"PRESS_MSG_{name} = {m * 5 * PRESS_ROW_LINES}")
    for k in range(6):
        col = [int(t[k * 8:(k + 1) * 8].replace("#", "1").replace(".", "0"), 2) for t in lines]
        print(f"    IN_ONE_PAGE {len(col)}")
        emit_table(f"PRESS_{k}", col)
    print()


def main():
    print("; generated by scripts/title.py, do not edit")
    print()
    field()
    words()
    press()


if __name__ == "__main__":
    sys.exit(main())
