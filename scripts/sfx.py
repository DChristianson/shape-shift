#!/usr/bin/env python3
"""The game's sounds: each effect's frames, and the drones' settings.

    python3 scripts/sfx.py > _sfx.asm          # the tables (bank 7)
    python3 scripts/sfx.py --wav DIR           # a preview .wav of each sound
    python3 scripts/sfx.py --list              # names, lengths, bytes

An effect is a list of table frames, each (volume, control, frequency): a
channel's AUDV (0-15), AUDC (0-15) and AUDF (0-31). It plays on channel 0
at RATE frames a table frame (1, 2, 4 or 8), from the frame its source
starts (_audio.asm). A drone is channel 1's steady sound while the game's
state calls for it; its settings are constants the driver reads.

Pitches, at about 31,400 Hz of audio clock (scripts/tia_sound.py):
    control 4 (pure)      15702 / (F + 1) Hz: F 29 C5, 23 E5, 19 G5, 14 C6
    control 12 (pure, /3)  5234 / (F + 1) Hz: F 19 C4, 15 E4, 12 G4, 9 C5
    control 6 (div 31)     1013 / (F + 1) Hz, hollow and buzzy
    control 1 (poly 4), 8 (noise), 15 (poly 5, /3): rough and rumbling
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tia_sound  # noqa: E402

PURE, PURE3, DIV31, POLY4, NOISE, RUMBLE = 4, 12, 6, 1, 8, 15


def fade(n, v0, v1):
    """n volumes from v0 to v1."""
    if n == 1:
        return [v0]
    return [round(v0 + (v1 - v0) * i / (n - 1)) for i in range(n)]


def note(ctrl, freq, vols):
    return [(v, ctrl, freq) for v in vols]


def echo(frames, delay, repeats, gain=0.5):
    """frames, then repeats copies, each delay frames after the last and
    gain as loud. One channel plays one tone a frame: where a copy overlaps
    the sound before it, the louder frame wins."""
    out = list(frames) + [(0, 0, 0)] * (delay * repeats)
    for r in range(1, repeats + 1):
        g = gain ** r
        for i, (v, c, f) in enumerate(frames):
            k = i + delay * r
            e = round(v * g)
            if e > out[k][0]:
                out[k] = (e, c, f)
    return out


def static():
    """Blasts of static over the load screen: noise, its pitch and level
    jumping a frame at a time, with drop-outs."""
    r = random.Random(7)
    out = []
    for i in range(24):
        v = 0 if r.random() < 0.15 else r.randint(5, 11)
        out.append((max(0, v - i // 6), NOISE, r.randint(0, 7)))
    return out


def start():
    """PRESS START taken: a bright step up, echoing twice."""
    chime = note(PURE, 29, [10, 10, 9, 9, 8, 8]) + note(PURE, 14, fade(8, 10, 2))
    return echo(chime, len(chime), 2)


def shot():
    """A block shot out: a sizzle that falls away."""
    return [(v, NOISE, f) for v, f in zip(fade(14, 11, 1), range(2, 16))]


def drip():
    """A drip landing: a short high plink, echoing three times."""
    return echo(note(PURE, 6, [8, 6, 4]) + note(PURE, 7, [2, 1]), 7, 3)


def turn():
    """The board turning a quarter: a whoosh up and back, the turn's 20
    frames."""
    fs = [16, 14, 12, 10, 9, 8, 7, 7, 6, 6, 6, 6, 7, 7, 8, 9, 10, 12, 14, 16]
    vs = fade(6, 2, 6) + [6] * 8 + fade(6, 6, 1)
    return [(v, NOISE, f) for v, f in zip(vs, fs)]


def refused():
    """A turn refused, out of range: a dull bonk, falling a step with each
    step of the red flash's fade (4 frames each)."""
    return note(DIV31, 8, [9, 6, 3, 1])


def match():
    """A match: C, E, G, C up an octave, then the whole of it echoing
    back, quieter."""
    arp = (note(PURE, 29, [9] * 5) + note(PURE, 23, [9] * 5) +
           note(PURE, 19, [9] * 5) + note(PURE, 14, fade(12, 10, 2)))
    return echo(arp, len(arp), 1)


