    processor 6502
NO_ILLEGAL_OPCODES = 1 ; SLEEP pads odd cycles with bit VSYNC
    include "vcs.h"
    include "macro.h"
    include "bank_switch_f4.h"

NTSC = 0
PAL60 = 1

    IFNCONST SYSTEM
SYSTEM = NTSC
    ENDIF

; rotation debugging: make -B ROT_DEBUG=1 (or 2)
;   0 normal
;   1 slow: one rotation step every ROT_SLOW_MASK+1 frames (each angle shows for 4 steps)
;   2 manual: each up/down press advances exactly one angle, then holds
    IFNCONST ROT_DEBUG
ROT_DEBUG = 0
    ENDIF
ROT_SLOW_MASK = $1f

; ----------------------------------
; constants


#if SYSTEM = NTSC
; NTSC Colors
SKY_BLUE = $A0
SKY_YELLOW = $FA
DARK_WATER = $A0
SUN_RED = $30
CLOUD_ORANGE = $22
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $F1
TIMER_RED = $4f
GREEN = $B3
RED = $43
YELLOW = $1f
WHITE = $0f
BLACK = 0
BROWN = $F1
ENERGY_HUE = $B0 ; refhraktor's power teal
SIDEBAR_COLOR = BLACK ; the sidebar above the tank: drawn black (the tank's own: TANK_COLOR)
SCANLINES = 262
#else
; PAL Colors
; Mapped by Al_Nafuur @ AtariAge
SKY_BLUE = $92
SKY_YELLOW = $2A
DARK_WATER = $92
SUN_RED = $42
CLOUD_ORANGE = $44
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $21
TIMER_RED = $6f
GREEN = $72
RED = $65
YELLOW = $2E
WHITE = $0E
BLACK = 0
BROWN = $21
ENERGY_HUE = $50
SIDEBAR_COLOR = BLACK
SCANLINES = 262
#endif

ENERGY_COLOR = ENERGY_HUE | $0c ; beam, melt, drips and the power rail
PLAYER_CENTER = 4 ; beam pixel offset from player_x

MIN_PLAYER_X = 5
; the sidebar: pixels SIDEBAR_X-159, a shade of their own (SIDEBAR_COLOR) from
; the top of the screen to the track, with the target image in it. COLUBK's
; on most lines (written on cycle 64, pixel 124), else the playfield in score
; mode (_board.asm); the entrance draws it with the playfield (_enter.asm)
SIDEBAR_X = 124
SIDEBAR_PF0 = $f0 ; reflected: playfield pixels 36-39 (and 0-3)
SIDEBAR_PF1 = $f8 ; and 31-35 (and 4-8)
IMAGE_X = 128 ; the target image (P1, quad width): its 7 lit columns, 128-155
IMAGE_BORDER = $fe ; the image's border cells: its 7 columns
IMAGE_CELL_LINES = 6 ; lines per image row
IMAGE_LINES = 6 * IMAGE_CELL_LINES ; the image: the top border, then the 5 rows
IMAGE_DRY = $08       ; the image's shape above the tank's waterline (teal below)
TANK_COLOR = $02      ; the tank's background, from its top: the rail's darkest grey
PLAYER_START_X = CENTER_X - PLAYER_CENTER ; the ship under the board's middle column

; the shifts: level_counter is the shift (high nibble, 0 to NUM_SHIFTS - 1)
; and the position in it (low nibble): SHIFT_SHAPES shapes from 0, then
; the shift's boss at SHIFT_SHAPES. A win moves on a position; the boss's
; to the next shift's first (after the last shift: the first again).
; load_shape (bank 2) picks each one's shape, next_board_mode (bank 6)
; announces the shift and the boss, move_tick (bank 6) moves them.
SHIFT_SHAPES = 8
NUM_SHIFTS = 10

; the movement engine's patterns (move_tick, bank 6)
MOVE_NONE   = 0       ; still
MOVE_SWAY   = 1       ; side to side
MOVE_BOB    = 2       ; up and down, twice as fast
MOVE_EIGHT  = 3       ; both: a figure eight
MOVE_QSPIN  = 4       ; sway, a quarter turn each time it crosses the middle
MOVE_FSPIN  = 5       ; bob, then a full turn at the middle, then still
MOVE_PATROL = 6       ; back and forth, a row a wall, turning at the middle row's
MOVE_WANDER = 7       ; straight drifts that bounce, x and y at 2:3
MOVE_CYCLE_A = 8      ; the final bosses': a pattern a time from MOVE_CYCLES,
MOVE_CYCLE_B = 9      ;   the next each time one comes round (move_tick)

; the power economy: the tank (tank_dry) is the shift's power. Shots and
; turns drain it at the shift table's costs, in image lines (of
; IMAGE_LINES), and play ends when it runs dry. A match's pour puts back
; what the next board needs: its blocks to shoot (SHAPE_SHOTS, from
; scripts/shape_shots.py) and POUR_TURNS turns, at the shift's costs,
; capped at full; a boss's fills it, so every shift starts full. The
; pour's stream lasts long enough for POUR_GAIN_MAX (a gain past it is cut
; to it).
POUR_TURNS = 4
POUR_GAIN_MAX = 20
TANK_START_DRY = TANK_EMPTY - 4 * TANK_UNITS ; a new game's tank, near empty: the
                      ; first shift's pour fills it
; tank_dry counts quarter lines (TANK_UNITS a line: a binary fixed point,
; the line in its high bits), so a cost can be a part of a line: the beam
; drains a shot's cost a quarter at a time as it charges (tank_tick), and
; a refused turn costs TURN_REFUSED_UNITS (move_tick). The kernels draw
; whole lines: tank_lines, tank_dry / TANK_UNITS (logic_tick). The tank is
; empty at TANK_EMPTY and still plays; a cost it can't pay leaves it past
; TANK_DRY, dry (tank_tick)
TANK_UNITS = 4
TANK_EMPTY = IMAGE_LINES * TANK_UNITS
TANK_DRY = TANK_EMPTY + 1
TURN_REFUSED_UNITS = 1

; the shapes of shift X: SHIFT_SHAPES in a row from SHIFT_FIRST, two shifts
; a tier (the even shift the easier half), then SHIFT_BOSS: one of the next
; tier's other 4, a step harder; the last tier's two shifts have no next
; tier: theirs are the final bosses (scripts/final_bosses.py: shape
; NUM_SHAPES and up, harder than the library). load_shape (bank 2) and the pour
; (bank 4, for the next board's need) each build them.
  MAC SHIFT_FIRST_TABLE
.shift SET 0
    REPEAT NUM_SHIFTS
    byte TIER_0_START + (.shift / 2) * (TIER_1_START - TIER_0_START) + (.shift & 1) * SHIFT_SHAPES
.shift SET .shift + 1
    REPEND
  ENDM
  MAC SHIFT_BOSS_TABLE
.shift SET 0
    REPEAT NUM_SHIFTS
      IF .shift / 2 + 1 < NUM_TIERS
    byte TIER_0_START + (.shift / 2 + 1) * (TIER_1_START - TIER_0_START) + 2 * SHIFT_SHAPES + (.shift & 1)
      ELSE
    byte NUM_SHAPES + .shift - 2 * (NUM_TIERS - 1) ; a final boss
      ENDIF
.shift SET .shift + 1
    REPEND
    IF TIER_1_START - TIER_0_START < 2 * SHIFT_SHAPES + 4 || (NUM_SHIFTS + 1) / 2 > NUM_TIERS
        ECHO "SHIFT_FIRST, SHIFT_BOSS: a tier is two shifts' shapes and 4 bosses"
        ERR
    ENDIF
  ENDM

; the shift table: a row a shift, everything that sets a shift apart but
; its shapes (load_shape takes those from its tier). Each bank builds the
; columns it reads (SHIFT_COLUMN SHIFT_COL_*, a byte a shift), so a shift
; is tuned here alone.
;   {1} its shapes' movement, {2} its boss's (MOVE_*)
;   {3} the tank lines a block's full charge costs (tank_tick drains it
;       a quarter at a time as the beam charges), {4} a turn (move_tick);
;       the pour's refill is the next board's, at these
;   {5} its boss's name (TEXT_BOSS, _text_data.asm)
; The shapes are still for the first two shifts; from the third they move
; as the boss two shifts before them did. Every boss moves.
SHIFT_COL_MOVE = 0
SHIFT_COL_BOSS_MOVE = 1
SHIFT_COL_SHOT = 2
SHIFT_COL_TURN = 3
SHIFT_COL_NAME = 4
  MAC SHIFT_ROW
    IF SHIFT_COL == SHIFT_COL_MOVE
    byte {1}
    ENDIF
    IF SHIFT_COL == SHIFT_COL_BOSS_MOVE
    byte {2}
    ENDIF
    IF SHIFT_COL == SHIFT_COL_SHOT
    byte {3}
    ENDIF
    IF SHIFT_COL == SHIFT_COL_TURN
    byte {4}
    ENDIF
    IF SHIFT_COL == SHIFT_COL_NAME
    byte {5}
    ENDIF
  ENDM
  MAC SHIFT_COLUMN ; {1}: SHIFT_COL_*
