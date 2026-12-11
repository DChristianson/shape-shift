"""Rotated board kernel generator.

    python3 scripts/grid.py --emit > _board_data.asm            # positions (bank 0)
    python3 scripts/grid.py --emit-kernels > _board_kernels.asm # kernels (bank 2)
    python3 scripts/grid.py                                     # animate the rotation

Only 15, 30 and 45 degrees are emitted: 75 and 60 are drawn by the 15 and 30
kernels mirrored left-right (see board_setup in _board.asm).

Every kernel line draws the sidebar: COLUBK black early in the line (in
grid_draw_line, or the skip routines) and SIDEBAR_COLOR on cycle 64 exactly,
so the emitted kernels count every cycle (see sidebar_kernel).
"""
import sys
import math
import heapq

def rotate_point(px, py, cx, cy, angle):
    """Rotate point (px, py) around center (cx, cy) by angle (radians)."""
    dx, dy = px - cx, py - cy
    qx = cx + dx * math.cos(angle) - dy * math.sin(angle)
    qy = cy + dx * math.sin(angle) + dy * math.cos(angle)
    return qx, qy

def square_corners(top_left, size):
    """Return 4 corner points of a square given its top-left corner and size."""
    x, y = top_left
    return [
        (x, y),
        (x + size, y),
        (x + size, y + size),
        (x, y + size)
    ]

def rotated_squares_positions(grid_size=5, square_size=1, margin=0, angle_deg=30):
    """Compute rotated top-left corners and crossing counts per horizontal line."""

    grid_step = int(square_size + margin)
    grid_size = int(grid_size * grid_step - margin)

    angle = math.radians(angle_deg)
    half_grid = grid_size // 2

    # Compute center of the middle square (around which we rotate)
    min_x = 0 - half_grid
    min_y = 0 - half_grid
    max_x = half_grid
    max_y = half_grid
    center_x = 0
    center_y = 0

    rotated_topleft_positions = []

    # Generate grid and rotate each square
    for row in range(min_y, max_y, grid_step):
        for col in range(min_x, max_x, grid_step):
            # Rotate the square’s *center*
            square_center = (col + square_size / 2, row + square_size / 2)
            new_cx, new_cy = rotate_point(square_center[0], square_center[1],
                                          center_x, center_y, angle)
            # Compute new top-left from rotated center
            new_top_left = (new_cx - square_size / 2, new_cy - square_size / 2)
            rotated_topleft_positions.append(new_top_left)

    return rotated_topleft_positions

def assign_labels(positions, grid_size):
    # Compute inflection points
    # assumption that we are in row x col order
    pq = []
    assignments = [None] * len(positions)
    for n, (x, y) in enumerate(positions):
        row = int(n / grid_size)
        col = n - row * grid_size
        heapq.heappush(pq, (y, x, n, row, col))
        n += 1

    # take first two, if next one is to right assign 0 otherwise 4
    _, x0, _, r0, c0 = heapq.heappop(pq)
    _, x1, _, r1, c1 = heapq.heappop(pq)

    if x0 < x1:
        x = 0
        dir = 1
    else:
        x = grid_size - 1
        dir = -1

    if r0 == r1:
        dc = c1 - c0
        for c in range(c0, grid_size - 1 - c0 + dc, dc):
            for r in range(0, grid_size):
                assignments[r * grid_size + c] = x
            x = x + dir
    else:
        dr = r1 - r0
        for r in range(r0, grid_size - 1 - r0 + dr, dr):
            for c in range(0, grid_size):
                assignments[r * grid_size + c] = x
            x = x + dir

    return assignments

