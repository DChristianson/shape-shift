"""Tables for the text screens (bank 5, _text.asm): every line of text they
show, pre-rendered for the 48 pixel kernel, and the digits a line can show
live.

    python3 scripts/text.py > _text_data.asm
    python3 scripts/text.py --preview      # the lines as text, to check them

A line is 48 pixels, six bytes (column 0 the left), TEXT_ROWS rows of a
proportional font, top first; the kernel draws each row TEXT_ROW_LINES
lines. Lines are centred in the 48 pixels; letters are set a pixel apart, a
space is SPACE pixels (with its gaps, 4 between words).

Two sets of tables, so the text fits its pages (_text.asm reads a line's
six columns through six pointers, and bit 0 of its colour picks the set):

  set A, TEXT_A_C0 .. TEXT_A_C5: the static lines (TEXT_<NAME>, the
    how-to pages', the bosses' names). Columns 0-3 and 5 start their
    pages, a line's rows at TEXT_<NAME> in each; column 4 is packed (lines
    whose bytes are the same share them), a line's at TEXT_<NAME>_C4.
  set B, TEXT_B_C0 .. TEXT_B_C5: the live lines and the tutorial's pages.
    Columns 0-3 and 5 start at TEXT_B_LOW in their pages; column 4 starts
    its page with the live lines' digits, then the tutorial's, packed.

A live line has a digit slot ("{d}" in its text): the slot always lands in
column 4 (pixels 32-39), so only column 4 changes with the digit: digit d
of line NAME at TEXT_DIG_<NAME> + d * TEXT_ROWS.

The how-to-play screens (GM_HOWTO) are HOW_PAGES pages of 3 lines: their
lines' indexes in TEXT_HOW and TEXT_HOW_C4, page * 3 + line.

The tutorial's pages (GM_INSTRUCT in shift 0: a page a board, its text in
scripts/tutorial.py) are set B: a line's indexes in TUTOR_PAGE and
TUTOR_PAGE_C4, board * 3 + line. Lines with the same text share their
rows.

Each table is a macro (TEXT_A_C0_TABLE ...), and the small index tables
TEXT_LINE_TABLES, so _text.asm places each in the page its layout gives it.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tutorial  # noqa: E402

TEXT_ROWS = 5
TEXT_ROW_LINES = 2
SPACE = 2
SLOT = (32, 36)  # a digit slot starts on one of these pixels (column 4,
                 # room for the widest digit: 4)

# 5 rows, top first; # = on. Letters 4 wide (M, W, V, Y 5; I, ' 1; T 3);
# digits 3 wide (hex A-F as letters, 4) to tell 0 from O
FONT = {
    'A': [".##.", "#..#", "####", "#..#", "#..#"],
    'B': ["###.", "#..#", "###.", "#..#", "###."],
    'C': [".###", "#...", "#...", "#...", ".###"],
    'D': ["###.", "#..#", "#..#", "#..#", "###."],
    'E': ["####", "#...", "###.", "#...", "####"],
    'F': ["####", "#...", "###.", "#...", "#..."],
    'G': [".###", "#...", "#.##", "#..#", ".###"],
    'H': ["#..#", "#..#", "####", "#..#", "#..#"],
    'I': ["#", "#", "#", "#", "#"],
    'K': ["#..#", "#.#.", "##..", "#.#.", "#..#"],
    'L': ["#...", "#...", "#...", "#...", "####"],
    'M': ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
    'N': ["#..#", "##.#", "#.##", "#..#", "#..#"],
    'O': [".##.", "#..#", "#..#", "#..#", ".##."],
    'P': ["###.", "#..#", "###.", "#...", "#..."],
    'R': ["###.", "#..#", "###.", "#.#.", "#..#"],
    'S': [".###", "#...", ".##.", "...#", "###."],
    'T': ["###", ".#.", ".#.", ".#.", ".#."],
    'U': ["#..#", "#..#", "#..#", "#..#", ".##."],
    'V': ["#...#", "#...#", "#...#", ".#.#.", "..#.."],
    'W': ["#...#", "#...#", "#.#.#", "##.##", "#...#"],
    'Y': ["#...#", ".#.#.", "..#..", "..#..", "..#.."],
    "'": ["#", "#", ".", ".", "."],
    'x': ["...", "...", "#.#", ".#.", "#.#"],
    '0': ["###", "#.#", "#.#", "#.#", "###"],
    '1': [".#.", "##.", ".#.", ".#.", "###"],
    '2': ["###", "..#", "###", "#..", "###"],
    '3': ["###", "..#", ".##", "..#", "###"],
    '4': ["#.#", "#.#", "###", "..#", "..#"],
    '5': ["###", "#..", "###", "..#", "###"],
    '6': ["###", "#..", "###", "#.#", "###"],
    '7': ["###", "..#", "..#", ".#.", ".#."],
    '8': ["###", "#.#", "###", "#.#", "###"],
    '9': ["###", "#.#", "###", "..#", "###"],
}
HEX = "0123456789ABCDEF"

BOSSES = ["FHLANGE", "KOG", "FHERRULE", "KLINKER", "BAFHLE",
          "MANIFHOLD", "KRUCIBLE", "FHLYWHEEL", "KATALYST", "FHURNACE",
          "KAMSHAFT", "FHULKRUM", "KOUPLING", "FHORGE", "KONDUIT",
          "KASTING", "KRANK", "FHUNNEL", "KONVEYOR", "FHITTING",
          "KOLLET", "FHLUE", "KANISTER", "FHILAMENT"]
MAX_SHIFT = 24  # SHIFT n's digits: 0 (the tutorial) to the last shift

# (name, text, digits a live line can show)
LINES = [
    ("SHIFT_N", "SHIFT {d}", [str(n) for n in range(MAX_SHIFT + 1)]), # the shift (0 the tutorial)
    ("FHORM_0X7", "FHORM 0x7", None),
    ("SHAPES", "SHAPES", None),
    ("SHIFT_SHAPE", "SHIFT SHAPE", None),
    ("INCOMING", "INCOMING", None),
] + [("BOSS_%d" % i, b, None) for i, b in enumerate(BOSSES)] + [
    ("GAME_OVER", "GAME OVER", None),
    ("ALL_SHIFTS", "ALL SHIFTS", None),
    ("FHORMED", "FHORMED", None),
    ("WELL_DONE", "WELL DONE", None),
    ("FHORM_N", "FHORM {d}", HEX[1:8]),  # the shape reached in the shift, from 1
    ("OVER", "OVER<<", None),              # SHIFT n OVER: a shift done (2 pixels left of
                                           # centre: its column 4 blank, which packs)
]

# how to play (GM_HOWTO): 3 lines a page. The last page (power) is skipped
# in easy mode, where the tank stays full
HOW = [
    ("CARVE THE", "FHORM AT", "THE RIGHT"),
    ("HOLD FIRE", "TO MELT", "A BLOCK"),
    ("PUSH UP OR", "DOWN TO", "TURN IT"),
    ("SHOTS AND", "TURNS USE", "POWER"),
]
LINES += [("HOW_%d" % i, text, None)
          for i, text in enumerate(l for page in HOW for l in page)]


def glyph(d):
    """a digit slot's glyph: its characters a pixel apart (10 is two)"""
    g = FONT[d[0]]
    for c in d[1:]:
        g = [a + "." + b for a, b in zip(g, FONT[c])]
    return g


