"""A TIA sound model, for previewing the game's sounds without Stella.

Each channel's frequency divider runs on the audio clock, two ticks a
scanline (NTSC: 262 lines at 59.94 frames a second, about 31,440 Hz). On
each divided tick the channel's control (AUDC) picks what its output does,
as in Ron Fries's TIASound, which Stella's sound grew from:

    0, 11   set high (silence)        8      9-bit poly (white noise)
    1       4-bit poly                6, 10  div 31 (a low, hollow square)
    2       div 15 -> 4-bit poly      7, 9   5-bit poly -> div 2
    3       5-bit poly -> 4-bit poly  12, 13 pure, the clock / 3 (lower)
    4, 5    pure tone (div 2)         14     div 93 -> pure
                                      15     5-bit poly -> pure, clock / 3

render(frames) takes a list of frames, each (c0, c1): a channel's
(volume, control, frequency) or None, and returns 8-bit unsigned samples.
write_wav(path, samples) writes them.
"""
import struct

SAMPLES_PER_FRAME = 2 * 262
RATE = round(SAMPLES_PER_FRAME * 59.94)     # 31,405 Hz


def lfsr(bits, taps):
    """A maximal-length shift register's output bits, one period."""
    state = (1 << bits) - 1
    out = []
    for _ in range((1 << bits) - 1):
        out.append(state & 1)
        fb = 0
        for t in taps:
            fb ^= (state >> t) & 1
        state = (state >> 1) | (fb << (bits - 1))
    return out


BIT4 = lfsr(4, (0, 1))
BIT5 = lfsr(5, (0, 2))
BIT9 = lfsr(9, (0, 4))
DIV31 = [1 if i in (0, 18) else 0 for i in range(31)]


class Channel:
    def __init__(self):
        self.ctrl = self.freq = self.vol = 0
        self.count = 1
        self.p4 = self.p5 = self.p9 = 0
        self.out = 0

    def set(self, vol, ctrl, freq):
        self.vol, self.ctrl, self.freq = vol & 15, ctrl & 15, freq & 31

    def tick(self):
        c = self.ctrl
        if c in (0, 11):
            return self.vol                 # set high: a constant, silence
        self.count -= 1
        if self.count > 0:
            return self.out
        self.count = (self.freq + 1) * (3 if c & 0x0c == 0x0c else 1)
        self.p5 = (self.p5 + 1) % 31
        if (c & 0x02) == 0 or ((c & 0x01) == 0 and DIV31[self.p5]) or \
                ((c & 0x01) == 1 and BIT5[self.p5]):
            if c & 0x04:                    # pure: toggle
                self.out = 0 if self.out else self.vol
            elif c & 0x08:
                if c == 8:                  # 9-bit poly
                    self.p9 = (self.p9 + 1) % 511
                    self.out = self.vol if BIT9[self.p9] else 0
                else:                       # 5-bit poly
                    self.out = self.vol if BIT5[self.p5] else 0
            else:                           # 4-bit poly
                self.p4 = (self.p4 + 1) % 15
                self.out = self.vol if BIT4[self.p4] else 0
        return self.out


def render(frames):
    ch = [Channel(), Channel()]
    samples = bytearray()
    dc = 0.0
    for fr in frames:
        for k in (0, 1):
            v = fr[k] if k < len(fr) else None
            if v:
                ch[k].set(*v)
            else:
                ch[k].set(0, 0, 0)
        for _ in range(SAMPLES_PER_FRAME):
            s = ch[0].tick() + ch[1].tick()     # 0-30
            dc += (s - dc) * 0.002              # a TV's speaker passes no DC
            samples.append(max(0, min(255, int(128 + (s - dc) * 8))))
    return bytes(samples)


def write_wav(path, samples, rate=RATE):
    with open(path, 'wb') as f:
        f.write(b'RIFF' + struct.pack('<I', 36 + len(samples)) + b'WAVE')
        f.write(b'fmt ' + struct.pack('<IHHIIHH', 16, 1, 1, rate, rate, 1, 8))
        f.write(b'data' + struct.pack('<I', len(samples)) + samples)
