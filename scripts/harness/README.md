# Headless harness

A small Atari 2600 emulator in Python (no dependencies) for checking the
kernels without opening Stella: frame line counts, TIA writes with their
cycle times, and rendered pixels. Build first (`make`); the scripts take a
ROM and its symbol file from `roms/`.

`vcs.py` is the emulator (6502, RIOT timer, F6/F4 banks, TIA write log, a
renderer and a PNG writer). Its RIOT timer starts counting on the cycle after
the TIM64T write; with that, its frame line counts matched Stella's.

The other scripts drive one input script: power on, the title, a fire
press, then seeded random stick and fire, with a forced win every 1000
frames. Two builds run on it see the same inputs.

| Script | What it checks |
|---|---|
| `equiv.py ROM SYM [--frames N] [--visible] [--ramwatch lo-hi]` | One line per frame: index, game mode, lines (VSYNC to VSYNC), a hash of the frame's TIA writes. `diff` two builds' output. `--visible` hashes what the frame shows rather than when vblank code ran. Prints the lowest stack pointer, and writes to a RAM range. |
| `pixtrace.py ROM SYM [--frames N] [--poke name=value] [--png-auto --png-dir DIR]` | Renders every frame and hashes its pixels (about 0.08 s a frame). `--poke` sets a variable every frame, for example `board_x=35`. |
| `shiftcmp.py A.a26 A.sym B.a26 B.sym SHIFT FRAMES` | Build B's pixels against build A's moved down SHIFT lines. |
| `headroom.py ROM SYM label...` | The least timer left (64-cycle units) when each wait loop is reached, for example `waitOnVBlank waitOnOverscan`. |
| `sweep.py ROM SYM` | Line counts over board offsets: turns, fire, melt, beam and drips at each setting. |
| `sweep_rot.py ROM SYM [PNG_DIR]` | Line counts with each rotation step held, at the offset corners. |

Every frame should be 262 lines. For a change that shouldn't alter the
picture, compare `pixtrace.py` output against the build before it.
