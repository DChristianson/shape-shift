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
clock's counts, each UNIT frames (a text screen's timer: 2; the title's, 1).
Its events are two bytes: the note's length in counts (0: the end), then its
envelope's shift << 6 | quiet << 5 | its pitch (0: a rest). The player walks
them to t (the title's: from its bar's first event, t the frames into it); the counts since the note began, >> the shift, index SONG_ENV for
its volume (its second half, quieter, if quiet).

The title's song has drums on channel 1, from the title's idle count (4
frames each): an intro of DRUM_INTRO_COUNTS, then bars of DRUM_BAR_COUNTS,
each a pattern (DRUM_BARS): (length in frames, SFX_* + 1) events playing
scripts/sfx.py's drum sounds, a frame a table frame.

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
import sfx  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIAMAT = os.environ.get('TIAMAT', os.path.join(os.path.dirname(ROOT), 'tiamat'))

# the title song's drums: a 20 frame intro (the static blast at double
# speed, then a quick scratch back and forward), then boom-bap on the 6/8
# bar's eighths (10 frames each at tempo=8: 120 BPM), a scratch fill closing
# each strain, and a last kick
DRUM_PATTERNS = {
    'INTRO': [(12, 'SFX_BLAST'), (4, 'SFX_SCRATCH_B4'), (4, 'SFX_SCRATCH_F4')],
    'A': [(20, 'SFX_KICK'), (10, 'SFX_HAT'), (20, 'SFX_SNARE'), (10, 'SFX_HAT')],
    'B': [(20, 'SFX_KICK'), (10, 'SFX_KICK'), (20, 'SFX_SNARE'), (10, 'SFX_HAT')],
    'FILL': [(20, 'SFX_KICK'), (10, 'SFX_KICK'), (10, 'SFX_SNARE'), (10, 'SFX_SCRATCH_F5'),
             (10, 'SFX_SCRATCH_B5')],
    'END': [(12, 'SFX_KICK')],
}
TITLE_DRUMS = ['INTRO'] + (['A', 'B'] * 3 + ['A', 'FILL']) * 2 + ['END']
DRUM_COUNT = 4                                  # the title's idle count: 4 frames
DRUM_BAR = 60                                   # a bar's frames

# name, source, unit (frames a count), the clock's counts (the song must fit),
# frames of rest before it, quiet, drums, what it is for
SONGS = [
    ('SONG_WESTMINSTER', 'westminster.tmt', 2, 150, 0, False, None,
     'a shift starts (GM_INSTRUCT)'),
    ('SONG_YUUYAKE', 'yuuyake_koyake.tmt', 2, 255, 0, False, None,
     'a shift ends (GM_SHIFT_OVER)'),
    ('SONG_LANTERN', 'lantern_street.tmt', 1, 4 * 254, 20, True, TITLE_DRUMS,
     'the title (GM_TITLE), with drums'),
]

# TIAMAT's default envelope (env=0), a level each frame at stretch 1: its
# held steps last 2^s frames for a note of 10 * 2^s frames or more. Scaled to
# a top of 10, to sit level with the effects; quiet, 8, under the drums
ENV_LEVELS = [5, 10, 15, 15, 15, 12, 12, 12, 8, 7, 6, 5, 4, 3, 2, 1]
SONG_ENV = [round(v * 10 / 15) for v in ENV_LEVELS] + [round(v * 8 / 15) for v in ENV_LEVELS]
ENV_LEN = len(ENV_LEVELS)
SHIFT_MAX = 3

PURE, PURE3 = 4, 12
NOTE_NAMES = {'c': 0, 'd': 2, 'e': 4, 'f': 5, 'g': 7, 'a': 9, 'b': 11}

# the preview: overscan's write (audio_tick, near line 240) is frame sample
# 0; the kernel's is this many lines on (the harness's timings): the text
# kernel's at its first text line's setup line (line 90), the title's
# after its fourth row's gap
MID_LINES = {2: 112, 1: 134}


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
            starts.append((int(m.group(1)), 0 if name.strip('~-') == '' else note_number(name)))
        m = re.match(r'(\d+): END', line)
        if m:
            end = int(m.group(1))
    if end is None:
        sys.exit('%s: no END in %d frames' % (path, frames))
    return starts, end


