#!/usr/bin/env python3
"""The game's songs: each one's notes, from its TIAMAT source (assets/songs/).

    python3 scripts/songs.py > _songs.asm      # the tables (bank 7)
    python3 scripts/songs.py --wav DIR         # a preview .wav of each, as the game plays it
    python3 scripts/songs.py --list            # names, lengths, bytes

TIAMAT (github.com/DChristianson/tiamat) plays each source: its host
tiamat_test prints a line at each note's start, which gives the notes and
their frames. Set TIAMAT to the checkout (default ../tiamat, built: make
host). The tables are committed, so a build doesn't need it.

A song plays on channel 0 from a mode's own clock (_audio.asm): t, in that
clock's counts, each UNIT frames (a text screen's timer: 2). Its events are
two bytes: the note's length in counts (0: the end), then its envelope's
shift << 5 | its pitch (0: a rest). The player walks them to t; the counts
since the note began, >> the shift, index SONG_ENV for its volume.

Pitches: the nearest pure tone (control 4 or 12), or where that is more than
25 cents out, TIAMAT's TIUNA ring tuning: AUDF and AUDF + 1 in turn, a
fraction of the time (rounded to eighths). AUDF0 changes twice a frame, in
overscan and once mid-screen (song_audf_mid): update u = 2 * (frame & 3) +
(0 overscan, 1 mid) plays AUDF + 1 if bit u of RING_BITS[eighths] is set.
"""
import math
import os
import platform
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tia_sound  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIAMAT = os.environ.get('TIAMAT', os.path.join(os.path.dirname(ROOT), 'tiamat'))

# name, source, unit (frames a count), the clock's counts (the song must fit),
# what it is for
SONGS = [
    ('SONG_WESTMINSTER', 'westminster.tmt', 2, 150, 'a shift starts (GM_INSTRUCT)'),
]

# TIAMAT's default envelope (env=0), a level each frame at stretch 1: its
# held steps last 2^s frames for a note of 10 * 2^s frames or more. Scaled to
# a top of 10, to sit level with the effects
ENV_LEVELS = [5, 10, 15, 15, 15, 12, 12, 12, 8, 7, 6, 5, 4, 3, 2, 1]
VMAX = 10
SONG_ENV = [round(v * VMAX / 15) for v in ENV_LEVELS]

PURE, PURE3 = 4, 12
NOTE_NAMES = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}

# the preview: overscan's write (audio_tick, near line 240) is frame sample
# 0; the text kernel's, at its first text line's setup line (line 90), is
# 112 lines on (the harness's timings)
MID_SAMPLE = 2 * 112


def note_number(name):
    """TIAMAT's note number (C_1 = 1, A4 = 46) for a name like g#4."""
    m = re.fullmatch(r'([a-g])([#b]?)(\d)', name)
    n = NOTE_NAMES[m.group(1)] + {'': 0, '#': 1, 'b': -1}[m.group(2)]
    return 12 * (int(m.group(3)) + 1) + n - 23


def hz(n):
    return 440 * 2 ** ((n - 46) / 12)


def cents(f, n):
    return 1200 * math.log2(f / hz(n))


def tiuna():
    """TIAMAT's TIUNA tables (src/a26_demos/_tunings.asm), by name: a byte a note."""
    t, cur = {}, None
    for line in open(os.path.join(TIAMAT, 'src', 'a26_demos', '_tunings.asm')):
        m = re.match(r'(SCALE_\w+_TIUNA) = ', line)
        if m:
            cur = m.group(1)
            t[cur] = []
            continue
        m = re.match(r'\s+byte (\d+)', line)
        if cur and m:
            t[cur].append(int(m.group(1)))
        elif cur and line.strip() and not line.strip().startswith(';'):
            cur = None
    return t


