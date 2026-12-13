"""Tables for the board entrance (bank 3, _enter.asm): "spin & burst" from the
board transitions sketches. A single cell spins down onto the screen, swells
and glows, then bursts into the full board.

    python3 scripts/enter.py > _enter_data.asm

Geometry follows the sketches: a board cell is 16 x 17 css px (8 pixels by
14 lines), the column pitch 9 pixels and the row pitch 17 lines. The board's
center is between two lines (ENTER_CENTER: the row 2 cell is 105..118) and on
pixel CENTER_X, where the game's 0 degree kernel puts it (the middle of the
play area, left of the sidebar), so the burst's last frame
is the board play starts on. Line numbers are frame lines (0 = the first VSYNC
line), as the harness counts them.

Hero frames (the single cell): P0, double width, at HERO_X. The kernel draws
lines HERO_TOP..LAST_LINE, Y counting down to 0 on LAST_LINE. A bitmap per
frame, stored bottom line first, read through (enter_ptr),y with enter_ptr =
bitmap - bot on the lines where 0 <= Y - bot < h.

Burst frames: the board's 5 columns are M0, P1, P0 (double width, then single
width for the held board), M1 and the ball, left to right, positioned in
vblank. Every line of a column shows the same pattern, so a frame is a list
of segments, top down, BURST_TOP..LAST_LINE: GRP0, GRP1 and the line count.
GRP1 is also stored to ENAM0, ENAM1 and ENABL: P1's pattern is right aligned,
so its bit 1 is set whenever the other columns' rows are on.
"""
import math

FPS = 60
HERO_TOP = 37         # 36, the first visible line, is the sidebar's alone
BURST_TOP = 37
LAST_LINE = 175       # 176 sets up the target image's positioning lines
ENTER_CENTER = 112    # the board's rows are 71 + 17 r, 14 lines each: 71..152

CSS_PX = 2.0          # css px per pixel (the sketches draw 2 css px a pixel)
CSS_LINE = 1.24       # and per line
CELL_W, CELL_H = 16.0, 17.0   # a cell in css px
PITCH_X, PITCH_Y = 9, 17      # pixels, lines
CENTER_X = 62          # SIDEBAR_X / 2

# timings (s), from the sketch
FALL = 1.1            # the cell spins down and grows
PULSE = 0.3           # then pulses
BURST_HERO = 0.35     # the hero shrinks back to a cell
BURST = 0.5           # the others fly out
HOLD = 0.1            # the finished board, before play
FALL_DY = -150.0      # css px above its place
FALL_TURNS = 1080.0
GLOW_FROM = 1.0       # s: the hero takes the energy colour (the sketch's glow)

HERO_FRAMES = round((FALL + PULSE) * FPS)
BURST_FRAMES = round(BURST * FPS)
HOLD_FRAMES = round(HOLD * FPS)
ENTER_FRAMES = HERO_FRAMES + BURST_FRAMES + HOLD_FRAMES

HERO_X = CENTER_X - 8 - 1   # 16 pixels wide; a stretched player starts a pixel late


def clamp(x, a, b):
    return max(a, min(b, x))


def seg(s, a, b):
    return clamp((s - a) / (b - a), 0.0, 1.0)


def lerp(a, b, k):
    return a + (b - a) * k


def e_out(k):
    return 1 - (1 - k) ** 3


def e_back(k):
    c1 = 1.70158
    c3 = c1 + 1
    return 1 + c3 * (k - 1) ** 3 + c1 * (k - 1) ** 2


