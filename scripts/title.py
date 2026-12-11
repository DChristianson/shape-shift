"""Title screen tables (_screens.asm): the FHORMENTER logo as an asymmetric
playfield, in refhraktor's letter style, its form-in steps, the glitch gaps,
and PRESS START for the 48 pixel kernel.

    python3 scripts/title.py > _title.asm

The letters are cut into BANDS, top first, each band BAND_LINES[k] lines tall:
a cap, a notch (the left stem breaks off under the cap), then upper, middle,
lower and bottom. Edit GLYPHS to change a letter (# = on, one string per
band); every band of a glyph is the same width, and letters are set one
pixel apart, centred in the 40 playfield pixels (38 leaves a pixel each side).

Forming: the logo is cut into blocks of one pixel by one band. Each block gets
a place in a shuffled order, swept left to right by SWEEP, and step s of
TITLE_STEPS shows the first s / (TITLE_STEPS - 1) of them: step 0 is black,
the last step the whole logo. Unforming plays the steps backwards.

Every logo table is indexed by step * TITLE_ROWS + band, band 0 the bottom
(the kernel counts down from the top), one table per playfield register and
half.

The glitches are gaps, on the formed logo only (forming and unforming draw
the bands whole). Its kernel draws it a line at a time from the TITLE_LINE_*
tables, each playfield byte and'ed with a mask byte for its line: PF1 and
PF2 on the left and PF0 on the right with mask L, the rest with mask R (at
title_mask + TITLE_MASK_RIGHT). _screens.asm's title_update animates the
masks: gaps of one pixel that drift up and down, opening and closing, each in
a lane: a mask and bit, and a run of lines within GAP_LINES where clearing
the bit cuts only GAP_TARGETS cells (a bit cuts a cell in each of the
registers its mask reaches).
"""
import random
import sys

BANDS = ["cap", "notch", "upper", "middle", "lower", "bottom"]
BAND_LINES = [6, 4, 7, 7, 7, 6]
TITLE_ROWS = len(BANDS)
TITLE_STEPS = 16
SWEEP = 0.7          # 0: blocks appear in random order, larger: more left to right
SEED = 7

TITLE = "FHORMENTER"
# from refhraktor's title (REFHRAKTOR): F, H, O, E, T and its narrow r; the
# m and n are new, narrowed so the logo fits 38 pixels
GLYPHS = {
    'F': ["###", "...", "#..", "##.", "#..", "#.."],
    'H': ["#.#", "..#", "#.#", "###", "#.#", "#.#"],
    'O': ["###", "..#", "#.#", "#.#", "#.#", "###"],
    'R': ["###", "..#", "#.#", "#..", "#..", "#.."],
    'M': ["####", ".##.", "#..#", "#..#", "#..#", "#..#"],
    'E': ["##", "..", "#.", "##", "#.", "##"],
    'N': ["###", "..#", "#.#", "#.#", "#.#", "#.#"],
    'T': ["###", "...", ".#.", ".#.", ".#.", ".#."],
}

GAP_LINES = (11, 29) # logo lines (0 the top) gaps may cover: scanlines 103-121
# letters that may have gaps: their cells (None: all of them). The first R
# and E: their left stems; T's stem cuts the second E's left stem too
GAP_TARGETS = {'F': [0], 'H': [0], 'R': [0], 'E': [0], 'N': None, 'T': [1]}
MIN_LANE = 2         # lines


PRESS = "PRESS START"
FONT = {  # 3 x 5
    'P': ["###", "#.#", "###", "#..", "#.."],
    'R': ["##.", "#.#", "##.", "#.#", "#.#"],
    'E': ["###", "#..", "##.", "#..", "###"],
    'S': ["###", "#..", "###", "..#", "###"],
    'T': ["###", ".#.", ".#.", ".#.", ".#."],
    'A': [".#.", "#.#", "###", "#.#", "#.#"],
    ' ': ["...", "...", "...", "...", "..."],
}
PRESS_ROW_LINES = 2


