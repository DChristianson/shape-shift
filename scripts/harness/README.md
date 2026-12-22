# Headless harness

A small Atari 2600 emulator in Python (no dependencies) for checking the
kernels without opening Stella: frame line counts, TIA writes with their
cycle times, and rendered pixels. Build first (`make`); the scripts take a
ROM and its symbol file from `roms/`.

`vcs.py` is the emulator (6502, RIOT timer, F6/F4 banks, TIA write log, a
renderer and a PNG writer). Its RIOT timer starts counting on the cycle after
the TIM64T write; with that, its frame line counts matched Stella's. Its renderer
honours CTRLPF's playfield priority (bit 2), which the title's carriers use
for a curtain.

The other scripts drive one input script: power on, the title, right on
the stick to pick FIRST SHIFT, a fire press, then seeded random stick and
fire, with a forced win every 1000 frames. Two builds run on it see the
same inputs. Picking FIRST SHIFT matters: the title's default is the
tutorial (shift 0), where the tank stays full and the targeting aids are
on, so power and cost checks would measure nothing. Scripts that press
fire every 200 frames take the stick from `vcs.title_stick(i)`, which
presses right at frames 190-191; `shift_walk.py` sets the level itself.

| Script | What it checks |
|---|---|
| `equiv.py ROM SYM [--frames N] [--visible] [--ramwatch lo-hi]` | One line per frame: index, game mode, lines (VSYNC to VSYNC), a hash of the frame's TIA writes. `diff` two builds' output. `--visible` hashes what the frame shows rather than when vblank code ran. Prints the lowest stack pointer, and writes to a RAM range. |
| `pixtrace.py ROM SYM [--frames N] [--poke name=value] [--png-auto --png-dir DIR]` | Renders every frame and hashes its pixels (about 0.08 s a frame). `--poke` sets a variable every frame, for example `board_x=35`. |
| `shiftcmp.py A.a26 A.sym B.a26 B.sym SHIFT FRAMES` | Build B's pixels against build A's moved down SHIFT lines. |
| `headroom.py ROM SYM label...` | The least timer left (64-cycle units) when each wait loop is reached, for example `waitOnVBlank waitOnOverscan`. |
| `sweep.py ROM SYM` | Line counts over board offsets: turns, fire, melt, beam and drips at each setting. |
| `sweep_rot.py ROM SYM [PNG_DIR]` | Line counts with each rotation step held, at the offset corners. |

These drive their own input, for the game's rules (each has its usage at its top):

| Script | What it checks |
|---|---|
| `trace.py ROM SYM [--frames N] [--force F:MODE:TIMER] [--label WAIT ...]` | Random play with a win every 700 frames; a line per frame of the movement, turn and tank state. On stderr the lowest stack pointer and each wait loop's least timer left, by mode. |
| `trace_turns.py TRACE.out ...` | From `trace.py`'s output: line counts, turns taken and refused, the board holding still and in the rotated window while it turns, the tint, the turn cost. |
| `pixhash.py ROM SYM FRAMES "" "" DIR` | A pixel hash a frame, through start and some play; `diff` two builds'. |
| `shift_walk.py ROM SYM START END` | Wins board after board from level START: each shape, the instructions and boss screens, each pour against the next board's need, a full tank at each shift. |
| `power_cases.py ROM SYM gain\|dry\|winfirst` | The pour's gain at several tank levels; a dry tank to game over and the title; a win on a dry tank. |
| `costs.py ROM SYM` | The beam's charge steps, a release and recharge, a refused and a taken turn. |
| `lines.py ROM SYM` | The tank's first line, where its sprite and the ship are placed, and the board's lowest line at rest and at each turning step. |
| `tank_png.py ROM SYM OUT.png DRY ...` | The tank at each `tank_dry` (4 units a line), side by side. |
| `tank_pages.py [LST [SYM]]` | Branches crossing a page in the tank and track copies (bank 6's, bank 4's two), and the padding before a copy that would clear them. Run it after changing code that comes before them; exits 1 on a crossing. |
| `audio_trace.py ROM SYM [--frames N] [--win-every N] [--fail-at F] [--force F:MODE:TIMER]` | What each audio channel plays, as runs of (volume, control, frequency) by frame and mode. |

Every frame should be 262 lines. For a change that shouldn't alter the
picture, compare `pixtrace.py` output against the build before it.