def hero_bitmap(scale, angle):
    """A cell scaled and turned (degrees) as double width player lines, top
    down, and the line its center is above. Each line samples its 2 x 1
    pixel cells 3 x 3."""
    hw, hh = CELL_W * scale / 2, CELL_H * scale / 2
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    n = int(math.ceil((abs(hw * sa) + abs(hh * ca)) / CSS_LINE))
    lines = []
    for ln in range(-n, n):
        byte = 0
        for bit in range(8):
            hits = 0
            for sy in (0.17, 0.5, 0.83):
                for sx in (0.17, 0.5, 0.83):
                    x = ((bit - 4) * 2 + sx * 2) * CSS_PX
                    y = (ln + sy) * CSS_LINE
                    u = x * ca + y * sa
                    v = -x * sa + y * ca
                    if abs(u) <= hw and abs(v) <= hh:
                        hits += 1
            if hits >= 5:
                byte |= 0x80 >> bit
        lines.append(byte)
    while lines and lines[0] == 0 and lines[-1] == 0:
        lines = lines[1:-1]
        n -= 1
    return n, lines


def hero_frame(i):
    """(top line, bitmap top down, colour) of hero frame i."""
    s = i / FPS
    if s < FALL:
        k = e_out(s / FALL)
        scale = lerp(0.4, 1.7, k)
        dy = lerp(FALL_DY, 0, k)
        angle = ((1 - k) * FALL_TURNS) % 90
    else:
        scale = 1.7 + math.sin(seg(s, FALL, FALL + PULSE) * math.pi) * 0.25
        dy = 0
        angle = 0
    angle = round(angle / 3) * 3    # fewer distinct bitmaps
    scale = round(scale * 40) / 40
    n, bitmap = hero_bitmap(scale, angle)
    top = int(round(ENTER_CENTER + dy / CSS_LINE)) - n
    colour = "ENERGY_COLOR" if s >= GLOW_FROM else "WHITE"
    return top, bitmap, colour


def bits_centered(n):
    """n of a double width player's 8 bits, centred."""
    n = clamp(n, 0, 8)
    lead = (8 - n) // 2
    return ((0xff << (8 - n)) & 0xff) >> lead