def slot_width(digs):
    """a live line's slot: its widest digit, at least 4"""
    return max([4] + [len(glyph(d)[0]) for d in digs])


def layout(text, digit=None, slotw=4):
    """48-pixel rows: centred, a slot (slotw wide) pushed into SLOT and
    column 4"""
    nudge = len(text) - len(text.rstrip("<"))  # each trailing "<": a pixel left
    text = text.rstrip("<")
    rows = [""] * TEXT_ROWS
    slot = None
    first = True
    for w, word in enumerate(text.split(" ")):
        if w:
            rows = [r + "." * (SPACE + 1) for r in rows]
            first = True
        i = 0
        while i < len(word):
            if not first:
                rows = [r + "." for r in rows]
            first = False
            if word.startswith("{d}", i):
                slot = len(rows[0])
                g = glyph(digit) if digit is not None else ["."] * TEXT_ROWS
                g = [x.ljust(slotw, ".") for x in g]
                i += 3
            else:
                g = FONT[word[i]]
                i += 1
            assert len(g) == TEXT_ROWS and len(set(map(len, g))) == 1, (text, word)
            rows = [r + x for r, x in zip(rows, g)]
    rows = [r.rstrip(".") if slot is None else r for r in rows]
    width = max(len(r) for r in rows)
    assert width <= 48, (text, width)
    pad = (48 - width) // 2 - nudge
    if slot is not None:
        pad = min(max(pad, SLOT[0] - slot), min(SLOT[1], 40 - slotw) - slot)
        assert pad >= 0 and pad + width <= 48, (text, pad, width)
    return [("." * pad + r).ljust(48, ".") for r in rows]


