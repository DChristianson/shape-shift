"""Tables for the text screens (bank 5, _text.asm): every line of text they
show, pre-rendered for the 48 pixel kernel, and the digits a line can show
live.

    python3 scripts/text.py > _text_data.asm
    python3 scripts/text.py --preview      # the lines as text, to check them

A line is 48 pixels, six bytes (column 0 the left), TEXT_ROWS rows of a
proportional font, top first; the kernel draws each row TEXT_ROW_LINES
lines. Lines are centred in the 48 pixels; letters are set a pixel apart, a
space is SPACE pixels (with its gaps, 4 between words).

Tables: TEXT_C0 .. TEXT_C5, one per column, each in one page (the kernel's
abs,y reads never cross one). A line's rows are at TEXT_<NAME> + row in
columns 0-3 and 5: the kernel reads them with Y = TEXT_<NAME>, and column 4
with X (txt_dig), which has its own index.

A live line has a digit slot ("{d}" in its text): the slot always lands in
column 4 (pixels 32-39), so only column 4 changes with the digit. Its
digits' column 4 bytes start TEXT_C4: digit d of line NAME at
TEXT_DIG_<NAME> + d * TEXT_ROWS. A static line's column 4 bytes come after
them, at TEXT_<NAME>_C4, shared with any line (or digit) whose bytes are the
same: column 4 is the fullest table, and packing it keeps it in one page.

The how-to-play screens (GM_HOWTO) are HOW_PAGES pages of 3 lines: their
lines' indexes in TEXT_HOW and TEXT_HOW_C4, page * 3 + line.

The tutorial's pages (GM_INSTRUCT in shift 0: a page a board, its text in
scripts/tutorial.py) have their own tables, TUTOR_C0 .. TUTOR_C5, laid out
the same way (the text kernel has a copy that reads them): a line's
indexes in TUTOR_PAGE and TUTOR_PAGE_C4, board * 3 + line. Lines with the
same text share their rows.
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
          "MANIFHOLD", "KRUCIBLE", "FHLYWHEEL", "KATALYST", "FHURNACE"]

# (name, text, digits a live line can show)
LINES = [
    ("SHIFT_N", "SHIFT {d}", [str(n) for n in range(11)]), # the shift: level_counter's high nibble (0 the tutorial, 1-10)
    ("FHORM_0X8", "FHORM 0x8", None),
    ("SHAPES", "SHAPES", None),
    ("SHIFT_SHAPE", "SHIFT SHAPE", None),
    ("INCOMING", "INCOMING", None),
] + [("BOSS_%d" % i, b, None) for i, b in enumerate(BOSSES)] + [
    ("GAME_OVER", "GAME OVER", None),
    ("ALL_SHIFTS", "ALL SHIFTS", None),
    ("FHORMED", "FHORMED", None),
    ("WELL_DONE", "WELL DONE", None),
    ("FHORM_N", "FHORM {d}", HEX[:10]),  # the shape reached in the shift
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


def build(lines=None):
    lines = LINES if lines is None else lines
    tables = [[] for _ in range(6)]
    names, digits = [], []
    for name, text, digs in lines:
        names.append((name, len(tables[0])))
        cols = columns(layout(text, digs[0], slot_width(digs)) if digs else layout(text))
        for k in (0, 1, 2, 3, 5):
            tables[k] += cols[k]
        if digs:
            digits.append((name, text, digs))
    c4 = tables[4]
    for name, text, digs in digits:
        names.append(("DIG_" + name, len(c4)))
        ref = columns(layout(text, digs[0], slot_width(digs)))
        for d in digs:
            cols = columns(layout(text, d, slot_width(digs)))
            for k in (0, 1, 2, 3, 5):
                assert cols[k] == ref[k], (text, d, k)  # the digit stays in column 4
            c4 += cols[4]
    for name, text, digs in lines:
        if not digs:
            names.append((name + "_C4", pack(c4, columns(layout(text))[4])))
    for t in tables:
        assert len(t) <= 256, len(t)
    return tables, names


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
    tables, names = build()
    print("; generated by scripts/text.py, do not edit")
    print(f"TEXT_ROWS = {TEXT_ROWS}")
    print(f"TEXT_ROW_LINES = {TEXT_ROW_LINES}")
    for name, off in names:
        print(f"TEXT_{name} = {off}")
    print()
    print("; a line per boss, shift 0-9")
    print("TEXT_BOSS")
    print("    byte " + ", ".join(f"TEXT_BOSS_{i}" for i in range(len(BOSSES))))
    print("TEXT_BOSS_C4")
    print("    byte " + ", ".join(f"TEXT_BOSS_{i}_C4" for i in range(len(BOSSES))))
    print(f"TEXT_BOSSES = {len(BOSSES)}")
    print()
    print("; how to play: a line per page and line, page * 3 + line")
    print(f"HOW_PAGES = {len(HOW)}")
    n = 3 * len(HOW)
    print("TEXT_HOW")
    print("    byte " + ", ".join(f"TEXT_HOW_{i}" for i in range(n)))
    print("TEXT_HOW_C4")
    print("    byte " + ", ".join(f"TEXT_HOW_{i}_C4" for i in range(n)))
    print()
    tutor, tnames = build(TUTOR_LINES)
    print("; the columns, rows top first, each in one page (column 4, the")
    print("; longest, first; each of the others with the tutorial's after it)")
    for k in (4, 0, 1, 2, 3, 5):
        t = tables[k]
        print(f"    IN_ONE_PAGE {len(t)}")
        emit_table(f"TEXT_C{k}", t)
        if k != 4:
            assert len(t) + len(tutor[k]) <= 256, ("TUTOR shares TEXT's page", k)
            print(f"    IN_ONE_PAGE {len(tutor[k])}")
            emit_table(f"TUTOR_C{k}", tutor[k])
    print(f"    IN_ONE_PAGE {len(tutor[4])}")
    emit_table("TUTOR_C4", tutor[4])
    print()
    tables, names = tutor, tnames
    print("; the tutorial's pages (scripts/tutorial.py): their own tables")
    for name, off in names:
        print(f"TUTOR_{name} = {off}")
    n = len(TUTOR_TEXTS)
    print(f"TUTOR_PAGES = {n // 3}")
    print(f"TUTOR_PAGE_TITLE = {len(tutorial.BOARDS)} ; TUTORIAL (GM_TUTORIAL)")
    print("TUTOR_PAGE")
    for i in range(0, n, 3):
        print("    byte " + ", ".join(f"TUTOR_{TUTOR_NAME[t]}" if t else TUTOR_BLANK
                                   for t in TUTOR_TEXTS[i:i + 3]))
    print("TUTOR_PAGE_C4")
    for i in range(0, n, 3):
        print("    byte " + ", ".join(f"TUTOR_{TUTOR_NAME[t]}_C4" if t else "0"
                                   for t in TUTOR_TEXTS[i:i + 3]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
