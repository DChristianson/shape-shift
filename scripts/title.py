"""Title sequence tables (_screens.asm, bank 1): the carriers and their AI
ASSIST sign (assets/assist.aseprite), the field of shapes, the SHAPE / SHIFT
words and PRESS START.

    python3 scripts/title.py > _title.asm

The carriers: the aseprite's 48 x 24 frames, lit where opaque, drawn by
the 48 pixel kernel 2 lines a row. Column 0 (pixels 0-7) is the person, 5
the robot, 1-4 the sign; only the person's and the robot's columns change
between frames. Each column is a block of 25 bytes, index 0 blank and 1-24
its rows from the bottom up (the kernel counts down). A column drops d rows
with its pointer moved up d (it reads zeros after the block) and hops with
it moved down (zeros before), so the hold frame (they stand, hop and drop
in it; the sign falls in it) has its blocks in one page with that padding:
BAND_A. The walk's other frames are in BAND_B. No read crosses a page.

The field: FIELD_ROWS rows of shapes, each a ring of RING pixels (3 shapes
and their gaps) that the playfield repeats on the right half. A row is 5
cell rows of CELL_LINES lines; its ring is copied into RAM as PF0, PF1, PF2
when it slides in, then turned a pixel at a time.

The words: SHAPE over field row 1, SHIFT over row 2, in refhraktor's band
lettering (BANDS lines a band: one field row), drawn by quad-width players
and missiles: P0 the first 8 columns, P1 the next 8, M0 and M1 one each.
"""
import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ASSIST = os.path.join(HERE, '..', 'assets', 'assist.aseprite')

BAND_ROWS = 24
HOLD_FRAME = 0       # the frame the carriers stand, hop and drop in
HOP_ROOM = 3         # rows a column can hop (zeros before the person's block)
DROP_ROOM = 24       # rows a column can drop before it's gone (zeros after)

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

# the hop and the drop: rows down by frame (negative: up)
JUMP = [round(-(1.0 * j - 0.09 * j * j)) for j in range(60)]

# the strip's messages, each PRESS_LINES lines: PRESS START, then the
# modes the stick picks on the title (PRESS_MSG_*, _screens.asm)
PRESS = ["PRESS START", "< NORMAL >", "< EASY >"]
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
}
PRESS_ROW_LINES = 2


def aseprite_frames(path):
    """every frame of a 32 bit aseprite file: rows of 0/1, lit where opaque"""
    d = open(path, 'rb').read()
    _, magic, nframes, w, h, depth = struct.unpack_from('<IHHHHH', d, 0)
    assert magic == 0xA5E0 and depth == 32, 'a 32 bit aseprite file'
    off, frames = 128, []
    for _ in range(nframes):
        fsize, _, old, _ = struct.unpack_from('<IHHH', d, off)
        n = struct.unpack_from('<I', d, off + 12)[0] or old
        grid = [[0] * w for _ in range(h)]
        p = off + 16
        for _ in range(n):
            csize, ctype = struct.unpack_from('<IH', d, p)
            body = d[p + 6:p + csize]
            if ctype == 0x2005:  # a cel
                _, x, y, _, ct = struct.unpack_from('<HhhBH', body, 0)
                assert ct == 2, 'compressed cels only'
                cw, ch = struct.unpack_from('<HH', body, 16)
                px = zlib.decompress(body[20:])
                for yy in range(ch):
                    for xx in range(cw):
                        if px[(yy * cw + xx) * 4 + 3] and 0 <= y + yy < h and 0 <= x + xx < w:
                            grid[y + yy][x + xx] = 1
            p += csize
        frames.append(grid)
        off += fsize
    assert w == 48 and h == BAND_ROWS, 'the carriers are 48 x 24'
    return frames


def column_block(grid, col):
    """25 bytes: blank, then the column's rows bottom up"""
    out = [0]
    for r in range(BAND_ROWS - 1, -1, -1):
        bits = grid[r][col * 8:col * 8 + 8]
        out.append(sum(b << (7 - i) for i, b in enumerate(bits)))
    return out


def emit_table(name, values, comment=None):
    if comment:
        print(f"; {comment}")
    if name:
        print(name)
    for i in range(0, len(values), 16):
        print("    byte " + ",".join(f"${v & 0xff:02x}" for v in values[i:i + 16]))


