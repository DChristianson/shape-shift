import math
import heapq
import matplotlib.pyplot as plt
from collections import deque
from matplotlib.patches import Rectangle
from matplotlib.animation import FuncAnimation
from collections import Counter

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

def emit_plan(positions, assignments, num_sprites, square_height):

    square_height *= 2.0
    positions = list((x, y * 2.0) for (x, y) in positions)
    values = sorted(zip(positions, assignments), key=lambda x: (x[0][1], x[0][0]))

    current_xpos = [None] * num_sprites

    # find initial xpos
    sprites_left = num_sprites
    for (x, _), n in values:
        if current_xpos[n] is not None:
            continue
        current_xpos[n] = round(x)
        sprites_left -= 1
        if sprites_left <= 0:
            break

    # initial positions
    initial_positions = [0] * num_sprites
    for n in range(0, num_sprites):
        shim = 0 if n < 2 else 1
        x = int(current_xpos[n])
        initial_positions[n] = x + shim

    first_ypos = int(min(y for _, y in positions))
    last_ypos = int(max(y for _, y in positions)) 
    max_height = 128
    draw_height = int(last_ypos - first_ypos + 1 + square_height)
    last_end = [0] * num_sprites
    next_row = [0] * num_sprites
    hmoveL= list([] for _ in range(0, draw_height))
    gfx_startL = list([] for _ in range(0, draw_height))
    gfx_endL = list([] for _ in range(0, draw_height))
    for (x, y), n in values:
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
        gfx_startL[start_y].append((next_row[n], n))
        next_row[n] += 1
    for n, end_y in enumerate(last_end):
        gfx_endL[end_y].append(n)

    plan = []

    # preamble
    for n, v in enumerate(initial_positions):
        plan.append(f"SET_X {n}, {v}")
    plan.append('sta WSYNC')
    plan.append('sta HMOVE')
    plan.append('sta WSYNC')
    plan.append('sta HMCLR')

    margin = int((max_height - draw_height) / 2)
    skip_lines = int(margin)
    for i in range(0, draw_height):
        hmoves = sorted(hmoveL[i])
        starts = sorted(gfx_startL[i])
        ends = sorted(gfx_endL[i])
        needs_hmove = len(hmoves) > 0
        needs_gfx = len(starts) > 0 or len(ends) > 0
        if not (needs_hmove or needs_gfx):
            skip_lines += 1
            continue
        if skip_lines > 0:
            plan.append(f"SKIP_LINES {skip_lines}")
            skip_lines = 0
        for row, n in starts:
            plan.append(f"UPDATE_GFX {n}, {row}")
        if len(ends):
            plan.append("lda #0")
            plan += [f"sta grid_draw_col_{n}" for n in ends]
        last_dx = None
        for dx, n in hmoves:
            if last_dx != dx:
                plan.append(f'lda #{(-dx) << 4}')
                last_dx = dx
            plan.append(f'sta HMP0+{n}')
        plan.append(f'; begin line {i}')
        plan.append('DRAW_LINE')

    plan.append(f'SKIP_LINES {max_height - draw_height - margin + skip_lines}')
    plan.append('DRAW_RETURN')

    return plan

paused = False
margin = 1

    
def animate_rotation_with_crossings(grid_size=5, square_size=8.0, angle_step=15):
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
            plan = emit_plan(positions, assignments, 5, square_size)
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
    

animate_rotation_with_crossings()

