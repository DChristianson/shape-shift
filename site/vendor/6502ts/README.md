# 6502.ts (Stellerator), vendored

The embedded Stellerator emulator from [6502.ts](https://github.com/6502ts/6502.ts)
by Christian Speckner and contributors, MIT licence (`6502ts-LICENSE.md`; its
bundled dependencies keep theirs, `stellerator.js.LICENSE.txt`).

This is a build of the fork [DChristianson/6502.ts](https://github.com/DChristianson/6502.ts),
branch `frame-tagged-ram` (commit `44dcf7a`), the same files pitfall-revizited
vendors. On top of upstream it has RAM peek and poke and, with every video
frame, a snapshot of RAM ($80-$FF) taken when that frame completed. The
embedded API doesn't expose these: a page reaches them through private
fields, which is safe only because these files are pinned here:

- `stellerator._emulationService.peek(address)` / `.poke(address, value)`
- `stellerator._videoDriver._video.newFrame` (an event), and in its handler
  `stellerator._videoDriver._video.getFrameRam()`

Both pages use it: the play page (`site/index.html`) only plays, and the
playtest page (`site/playtest/`) reads and writes RAM.

To update: build the fork (`webpack` with the config's worker and
embedded-API targets) and copy `dist/embedded-bundle/*` and
`dist/stellerator-embedded/worker/stellerator.js.LICENSE.txt` here.

| File | SHA-256 |
|---|---|
| `stellerator-embedded.js` | `2b6f92d4712be5b06ae237b9c7ab04884c4bc48b879ea63455448bfb1715187b` |
| `stellerator.js` | `3fe5a5b8a55797dca9a6f39934d8985700ee1035ca70a5e0b79fe863eed97803` |
