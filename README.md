# Shape / Shift

A puzzle game for the Atari 2600.

**[Play it online](https://dchristianson.github.io/shape-shift/)** · [How it was made](https://dchristianson.github.io/shape-shift/ai/)

You've taken a job in an alien factory. Your job is to carve shapes (Fhorms) using the beam from your mobile targeting pod. Each shift you get a limited supply of power, and every shot and every turn of the board uses some of it. Finish the shift's shapes and a boss Fhorm arrives. It's more complex, and it moves to avoid being carved.

## How to play

### Controls

| Input | Action |
|---|---|
| Joystick left / right | Move the pod |
| Joystick up / down | Turn the board |
| Hold fire | Melt the nearest block above the pod |
| Fire (title screen) | Start a game |
| Joystick left / right (title screen) | Pick TUTORIAL or FIRST SHIFT |
| Game Reset switch | Start over |

You can't turn the board while holding fire.

If you leave the title screen alone for a while, it shows how to play. Press fire to skip it and start a game.

### The goal

Melt away every block that isn't part of the target Fhorm shown beside the board. The board matches in any orientation.

If you melt a block the Fhorm needs, the board fails and you try the same Fhorm again.

### Power

The tank shows how much power you have left. Shooting and turning use power. Completing a Fhorm refills some of it, and beating a boss fills it up. When the tank runs dry the game is over.

### The tutorial

TUTORIAL, under PRESS START on the title screen, starts with the tutorial (shift 0); FIRST SHIFT skips it. The tutorial is eight boards, each after a page saying what it teaches: melting, turning, turning first, another that needs a turn, a choice of two, one without clues, and two slow bosses. Then it carries on into the first shift.

In the tutorial the tank stays full, and failing a board just tries it again. On the first five boards the block above the pod changes color: green if it's safe to melt, red if melting it would fail the board.

On the same boards the stripes show a way to carve the Fhorm: the striped blocks are the ones that way doesn't use, so they're safe to melt. Where there's more than one way, the stripes blink between them about once a second. Melting one block can rule a way out, so the stripes update after each block goes. They appear a moment after the board stops turning, once the game has tried the Fhorm every way round. The tank is full from the first page.

The boards, their pages and what each one turns on are data in [scripts/tutorial.py](scripts/tutorial.py), which checks each board teaches what it should.

### Shifts and bosses

After the tutorial there are 24 shifts of seven Fhorms, each ending with a boss. Each game picks every shift's Fhorms at random from a pool at that shift's difficulty. Each shift's boss is always the same, harder than any Fhorm of its shift or the next. Bosses move around the board, and from the third shift on, the regular Fhorms move too. The first seven shifts move at half speed, each boss showing a new pattern; from shift 8 everything moves at full speed. From shift 3 some boards start with a block already gone, and from shift 15 the blocks you melt grow back every couple of seconds, so finish quickly.

## Inspiration and credits

Shape/Shift is inspired by **Kachi's Pond** for the [GameTank](https://gametank.zone/emulator/web/?game=44), which I played at PRGE 2025. The core idea, shooting away blocks to carve a target shape, comes from it. Kachi's Pond is itself inspired by Sega's [Katachidasu](https://www.youtube.com/watch?v=IWKJxhQ3Gpg).

This work would not be possible without the [AtariAge forums](https://www.atariage.com/forums) and all the tools and resources developed by the Atari 2600 homebrew community.

## Licensing

The Shape/Shift source code is released under the [MIT License](LICENSE).

The Shape/Shift name, logo, visual identity, original artwork, sprites, and other creative assets are Copyright © 2025-2026 DChristianson. These are not separately licensed for reuse. All rights reserved. [NOTICE](NOTICE) lists the files and data they cover: the title graphics, the font and the player sprite.

The MIT License does not grant rights to use the Shape/Shift name or branding as the name or branding of derivative projects. Forks and derivatives are welcome, but should use their own names and visual identities.