def fail():
    """A fail: a rough buzz sliding down."""
    out = []
    for i, v in enumerate(fade(30, 10, 1)):
        out.append((v, POLY4, 8 + i * 18 // 29 + (i & 1)))
    return out


def enter():
    """A board coming in: a soft rising sweep."""
    vs = fade(6, 2, 6) + [6] * 10 + fade(8, 6, 1)
    return [(v, PURE3, 28 - i * 18 // 23) for i, v in enumerate(vs)]


def boss():
    """The boss's announcement: an alarm, two tones turn about, for its
    four seconds."""
    out = []
    for i in range(60):
        f = 11 if (i // 2) % 2 == 0 else 14
        v = 9 if i < 52 else 9 - (i - 51)
        out.append((max(1, v), PURE3, f))
    return out


def game_over():
    """Game over: G, E flat, C, and a long low G."""
    def held(f, n):
        return note(PURE3, f, fade(n, 9, 4))
    return held(12, 8) + held(16, 8) + held(19, 8) + note(PURE3, 26, fade(24, 9, 1))


def at(length, events, fill=(0, 0, 0)):
    """length frames of fill, with each (frame, frames) event laid in."""
    out = [fill] * length
    for start, frames in events:
        for i, fr in enumerate(frames):
            if 0 <= start + i < length:
                out[start + i] = fr
    return out


def rattle(n):
    """The fail exits' shake: a low rattle, n frames."""
    return [((8 if i % 2 == 0 else 4) - i * 4 // max(1, n), POLY4, 20 if (i // 2) % 2 else 24)
            for i in range(n)]


def clunk(vols=(9, 6, 3), freq=10):
    return note(DIV31, freq, vols)


def sink():
    """The old target dissolving into the tank: bubbles, deeper as it
    goes, its 40 frames."""
    out = []
    for i in range(40):
        v = (7 if i % 4 < 2 else 3) * (40 - i) // 40
        out.append((v, POLY4, 10 + i * 15 // 39))
    return out


def form():
    """The next target forming under the surface: a tick a cell (25 of
    them, 2 frames apart) rising, then a shimmer as it settles."""
    out = []
    for c in range(25):
        f = 24 - c * 18 // 24
        out += [(5, PURE, f), (1, PURE, f)]
    for i in range(14):
        out.append((max(1, 6 - i * 5 // 13), PURE, 14 if i % 2 else 11))
    return out


# the title song's drums (scripts/songs.py plays them on channel 1, a
# frame a table frame): a low rumble cut to a kick, a noise snare and
# hat, and the load screen's static as a scratch
def kick():
    """A low rumble (RUMBLE, 24-25) cut to a hit."""
    vols = [11, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1]
    return [(v, RUMBLE, 24 + (i // 2) % 2) for i, v in enumerate(vols)]


def snare():
    return [(v, NOISE, f) for v, f in zip([10, 9, 7, 5, 4, 3, 2, 1], [6, 6, 7, 7, 8, 8, 9, 9])]


def hat():
    return [(4, NOISE, 1), (2, NOISE, 1)]


def blast():
    """The static blast at double speed."""
    return static()[::2]


def scratch(n, forward):
    """The static blast as a scratch, n frames: its first n swept up in
    pitch (forward), or its next n backwards, swept down."""
    blast = static()
    src = blast[:n] if forward else blast[n:2 * n][::-1]
    out = []
    for i, (v, c, f) in enumerate(src):
        sweep = round(7 * (1 - i / max(1, n - 1))) if forward else round(7 * i / max(1, n - 1))
        out.append((max(v, 6), c, max(0, min(7, (sweep + f) // 2))))
    return out


def shift_title():
    """The tutorial's pages: a rising fanfare, C, E, G, then a high C held."""
    return (note(PURE3, 19, fade(6, 9, 7)) + note(PURE3, 15, fade(6, 9, 7)) +
            note(PURE3, 12, fade(6, 9, 7)) + note(PURE3, 9, fade(24, 10, 1)))


def erase():
    """The win's random erase: sparkles as the blocks flash out, thinning
    over its 80 frames."""
    r = random.Random(3)
    out = []
    for i in range(96):
        if i < 80 and i % 4 == 0:
            out.append((max(2, 8 - i // 14), PURE, r.randint(5, 13)))
        elif i < 80 and i % 4 == 1:
            out.append((max(1, 4 - i // 20), PURE, out[-1][2]))
        else:
            out.append((0, 0, 0))
    return out


def collapse():
    """The win's collapse: a rush inward, rising, then the flash."""
    rush = [(v, NOISE, 20 - i * 18 // 29) for i, v in enumerate(fade(30, 3, 9))]
    return rush + note(PURE, 8, [10, 8, 6, 4, 2, 1])


def exit_drop():
    """The fail's shake, then blocks dropping out: a falling whistle for
    each, every 10 frames (rate 2: 5 table frames)."""
    out = [(v, c, f) for i, (v, c, f) in enumerate(rattle(24)) if i % 2 == 0]
    while len(out) < 55:
        out += [(v, PURE, f) for v, f in zip([6, 5, 4, 3, 2], [8, 11, 14, 17, 20])]
    return out[:55]


def exit_rows():
    """The fail's shake, then the rows closing in (two clunks), the line
    (a zap), it shrinking (two ticks), and the last cell's blink (rate 2)."""
    shake = [(v, c, f) for i, (v, c, f) in enumerate(rattle(24)) if i % 2 == 0]
    tick = note(PURE, 10, [5, 2])
    blink = [(5, PURE, 5), (0, 0, 0)] * 4
    return at(45, [(0, shake), (12, clunk()), (17, clunk()),
                   (22, note(PURE3, 6, [9, 7, 4, 2])), (27, tick), (31, tick), (35, blink)])


def exit_cols():
    """The fail's shake, then the columns closing in (two clunks), the
    column's rows (two more, higher), and the last cell's blink (rate 2)."""
    shake = [(v, c, f) for i, (v, c, f) in enumerate(rattle(24)) if i % 2 == 0]
    blink = [(5, PURE, 5), (0, 0, 0)] * 4
    return at(45, [(0, shake), (12, clunk()), (17, clunk()),
                   (22, clunk(freq=7)), (27, clunk(freq=7)), (32, blink)])


def enter_drop():
    """The column drop: a falling whistle, a thud as it lands, two
    bounces, then a click as each pair of lines joins."""
    whistle = [(5, PURE, f) for f in range(6, 16)]
    click = note(PURE3, 9, [5, 2])
    return at(48, [(0, whistle), (10, clunk((9, 6, 3), 12)), (19, clunk((6, 4, 2), 12)),
                   (25, clunk((3, 1), 12)), (32, click), (44, click)])


def enter_slide():
    """The row slide: a swoosh easing in, a click as it stops, then a click
    as each pair of lines joins."""
    swoosh = [(v, NOISE, 4 + i * 8 // 22) for i, v in enumerate(fade(23, 6, 2))]
    click = note(PURE3, 9, [5, 2])
    return at(48, [(0, swoosh), (23, note(PURE, 8, [6, 3])), (32, click), (44, click)])



def victory():
    """The win screen: a fanfare up the scale, a trill, and the top note
    ringing out, echoing once."""
    run = (note(PURE, 29, [10] * 3) + note(PURE, 23, [10] * 3) +
           note(PURE, 19, [10] * 3) + note(PURE, 14, [11] * 5))
    trill = [(9, PURE, 14 if i % 2 else 11) for i in range(8)]
    tune = run + trill + note(PURE, 14, fade(16, 10, 1))
    return echo(tune, len(tune), 1)


# name, rate (frames a table frame), frames, what it is for
def regrow():
    """A melted block growing back: the shot's sizzle in reverse, rising
    and swelling, then a soft click as it sets."""
    return ([(v, NOISE, f) for v, f in zip(fade(10, 2, 9), range(15, 5, -1))] +
            note(PURE, 12, [6, 3]))


EFFECTS = [
    ('SFX_START', 1, start()),
    ('SFX_SHOT', 1, shot()),
    ('SFX_DRIP', 1, drip()),
    ('SFX_TURN', 1, turn()),
    ('SFX_REFUSED', 4, refused()),
    ('SFX_MATCH', 1, match()),
    ('SFX_FAIL', 2, fail()),
    ('SFX_ENTER', 1, enter()),
    ('SFX_BOSS', 4, boss()),
    ('SFX_GAMEOVER', 2, game_over()),
    ('SFX_SINK', 1, sink()),
    ('SFX_FORM', 1, form()),
    ('SFX_SHIFT', 2, shift_title()),
    ('SFX_ERASE', 1, erase()),
    ('SFX_COLLAPSE', 1, collapse()),
    ('SFX_EXIT_DROP', 2, exit_drop()),
    ('SFX_EXIT_ROWS', 2, exit_rows()),
    ('SFX_EXIT_COLS', 2, exit_cols()),
    ('SFX_ENTER_DROP', 1, enter_drop()),
    ('SFX_ENTER_SLIDE', 1, enter_slide()),
    ('SFX_VICTORY', 2, victory()),
    ('SFX_KICK', 1, kick()),
    ('SFX_SNARE', 1, snare()),
    ('SFX_HAT', 1, hat()),
    ('SFX_BLAST', 1, blast()),
    ('SFX_SCRATCH_F4', 1, scratch(4, True)),
    ('SFX_SCRATCH_B4', 1, scratch(4, False)),
    ('SFX_SCRATCH_F5', 1, scratch(5, True)),
    ('SFX_SCRATCH_B5', 1, scratch(5, False)),
    ('SFX_REGROW', 1, regrow()),
]

# channel 1's drones: (control, frequency, volume) and how the driver moves
# them; the previews follow the same rule
DRONES = [
    ('DRONE_BEAM', DIV31, 31, 3,
     'the beam charging: frequency 31 down to 18 as player_fire climbs to 56'),
    ('DRONE_POUR', NOISE, 10, 3,
     'the pour\'s stream on the water: noise, frequency 10 to 13 with frame & 3'),
]


def drone_frames(name):
    if name == 'DRONE_BEAM':
        return [(3, DIV31, 31 - (pf >> 2)) for pf in range(1, 57)] * 1
    if name == 'DRONE_POUR':
        return [(3, NOISE, 10 + (fr & 3)) for fr in range(90)]
    raise KeyError(name)


def check():
    for name, rate, frames in EFFECTS:
        assert rate in (1, 2, 4, 8), name
        assert 1 <= len(frames) <= 127, (name, len(frames))
        for v, c, f in frames:
            assert 0 <= v <= 15 and 0 <= c <= 15 and 0 <= f <= 31, (name, v, c, f)


def emit(out):
    check()
    out.write('; generated by scripts/sfx.py, do not edit\n')
    out.write('; the effects (channel 0) and the drones\' settings (channel 1):\n')
    out.write('; each effect frame is volume << 4 | control, then frequency\n\n')
    for name, ctrl, freq, vol, what in DRONES:
        out.write('; %s\n%s_C = %d\n%s_F = %d\n%s_V = %d\n' % (what, name, ctrl, name, freq, name, vol))
    out.write('\n')
    for k, (name, rate, frames) in enumerate(EFFECTS):
        out.write('%s = %d ; %d frames, %d table frames at %d a frame\n'
                  % (name, k, len(frames) * rate, len(frames), rate))
    out.write('SFX_COUNT = %d\n\n' % len(EFFECTS))
    for name, rate, frames in EFFECTS:
        out.write('%s_DATA\n' % name)
        for i in range(0, len(frames), 8):
            out.write('    byte %s\n' % ', '.join('$%02x, %d' % ((v << 4) | c, f)
                                                for v, c, f in frames[i:i + 8]))
    shifts = {1: 0, 2: 1, 4: 2, 8: 3}
    out.write('\n; by effect: its table, its length (table frames), its rate (a shift)\n')
    def table(label, items):                    # 8 a line: dasm's lines are short
        out.write('%s\n' % label)
        for k in range(0, len(items), 8):
            out.write('    byte %s\n' % ', '.join(items[k:k + 8]))
    table('SFX_LO', ['<%s_DATA' % n for n, _, _ in EFFECTS])
    table('SFX_HI', ['>%s_DATA' % n for n, _, _ in EFFECTS])
    table('SFX_LEN', ['%d' % len(f) for _, _, f in EFFECTS])
    table('SFX_RATE', ['%d' % shifts[r] for _, r, _ in EFFECTS])


def wavs(path):
    os.makedirs(path, exist_ok=True)
    tail = [(None, None)] * 12
    for name, rate, frames in EFFECTS:
        fr = [(f, None) for f in frames for _ in range(rate)] + tail
        tia_sound.write_wav(os.path.join(path, name.lower() + '.wav'), tia_sound.render(fr))
    for name, *_ in DRONES:
        fr = [(None, f) for f in drone_frames(name)] + tail
        tia_sound.write_wav(os.path.join(path, name.lower() + '.wav'), tia_sound.render(fr))


def main():
    if '--wav' in sys.argv:
        wavs(sys.argv[sys.argv.index('--wav') + 1])
    elif '--list' in sys.argv:
        check()
        for name, rate, frames in EFFECTS:
            print('%-14s %3d frames (%.2f s)  %3d bytes' % (name, len(frames) * rate,
                                                         len(frames) * rate / 59.94, 2 * len(frames)))
    else:
        emit(sys.stdout)


if __name__ == '__main__':
    main()