def logo():
    """bands of 40 pixels, top first"""
    rows = [""] * TITLE_ROWS
    for i, ch in enumerate(TITLE):
        g = GLYPHS[ch]
        assert len(g) == TITLE_ROWS, ch
        assert len(set(map(len, g))) == 1, ch
        for r in range(TITLE_ROWS):
            rows[r] += ("." if i else "") + g[r]
    width = len(rows[0])
    assert width <= 38, f"logo is {width} pixels wide"
    pad = (40 - width) // 2
    return [("." * pad + row).ljust(40, ".") for row in rows]


def gap_lanes(rows):
    """(side, bit, lo, hi, cells): runs of lines, as the kernel's Y, where
    clearing the bit in that side's PF1 and PF2 cuts a target cell and no
    other lit cell"""
    owner, x = {}, (40 - len(logo_width_row())) // 2
    for i, ch in enumerate(TITLE):
        w = len(GLYPHS[ch][0])
        for k in range(w):
            if ch in GAP_TARGETS and (GAP_TARGETS[ch] is None or k in GAP_TARGETS[ch]):
                owner[x + k] = ch
        x += w + 1
    lines = [r for r, n in zip(rows, BAND_LINES) for _ in range(n)]
    total = len(lines)
    lanes = []
    for side in "LR":
        for bit in range(8):
            # L: PF1L, PF2L, PF0R; R: PF0L, PF1R, PF2R (PF0 holds bits 4-7)
            if side == "L":
                cells = [11 - bit, 12 + bit] + ([16 + bit] if bit >= 4 else [])
            else:
                cells = [31 - bit, 32 + bit] + ([bit - 4] if bit >= 4 else [])
            ok = []
            for ln in range(GAP_LINES[0], GAP_LINES[1] + 1):
                lit = [c for c in cells if lines[ln][c] == "#"]
                ok.append(bool(lit) and all(c in owner for c in lit))
            run = None
            for i, good in enumerate(ok + [False]):
                ln = GAP_LINES[0] + i
                if good and run is None:
                    run = ln
                elif not good and run is not None:
                    if ln - run >= MIN_LANE:
                        hit = sorted({owner[c] for c in cells if c in owner})
                        # kernel Y counts down from total - 1 at the top
                        lanes.append((side, bit, total - ln, total - 1 - run, "".join(hit)))
                    run = None
    assert 0 < len(lanes) <= 16, len(lanes)
    return lanes


def logo_width_row():
    return ".".join(GLYPHS[ch][0] for ch in TITLE)


def pf_bytes(row):
    """40 pixels -> PF0, PF1, PF2 for each half"""
    out = []
    for half in (row[:20], row[20:]):
        on = [c == "#" for c in half]
        pf0 = sum(1 << (4 + i) for i in range(4) if on[i])
        pf1 = sum(1 << (7 - i) for i in range(8) if on[4 + i])
        pf2 = sum(1 << i for i in range(8) if on[12 + i])
        out += [pf0, pf1, pf2]
    return out


def steps(rows):
    rng = random.Random(SEED)
    blocks = sorted({(r, x) for r, row in enumerate(rows)
                     for x, c in enumerate(row) if c == "#"})
    keyed = sorted(blocks, key=lambda b: rng.random() + SWEEP * b[1] / 40)
    rank = {b: i for i, b in enumerate(keyed)}
    out = []
    for s in range(TITLE_STEPS):
        shown = len(blocks) * s // (TITLE_STEPS - 1)
        out.append(["".join("#" if c == "#" and rank[(r, x)] < shown else "."
                            for x, c in enumerate(row)) for r, row in enumerate(rows)])
    return out


def emit_table(name, values, comment=None):
    if comment:
        print(f"; {comment}")
    print(name)
    for i in range(0, len(values), 16):
        print("    byte " + ",".join(f"${v:02x}" for v in values[i:i + 16]))