def columns(rows):
    """6 lists of TEXT_ROWS bytes, top row first"""
    return [[int(r[k * 8:(k + 1) * 8].replace("#", "1").replace(".", "0"), 2)
             for r in rows] for k in range(6)]


def pack(table, data):
    """data's offset in table: where it already is (or the table's end
    starts it), else appended"""
    n = len(data)
    for i in range(len(table) - n + 1):
        if table[i:i + n] == data:
            return i
    for k in range(n - 1, 0, -1):
        if table[-k:] == data[:k]:
            table += data[k:]
            return len(table) - n
    table += data
    return len(table) - n


# the tutorial's pages: a line's name by its text (lines alike share)
TUTOR_TITLE = ["TUTORIAL", "", ""]  # the tutorial's title (GM_TUTORIAL): a page after the boards'
TUTOR_TEXTS = [t for b in tutorial.BOARDS for t in b["page"]] + TUTOR_TITLE
assert all(len(b["page"]) == 3 for b in tutorial.BOARDS)
TUTOR_LINES = [("TUT_%d" % i, t, None)
               for i, t in enumerate(dict.fromkeys(TUTOR_TEXTS)) if t]
TUTOR_NAME = {t: n for n, t, _ in TUTOR_LINES}
TUTOR_BLANK = "$ff"  # a blank line ('') in TUTOR_PAGE: no rows of its own (_text.asm)


B_LOW = 0x9c  # set B's columns 0-3 and 5 start their pages at this low byte


def line_cols(text, digs, d=None):
    """a line's 6 columns (a live line's with digit d: its first if None)"""
    if digs:
        return columns(layout(text, digs[0] if d is None else d, slot_width(digs)))
    return columns(layout(text))


def build():
    """The two sets of tables (_text.asm picks a line's by bit 0 of its
    colour). Set A: the static lines, columns 0-3 and 5 from the start of
    their pages, column 4 packed. Set B: the live lines and the tutorial's,
    columns 0-3 and 5 from B_LOW in theirs, column 4 the live lines' digits
    then the tutorial's packed. Returns (A tables, B tables, names): each
    name with its value"""
    a = [[] for _ in range(6)]
    b = [[] for _ in range(6)]
    names = []
    static = [(n, t) for n, t, digs in LINES if not digs]
    live = [(n, t, digs) for n, t, digs in LINES if digs]
    for n, t in static:
        names.append(("TEXT_" + n, len(a[0])))
        cols = line_cols(t, None)
        for k in (0, 1, 2, 3, 5):
            a[k] += cols[k]
    for n, t in static:
        names.append(("TEXT_%s_C4" % n, pack(a[4], line_cols(t, None)[4])))
    for n, t, digs in live:
        names.append(("TEXT_" + n, B_LOW + len(b[0])))
        ref = line_cols(t, digs)
        for k in (0, 1, 2, 3, 5):
            b[k] += ref[k]
    for n, t, digs in live:
        first = int(digs[0])
        assert [int(d) for d in digs] == list(range(first, first + len(digs))), n
        names.append(("TEXT_DIG_" + n, len(b[4]) - first * TEXT_ROWS))  # digit d at + d * TEXT_ROWS
        ref = line_cols(t, digs)
        for d in digs:
            cols = line_cols(t, digs, d)
            for k in (0, 1, 2, 3, 5):
                assert cols[k] == ref[k], (t, d, k)  # the digit stays in column 4
            b[4] += cols[4]
    for n, t, _ in TUTOR_LINES:
        names.append(("TUTOR_" + n, B_LOW + len(b[0])))
        cols = line_cols(t, None)
        for k in (0, 1, 2, 3, 5):
            b[k] += cols[k]
    for n, t, _ in TUTOR_LINES:
        names.append(("TUTOR_%s_C4" % n, pack(b[4], line_cols(t, None)[4])))
    for k in range(6):
        assert len(a[k]) <= 256, ("set A, column", k, len(a[k]))
        room = 256 - (0 if k == 4 else B_LOW)
        assert len(b[k]) <= room, ("set B, column", k, len(b[k]), room)
    return a, b, names