def tune(n, tables):
    """(control, AUDF, eighths) for note n."""
    err, c, f = min((abs(cents(tia_sound.RATE / (d * (f + 1)), n)), c, f)
                    for c, d in ((PURE, 2), (PURE3, 6)) for f in range(32))
    if err <= 25:
        return c, f, 0
    i = n - 1                                   # the tables start at note 1
    c = tables['SCALE_AUDCX_TIUNA'][i]
    f = tables['SCALE_AUDFX_TIUNA'][i]
    q = round(tables['SCALE_FRAQ_TIUNA'][i] * 8 / 256)
    if q == 8:
        f, q = f + 1, 0
    return c, f, q


def ring_bits(q):
    """q of 8 bits set, spread evenly (bit u: does update u carry)."""
    return sum(1 << u for u in range(8) if (u + 1) * q // 8 > u * q // 8)


def tiamat_notes(path, frames=4000):
    """[(frame, note number or 0), ...] and the end frame, from tiamat_test."""
    exe = os.path.join(TIAMAT, 'build', '%s_%s' % (platform.system().lower(),
                                                   platform.machine().lower()), 'tiamat_test')
    out = subprocess.run([exe, '-n', str(frames), path], capture_output=True, text=True,
                         check=True).stdout
    starts, end = [], None
    for line in out.splitlines():
        m = re.match(r'(\d+): Ch0: *(\S+) ', line)
        if m:
            name = m.group(2)
            starts.append((int(m.group(1)), 0 if name in ('~', '--') else note_number(name)))
        m = re.match(r'(\d+): END', line)
        if m:
            end = int(m.group(1))
    if end is None:
        sys.exit('%s: no END in %d frames' % (path, frames))
    return starts, end


def load():
    """Each song: (name, unit, counts, what, events [(length in counts, shift, note)]),
    and the pitches: [(note number, control, AUDF, eighths)], index 1 on."""
    tables = tiuna()
    songs, notes = [], set()
    for name, src, unit, fits, what in SONGS:
        starts, end = tiamat_notes(os.path.join(ROOT, 'assets', 'songs', src))
        events = []
        for (at, n), (nxt, _) in zip(starts, starts[1:] + [(end, 0)]):
            if at % unit or nxt % unit:
                sys.exit('%s: a note at frame %d, not on the clock (%d frames a count)'
                         % (name, at if at % unit else nxt, unit))
            frames = nxt - at
            s = max(0, int(math.log2(frames / 10))) if frames >= 10 else 0
            shift = max(0, s - int(math.log2(unit)))
            length = frames // unit
            while length > 255:                 # past a byte: the note, then rests
                events.append((255, shift, n))
                length -= 255
                n = 0
            events.append((length, shift, n))
            if n:
                notes.add(n)
        counts = sum(e[0] for e in events)
        if counts > fits:
            sys.exit('%s: %d counts, its clock has %d' % (name, counts, fits))
        songs.append((name, unit, counts, what, events))
    pitches = [(n,) + tune(n, tables) for n in sorted(notes)]
    if len(pitches) > 31:
        sys.exit('more than 31 pitches')
    return songs, pitches


def emit(out):
    songs, pitches = load()
    index = {p[0]: i + 1 for i, p in enumerate(pitches)}
    out.write('; generated by scripts/songs.py, do not edit\n')
    out.write('; the songs (channel 0), from assets/songs/: each event is its length\n')
    out.write('; in the clock\'s counts (0: the end), then shift << 5 | pitch (0: a rest)\n\n')
    for i, (name, unit, counts, what, events) in enumerate(songs):
        out.write('%s = $%02x ; %s: %d counts of %d frames (%.2f s)\n'
                  % (name, 0x80 | i, what, counts, unit, counts * unit / 59.94))
        out.write('%s_COUNTS = %d\n' % (name, counts))
    for name, unit, counts, what, events in songs:
        out.write('\n%s_DATA\n' % name)
        for k in range(0, len(events), 8):
            out.write('    byte %s\n' % ', '.join('%d, $%02x' % (ln, (s << 5) | (index[n] if n else 0))
                                                for ln, s, n in events[k:k + 8]))
        out.write('    byte 0\n')
    out.write('\n; by song (its number & $7f)\n')
    out.write('SONG_LO\n    byte %s\n' % ', '.join('<%s_DATA' % s[0] for s in songs))
    out.write('SONG_HI\n    byte %s\n' % ', '.join('>%s_DATA' % s[0] for s in songs))
    out.write('\n; by pitch (1 on): control, AUDF, the ring tuning\'s eighths\n')
    names = ['%s (%+.0f cents)' % (pname(n), cents(freq(c, f, q), n)) for n, c, f, q in pitches]
    out.write('; %s\n' % ', '.join(names))
    out.write('SONG_PITCH_C = . - 1\n    byte %s\n' % ', '.join('%d' % p[1] for p in pitches))
    out.write('SONG_PITCH_F = . - 1\n    byte %s\n' % ', '.join('%d' % p[2] for p in pitches))
    out.write('SONG_PITCH_Q = . - 1\n    byte %s\n' % ', '.join('%d' % p[3] for p in pitches))
    out.write('\n; the envelope: volume by counts since the note began, >> its shift\n')
    out.write('SONG_ENV_LEN = %d\n' % len(SONG_ENV))
    out.write('SONG_ENV\n    byte %s\n' % ', '.join('%d' % v for v in SONG_ENV))
    out.write('\n; the ring tuning: by eighths, bit u carries at update u\n')
    out.write('RING_BITS\n    byte %s\n' % ', '.join('%%%s' % format(ring_bits(q), '08b')
                                                  for q in range(8)))


def freq(c, f, q):
    d = 6 if c == PURE3 else 2
    return tia_sound.RATE / (d * (f + 1 + q / 8))


def pname(n):
    m = n + 23
    return ['c', 'c#', 'd', 'd#', 'e', 'f', 'f#', 'g', 'g#', 'a', 'a#', 'b'][m % 12] + str(m // 12 - 1)


def play(events, unit, pitches, frames):
    """The game's player, frame by frame: [(AUDV, AUDC, AUDF, AUDF mid-screen)]."""
    index = {p[0]: i + 1 for i, p in enumerate(pitches)}
    table = [None] + pitches
    out = []
    for fr in range(frames):
        t = fr // unit
        for ln, s, n in events:
            if t < ln:
                break
            t -= ln
        else:
            out.append(None)
            continue
        e = t >> s
        if not n or e >= len(SONG_ENV) or not SONG_ENV[e]:
            out.append(None)
            continue
        _, c, f, q = table[index[n]]
        u = 2 * (fr & 3)
        bits = ring_bits(q)
        out.append((SONG_ENV[e], c, f + (bits >> u & 1), f + (bits >> (u + 1) & 1)))
    return out


def render(frames):
    ch, other = tia_sound.Channel(), tia_sound.Channel()
    samples, dc = bytearray(), 0.0
    for fr in frames:
        for i in range(tia_sound.SAMPLES_PER_FRAME):
            if i in (0, MID_SAMPLE):
                if fr:
                    ch.set(fr[0], fr[1], fr[2] if i == 0 else fr[3])
                else:
                    ch.set(0, 0, 0)
            x = ch.tick() + other.tick()
            dc += (x - dc) * 0.002
            samples.append(max(0, min(255, int(128 + (x - dc) * 8))))
    return bytes(samples)


def wavs(path):
    os.makedirs(path, exist_ok=True)
    songs, pitches = load()
    for name, unit, counts, what, events in songs:
        frames = play(events, unit, pitches, counts * unit + 30)
        tia_sound.write_wav(os.path.join(path, name.lower() + '.wav'), render(frames))


def main():
    if '--wav' in sys.argv:
        wavs(sys.argv[sys.argv.index('--wav') + 1])
    elif '--list' in sys.argv:
        songs, pitches = load()
        for name, unit, counts, what, events in songs:
            print('%-18s %4d frames (%.2f s)  %3d bytes  %s' % (
                name, counts * unit, counts * unit / 59.94, 2 * len(events) + 1, what))
        for n, c, f, q in pitches:
            print('  %-4s control %2d, AUDF %2d + %d/8: %+.1f cents' % (
                pname(n), c, f, q, cents(freq(c, f, q), n)))
    else:
        emit(sys.stdout)


if __name__ == '__main__':
    main()