SHIFT_COL SET {1}
.shift_column
    ;         shapes       boss         shot turn name
    SHIFT_ROW MOVE_NONE,   MOVE_BOB,    1,   1,   0    ; 0 FHLANGE
    SHIFT_ROW MOVE_NONE,   MOVE_SWAY,   1,   1,   1    ; 1 KOG
    SHIFT_ROW MOVE_BOB,    MOVE_EIGHT,  1,   1,   2    ; 2 FHERRULE
    SHIFT_ROW MOVE_SWAY,   MOVE_QSPIN,  1,   1,   3    ; 3 KLINKER
    SHIFT_ROW MOVE_EIGHT,  MOVE_FSPIN,  1,   1,   4    ; 4 BAFHLE
    SHIFT_ROW MOVE_QSPIN,  MOVE_PATROL, 1,   1,   5    ; 5 MANIFHOLD
    SHIFT_ROW MOVE_FSPIN,  MOVE_WANDER, 1,   1,   6    ; 6 KRUCIBLE
    SHIFT_ROW MOVE_PATROL, MOVE_QSPIN,  1,   1,   7    ; 7 FHLYWHEEL
    SHIFT_ROW MOVE_WANDER, MOVE_CYCLE_A, 1,  1,   8    ; 8 KATALYST
    SHIFT_ROW MOVE_QSPIN,  MOVE_CYCLE_B, 1,  1,   9    ; 9 FHURNACE
    IF * - .shift_column != NUM_SHIFTS
        ECHO "the shift table: a row a shift"
        ERR
    ENDIF
  ENDM