def burst_frame(j):
    """Positions, sizes and segments of burst frame j (past the last: the
    board, held)."""
    s = j / FPS
    q = seg(s, 0, BURST)
    f = e_back(q)
    cell = lerp(0.3, 1, q)
    hero = lerp(1.7, 1, e_out(seg(s, 0, BURST_HERO)))
    final = j >= BURST_FRAMES
    # cell width: 2, 4 or 8 pixels (missiles and the ball can be no other)
    w = 2 if cell * 8 < 3 else 4 if cell * 8 < 6 else 8
    ch = round(7 * cell)                 # half height, lines
    hh = round(7 * hero)
    if final:
        g0_cell = g0_hero = 0xff         # single width P0, as the game draws it
    else:
        g0_cell = bits_centered(max(1, w // 2))
        g0_hero = bits_centered(clamp(round(8 * hero / 2), 1, 8))
    g1_cell = 0xff >> (8 - w)            # right aligned
    assert g1_cell & 2
    rows = [round((r - 2) * PITCH_Y * f) for r in range(5)]
    segs = []
    for line in range(BURST_TOP, LAST_LINE + 1):
        d = line - ENTER_CENTER          # line d spans [d, d + 1) from the center
        on = any(dr - ch <= d < dr + ch for dr in rows)
        g0 = g0_hero if -hh <= d < hh else g0_cell if on else 0
        g1 = g1_cell if on else 0
        if segs and segs[-1][0] == g0 and segs[-1][1] == g1:
            segs[-1][2] += 1
        else:
            segs.append([g0, g1, 1])
    xs = [round(CENTER_X + (c - 2) * PITCH_X * f - w / 2) for c in range(5)]
    xs[1] -= 8 - w                       # P1's pattern is right aligned
    if final:
        xs[2] = CENTER_X - 4
        nusiz0 = 0x30
    else:
        xs[2] = HERO_X
        nusiz0 = 0x05 | (w.bit_length() - 1) << 4
    nusiz1 = (w.bit_length() - 1) << 4
    ctrlpf = (w.bit_length() - 1) << 4    # the ball's width (no playfield)
    # the kernel's ball colour write lands by cycle 35 (pixel 37); the ball
    # stays inside the board's middle (58-106), where it always was
    assert 58 <= xs[4] and xs[4] + w <= 106, (j, xs[4], w)
    assert xs[0] >= 2, xs                # ENAM0 lands by cycle 23 (pixel 1)
    flat = [v for s3 in segs for v in s3]
    return xs, nusiz0, nusiz1, ctrlpf, flat


class Blob:
    """Bitmaps or segment lists, shared where one is already in the blob."""
    def __init__(self):
        self.data = []

    def place(self, values):
        n = len(values)
        for k in range(len(self.data) - n + 1):
            if self.data[k:k + n] == values:
                return k
        self.data.extend(values)
        return len(self.data) - n


def emit(label, values, fmt="${:02x}"):
    print(label)
    for i in range(0, len(values), 16):
        print("    byte " + ", ".join(fmt.format(v) if isinstance(v, int) else v
                                   for v in values[i:i + 16]))


def main():
    hero_blob = Blob()
    ptr, bot, h, col = [], [], [], []
    for i in range(HERO_FRAMES):
        top, bitmap, colour = hero_frame(i)
        first, end = max(top, HERO_TOP), min(top + len(bitmap), LAST_LINE + 1)
        lines = bitmap[first - top:end - top]
        if not lines or not any(lines):
            lines, end = [0], HERO_TOP + 1
        off = hero_blob.place(lines[::-1])    # bottom line first
        y_bot = LAST_LINE - (end - 1)         # Y on the bitmap's bottom line
        ptr.append(off - y_bot)
        bot.append(y_bot)
        h.append(len(lines))
        col.append(colour)

    seg_blob = Blob()
    xs_t = [[] for _ in range(5)]
    n0, n1, cp, sp = [], [], [], []
    for j in range(BURST_FRAMES + 1):
        xs, nusiz0, nusiz1, ctrlpf, flat = burst_frame(j)
        sp.append((seg_blob.place(flat), len(flat)))
        for c in range(5):
            xs_t[c].append(xs[c])
        n0.append(nusiz0)
        n1.append(nusiz1)
        cp.append(ctrlpf)

    print("; generated by scripts/enter.py, do not edit")
    print(f"ENTER_FRAMES = {ENTER_FRAMES}")
    print(f"ENTER_HERO_FRAMES = {HERO_FRAMES}")
    print(f"ENTER_BURST_FRAMES = {BURST_FRAMES} ; then the board, held")
    print(f"ENTER_HERO_LINES = {LAST_LINE + 1 - HERO_TOP}")
    print(f"ENTER_HERO_X = {HERO_X}")
    print()
    print("; hero frames: (ENTER_HERO_PTR),y is the bitmap where 0 <= Y - BOT < H")
    emit("ENTER_HERO_PTR_LO", [f"<(ENTER_HERO_GFX {p:+d})" for p in ptr])
    emit("ENTER_HERO_PTR_HI", [f">(ENTER_HERO_GFX {p:+d})" for p in ptr])
    emit("ENTER_HERO_BOT", bot)
    emit("ENTER_HERO_H", h)
    emit("ENTER_HERO_COLOR", col)
    print()
    print("; burst frames, then the board held: x of M0, P1, P0, M1, the ball")
    for c, name in enumerate(("M0", "P1", "P0", "M1", "BL")):
        emit(f"ENTER_X_{name}", xs_t[c], "{:d}")
    emit("ENTER_NUSIZ0", n0)
    emit("ENTER_NUSIZ1", n1)
    emit("ENTER_CTRLPF", cp)
    print("; segments: GRP0, GRP1 (and the enables), lines. END: the list's length")
    emit("ENTER_SEG_LO", [f"<(ENTER_SEGS + {o})" for o, _ in sp])
    emit("ENTER_SEG_HI", [f">(ENTER_SEGS + {o})" for o, _ in sp])
    emit("ENTER_SEG_END", [n for _, n in sp])
    print()
    print(f"; {len(hero_blob.data)} bytes")
    emit("ENTER_HERO_GFX", hero_blob.data)
    print(f"; {len(seg_blob.data)} bytes")
    emit("ENTER_SEGS", seg_blob.data)


if __name__ == "__main__":
    main()