def band(frames):
    nf = len(frames)
    blocks = {(f, c): column_block(g, c) for f, g in enumerate(frames) for c in range(6)}
    for c in range(1, 5):
        for f in range(nf):
            assert blocks[(f, c)] == blocks[(0, c)], 'the sign is the same in every frame'
    hold = HOLD_FRAME
    walk = [f for f in range(nf) if f != hold]
    # page A: the hold frame's columns, with room to hop before and to drop
    # after each. A sign column's lowest rows are blank, so the gap before
    # one can be shorter
    sign_blank = min(next(i for i in range(1, 25) if blocks[(hold, c)][i]) for c in range(1, 5))
    gap_to_sign = DROP_ROOM + 1 - sign_blank
    page_a, where = [0] * HOP_ROOM, {}
    for c in range(6):
        where[(hold, c)] = len(page_a)
        page_a += blocks[(hold, c)]
        page_a += [0] * (gap_to_sign if c + 1 in (1, 2, 3, 4) else DROP_ROOM)
    off = len(page_a) - DROP_ROOM   # 25 zeros: a column that's gone
    page_a += [0]
    assert len(page_a) <= 256, len(page_a)
    for c in range(6):
        s = where[(hold, c)]
        assert not any(page_a[s - HOP_ROOM:s + 1]), c
        assert not any(page_a[s + 25:s + 25 + DROP_ROOM]), c
    page_b, where_b = [], {}
    for f in walk:
        for c in (0, 5):
            where_b[(f, c)] = len(page_b)
            page_b += blocks[(f, c)]
    assert len(page_b) <= 256
    print(f"BAND_ROWS = {BAND_ROWS}")
    print(f"BAND_FRAMES = {nf}")
    print(f"BAND_HOLD = {hold}  ; the frame they stand, hop and drop in")
    print(f"BAND_HOP = {HOP_ROOM}  ; rows a column can hop")
    print(f"BAND_DROP = {DROP_ROOM}  ; rows a column can drop, then it's gone")
    print()
    print("; the carriers (assets/assist.aseprite), the hold frame:")
    for r in range(BAND_ROWS):
        print(";   " + "".join(".#"[b] for b in frames[hold][r]))
    print("    ALIGN 256")
    emit_table("BAND_A", page_a, "the hold frame's columns, spaced for the hop and the drop")
    print(f"BAND_OFF = BAND_A + {off}  ; a column that's gone: zeros")
    print("    ALIGN 256")
    emit_table("BAND_B", page_b, "the walk's other frames: the person's and the robot's columns")
    lo, hi = [], []
    for c in range(6):
        for f in range(nf):
            if (f, c) in where_b:
                a = f"BAND_B + {where_b[(f, c)]}"
            else:
                a = f"BAND_A + {where[(hold, c)]}"
            lo.append(f"<({a})")
            hi.append(f">({a})")
    print("; per column and frame (column * BAND_FRAMES + frame): its block")
    print("BAND_COL_LO")
    for c in range(6):
        print("    byte " + ", ".join(lo[c * nf:(c + 1) * nf]))
    print("BAND_COL_HI")
    for c in range(6):
        print("    byte " + ", ".join(hi[c * nf:(c + 1) * nf]))
    jump = []
    for d in JUMP:
        if d > DROP_ROOM:
            break
        assert d >= -HOP_ROOM
        jump.append(d)
    print(f"JUMP_FRAMES = {len(jump)}  ; then the column's gone")
    emit_table("JUMP_D", jump, "rows down (negative: up), by frames into a hop")
    print()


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
        name = "".join(c for c in msg if c.isalpha() or c == " ").strip().replace(" ", "_")
        print(f"PRESS_MSG_{name} = {m * 5 * PRESS_ROW_LINES}")
    for k in range(6):
        col = [int(t[k * 8:(k + 1) * 8].replace("#", "1").replace(".", "0"), 2) for t in lines]
        print(f"    IN_ONE_PAGE {len(col)}")
        emit_table(f"PRESS_{k}", col)
    print()


def main():
    print("; generated by scripts/title.py, do not edit")
    print()
    band(aseprite_frames(ASSIST))
    field()
    words()
    press()


if __name__ == "__main__":
    sys.exit(main())