def emit_plan(positions, assignments, num_sprites, square_height, mirrorable=False, adjust=(0, 0)):

    square_height *= 2.0
    positions = list((x, y * 2.0) for (x, y) in positions)
    # positions are in (row, col) order of the unrotated grid; remember which
    # cell each square is so the kernel reads that cell's gfx byte
    # (grid_gfx + col * grid_size + row, see load_gfx)
    grid_size = int(round(len(positions) ** 0.5))
    cells = [(i % grid_size) * grid_size + i // grid_size for i in range(len(positions))]
    values = sorted(zip(positions, assignments, cells), key=lambda x: (x[0][1], x[0][0]))

    current_xpos = [None] * num_sprites

    # find initial xpos
    sprites_left = num_sprites
    for (x, _), n, _ in values:
        if current_xpos[n] is not None:
            continue
        current_xpos[n] = round(x)
        sprites_left -= 1
        if sprites_left <= 0:
            break

    # initial positions
    initial_positions = [0] * num_sprites
    for n in range(0, num_sprites):
        x = int(current_xpos[n])
        initial_positions[n] = x

    first_ypos = int(min(y for _, y in positions))
    last_ypos = int(max(y for _, y in positions)) 
    max_height = 128
    draw_height = int(last_ypos - first_ypos + 1 + square_height)
    last_end = [0] * num_sprites
    next_row = [0] * num_sprites
    hmoveL= list([] for _ in range(0, draw_height))
    gfx_startL = list([] for _ in range(0, draw_height))
    gfx_endL = list([] for _ in range(0, draw_height))
    for (x, y), n, cell in values:
        start_y = int(y - first_ypos)
        last_end_y = last_end[n]
        if last_end_y < start_y:
            gfx_endL[last_end_y].append(n)
        end_y = start_y + int(square_height) - 1
        last_end[n] = end_y
        dx = int(x - current_xpos[n])
        if dx != 0:
            current_xpos[n] = current_xpos[n] + dx
            hmoveL[start_y].append((dx, n))
        gfx_startL[start_y].append((next_row[n], n, cell))
        next_row[n] += 1
    for n, end_y in enumerate(last_end):
        gfx_endL[end_y].append(n)

    # The kernel holds Y=0 throughout (position_board leaves it there), so
    # clearing a column is a single `sty`. A draw followed by blank lines is
    # merged into DRAW_SKIP. Mirrored kernels read HMOVE amounts from hm_vars
    # (board_setup negates them), so one kernel serves angle and 90-angle.
    #
    # Cycle budget for a line that directly follows a draw: grid_draw_line
    # returns at cycle 37, and the next draw's WSYNC write must land by 76.
    DRAW_RET = 37
    DRAW_LINE_COST = 6 + 3          # jsr, sta WSYNC
    DRAW_SKIP_COST = 2 + 6 + 6 + 3  # ldx, jsr, jsr, sta WSYNC
    if mirrorable:
        assert initial_positions == sorted(initial_positions), "mirrored positioning needs ascending x"

    margin = int((max_height - draw_height) / 2)
    lines = []                      # (skip_before, ops, cycles)
    skip_lines = margin + adjust[0]
    for i in range(0, draw_height):
        hmoves = sorted(hmoveL[i])
        starts = sorted(gfx_startL[i])
        ends = sorted(gfx_endL[i])
        if not (hmoves or starts or ends):
            skip_lines += 1
            continue
        ops = []
        cycles = 0
        for row, n, cell in starts:
            ops.append(f"UPDATE_GFX {n}, {cell}")
            cycles += 6
        for n in ends:
            ops.append(f"sty grid_draw_col_{n}")
            cycles += 3
        last_dx = None
        for dx, n in hmoves:
            v = (-dx) << 4
            if last_dx != dx:
                if mirrorable:
                    assert 0 < v <= 80 and v % 16 == 0, f"no hm var for {v}"
                    ops.append(f"lda hm_vars+{v // 16 - 1}")
                    cycles += 3
                else:
                    ops.append(f"lda #{v}")
                    cycles += 2
                last_dx = dx
            ops.append(f"sta HMP0+{n}")
            cycles += 3
        ops.append(f"; begin line {i}")
        lines.append((skip_lines, ops, cycles))
        skip_lines = 0
    final_skip = max_height - draw_height - margin + skip_lines + adjust[1]

    plan = ["jsr position_board"]
    first_skip = lines[0][0]
    assert first_skip > 0
    plan.append(f"SKIP_LINES {first_skip}")
    for k, (_, ops, _) in enumerate(lines):
        plan += ops
        next_skip = lines[k + 1][0] if k + 1 < len(lines) else final_skip
        # this line's ops ran right after the previous draw unless a skip came first
        tight = k > 0 and lines[k][0] == 0
        budget = 76 - DRAW_RET - lines[k][2]
        if next_skip > 0 and (not tight or budget >= DRAW_SKIP_COST):
            plan.append(f"DRAW_SKIP {next_skip}")
        else:
            assert not tight or budget >= DRAW_LINE_COST, f"line {k} over budget"
            plan.append("DRAW_LINE")
            if next_skip > 0:
                plan.append(f"SKIP_LINES {next_skip}")
    plan.append('DRAW_RETURN')

    return initial_positions, plan, lines, final_skip


# The sidebar kernels' cycles (see SIDEBAR_LINES in _board.asm and
# grid_draw_line): grid_draw_line returns at DRAW_RET; a skip routine returns
# in the line before a draw at SKIP_RET, a line begun inline is at INLINE_RET
# after its black write. The sidebar's lda/sta must start by SIDE_START, and
# after it a jsr to grid_draw_line has its WSYNC by cycle 76.
DRAW_RET = 40
SKIP_RET = 16
INLINE_RET = 5
SIDE_START = 59


def op_units(ops):
    """ops as (cycles, [instructions]): an lda stays with the stores after it."""
    units = []
    for op in ops:
        if op.startswith(';'):
            units.append((0, [op]))
        elif op.startswith('UPDATE_GFX'):
            units.append((6, [op]))
        elif op.startswith('sty'):
            units.append((3, [op]))
        elif op.startswith('lda hm'):
            units.append((3, [op]))
        elif op.startswith('lda #'):
            units.append((2, [op]))
        elif op.startswith('sta HMP'):
            c, ins = units[-1]
            assert ins[-1].startswith(('lda', 'sta HMP'))
            units[-1] = (c + 3, ins + [op])
        else:
            raise ValueError(op)
    return units


def side_write(cycle):
    """Pad from cycle to the sidebar's write on 64."""
    pad = SIDE_START - cycle
    assert pad >= 0, f"line over budget: {cycle}"
    if pad == 1:                          # no 1 cycle pad: a 4 cycle store
        return ["lda #SIDEBAR_COLOR", "sta.w COLUBK"]
    return delay(pad) + ["lda #SIDEBAR_COLOR", "sta COLUBK"]


DELAY_SLED = 24                           # nops in _rotated.asm's delay_sled


def delay(cycles):
    """Code that takes cycles (not 1): a jsr into delay_sled once it's long."""
    out = []
    if cycles >= 15 and cycles % 2:
        out.append("bit VSYNC")
        cycles -= 3
    if cycles >= 12 and cycles % 2 == 0:
        k = (cycles - 12) // 2
        assert k <= DELAY_SLED
        return out + [f"jsr delay_sled_end - {k}"]
    return out + ([f"SLEEP {cycles}"] if cycles else [])


def sidebar_kernel(lines, final_skip):
    """A kernel's code from emit_plan's lines: each draw's ops run on the line
    before it (right after the previous draw, or on the last skip line; on the
    last two when they need more time)."""
    out = ["jsr position_board_k"]

    def skip_then_ops(m, ops, first):
        """m lines before a draw (m >= 1), the last running its ops."""
        units = op_units(ops)
        total = sum(c for c, _ in units)
        budget = SIDE_START - SKIP_RET
        groups = [units]
        if total > budget:                # the ops on the last two lines
            assert m >= 2, "ops over budget with one skip line"
            a, used = [], 0
            while units and used + units[0][0] <= budget:
                used += units[0][0]
                a.append(units.pop(0))
            groups = [a, units]
            assert sum(c for c, _ in units) <= SIDE_START - INLINE_RET
        code = []
        full = m - len(groups)
        if first:
            assert full >= 1
            # X = the lines above, and the lines below pushed for the end,
            # both moved by board_y (clamped to what they leave)
            code += [f"ROTATED_LINES {full}, {final_skip - 2}", "jsr sidebar_on_k"]
        else:
            code += [f"ldx #{full}", "jsr sidebar_skip_k"]
        start = SKIP_RET
        for k, g in enumerate(groups):
            if k:
                code += ["sta WSYNC", "lda #0", "sta COLUBK"]
                start = INLINE_RET
            for _, ins in g:
                code += ins
            code += side_write(start + sum(c for c, _ in g))
        return code + ["jsr grid_draw_line"]

    out += skip_then_ops(lines[0][0], lines[0][1], True)
    for k in range(len(lines)):
        if k + 1 < len(lines):
            m, ops, cycles = lines[k + 1]
            if m == 0:                    # tight: right after this draw
                for _, ins in op_units(ops):
                    out += ins
                out += side_write(DRAW_RET + cycles)
                out.append("jsr grid_draw_line")
            else:
                out += side_write(DRAW_RET)
                out += skip_then_ops(m, ops, False)
        else:
            # the last lines: draw_return's WSYNC ends the one before what
            # was its first line, which it now draws itself
            assert final_skip >= 2
            out += ["pla", "tax"]          # the lines below, from ROTATED_LINES
            out += side_write(DRAW_RET + 6)
            out += ["jsr sidebar_skip_k",
                    "JMP_LBL draw_return_far      ; arrives at cycle 41"]
    return out

paused = False
margin = 1

    
def animate_rotation_with_crossings(grid_size=5, square_size=8.0, angle_step=15):
    import matplotlib.pyplot as plt
    from matplotlib.patches import Rectangle
    from matplotlib.animation import FuncAnimation
    fig, ax = plt.subplots(figsize=(6, 6))
    ax.set_aspect('equal')
    ax.set_xlim(-64, 64)
    ax.set_ylim(64, -64)
    ax.set_title("Rotating 5x5 Grid of Squares with Crossing Counts")
    center_x = grid_size // 2 + 0.5
    center_y = grid_size // 2 + 0.5

    # Create rectangles
    rects = [Rectangle((0, 0), square_size, square_size, fill=False, edgecolor='blue') for _ in range(grid_size**2)]
    labels = []
    for rect in rects:
        ax.add_patch(rect)
        labels.append(ax.text(0, 0, "?"))
    ax.plot(center_x, center_y, 'ro', label='Center')
    ax.legend()

    solved = set()

    # Horizontal reference line (middle of grid)
    ax.axhline(y=center_y, color='gray', linestyle='--', linewidth=1)
    count_text = ax.text(center_x + 3, center_y, "", fontsize=12, color='darkred', va='center')
    def update(frame_angle):
        global margin
        margin = 1
        plan = None
        while (True):
            positions = rotated_squares_positions(
                grid_size=grid_size, square_size=square_size, margin=margin, angle_deg=frame_angle
            )
            for rect, (x, y) in zip(rects, positions):
                rect.set_xy((x, y))
            
            assignments = assign_labels(positions, grid_size=grid_size)
            _, plan, _, _ = emit_plan(positions, assignments, 5, square_size)
            if plan is not None:
                break 
            margin += 1        

        if frame_angle not in solved:
            solved.add(frame_angle)
            print(f"DRAW_BOARD_{frame_angle}")
            for step in plan:
                print(f'        {step}')

        for label, assignment in zip(labels, assignments):
            label.set_text(str(assignment))

        for label, (x, y) in zip(labels, positions):
            label.set_position((x + 0.5, y + 0.5))

        # Count how many squares cross the horizontal line at center_y
        count = 0
        for x, y in positions:
            if y <= center_y <= y + square_size:
                count += 1

        count_text.set_text(f"Crossing @ center_y = {count}")
        ax.set_title(f"Rotating 5x5 Grid (Angle={frame_angle:.1f}°)")
        return rects + [count_text]
    
    ani = FuncAnimation(
        fig, update, frames=range(0, 90, angle_step),
        interval=100, blit=False, repeat=False
    )

    def toggle_pause(event):
        global paused
        if event.key == 'p':  # Press 'p' to toggle pause
            if paused:
                ani.resume()
                print("Animation Resumed")
            else:
                ani.pause()
                print("Animation Paused")
            paused = not paused

    fig.canvas.mpl_connect('key_press_event', toggle_pause)

    plt.show()
    

# angle -> (mirrorable, (first skip adjust, final skip adjust))
# position_board always spends 6 lines (+2 for hmove), one more than the 5
# the line counts assume, so the final skip gives up a line. The first skip
# keeps each board where the hand-tuned kernels drew it.
KERNELS = {
    15: (True, (1, -2)),
    30: (True, (1, -2)),
    45: (False, (0, -1)),
}

def emit_board_data(grid_size=5, square_size=8.0, margin=1, kernels_out=False):
    out = ["; generated by scripts/grid.py --emit, do not edit", "",
           "; resp_obj x per object, ascending (mirrored kernels position in reverse)",
           "BOARD_XPOS"]
    kernels = ["; generated by scripts/grid.py --emit-kernels, do not edit"]
    xposes = {}
    for angle, (mirrorable, adjust) in KERNELS.items():
        positions = rotated_squares_positions(grid_size, square_size, margin, angle)
        assignments = assign_labels(positions, grid_size)
        xpos, _, lines, final_skip = emit_plan(positions, assignments, 5, square_size, mirrorable, adjust)
        xposes[angle] = xpos
        out.append(f"BOARD_XPOS_{angle}")
        out.append("    byte " + ", ".join(f"{x} + CENTER_X" for x in xpos))
        kernels.append(f"DRAW_BOARD_{angle}")
        kernels += [f"        {step}" for step in sidebar_kernel(lines, final_skip)]
    out += board_dx_tables(xposes)
    return "\n".join(kernels if kernels_out else out) + "\n"


# board_x's range in each kernel, by rotation step (shape_rot / 4: 0 degrees,
# then 75 60 45 30 15 as BOARD_MIRROR and BOARD_XPOS_LAST in _board.asm).
# A rotated kernel positions its objects in ascending x, one line each
# (position_board_k): resp_obj_k's next call must start its WSYNC by cycle
# 75, so the first four objects take x (+1 for a missile or the ball) <= 89;
# the last, with the line after it, <= 134. All stay clear of the rows'
# HMOVE comb (x >= 8) and the sidebar (8 pixels wide, so x <= SIDEBAR_X - 9). Step 0's kernel
# (DRAW_BOARD_0) shifts the board on HMOVE lines instead: BOARD_X_MIN..MAX.
CENTER_X = 62                       # _board.asm: SIDEBAR_X / 2
MIRROR_X = 2 * CENTER_X - 8
SIDEBAR_X = 124
STEPS = [(15, True), (30, True), (45, False), (30, False), (15, False)]

def board_dx_range(xpos, mirrored):
    xs = [x + CENTER_X for x in xpos]
    if mirrored:
        xs = [MIRROR_X - x for x in xs]
        order = [4, 3, 2, 1, 0]
    else:
        order = [0, 1, 2, 3, 4]
    hi = min([89 - (obj >= 2) - xs[obj] for obj in order[:4]] +
             [134 - (order[4] >= 2) - xs[order[4]]] +
             [SIDEBAR_X - 9 - x for x in xs])
    lo = 8 - min(xs)
    assert all(xs[a] <= xs[b] for a, b in zip(order, order[1:])), xs
    return lo, hi

def board_dx_tables(xposes):
    ranges = [board_dx_range(xposes[a], m) for a, m in STEPS]
    lo = ", ".join(["BOARD_X_MIN"] + [f"{l}" for l, _ in ranges])
    hi = ", ".join(["BOARD_X_MAX"] + [f"{h}" for _, h in ranges])
    return ["",
            "; board_x's range in each kernel, by shape_rot / 4 (0 degrees, then",
            "; 75 60 45 30 15): what the rotated kernels' positioning allows",
            "BOARD_DX_MIN",
            f"    byte {lo}",
            "BOARD_DX_MAX",
            f"    byte {hi}"]

if __name__ == "__main__":
    if "--emit-kernels" in sys.argv:
        sys.stdout.write(emit_board_data(kernels_out=True))
    elif "--emit" in sys.argv:
        sys.stdout.write(emit_board_data())
    else:
        animate_rotation_with_crossings()