def preview():
    for name, text, digs in LINES + TUTOR_LINES:
        for d in (digs or [None])[:2] if digs else [None]:
            print(name, repr(text), d if d is not None else "")
            for r in layout(text, d, slot_width(digs) if digs else 4):
                print("  |" + r.replace(".", " ") + "|")


def emit_table(label, data, note=""):
    print(f"{label}{('  ; ' + note) if note else ''}")
    for i in range(0, len(data), 16):
        print("    byte " + ", ".join(f"${v:02x}" for v in data[i:i + 16]))


def main():
    if "--preview" in sys.argv:
        preview()
        return 0
    a, b, names = build()
    val = dict(names)
    print("; generated by scripts/text.py, do not edit")
    print(f"TEXT_ROWS = {TEXT_ROWS}")
    print(f"TEXT_ROW_LINES = {TEXT_ROW_LINES}")
    print(f"TEXT_B_LOW = ${B_LOW:02x} ; set B's columns 0-3 and 5: their pages' first byte")
    for name, v in names:
        print(f"{name} = {v}")
    print(f"TEXT_BOSSES = {len(BOSSES)}")
    print(f"HOW_PAGES = {len(HOW)}")
    n = len(TUTOR_TEXTS)
    print(f"TUTOR_PAGES = {n // 3}")
    print(f"TUTOR_PAGE_TITLE = {len(tutorial.BOARDS)} ; TUTORIAL (GM_TUTORIAL)")
    print(f"TUTOR_BLANK = {TUTOR_BLANK} ; a blank line in TUTOR_PAGE: no rows of its own")
    print()
    print("; the lines' indexes: a boss's (shift table order), the how-to")
    print("; pages' (page * 3 + line), the tutorial's pages' (board * 3 + line)")
    print("  MAC TEXT_LINE_TABLES")
    print("TEXT_BOSS")
    print("    byte " + ", ".join(f"TEXT_BOSS_{i}" for i in range(len(BOSSES))))
    print("TEXT_BOSS_C4")
    print("    byte " + ", ".join(f"TEXT_BOSS_{i}_C4" for i in range(len(BOSSES))))
    m = 3 * len(HOW)
    print("TEXT_HOW")
    print("    byte " + ", ".join(f"TEXT_HOW_{i}" for i in range(m)))
    print("TEXT_HOW_C4")
    print("    byte " + ", ".join(f"TEXT_HOW_{i}_C4" for i in range(m)))
    print("TUTOR_PAGE")
    for i in range(0, n, 3):
        print("    byte " + ", ".join(f"TUTOR_{TUTOR_NAME[t]}" if t else "TUTOR_BLANK"
                                   for t in TUTOR_TEXTS[i:i + 3]))
    print("TUTOR_PAGE_C4")
    for i in range(0, n, 3):
        print("    byte " + ", ".join(f"TUTOR_{TUTOR_NAME[t]}_C4" if t else "0"
                                   for t in TUTOR_TEXTS[i:i + 3]))
    print("  ENDM")
    print()
    print("; the columns, rows top first: TEXT_A_Ck (set A) to start a page,")
    print("; TEXT_B_Ck (set B) at TEXT_B_LOW in one (column 4 at its start)")
    for k in range(6):
        for name, t in (("A", a[k]), ("B", b[k])):
            print(f"  MAC TEXT_{name}_C{k}_TABLE ; {len(t)} bytes")
            emit_table(f"TEXT_{name}_C{k}", t)
            print("  ENDM")
    return 0


if __name__ == "__main__":
    sys.exit(main())
