# Playtest

Measures how hard each shape is for people: a page that runs the game,
picks the shapes, and records play; and scripts that turn the recordings
into tables.

## The page (`site/playtest/`)

`make site` (or `make playtest`) builds it: the ROMs and `study.json` (the
RAM fields logged and the shapes served, from the NTSC symbols and
`_shapes.asm`). The emulator is the 6502.ts fork's frame-tagged-ram build,
vendored in `site/vendor/6502ts/` and shared with the play page: the page
reaches its RAM access through private fields (see that folder's README).

Serve `site/` (for example `python3 -m http.server -d site`) and open
`/playtest/`. A session is the game's first 3 tutorial boards (its pages,
aids and full tank: `build_study.py --tutorial N` sets how many, 0 none),
then 2 practice shapes, then 30 study shapes in a random order: 6 from
each tier, picked at random from a pool of 120 (24 a tier, spread over the
whole library; `build_study.py --per-tier`, `--session-per-tier`), so
sessions together cover the pool (`?shapes=N` plays N, spread over the
tiers; `?shapes=all` the whole pool), on shift 1 (a still board; `?shift=N`, 1 to
24, for another shift's movement and speed). Each shift's boards are played
on a position that doesn't start with a block missing, and the page turns
regrowth off, so every study shape is played whole. The page keeps the title on TUTORIAL, and after the last tutorial
board's win moves the game to the shift. Tutorial attempts are logged as
kind `tutorial`, with no rating or limit (the game retries a failed one);
`analyze.py` sums them per session and leaves them out of the shape tables.
After each cleared shape the player rates it 1 to 5; three fails move on.
The tank is refilled for every board. At the
end the player downloads a JSON file. Sessions are also kept in the
browser's localStorage as they go.

No ROM change: the page writes each board's shape into RAM whenever the
target forms or a board enters. `poke_check.py` checks that on the harness.
`?debug=1` exposes the page's state as `window.__playtest`, for automated
checks.

## Scripts

| Script | What it does |
|---|---|
| `build_study.py SYM SHAPES_ASM OUT` | Writes `study.json`. |
| `poke_check.py ROM SYM` | The shape override on the harness: the chosen shape and shift reach play, wins at any rotation, fails and their retries, no screens between boards. |
| `bot_session.py ROM SYM STUDY OUT [--hesitate F] [--error P] [--abort P]` | A scripted player with known habits, through the page's controller, writing a session file. For checking `analyze.py`. |
| `e2e_playtest.mjs URL [SESSION_OUT]` | The playtest page in headless Chrome (`URL`: `/playtest/?debug=1`): the override on every board, a win, three fails and moving on, ratings by click and key, and RAM frames without gaps. |
| `e2e_play.mjs URL STUDY` | The play page in headless Chrome: every key in its table, checked through RAM. |
| `analyze.py STUDY SESSION... [--out DIR]` | `attempts.csv`, `decisions.csv`, `shapes.csv`, and a summary: errors by kind, idle time by angle to the target image, per-shape correlation with `shapes.py`'s estimate, and the split-half reliability across sessions. |
| `shape_features.py [--study STUDY] [--out CSV] [--outcomes SHAPES_CSV]` | Each shape solved exactly (frames, power, turns), and the features that might explain play: puzzle structure, recognition, order planning. Writes one row a shape, keyed by library id; prints which features move together on these shapes, and with `analyze.py`'s `shapes.csv` their rank correlation with each outcome. |

The browser tests need the site served (`python3 -m http.server 8765 -d
site`, after `make site`), Node 22 or later, and Chrome (`CHROME` names
another binary).

The measures are described at the top of `analyze.py`, the features at the
top of `shape_features.py`.