def main():
    rows = logo()
    lines = sum(BAND_LINES)
    print("; generated by scripts/title.py, do not edit")
    print(";")
    for row, n in zip(rows, BAND_LINES):
        print(f";   {row}  x{n}")
    print()
    print(f"TITLE_ROWS = {TITLE_ROWS}")
    print(f"TITLE_STEPS = {TITLE_STEPS}")
    print(f"TITLE_LINES = {lines}")
    print("; the kernel's Y (from TITLE_LINES - 1 down) after each band's last line")
    end = lines - 1
    for k, n in enumerate(BAND_LINES):
        end -= n
        print(f"TITLE_BAND_END_{k} = {end & 0xff}")
    # the masks: both are read for every line (kernel Y 0 to lines - 1);
    # mask R's gap lines must miss what mask L reads outside its own
    lo = lines - 1 - GAP_LINES[1]
    right = lines - lo
    print(f"TITLE_MASK_RIGHT = {right}  ; mask R, after mask L")
    print(f"TITLE_MASK_BYTES = {right + lines}")
    print(f"PRESS_LINES = {5 * PRESS_ROW_LINES}")
    print()

    # one table per register, each in its own page (the kernel's abs,x reads
    # never cross one)
    frames = steps(rows)
    tables = [[] for _ in range(6)]
    for frame in frames:
        for r in range(TITLE_ROWS - 1, -1, -1):  # band 0 = bottom
            for k, v in enumerate(pf_bytes(frame[r])):
                tables[k].append(v)
    for k, name in enumerate(["PF0L", "PF1L", "PF2L", "PF0R", "PF1R", "PF2R"]):
        print("    ALIGN 256")
        emit_table(f"TITLE_{name}", tables[k])
        print()
    emit_table("TITLE_BASE", [s * TITLE_ROWS for s in range(TITLE_STEPS)],
               "the step's first table index")
    print()

    # the formed logo a line at a time, kernel Y (bottom line first), one
    # page: the kernel's abs,y reads never cross one (PF0L isn't first: it's
    # also read at -1)
    full = [r for r, n in zip(rows, BAND_LINES) for _ in range(n)][::-1]
    line_tables = [[] for _ in range(6)]
    for row in full:
        for k, v in enumerate(pf_bytes(row)):
            line_tables[k].append(v)
    print("    ALIGN 256")
    for k, name in [(1, "PF1L"), (0, "PF0L"), (2, "PF2L"), (3, "PF0R"), (4, "PF1R"), (5, "PF2R")]:
        emit_table(f"TITLE_LINE_{name}", line_tables[k])
    print()

    lanes = gap_lanes(rows)
    print(f"TITLE_LANES = {len(lanes)}")
    for side, bit, lo, hi, cells in lanes:
        print(f";   {side} bit {bit}: kernel Y {lo}-{hi}, cells {cells}")
    emit_table("TITLE_LANE_CLEAR", [0xff ^ (1 << b) for _, b, _, _, _ in lanes],
               "per lane: its mask bit, clear")
    emit_table("TITLE_LANE_OFF", [right if side == 'R' else 0 for side, _, _, _, _ in lanes],
               "its mask: the left's or the right's")
    emit_table("TITLE_LANE_LO", [lo for _, _, lo, _, _ in lanes], "its lines: kernel Y, lowest")
    emit_table("TITLE_LANE_HI", [hi for _, _, _, hi, _ in lanes], "and highest")
    emit_table("TITLE_LANE_SPAN", [hi - lo + 1 for _, _, lo, hi, _ in lanes], "how many")
    print()

    # PRESS START: 48 pixels, 6 bytes a line, bottom line first
    text = [""] * 5
    for i, ch in enumerate(PRESS):
        for r in range(5):
            text[r] += ("." if i else "") + FONT[ch][r]
    width = len(text[0])
    assert width <= 48
    pad = (48 - width) // 2
    text = [("." * pad + t).ljust(48, ".") for t in text]
    lines = [t for t in text for _ in range(PRESS_ROW_LINES)][::-1]
    for k in range(6):
        col = [int(t[k * 8:(k + 1) * 8].replace("#", "1").replace(".", "0"), 2) for t in lines]
        emit_table(f"PRESS_{k}", col)
    print()


if __name__ == "__main__":
    sys.exit(main())