def load():
    """Each song as a dict (name, unit, counts, what, events [(length in counts,
    shift, note)], quiet, drums), and the pitches: [(note number, control, AUDF,
    eighths)], index 1 on."""
    tables = tiuna()
    songs, notes = [], set()
    for name, src, unit, fits, rest, quiet, drums, what in SONGS:
        starts, end = tiamat_notes(os.path.join(ROOT, 'assets', 'songs', src))
        if rest:
            starts = [(-rest, 0)] + starts
        events = []
        # on the clock: each start rounded down to a count (TIAMAT's weights
        # can split a step on odd frames)
        starts = [(at - at % unit, n) for at, n in starts]
        end -= end % unit
        for (at, n), (nxt, _) in zip(starts, starts[1:] + [(end, 0)]):
            frames = nxt - at
            if frames <= 0:
                sys.exit('%s: two notes in a count at frame %d' % (name, at))
            s = max(0, int(math.log2(frames / 10))) if frames >= 10 else 0
            shift = min(SHIFT_MAX, max(0, s - int(math.log2(unit))))
            length = frames // unit
            while length > 255:                 # past a byte: the note, then rests
                events.append((255, shift, n))
                length -= 255
                n = 0
            events.append((length, shift, n))
            if n:
                notes.add(n)
        bars = None
        if drums:                               # the title's: a walk from each bar's first event
            bars, at, edge = [], 0, drum_len(drums[0])
            for k, (ln, _, _) in enumerate(events):
                if at == edge:
                    bars.append(2 * k)
                    edge += DRUM_BAR
                elif at > edge:
                    sys.exit('%s: a note across bar %d' % (name, len(bars)))
                at += ln
            while len(bars) < len(drums) - 1:  # past its end: the end
                bars.append(2 * len(events))
            if 2 * len(events) > 255:
                sys.exit('%s: too long for the bars\' walk' % name)
        if len(events) > 127:
            sys.exit('%s: %d events, the player walks 127' % (name, len(events)))
        counts = sum(e[0] for e in events)
        if drums:
            counts = max(counts, sum(drum_len(p) for p in drums) // unit)
            if drum_len(drums[0]) % DRUM_COUNT or any(drum_len(p) != DRUM_BAR for p in drums[1:-1]) \
                    or drum_len(drums[-1]) > DRUM_BAR:
                sys.exit('%s: the drums\' intro must be whole counts, their bars %d frames'
                         % (name, DRUM_BAR))
            effects = {nm: (rate, fr) for nm, rate, fr in sfx.EFFECTS}
            for p in drums:
                for _, nm in DRUM_PATTERNS[p]:
                    if effects[nm][0] != 1:
                        sys.exit('%s: a drum, not a frame a table frame' % nm)
        if counts > fits:
            sys.exit('%s: %d counts, its clock has %d' % (name, counts, fits))
        songs.append(dict(name=name, unit=unit, counts=counts, what=what, events=events,
                          quiet=quiet, drums=drums, bars=bars))
    pitches = [(n,) + tune(n, tables) for n in sorted(notes)]
    if len(pitches) > 31:
        sys.exit('more than 31 pitches')
    return songs, pitches


def drum_len(pattern):
    return sum(ln for ln, _ in DRUM_PATTERNS[pattern])


def note_byte(shift, quiet, pitch):
    return (shift << 6) | (quiet << 5) | pitch


def emit(out):
    songs, pitches = load()
    index = {p[0]: i + 1 for i, p in enumerate(pitches)}
    out.write('; generated by scripts/songs.py, do not edit\n')
    out.write('; the songs (channel 0), from assets/songs/: each event is its length\n')
    out.write('; in the clock\'s counts (0: the end), then shift << 6 | quiet << 5 |\n')
    out.write('; pitch (0: a rest). Drums (channel 1): patterns of (length in frames,\n')
    out.write('; SFX_* + 1) events, by bar\n\n')
    for i, sg in enumerate(songs):
        out.write('%s = $%02x ; %s: %d counts of %d frames (%.2f s)\n'
                  % (sg['name'], 0x80 | i, sg['what'], sg['counts'], sg['unit'],
                     sg['counts'] * sg['unit'] / 59.94))
        out.write('%s_COUNTS = %d\n' % (sg['name'], sg['counts']))
    for sg in songs:
        out.write('\n%s_DATA\n' % sg['name'])
        ev = sg['events']
        for k in range(0, len(ev), 8):
            out.write('    byte %s\n' % ', '.join(
                '%d, $%02x' % (ln, note_byte(s, sg['quiet'], index[n] if n else 0))
                for ln, s, n in ev[k:k + 8]))
        out.write('    byte 0\n')
        if sg['drums']:
            names = list(DRUM_PATTERNS)
            dr = sg['drums']
            out.write('; its drums: the intro\'s counts, then each bar\'s pattern\n')
            out.write('DRUM_INTRO_COUNTS = %d\n' % (drum_len(dr[0]) // DRUM_COUNT))
            out.write('DRUM_INTRO_PAT = %d\n' % (names.index(dr[0]) + 1))
            out.write('DRUM_BAR_COUNTS = %d\n' % (DRUM_BAR // DRUM_COUNT))
            out.write('DRUM_BARS_N = %d\n' % (len(dr) - 1))
            out.write('DRUM_BARS\n    byte %s\n' % ', '.join('%d' % (names.index(p) + 1)
                                                         for p in dr[1:]))
            out.write('; and by bar, its melody\'s first event (its offset)\n')
            out.write('%s_BARS\n    byte %s\n' % (sg['name'], ', '.join('%d' % b for b in sg['bars'])))
    out.write('\n; by song (its number & $7f)\n')
    out.write('SONG_LO\n    byte %s\n' % ', '.join('<%s_DATA' % sg['name'] for sg in songs))
    out.write('SONG_HI\n    byte %s\n' % ', '.join('>%s_DATA' % sg['name'] for sg in songs))
    out.write('\n; the drum patterns (1 on): %s\n' % ', '.join(DRUM_PATTERNS))
    for name, events in DRUM_PATTERNS.items():
        out.write('DRUM_%s\n    byte %s, 0\n' % (name, ', '.join('%d, %s + 1' % e for e in events)))
    out.write('DRUM_PAT_LO = . - 1\n    byte %s\n' % ', '.join('<DRUM_%s' % n for n in DRUM_PATTERNS))
    out.write('DRUM_PAT_HI = . - 1\n    byte %s\n' % ', '.join('>DRUM_%s' % n for n in DRUM_PATTERNS))
    out.write('\n; by pitch (1 on): control, AUDF, the ring tuning\'s eighths\n')
    names = ['%s (%+.0f cents)' % (pname(n), cents(freq(c, f, q), n)) for n, c, f, q in pitches]
    for k in range(0, len(names), 6):
        out.write('; %s\n' % ', '.join(names[k:k + 6]))
    out.write('SONG_PITCH_C = . - 1\n    byte %s\n' % ', '.join('%d' % p[1] for p in pitches))
    out.write('SONG_PITCH_F = . - 1\n    byte %s\n' % ', '.join('%d' % p[2] for p in pitches))
    out.write('SONG_PITCH_Q = . - 1\n    byte %s\n' % ', '.join('%d' % p[3] for p in pitches))
    out.write('\n; the envelope: volume by counts since the note began, >> its shift;\n')
    out.write('; quiet notes\' from SONG_ENV_LEN on\n')
    out.write('SONG_ENV_LEN = %d\n' % ENV_LEN)
    out.write('SONG_ENV\n')
    for k in range(0, len(SONG_ENV), ENV_LEN):
        out.write('    byte %s\n' % ', '.join('%d' % v for v in SONG_ENV[k:k + ENV_LEN]))
    out.write('\n; the ring tuning: by eighths, bit u carries at update u\n')
    out.write('RING_BITS\n    byte %s\n' % ', '.join('%%%s' % format(ring_bits(q), '08b')
                                                  for q in range(8)))


def freq(c, f, q):
    d = 6 if c == PURE3 else 2
    return tia_sound.RATE / (d * (f + 1 + q / 8))


def pname(n):
    m = n + 23
    return ['c', 'c#', 'd', 'd#', 'e', 'f', 'f#', 'g', 'g#', 'a', 'a#', 'b'][m % 12] + str(m // 12 - 1)


def play(sg, pitches, frames):
    """The game's player, frame by frame: channel 0 [(AUDV, AUDC, AUDF, AUDF
    mid-screen) or None] and channel 1 [(AUDV, AUDC, AUDF) or None]."""
    index = {p[0]: i + 1 for i, p in enumerate(pitches)}
    table = [None] + pitches
    effects = {name: fr for name, rate, fr in sfx.EFFECTS}
    ch0, ch1 = [], []
    for fr in range(frames):
        t = fr // sg['unit']
        for ln, s, n in sg['events']:
            if t < ln:
                break
            t -= ln
        else:
            n = 0
        e = t >> s if n else ENV_LEN
        if e >= ENV_LEN or not SONG_ENV[e + ENV_LEN * sg['quiet']]:
            ch0.append(None)
        else:
            _, c, f, q = table[index[n]]
            u = 2 * (fr & 3)
            bits = ring_bits(q)
            ch0.append((SONG_ENV[e + ENV_LEN * sg['quiet']], c, f + (bits >> u & 1),
                        f + (bits >> (u + 1) & 1)))
        hit = None
        if sg['drums']:
            t = fr
            for p in sg['drums']:
                if t < drum_len(p):
                    for ln, name in DRUM_PATTERNS[p]:
                        if t < ln:
                            if t < len(effects[name]):
                                hit = effects[name][t]
                            break
                        t -= ln
                    break
                t -= drum_len(p)
        ch1.append(hit if hit and hit[0] else None)
    return ch0, ch1


def render(ch0, ch1, mid):
    a, b = tia_sound.Channel(), tia_sound.Channel()
    samples, dc = bytearray(), 0.0
    for f0, f1 in zip(ch0, ch1):
        for i in range(tia_sound.SAMPLES_PER_FRAME):
            if i in (0, mid):
                if f0:
                    a.set(f0[0], f0[1], f0[2] if i == 0 else f0[3])
                else:
                    a.set(0, 0, 0)
            if i == 0:
                b.set(*(f1 or (0, 0, 0)))
            x = a.tick() + b.tick()
            dc += (x - dc) * 0.002
            samples.append(max(0, min(255, int(128 + (x - dc) * 8))))
    return bytes(samples)


def wavs(path):
    os.makedirs(path, exist_ok=True)
    songs, pitches = load()
    for sg in songs:
        ch0, ch1 = play(sg, pitches, sg['counts'] * sg['unit'] + 30)
        tia_sound.write_wav(os.path.join(path, sg['name'].lower() + '.wav'),
                            render(ch0, ch1, 2 * MID_LINES[sg['unit']]))


def main():
    if '--wav' in sys.argv:
        wavs(sys.argv[sys.argv.index('--wav') + 1])
    elif '--list' in sys.argv:
        songs, pitches = load()
        for sg in songs:
            print('%-18s %4d frames (%.2f s)  %3d bytes  %s' % (
                sg['name'], sg['counts'] * sg['unit'], sg['counts'] * sg['unit'] / 59.94,
                2 * len(sg['events']) + 1 + (2 * len(sg['drums']) + 1 if sg['drums'] else 0),
                sg['what']))
        for n, c, f, q in pitches:
            print('  %-4s control %2d, AUDF %2d + %d/8: %+.1f cents' % (
                pname(n), c, f, q, cents(freq(c, f, q), n)))
    else:
        emit(sys.stdout)


if __name__ == '__main__':
    main()