; A cost the tank can't pay sets tank_dry TANK_DRY_WAIT past TANK_DRY
; (drawn all dry): play counts it back down a frame at a time, so the
; match test (a turn a frame) answers a final shot that wins before the
; board fails for want of power (tank_tick)
TANK_DRY_WAIT = 5
MAX_PLAYER_X = SIDEBAR_X - 10 ; the ship stops short of the sidebar
AUDIO_VOLUME = 8
SHAPE_ROT_MAX = 5 << 2
SHAPE_ROT_MID = 3 << 2
NUM_COLUMNS = 5
BLOCK_FIRE_THRESHOLD = 56 ; frames of fire per block: the melt rises a line every 4
DRIP_CTRLPF = $10 ; ball 2 clocks wide for the drip (the beam is 1)
DRIP_BLOCK_X = 3  ; the drip's centre: pixels right of its block's left edge
                  ; (blocks are the 8 clock ball; the drip's is 2)
DRIP_LINGER = 15  ; frames a drip keeps falling after the beam leaves its block
POWER_PIXELS = 40 ; playfield pixels across the screen
POWER_RIGHT = 35 ; the right flow starts at pixel 30 (POWER_RIGHT - 5), the
                 ; image's edge, as the left starts at pixel 4 (0-3 are dark)
POWER_FADE_MASK = 3 ; the rail dims a step every POWER_FADE_MASK + 1 frames

; game modes. Timed modes move on when mode_timer runs out.
; - board modes, run and drawn by the game bank (bank 0)
; - screen modes (no board), run by the screens bank (bank 1)
; - transitions, from GM_FAR up: the game bank runs their frame up to its
;   input, then hands it to the dispatcher (bank 3, far_vblank), whose
;   tables give each one's code (in any bank), length, colour and next mode.
;   Adding one changes no game bank code: a GM_ here after the last, and a
;   column in the dispatcher's tables.
GM_SHAPE   = 0 ; playing the current shape
GM_WIN     = 1 ; shape matched: turn it to match the preview, hold it green,
               ; then the next shape
GM_FAIL    = 2 ; target block shot: hold it red, then the same shape again
GM_STARTUP = 3 ; power on, times out to the title
GM_TITLE   = 4 ; waits for a fire press
GM_INTRO   = 5 ; times out to the shape
GM_FAR     = 6 ; the first transition
GM_ENTER   = 6 ; a new board enters, spin & burst (bank 3 draws it)
GM_INSTRUCT = 7 ; the shift's instructions (bank 5, text)
GM_BOSS    = 8 ; the boss's announcement (bank 5, text)
GM_GAMEOVER = 9 ; game over: the level reached (bank 5, text), then the title
GM_ENTER_COLS = 10 ; entrance: the centre column drops, the others replicate out
GM_ENTER_ROWS = 11 ; entrance: the middle row slides in, the others replicate out
GM_WIN_COLLAPSE = 12 ; exit on a match: cells collapse in (bank 3)
GM_WIN_ERASE = 13 ; exit on a match: cells flash and erase at random
GM_FAIL_SHAKE = 14 ; exit on a fail: shake, red, cells drop at random
GM_FAIL_ROWS = 15 ; exit on a fail: to the centre row, then a line
GM_FAIL_COLS = 16 ; exit on a fail: to the centre column, then collapse
GM_POUR    = 17 ; after a win's exit: the target sinks, the tank refills (bank 4)
GM_FORM    = 18 ; the next target forms under the surface, then it enters (bank 4)
GM_SINK    = 19 ; after a win's exit: the target dissolves into the tank (bank 4),
               ; then the next level; a shift's first shows its title, then
               ; the pour fills the tank
GM_VICTORY = 20 ; the last shift's boss beaten: the win screen (bank 5, text),
               ; then the title
GM_LAST    = 20
; the text screens' timers (half speed: _text.asm), for the dispatcher
; and the audio
INSTRUCT_FRAMES = 150 ; 5 s
BOSS_FRAMES = 120     ; 4 s
GAMEOVER_FRAMES = 180 ; 6 s
VICTORY_FRAMES = 240  ; 8 s
; a transition's next mode (FAR_NEXT, bank 3) can also be one of these
NEXT_LEVEL = $80    ; on a position (or a shift): its title (a shift's first), or the pour
SAME_SHAPE = $81    ; load this shape again (as a fail's), then it enters
NEXT_ENTRANCE = $82 ; this board enters: next_board_mode (bank 6) picks how
; Board transitions: a transition whose FAR_VBLANK is anim_vblank (bank 6)
; is drawn by the game bank's own kernels: anim_vblank runs its ANIM_STEP
; routine (which edits grid_gfx, board_x, board_y, board_color, tank_dry,
; shape_rot_dir...) and returns to board_vblank, the rest of the game
; bank's vblank, with no beam (anim_vblank marks fire up). Their state:
; anim_state.
MODE_FRAMES = 120 ; length of each timed mode
    IF BLOCK_FIRE_THRESHOLD != 14 * 4
        ECHO "BLOCK_FIRE_THRESHOLD: the melt (player_fire / 4 + 1) must cover 13 kernel lines"
        ERR
    ENDIF
SCREEN_LINES = 194 ; visible lines of a screen mode: as many as the board kernel draws
; the game's frame: 262 lines, whatever the board does. Vblank has the
; extra 64 cycles a quarter turn's middle frame (rotate_grid, load_gfx) needs
VBLANK_TIMER = 45   ; TIM64T
OVERSCAN_TIMER = 32
; target_match: one 2-bit result a slot, slot k in bits 2k+1..2k
; the board's offset from its place (board_x pixels right, board_y lines
; down). The play kernel (0 degrees) takes it whole, in these ranges; the
; rotated kernels (a quarter turn's frames) clamp it to their own windows
; (BOARD_DX_MIN/MAX from scripts/grid.py, and ROTATED_LINES). Transitions
; draw the board in its place: keep the offset 0 for them.
BOARD_X_MIN = -32   ; (column 0 at pixel 8: clear of the rows' HMOVE comb)
BOARD_X_MAX = 35
BOARD_Y_MIN = -12   ; (the stream tables have room for 16: scripts/drip.py BOARD_RISE)
BOARD_Y_MAX = 12
BOARD_SHIFT_LINES = 5 ; DRAW_BOARD_0's HMOVE lines for board_x: 7 left or 8 right each
    IF BOARD_X_MIN < -7 * BOARD_SHIFT_LINES || BOARD_X_MAX > 8 * BOARD_SHIFT_LINES
        ECHO "board_x: more than DRAW_BOARD_0's shift lines can move"
        ERR
    ENDIF
    IF BOARD_Y_MIN < -(18 - BOARD_SHIFT_LINES - 1) || BOARD_Y_MAX > 19
        ECHO "board_y: more lines than DRAW_BOARD_0 has above or below the board"
        ERR
    ENDIF

MATCH_YES      = 0  ; the board matches the target at this turn
MATCH_POSSIBLE = 1  ; not yet: extra blocks to shoot
MATCH_NEVER    = 2  ; a block the target needs is gone
MATCH_UNTESTED = 3  ; not tested since the board last turned

; the ship and its track's rails, for the game bank's track and the
; entrance's copy of it (bank 3)
  MAC SHIP_TABLES ; {1} ship graphics, {2} ship colours, {3} rail colours
; the ship: refhraktor's MK-I, 4 tread frames of 8 lines, top down
{1}
    byte $18,$3c,$30,$ff,$55,$ff,$3c,$18
    byte $18,$3c,$00,$ff,$aa,$ff,$3c,$18
    byte $18,$3c,$0c,$ff,$55,$ff,$3c,$18
    byte $18,$3c,$3c,$ff,$aa,$ff,$3c,$18
{2}
    byte $0a,$0c,$0e,$0e,$0f,$0e,$0e,$0c
{3}
    byte $02,$04,$0b
  ENDM

    include "_chrome.asm"

; ----------------------------------
; vars

  SEG.U VARS

    ORG $80

frame            ds 1
power_head       ds 1 ; playfield pixels the power has run in from each edge
power_level      ds 1 ; power rail luminance ($0c full), 0 = dark
level_counter    ds 1
game_mode        ds 1 ; GM_*
mode_timer       ds 1 ; frames left in a timed mode, 0 = untimed
test_rot         ds 1 ; quarter turns (rotate_grid's ccw) test_grid_match has given grid_test


player_input    ds 1 ; debounced input


player_x      ds 1
player_fire   ds 1
shape_rot_dir ds 1
shape_rot     ds 1

target_row    ds 1
target_col    ds 1
ball_slot     ds 1 ; 4 * the board column the ball draws (16: none), its slot in grid_draw_line
board_color   ds 1
beam_fire     ds 1 ; 2 on a beam frame (fire held, the beam's turn), else 0
beam_enabl    ds 1 ; ENABL on the lines DRAW_BOARD_0 can't pulse: the beam's solid gap under the target
beam_hmbl     ds 1 ; HMBL that moves the ball off the target block: the beam under the
                   ; player's center, a drip under the block's
melt_y        ds 1 ; target block lines with kernel Y < melt_y are melted (0, 1 = none)
drip_state    ds 1 ; row << 4 | frames left: drips fall from row (5 = below the board), $ff = none
stream_row    ds 1 ; this frame's first beam/drip row in DRAW_BOARD_0, $ff = none
stream_ptr    ds 2 ; DRIP_TABLE or BEAM_TABLE pointer for the kernel's (stream_ptr),y, per board row
ball_l0       ds 1 ; or'd into the ball's slot for the next row's line 0: the beam under the target, or the stream
; draw_return's scratch: the board kernel is done with stream_ptr by then
image_grp1    = stream_ptr   ; the target image's row
image_dots    = stream_ptr+1 ; the beam's dots through the image
target_shape  ds NUM_COLUMNS
target_match  ds 1 ; MATCH_* for each of the last 4 tests (slot frame & 3)

grid ds NUM_COLUMNS

; grid_copy is scratch for rotate_grid and test_grid_match early in vblank,
; and for load_shape in overscan. Between, it holds the power rail's
; playfield for the kernel: PF1, PF2 left, PF0, PF1, PF2 right
power_pf
grid_copy
grid_copy_0 ds 1
grid_copy_1 ds 1
grid_copy_2 ds 1
grid_copy_3 ds 1
grid_copy_4 ds 1

grid_test
grid_test_0 ds 1
grid_test_1 ds 1
grid_test_2 ds 1
grid_test_3 ds 1
grid_test_4 ds 1

grid_gfx
grid_gfx_0 ds NUM_COLUMNS
grid_gfx_1 ds NUM_COLUMNS
grid_gfx_2 ds NUM_COLUMNS
grid_gfx_3 ds NUM_COLUMNS
grid_gfx_4 ds NUM_COLUMNS

; the title screen (bank 1) borrows the board's RAM: play reloads it all
; (load_shape, refill_grid, load_gfx; draw_line_copy every frame) first
title_mask    = target_row  ; (TITLE_MASK_BYTES) the logo's masks, L then R: from
                            ; target_row through stream_hmbl (all reset or
                            ; recomputed before play reads them)
TITLE_GAPS    = 8           ; the mask's gaps
title_step    = grid_draw_line     ; logo form step, 0 (black) to TITLE_STEPS - 1
title_tick    = grid_draw_line + 1 ; frames into this step
title_unform  = grid_draw_line + 2 ; 0: forming or formed, else fire was pressed: unforming
title_base    = grid_draw_line + 3 ; title_step * TITLE_ROWS: the step's first table index
title_seed    = grid_draw_line + 4
press_line    = grid_draw_line + 5 ; PRESS START kernel line
press_tmp     = grid_draw_line + 6 ; (and title_update's scratch)
gap_line      = grid_draw_line + 7 ; (TITLE_GAPS) its line (kernel Y), bit 7: drifting up
gap_life      = gap_line + TITLE_GAPS ; (TITLE_GAPS) ticks left << 4 | its lane
title_lane    = gap_life + TITLE_GAPS ; the lane the next gap opens in (in turn)

board_mirror  ds 1 ; bit 7 set: kernel is drawn mirrored left-right
board_pos     ds 5 ; resp_obj x per board object
hm_vars       ds 5 ; hmove amounts for the mirrorable kernels, (k + 1) << 4 or negated
; vblank scratch on hm_vars: board_header sets hm_vars at the top of the
; kernel, so before it they are free
; kernel, so before it they are free. The title's masks run over these two
; (title_mask): the screens bank keeps its input in registers
power_a         = hm_vars     ; the ship's playfield pixel, for the power rail build
jx_player_input = hm_vars + 1 ; this frame's input: fire (bit 7) | stick
board_ball_x  ds 1 ; DRAW_BOARD_0 ball x: its column, or the beam on a clear shot
board_ctrlpf  ds 1 ; the board's CTRLPF (the ball's width): vblank and the
                   ; header draw in score mode, the board's lines don't
stream_hmbl   ds 1 ; HMBL for the stream's first row: a drip's DRIP_ALIGN, else 0
board_x       ds 1 ; the board's offset: pixels right (BOARD_X_MIN to BOARD_X_MAX)
board_y       ds 1 ;   and lines down (BOARD_Y_MIN to BOARD_Y_MAX)
move_t        ds 1 ; the frames into play, for the movement engine (bank 6)
move_tmp      ds 1 ;   and its scratch; after it, in overscan, logic_tick
tank_lines    = move_tmp ; leaves the tank's dry lines here for the kernels
turn_req      ds 1 ; a turn the player pressed (1 cw, -1 ccw), for bank 6 to
                   ; take or refuse (_move.asm); 0 none
rail_hue      ds 1 ; the power rail's hue: ENERGY_HUE, or a flash's (bank 6)
tank_dry      ds 1 ; the power left, as the target image draws it: its lines dry
                   ; from the top (0 full: teal to the top, IMAGE_LINES empty).
                   ; A line on a row's last can't change colour: it shows the one above's

CODE_RAM = .
    IF title_mask + TITLE_MASK_BYTES > stream_hmbl + 1
        ECHO "title_mask runs past the board's vars"
        ERR
    ENDIF

    ORG CODE_RAM


    ORG CODE_RAM

grid_draw_line ds __grid_draw_line_code_size
anim_state    ds 3 ; a board transition's own (the one running); in play,
move_cycle    = anim_state ; the final bosses' pattern count (move_tick); the screens bank's
                   ; and text screens' borrowed RAM never includes these
    IF . > $FC
        ECHO "RAM runs into the stack ($FC-$FF: 4 bytes, two jsr levels)"
        ERR
    ENDIF
grid_draw_col_0 = grid_draw_line + __grid_draw_col_0_offset
grid_draw_col_1 = grid_draw_line + __grid_draw_col_1_offset
grid_draw_col_2 = grid_draw_line + __grid_draw_col_2_offset
grid_draw_col_3 = grid_draw_line + __grid_draw_col_3_offset
grid_draw_col_4 = grid_draw_line + __grid_draw_col_4_offset
grid_draw_reg_0 = grid_draw_line + __grid_draw_reg_0_offset
grid_draw_reg_4 = grid_draw_line + __grid_draw_reg_4_offset


; ----------------------------------
; code

;-----------------------------------------------------------------------
; 32K, F4 bank switching: 8 banks, hotspots $FFF4-$FFFB
;   bank 0  the game: play's frame loop, the board kernels, the ship
;   bank 1  power on and the screens before play (_screens.asm)
;   bank 2  board designs: the target shapes (_designs.asm)
;   bank 3  the board entrance: a new board's animation (_enter.asm)
;   bank 4  success and fail transitions (empty for now)
;   bank 5  text screens (empty for now)
;   bank 6  game logic: power, shifts, movement (empty for now)
;   bank 7  audio (empty for now)
; JMP_LBL jumps between banks (through SWITCH_BANKS, at the same place in
; every bank); labels it jumps to are made with DEF_LBL.

; Bank 0's timed code (the kernels, and the loops that wait on the timer) is
; pinned: each section starts at a fixed place in the bank, so code added
; above it can't move its branches across pages and change its cycle counts.
; New logic goes at the end of the bank (before the $E00 page), which moves
; nothing. TIMED_AT pads up to the section and fails the build if the code
; above has grown into it: then move that code to the end, or move the
; section on a whole page ($100) and check its timing again.
; (Not ERR: an early pass, with sizes still unknown, can run over and be
; fine in the end. A symbol that is never defined fails the build only if
; the final pass still runs over.)
; IN_ONE_PAGE size: pad to the next page if the next size bytes would cross
; one (a table indexed in timed code: a read across a page takes a cycle more)
  MAC IN_ONE_PAGE
    IF (. & $ff) + {1} > $100
        ds $100 - (. & $ff), 0
    ENDIF
  ENDM

  MAC TIMED_AT ; {1}: the section's offset in the bank
    IF (. & $fff) > {1}
        ECHO "timed code at", {1}, "would move: the code above it is", [(. & $fff) - {1}]d, "bytes too long"
        byte TIMED_CODE_WOULD_MOVE
    ENDIF
    IF (. & $fff) < {1}
        ds {1} - (. & $fff), 0
    ENDIF
  ENDM

    START_BANK 0

; from the screens bank when the intro runs out, in its overscan (timer
; running): load the shape, then play
    DEF_LBL game_start
            jsr mode_timeout                ; game_mode = GM_INTRO: this shape
            jmp waitOnOverscan

newFrame

    ; 3 scanlines of vertical sync signal to follow

            ldx #%00000010
            stx VSYNC               ; turn ON VSYNC bit 1
            ldx #0

            sta WSYNC               ; wait a scanline
            sta WSYNC               ; another
            sta WSYNC               ; another = 3 lines total

            stx VSYNC               ; turn OFF VSYNC bit 1

    ; 37 scanlines of vertical blank to follow

;--------------------
; VBlank start

            lda #%00000010
            sta VBLANK

            lda #VBLANK_TIMER
            sta TIM64T

    ; check reset switches
            lda #$01
            bit SWCHB
            bne _end_switches
            JMP_LBL CleanStart
_end_switches

            inc frame

;; input
jx_update
            lda SWCHA
            lsr
            lsr
            lsr
            lsr
_jx_update_loop
            sta jx_player_input
            lda #$80
            and INPT4
            ora jx_player_input
            sta jx_player_input
            ; input handlers: only GM_SHAPE (play) takes input; win and fail
            ; hold the board. Handlers get A, and may use X.
            bmi jx_on_press_fire_up
            eor player_input ; debounce
            ldx game_mode
            bne jx_on_press_fire_return
            jmp jx_game_fire
jx_on_press_fire_up
            ldx game_mode
            bne jx_on_press_fire_return
            jmp jx_game_no_fire
jx_on_press_fire_return
            lda jx_player_input
            and #$0f
            eor #$0f
            and player_input ; debounce
            beq jx_on_move_return
            ldx game_mode
            bne jx_on_move_return
            jmp jx_game_move
jx_on_move_return
            lda jx_player_input
            sta player_input

;; game mode: only GM_SHAPE plays; win/fail hold the board (win turns it);
;; a transition's bank runs the rest of the frame itself
            lda game_mode
            beq jx_game_player_move_lr
            cmp #GM_FAR
            bcc ._game_not_enter
            JMP_LBL far_vblank              ; a transition: its bank runs the rest of the frame
._game_not_enter
            cmp #GM_WIN
            bne .test_game_skip
            jsr win_align
            jmp .test_game_skip

jx_game_player_move_lr
            ldx #0
            lda player_input
            lsr
            lsr
            lsr
            bcs ._jx_game_skip_left
            dex
._jx_game_skip_left
            lsr
            bcs ._jx_game_skip_right
            inx
._jx_game_skip_right
            txa
            clc
            adc player_x
            cmp #MIN_PLAYER_X
            bcs ._jx_game_move_check_right
            lda #MIN_PLAYER_X
._jx_game_move_check_right
            cmp #MAX_PLAYER_X
            bcc ._jx_game_move_save
            lda #MAX_PLAYER_X
._jx_game_move_save
            sta player_x


;; test: store this frame's match result, and win, fail or keep playing
            jsr test_game
.test_game_skip
    DEF_LBL board_vblank                    ; a board transition's step returns here
            ; the 0 degree kernel changes COLUPF for the target, and the ship
            ; COLUP0, so reset them every frame
            lda board_color
            sta COLUPF
            sta COLUP0
            sta COLUP1                      ; the target image recolours it too

;; board rotation
            lda shape_rot_dir
            beq ._skip_shape_rot
    IF ROT_DEBUG = 1
            lda frame
            and #ROT_SLOW_MASK
            bne ._skip_shape_rot
            lda shape_rot_dir
    ENDIF
            clc
            adc shape_rot
            beq ._shape_rot_lock
            bpl ._shape_rot_max_skip
            lda #SHAPE_ROT_MAX
._shape_rot_max_skip
            cmp #(SHAPE_ROT_MAX+1)
            bcc ._shape_rot_save
            lda #0
._shape_rot_lock
            sta shape_rot_dir
._shape_rot_save
            sta shape_rot
            bit shape_rot_dir
            bpl ._shape_rot_flip_cc
            clc
            adc #1
._shape_rot_flip_cc
            cmp #(SHAPE_ROT_MID)
            bne ._skip_shape_rot
            jsr rotate_grid
            jsr load_gfx
._skip_shape_rot
    IF ROT_DEBUG = 2
            ; hold once shape_rot lands on an angle (a multiple of 4)
            lda shape_rot
            and #3
            bne ._rot_debug_keep
            sta shape_rot_dir
._rot_debug_keep
    ENDIF

;; target col: board column under the player's center, using the same
;; 9 pixel pitch as DRAW_BOARD_0. The remainder (0-8) is how far the beam
;; must move right from the column's left edge to line up with the player.
            ldy #-1
            ldx #-1
            lda #(CENTER_X - 22 - PLAYER_CENTER) ; the board's left edge (less the
            clc                             ; beam's offset) with the board: board_x is
            adc board_x                     ; signed, the sum positive
            eor #$ff
            sec
            adc player_x                    ; player_x - that: carry clear if left of it
            bcc ._skip_target_row_calc      ; left of the board
._target_col_loop
            inx
            sbc #9
            bcs ._target_col_loop
            ; carry clear, A = remainder - 9  ->  A = -remainder
            eor #$ff
            sec
            sbc #8
            asl
            asl
            asl
            asl
            sta beam_hmbl                   ; HMBL: right by remainder
            cpx #NUM_COLUMNS
            bcc ._target_col_on_board
            ldx #-1                         ; right of the board
            bcs ._skip_target_row_calc
._target_col_on_board
            lda grid,x
            beq ._skip_target_row_calc
            lsr
            lsr
            lsr
            ldy #NUM_COLUMNS
._target_row_calc_loop
            dey
            bmi ._skip_target_row_calc
            lsr
            bcc ._target_row_calc_loop
._skip_target_row_calc
            ; a drip falls for DRIP_LINGER frames after the beam last
            ; melted its block (firing refreshes it, below); it stops if
            ; the column changes or the board turns
            lda drip_state
            bmi ._drip_done
            cpx target_col
            bne ._drip_stop
            lda shape_rot
            ora shape_rot_dir
            bne ._drip_stop
            dec drip_state
            lda drip_state
            and #$0f
            bne ._drip_done
._drip_stop
            lda #$ff
            sta drip_state
._drip_done
            stx target_col
            sty target_row

; board sizing
            lda #$30
            sta NUSIZ0
            sta NUSIZ1
            sta board_ctrlpf

; setup board
            jsr draw_line_copy

; target column is drawn by the ball (0 degree board only)
; swap the store registers of the target column's slot and slot 4
; (draw_line_copy restores the routine every frame)
            ldx #4
            lda shape_rot
            and #$fc
            bne ._swap_save
            lda target_col
            bmi ._swap_save
            tax
._swap_save
            txa
            asl
            asl
            sta ball_slot
            tay
            lda #ENABL
            sta.w grid_draw_reg_0,y
            txa
            clc
            adc #GRP0
            sta grid_draw_reg_4

; beam: fire held and the board not rotating. Firing melts the target block
; from the bottom up as the charge builds, and drips fall from under it while
; the beam is on it and for DRIP_LINGER frames after. The beam and the drips
; share the ball below the target (the stream): with fire, the beam on even
; frames and a drip on odd ones; without, a drip every frame. The beam runs
; under the player's center, a drip under its block's (beam_hmbl). The stream starts on the row under the
; target, or row 0 on a clear shot.
            ldy #0
            sty beam_enabl
            sty ball_l0
            ldx #0                          ; melt_y: no melt
            lda #$ff
            sta stream_row
            bit player_input
            bmi ._beam_off
            lda target_col                  ; off the board: no target, no beam
            bmi ._beam_off
            lda shape_rot
            ora shape_rot_dir
            bne ._beam_off
            lda player_fire
            lsr
            lsr
            tax
            inx                             ; melt_y = melted lines + 1
            lda target_row                  ; on a block: its drip from the row under it
            bmi ._drip_kept
            asl
            asl
            asl
            asl
            adc #($10 | DRIP_LINGER)        ; carry clear: row + 1, all frames left
            sta drip_state
._drip_kept
            lda frame
            lsr
            bcc ._beam_on
            lda drip_state
            bpl ._drip_frame
._beam_on
            ldy #2
            lda target_row                  ; $ff + 1 = row 0 on a clear shot
            clc
            adc #1
            sta stream_row
            bpl ._beam_save                 ; always
._beam_off
            lda drip_state
            bmi ._beam_save
._drip_frame
            lsr
            lsr
            lsr
            lsr
            sta stream_row
._beam_save
            sty beam_fire
            stx melt_y
            tya
            bne ._beam_hmbl_kept
            lda #((-DRIP_BLOCK_X & 15) << 4) ; a drip: under the block, not the player
            sta beam_hmbl
._beam_hmbl_kept

; stream pointer: the stream's first line reads STREAM_BASE + phase in
; DRIP_TABLE (drips fall) or BEAM_TABLE (the beam's dots rise). The kernel
; takes 16 off stream_ptr every row and reads (stream_ptr),y with Y = 13..1
; for lines 1-13, so row 0's pointer is STREAM_ROW_OFFSET[row] past the
; first line's, less 13.
            ldy stream_row
            bmi ._stream_ptr_done
            lda beam_fire
            bne ._stream_ptr_beam
            lda frame
            and #(DRIP_PERIOD - 1)
            clc
            adc STREAM_ROW_OFFSET,y
            adc #<(DRIP_TABLE + STREAM_BASE - 13)
            sta stream_ptr
            lda #>DRIP_TABLE
            bne ._stream_ptr_save           ; always
._stream_ptr_beam
            lda frame
            eor #$ff                        ; the dots rise
            and #(BEAM_PERIOD - 1)
            clc
            adc STREAM_ROW_OFFSET,y
            adc #<(BEAM_TABLE + STREAM_BASE - 13)
            sta stream_ptr
            lda #>BEAM_TABLE
._stream_ptr_save
            sta stream_ptr+1
._stream_ptr_done
            ldy #0                          ; the stream's first row: a drip's
            lda beam_fire                   ; offset, or none for the beam
            bne ._stream_hmbl_save
            lda frame
            and #(DRIP_PERIOD - 1)
            tay
            lda DRIP_ALIGN,y
            tay
._stream_hmbl_save
            sty stream_hmbl

; power rail (refhraktor's power track): firing, the power runs in from both
; screen edges a playfield pixel a frame until it reaches the ship; without
; fire it dims, then empties. The rail is lit left of the ship below pixel L,
; and right of it from pixel R:
;   L = min(head, p)   R = max(POWER_RIGHT - head, p + 1)
; where p is the ship center's playfield pixel. Pixels 0-3 (left PF0) stay
; dark, as in refhraktor, and the right runs from the target image's edge.
            txa                             ; melt_y: 0 when not firing
            beq ._power_drain
            lda #$0c
            sta power_level
            lda power_head
            cmp #POWER_PIXELS
            bcs ._power_build
            inc power_head
            bne ._power_build               ; always
._power_drain
            lda power_level
            beq ._power_empty
            lda frame
            and #POWER_FADE_MASK
            bne ._power_build
            dec power_level
            dec power_level
            bne ._power_build
._power_empty
            sta power_head                  ; A = 0
._power_build
            lda player_x
            clc
            adc #PLAYER_CENTER
            lsr
            lsr
            sta power_a                     ; p
            cmp power_head
            bcc ._power_left
            lda power_head
._power_left
            tay                             ; L
            ldx #4
._power_left_loop
            jsr power_ge
            eor #$ff
            sta power_pf,x
            dex
            bpl ._power_left_loop
            inc power_a                     ; p + 1
            lda #POWER_RIGHT
            sec
            sbc power_head
            bcc ._power_right_p             ; run all the way in
            cmp power_a
            bcs ._power_right
._power_right_p
            lda power_a
._power_right
            tay                             ; R
            ldx #4
._power_right_loop
            jsr power_ge
            ora power_pf,x
            sta power_pf,x
            dex
            bpl ._power_right_loop
            lda power_pf+3                  ; pixels 32-39 dark: the rail runs 4-30;
            and #$fe                        ; pixel 31, between it and the tank,
            sta power_pf+3                  ; is the fluid's join: lit with the
            and #$02                        ; rail's right end (pixel 30)
            lsr
            ora power_pf+3
            sta power_pf+3
            lda #0
            sta power_pf+4

; ball x: the column it draws, or under the player's center on a clear shot
; (0 degree board, column under the player empty: the beam runs to the top)
            lda ball_slot                   ; 4 * column, column <= 4
            lsr
            lsr                             ; carry clear: ball_slot & 3 = 0
            adc ball_slot
            adc ball_slot                   ; 9 * column
            adc #(CENTER_X - 22)            ; DRAW_BOARD_0 column pitch is 9
            clc
            adc board_x                     ; with the board (signed: the sum positive)
            ldx shape_rot
            cpx #4
            bcs ._ball_x_save               ; rotated board
            ldx target_col
            bmi ._ball_x_save               ; off the board
            ldx target_row
            bpl ._ball_x_save               ; a block stops the beam
            ldy beam_fire
            sty beam_enabl
            sty ball_l0
            ldy #ENERGY_COLOR
            sty COLUPF
            ldy beam_fire
            bne ._clear_shot_beam
            ldy #DRIP_CTRLPF                ; a drip: its width, under the column's
            sty board_ctrlpf                ; block centre (A = the column)
            clc
            adc #DRIP_BLOCK_X
            bne ._ball_x_save               ; always
._clear_shot_beam
            ldy #0                          ; ball -> 1 clock for the beam,
            sty board_ctrlpf                ; under the player's center
            lda player_x
            clc
            adc #PLAYER_CENTER
._ball_x_save
            sta board_ball_x

            jsr board_setup

; the sidebar in score mode, for the header and the positioning lines
            lda #SIDEBAR_PF0
            sta PF0
            lda #SIDEBAR_PF1
            sta PF1
            lda #0
            sta PF2
            sta COLUP0                      ; the playfield's left half: black
            sta COLUBK
            lda #SIDEBAR_COLOR
            sta COLUP1                      ; and its right half the sidebar
            lda board_ctrlpf
            ora #3                          ; reflected, score mode
            sta CTRLPF
;             lda frame
;             ldx #4
; .grid_update_loop
;             sta grid_cols,x
;             dex
;             bpl .grid_update_loop

;;;

            jmp vblankEnd

    TIMED_AT $2ec                           ; (board_kernel stays at $2f7)
vblankEnd
            ldx #$00
waitOnVBlank            
            cpx INTIM
            bmi waitOnVBlank
            sta WSYNC
            stx VBLANK                      ; 3  board_kernel on 3

board_kernel
            SLEEP 9                         ; (was the entrance's check, whose
                                            ; branch crossed a page: the header
                                            ; timer starts where it did)

            ; 5 header lines: mirrored board setup runs on the timer. A
            ; rotated board's kernel is in bank 2: the bank switch runs on
            ; the timer too, and bank 2 waits out the header
            lda #6
            sta TIM64T
            jsr board_header
            lda shape_rot
            cmp #4
            bcc _header_wait
            JMP_LBL draw_rotated            ; bank 2: the rotated kernels
_header_wait
            lda INTIM
            bne _header_wait
            sta WSYNC
            jmp DRAW_BOARD_0

; the board's kernels end here, in their last line (176) after its sidebar
; write: line 177 starts score mode for the positioning lines (178-180)
    TIMED_AT $328
    DEF_LBL draw_return_far                 ; bank 2's, at cycle 41
            SLEEP 18                        ;18 59
            lda #SIDEBAR_COLOR              ; 2 61
            sta COLUBK                      ; 3 64
draw_return
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
            sta COLUP0                      ; 3  8  the playfield's left half: black
            lda #SIDEBAR_COLOR              ; 2 10
            sta COLUP1                      ; 3 13  and its right half the sidebar
            lda #3                          ; 2 15  reflected, score mode (the
            sta CTRLPF                      ; 3 18  ball 1 clock: the beam's)
            lda #SIDEBAR_PF0                ; 2 20
            sta PF0                         ; 3 23
            lda #SIDEBAR_PF1                ; 2 25
            sta PF1                         ; 3 28
            sta HMCLR                       ; 3 31  the stream's last move
            ldx #1                          ; the target image
            lda #IMAGE_X
            jsr resp_obj                    ; line 178: out at cycle 69, so the
            ldx #0                          ; next call runs into 179, and its
            lda player_x                    ; WSYNC ends it: the ship on 180,
            jsr resp_obj                    ; whatever its x
            sta WSYNC                       ; line 181
            sta HMOVE                       ; 3  3
            lda #0                          ; 2  5  (every kernel ends with its
            sta GRP0                        ; 3  8  objects clear; these are to
            sta GRP1                        ; 3 11  be sure)
            sta ENAM0                       ; 3 14
            sta ENAM1                       ; 3 17
            sta PF0                         ; 3 20  the playfield sidebar off:
            sta PF1                         ; 3 23  COLUBK's from here
            sta CTRLPF                      ; 3 26  (the beam's dots: 1 clock)
            lda #7                          ; 2 28  the target image: quad width, teal
            sta NUSIZ1                      ; 3 31
            lda tank_lines                  ; 3 34  the tank: lines dry from the top
            sta hm_vars                     ; 3 37  (hm_vars: the kernels are done with them)
            lda #0                          ; 2 39  the top border row
            sta image_grp1                  ; 3 42
            lda #NUM_COLUMNS * IMAGE_CELL_LINES ; 2 44  the dots: (x * 6 + y - frame) & 4
            sec                             ; 2 46  for row x, 5 to 0
            sbc frame                       ; 3 49
            sta image_dots                  ; 3 52
            ldx #NUM_COLUMNS                ; 2 54  5: the top border, then target_shape 4..0
            ldy #IMAGE_CELL_LINES           ; 2 56
            bit VSYNC                       ; 3 59
            lda #SIDEBAR_COLOR              ; 2 61
            sta COLUBK                      ; 3 64

;; the target image, in the sidebar: a teal square with the target shape as
;; holes, in a border of cells. Its rows are target_shape columns 4..0 (the
;; target turned a quarter turn), under a top border row; the bottom border
;; is drawn under the track. The beam's dots run on down through these
;; lines, rising a line a frame. A row's last line sets up the next. The
;; square is teal below the tank's waterline, IMAGE_DRY above (tank_dry
;; lines, counted down in hm_vars).
._image_line                                ;       Y = 6..2
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
            tya                             ; 2  7
            clc                             ; 2  9
            adc image_dots                  ; 3 12
            and #4                          ; 2 14
            lsr                             ; 2 16
            and beam_fire                   ; 3 19
            sta ENABL                       ; 3 22  the beam from pixel 40: cycle 36
            lda image_grp1                  ; 3 25
            dec hm_vars                     ; 5 30  the tank: negative once wet
            bit hm_vars                     ; 3 33
            bpl ._positive_image            ; 2 35
            eor #IMAGE_BORDER               ; 2 37
            sta GRP1                        ; 3 40  image from pixel 128: cycle 65
            lda #ENERGY_COLOR               ; 2 42
            bne ._positive_image_done       ; 3 45 always true
._positive_image
            sta GRP1                        ; 3 39
            lda #IMAGE_DRY                  ; 2 41
            SLEEP 4                         ; 4 45
._positive_image_done 
            sta COLUP1                      ; 3 48
            SLEEP 11                        ;11 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            dey                             ; 2 66
            cpy #1                          ; 2 68
            bne ._image_line                ; 3 71
            sta WSYNC                       ;       Y = 1: the row's last line
            lda #0                          ; 2  2
            sta COLUBK                      ; 3  5
            lda image_dots                  ; 3  8
            clc                             ; 2 10
            adc #1                          ; 2 12
            and #4                          ; 2 14
            lsr                             ; 2 16
            and beam_fire                   ; 3 19
            sta ENABL                       ; 3 22
            lda image_dots                  ; 3 25  the next row's dots
            sec                             ; 2 27
            sbc #IMAGE_CELL_LINES           ; 2 29
            sta image_dots                  ; 3 32
            dex                             ; 2 34
            bmi ._image_done                ; 2 36
            lda target_shape,x              ; 4 40  the shape's blocks are bits 7-3:
            lsr                             ; 2 42  the image's 6-2, inside its border
            sta image_grp1                  ; 3 45
            ldy #IMAGE_CELL_LINES           ; 2 47
            dec hm_vars                     ; 5 52  (this line keeps the line above's colour)
            SLEEP 7                         ; 7 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            jmp ._image_line                ; 3 67
._image_done                                ;   37

;; the ship on its power track, after refhraktor's lower track: grey rails,
;; teal ties, and between them the power rail (power_pf) the ship draws
;; from as it fires. The rail runs to the sidebar's edge; the image's
;; bottom border row is drawn on the track. Ship line n (0-7) is track line
;; n; the ship's treads turn as it moves (player_x & 3 picks the frame). No
;; sidebar on the track.
            lda player_x                    ; 3 40
            and #3                          ; 2 42
            asl                             ; 2 44
            asl                             ; 2 46
            asl                             ; 2 48
            tay                             ; 2 50  Y = frame * 8 + line
            ldx #0                          ; 2 52  X = the line
            SLEEP 7                         ; 7 59
            lda #TANK_COLOR                 ; 2 61
            sta COLUBK                      ; 3 64
            sta WSYNC                       ; the track's setup line
            stx COLUBK                      ; 3  3
            stx ENABL                       ; 3  6  the beam ends at the ship
            stx COLUPF                      ; 3  9  black: the rail is set up below
            lda #1                          ; 2 11  rails and ties reflect
            sta CTRLPF                      ; 3 14
            lda #$c0                        ; 2 16
            sta PF0                         ; 3 19
            lda #$ff                        ; 2 21
            sta PF1                         ; 3 24
            sta PF2                         ; 3 27
            lda #IMAGE_BORDER               ; 2 29  the image's bottom border
            sta GRP1                        ; 3 32
            lda tank_lines                  ; 3 35  the tank's bottom: teal while
            cmp #IMAGE_LINES                ; 2 37  any power is left, grey once
            lda #ENERGY_COLOR               ; 2 39  it is empty
            bcc ._track_bottom_wet          ; 2 41
            lda #IMAGE_DRY                  ; 2 43
._track_bottom_wet
            sta COLUP1                      ; 3 46  (P1 from pixel 128: cycle 65)
_track_rail_loop                            ;       lines 3-5: the top rail
            sta WSYNC
            lda SHIP_GFX,y                  ; 4  4
            sta GRP0                        ; 3  7  ship is at pixel 5+: cycle 24+
            lda SHIP_COLOR,x                ; 4 11
            sta COLUP0                      ; 3 14
            lda TRACK_RAIL_COLOR,x          ; 4 18
            sta COLUPF                      ; 3 21  PF0 starts at cycle 22.6
            iny
            inx
            cpx #3
            bne _track_rail_loop
            sta WSYNC                       ;       line 6: ties
            lda SHIP_GFX,y                  ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+3
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #0                          ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            lda #$20                        ; 2 34
            sta PF0                         ; 3 37  right PF0: 28-49
            lda #$92                        ; 2 39
            sta PF1                         ; 3 42  right PF1: 39-54
            lda #0                          ; 2 44
            sta CTRLPF                      ; 3 47  no reflect: by 49
            lda #$02                        ; 2 49
            sta PF2                         ; 3 52  right PF2: 49-65
            iny                             ; 2 54
            inx                             ; 2 56
            lda #0                          ; 2 58
            sta PF0                         ; 3 61  the power lines' left PF0 (right PF0 ends at 54)
            lda power_level                 ; 3 64
            ora rail_hue                    ; 3 67  ENERGY_HUE, or a turn's flash
            sta COLUPF                      ; 3 70  past the ties' last pixel (67)
_track_power_loop                           ;       lines 7-8: the power rail
            sta WSYNC
            lda SHIP_GFX,y                  ; 4  4
            sta GRP0                        ; 3  7
            lda SHIP_COLOR,x                ; 4 11
            sta COLUP0                      ; 3 14
            lda power_pf+0                  ; 3 17
            sta PF1                         ; 3 20  left PF1: by 28
            lda power_pf+1                  ; 3 23
            sta PF2                         ; 3 26  left PF2: by 38
            lda power_pf+2                  ; 3 29
            sta PF0                         ; 3 32  right PF0: 28-49
            lda power_pf+3                  ; 3 35
            nop                             ; 2 37
            nop                             ; 2 39
            sta PF1                         ; 3 42  right PF1: 39-54
            lda power_pf+4                  ; 3 45
            nop                             ; 2 47
            nop                             ; 2 49
            sta PF2                         ; 3 52  right PF2: 49-65
            lda #0                          ; 2 54
            sta PF0                         ; 3 57  left PF0 dark again (right PF0 ends at 54)
            iny
            inx
            cpx #6
            bne _track_power_loop
            sta WSYNC                       ;       line 9: ties, reflected
            lda SHIP_GFX,y                  ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+6
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #1                          ; 2 19
            sta CTRLPF                      ; 3 22
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            iny
            sta WSYNC                       ;       line 10: the bottom rail
            lda SHIP_GFX,y                  ; 4  4
            sta GRP0                        ; 3  7
            lda #$0c                        ; 2  9  SHIP_COLOR+7
            sta COLUP0                      ; 3 12
            lda #$02                        ; 2 14
            sta COLUPF                      ; 3 17
            lda #$c0                        ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$ff                        ; 2 24
            sta PF1                         ; 3 27
            sta PF2                         ; 3 30
            ldx #0                          ;       the last line: return power across
            lda power_level                 ;       the screen while the rail is lit,
            beq ._track_return              ;       in its colour (a turn's flash too)
            ora rail_hue
            tax
._track_return
            sta WSYNC                       ;       the line after (228, the last)
            stx COLUBK                      ; 3  3
            lda #0
            sta GRP0
            sta GRP1
            sta PF0
            sta PF1
            sta PF2

    DEF_LBL far_footer                      ; a transition's screen ends here too
            ldx #3
_footer_loop
            sta WSYNC
            lda #0                          ; (the last line's return power: off)
            sta COLUBK
            dex
            bpl _footer_loop

overscanStart
            ; 27 lines (with vblank's 45: 262 in all), timed so the column swap fits
            lda #OVERSCAN_TIMER
            sta TIM64T
            ; undo the mirrored column swap so grid_gfx is in board order
            bit board_mirror
            bpl ._overscan_mode
            jsr swap_gfx_cols
._overscan_mode
            ; timed modes count down to their next mode (here, not in vblank,
            ; so loading a shape has the time it needs)
            lda mode_timer
            beq ._overscan_tick
            dec mode_timer
            bne ._overscan_tick
            jsr mode_timeout
._overscan_tick
            ; the frame's game logic (bank 6), then audio (bank 7)
            ldx #BANK_NUM                   ; to come back here
            JMP_LBL logic_tick
    DEF_LBL tick_return_0
waitOnOverscan
            lda INTIM
            bne waitOnOverscan
            sta WSYNC

            jmp newFrame


    TIMED_AT $553
    ; position object (x) at position (a)
    ; https://forums.atariage.com/topic/308513-a-working-horizontal-positioning-routine/
resp_obj
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec   
            sta WSYNC               ;-- --
_resp_obj_loop
            sbc #15                 ;2   2
            bcs _resp_obj_loop      ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23    
            rts

; A = game mode: start its timer.
; Returns X = the mode.
set_mode
            sta game_mode
            tax
            lda MODE_TIMER,x
            sta mode_timer
            rts

; X = board mode: its board and player colour
set_board_color
            lda BOARD_COLOR,x
            sta board_color
            sta COLUP0
            sta COLUP1
            rts

; win: turn the board to the preview's orientation a quarter turn at a time,
; the short way. The hold (mode_timer) starts once it is there.
;
; The preview draws column 4..0 as sprite lines with row 0 on the left: the
; target turned a quarter turn screen-ccw. rotate_grid's "ccw" loop (the one
; test_grid_match uses on grid_test) turns screen-cw, so the preview is the
; target after 3 of those turns.
;
; The win shows up a frame or two after the match (the results of all 4 turns
; must be in), so test_rot has moved on by then. The win restarts grid_test
; with test_rot = $80, and win_align tries one turn a frame (test_grid_match
; is too slow for 4 in one vblank). When it matches, test_rot & $7f = the
; matching turn + 1: how many cw turns the board is past the preview.
win_align
            bit test_rot
            bpl ._win_align_known
            jsr test_grid_match
            beq ._win_align_found           ; A = 0: matched
            lda test_rot
            cmp #$84
            bcc ._win_align_hold            ; (4 tries: can't miss, but never hang)
._win_align_found
            lda test_rot
            and #$7f
            sta test_rot
            bpl ._win_align_hold            ; always: turn from next frame
._win_align_known
            lda shape_rot
            ora shape_rot_dir
            bne ._win_align_hold            ; mid turn
            lda test_rot
            and #3
            beq ._win_align_done
            cmp #3
            bne ._win_align_cw
            inc test_rot                    ; 3 ccw: one more ccw is shorter
            lda #-1
            bne ._win_align_turn
._win_align_cw
            dec test_rot                    ; each cw undoes one ccw
            lda #1
._win_align_turn
            sta shape_rot_dir
._win_align_hold
            lda #MODE_FRAMES
            sta mode_timer
._win_align_done
            rts

; per board mode, indexed by GM_* (the screens bank has its own)
MODE_TIMER
    byte 0, MODE_FRAMES, MODE_FRAMES
BOARD_COLOR
    byte WHITE, GREEN, RED


    include "_board.asm"
    include "_board_data.asm"

;-----------------------------------------------------------------------
; bank 0 logic added since the timed code was pinned: it goes here, where
; it moves nothing

; check the grid against the target, after the ship moves in play. Not
; while rotating: the board can't be shot then, and turning the grid doesn't
; change the answer, so the slot gets MATCH_UNTESTED and the colour holds
; until every result is fresh again.
test_game
            ldx #MATCH_UNTESTED
            lda shape_rot
            bne ._test_save
            jsr test_grid_match             ; A: 0 match, 1-5 not yet, -1 never
            ldx #MATCH_YES
            tay
            beq ._test_save
            inx                             ; MATCH_POSSIBLE
            tay
            bpl ._test_save
            inx                             ; MATCH_NEVER
._test_save
            ; this frame's slot (frame & 3) of target_match = X
            lda frame
            and #$03
            tay
            lda MATCH_SPREAD,x              ; the result in every slot
            eor target_match
            and MATCH_SLOT,y                ; the bits that change, in this slot
            eor target_match
            sta target_match
            lda shape_rot
            ora player_fire
            bne ._test_game_done
            ; check for win condition
            ; check for fail condition
            lda target_match
            ldx #3                          ; slots 3..0, from the top bits
.test_game_end_loop
            asl
            bcs ._test_game_hi
            asl
            bcc .test_game_win              ; MATCH_YES
            bcs .test_game_continue         ; MATCH_POSSIBLE
._test_game_hi
            asl
            bcs ._test_game_done            ; MATCH_UNTESTED: keep the colour
.test_game_next                             ; MATCH_NEVER
            dex
            bpl .test_game_end_loop
.test_game_fail
            ldy #GM_FAIL
            byte #$2c
.test_game_win
            ldy #GM_WIN
            jsr test_grid_copy              ; win_align searches from a fresh grid_test (keeps Y)
            lda #$80
            sta test_rot                    ; bit 7: still searching
            lda #0
            sta shape_rot_dir               ; drop a turn pressed this frame
            tya                             ; (in Y, not on the stack: the stack stays 4 bytes)
            jsr set_mode                    ; X = mode
            jmp set_board_color             ; green, red
.test_game_continue                         ; (the board's colour in play: bank 6's
._test_game_done                            ; move_tint)
            rts

; target_match: a MATCH_* in every slot, and each slot's bits
MATCH_SPREAD
    byte $00, $55, $aa, $ff
MATCH_SLOT
    byte $03, $0c, $30, $c0

; input handlers for play, from jx_update
jx_game_fire
            ; HANDLE shooting, but not while the board is rotating
            lda shape_rot
            ora shape_rot_dir
            bne .game_fire_return
            ; player_fire counts frames held, and stops at the threshold so a
            ; charged beam shoots the moment it is under a block
            ldx player_fire
            cpx #BLOCK_FIRE_THRESHOLD
            bcs .game_fire_charged
            inx
            stx player_fire
            cpx #BLOCK_FIRE_THRESHOLD
            bne .game_fire_return
.game_fire_charged
            ldx target_col
            bmi .game_fire_return
            ldy target_row
            bmi .game_fire_return           ; empty column: nothing to hit
            lda GRID_BITS,y
            and grid,x
            sta grid,x
            ; update graphics
            txa
            asl
            asl
            clc
            adc target_col
            adc target_row
            tax
            ldy #0
            sty grid_gfx,x
            sty player_fire                 ; next block needs a full charge
.game_fire_return
            jmp jx_on_press_fire_return

jx_game_no_fire
            ; HANDLE shooting
            lsr player_fire
            jmp jx_on_press_fire_return            

jx_game_move
            ; no rotating while fire is held
            bit jx_player_input
            bpl ._jx_game_skip_down
            ldx #0
            lsr 
            bcc ._jx_game_skip_up
            lda #1
            bcs .jx_game_rot_board
._jx_game_skip_up
            lsr 
            bcc ._jx_game_skip_down
            lda #-1
.jx_game_rot_board
            sta turn_req                    ; bank 6 takes it, or refuses it
            jmp jx_on_move_return
._jx_game_skip_down
            jmp jx_on_move_return

; X = a board mode or a transition: start it. A board mode's timer and
; colour are in the tables here; a transition's in the dispatcher's
    DEF_LBL start_mode
            cpx #GM_FAR
            bcs ._start_far
            txa
            jsr set_mode
            jmp set_board_color
._start_far
            JMP_LBL far_start
    DEF_LBL far_rts                         ; far_start returns through here
            rts

; DRAW_BOARD_0's object for column 4, indexed by ball_slot (see OBJ_BY_SLOT)
OBJ_BY_SLOT_4
    byte 0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0, 4

    ;
    ; Lookup tables for graphics
    ;


;-----------------------------------------------------------------------
; the stream tables: each in one page, so the kernel's stream_ptr only ever
; changes its low byte. It runs from TABLE - 1 (so TABLE starts a byte or
; more into its page) up to TABLE + STREAM_BASE + PERIOD + 65.
; (code running into them fails the build: "Origin Reverse-indexed". An IF
; here would fire on dasm's early passes, which size forward references long)
    ORG BANK_ORG + $E00
    RORG BANK_RORG + $E00
    SHIP_TABLES SHIP_GFX, SHIP_COLOR, TRACK_RAIL_COLOR
    include "_beam.asm"
    IF (BEAM_TABLE & $FF) < 1 || (BEAM_TABLE & $FF) + STREAM_BASE + BEAM_PERIOD + 65 > $FF
        ECHO "BEAM_TABLE: stream_ptr leaves its page"
        ERR
    ENDIF

; (untimed code in the rest of this page)
; a timed mode ran out (called in overscan; game_start calls it for the
; intro): a transition's tables say what's next; a hold's end (win, fail,
; the intro) goes to the logic bank (hold_timeout), which may play an exit
; and comes back to timeout_load: the next shape or this one again, then
; next_board_mode (bank 6) picks how it enters
mode_timeout
            ldx game_mode
            cpx #GM_FAR
            bcc ._timeout_hold              ; win, fail, the intro
            JMP_LBL far_timeout             ; a transition: its tables say what's next
._timeout_hold
            JMP_LBL hold_timeout            ; the logic bank: an exit first, or timeout_load
; level_counter's shape (a win's next: the dispatcher's NEXT_SHAPE has
; moved it on); then its board enters
    DEF_LBL timeout_load
            JMP_LBL load_shape              ; designs bank: target_shape
    DEF_LBL load_shape_return
            jsr refill_grid
            jsr test_grid_copy
            jsr load_gfx
            ; a full board looks the same at every angle: drop any rotation
            lda #0
            sta shape_rot
            sta shape_rot_dir
            sta player_fire
            lda #$ff                        ; no drip
            sta drip_state
            ; no match results for the new shape yet
            lda #MATCH_UNTESTED * $55       ; every slot
            sta target_match
            JMP_LBL next_board_mode         ; the logic bank picks how it enters

    ORG BANK_ORG + $F00
    RORG BANK_RORG + $F00
STREAM_ROW_OFFSET ; 16 * row (5: the stream starts below the board, at line 0's entry)
    byte 0, 16, 32, 48, 64, 79
    include "_drip.asm"
    IF (DRIP_TABLE & $FF) < 1 || (DRIP_TABLE & $FF) + STREAM_BASE + DRIP_PERIOD + 65 > $FF
        ECHO "DRIP_TABLE: stream_ptr leaves its page"
        ERR
    ENDIF
; drips darken down the screen: COLUPF from each stream row's gap line 2
DRIP_ROW_COLOR
    byte ENERGY_HUE | $0c, ENERGY_HUE | $0c, ENERGY_HUE | $0a
    byte ENERGY_HUE | $08, ENERGY_HUE | $06, ENERGY_HUE | $04

; power_pf bytes: PF1, PF2 left, PF0, PF1, PF2 right (left PF0 is never lit)
POWER_PF_START
    byte 4, 12, 20, 24, 32
POWER_PF_WIDTH
    byte 8, 8, 4, 8, 8
; pixel a's own byte: its bits for pixels >= a
POWER_GE_SELF
    byte $ff, $7f, $3f, $1f, $0f, $07, $03, $01 ; PF1: pixel 4 is bit 7
    byte $ff, $fe, $fc, $f8, $f0, $e0, $c0, $80 ; PF2: pixel 12 is bit 0
    byte $f0, $e0, $c0, $80                     ; PF0: pixel 20 is bit 4
    byte $ff, $7f, $3f, $1f, $0f, $07, $03, $01 ; PF1
    byte $ff, $fe, $fc, $f8, $f0, $e0, $c0, $80 ; PF2
    IF (. & $FFF) > $FF4
        ECHO "the drip page runs into the bank switch hotspots"
        ERR
    ENDIF


    END_BANK

;-----------------------------------------------------------------------
    START_BANK 1
    include "_screens.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 2
    include "_designs.asm"
    include "_rotated.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 3
    include "_enter.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 4
    include "_pour.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 5
    include "_text.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 6
    include "_logic.asm"
    include "_anim_enter.asm"
    include "_anim_exit.asm"
    include "_move.asm"
    END_BANK

;-----------------------------------------------------------------------
    START_BANK 7
    include "_audio.asm"
    END_BANK

    END
