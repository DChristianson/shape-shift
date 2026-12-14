"""Branches crossing a page in the tank and track copies (TANK_TAIL).

    python3 tank_pages.py [LST [SYM]]     (default roms/shape-shooter_NTSC.*)

A branch that crosses a page takes a cycle more, and the tank's and track's
lines have none to spare. For each copy (bank 6's tank_play, bank 4's
tank_chrome and tank_pour) prints its branches that cross, and the
smallest padding before it (TANK_PLAY_PAD, TANK_CHROME_PAD, TANK_POUR_PAD
in shape-shooter.asm) that would leave none. Exits 1 if any crosses, but
for the branches in SLACK: they're on the track's lines 220 and 221, which
end 8+ cycles before their WSYNC is due, so a crossing's cycle is harmless.
"""
SLACK = {'.dry_1', '.color_1', '.dry_2', '.color_2', '.dry_3', '.color_3'}
import re, sys
lst = sys.argv[1] if len(sys.argv) > 1 else 'roms/shape-shooter_NTSC.lst'
symf = sys.argv[2] if len(sys.argv) > 2 else 'roms/shape-shooter_NTSC.sym'
sym = {}
for l in open(symf):
    p = l.split()
    try: sym[p[0]] = int(p[1], 16)
    except (IndexError, ValueError): pass
rows = []
for l in open(lst, errors='replace'):
    m = re.match(r'\s*\d+\s+([0-9a-f]{4})\s+(.*)', l)
    if m: rows.append((int(m.group(1), 16), m.group(2)))
def branches(lo, hi):
    out = []
    for a, t in rows:
        if not (lo <= a < hi): continue
        m = re.match(r'([0-9a-f]{2}) ([0-9a-f]{2})\s+(b(?:cc|cs|eq|ne|mi|pl|vc|vs))\s+(\S+)', t.strip())
        if not m: continue
        off = int(m.group(2), 16); off = off - 256 if off > 127 else off
        out.append((a + 2, a + 2 + off, m.group(3) + ' ' + m.group(4), a))
    return out
def org(label, bank): return 0x8000 + bank * 0x1000 + (sym[label] & 0xfff)
bad = 0
for name, bank, end, pad in (('tank_play', 6, 'TANK_SHIP_GFX', 'TANK_PLAY_PAD'),
                             ('tank_chrome', 4, 'tank_pour', 'TANK_CHROME_PAD'),
                             ('tank_pour', 4, 'POUR_SHIP_GFX', 'TANK_POUR_PAD')):
    lo = org(name, bank)
    hi = org(end, bank) if end in sym and org(end, bank) > lo else lo + 700
    br = branches(lo, hi)
    cross = [b for b in br if (b[0] >> 8) != (b[1] >> 8)]
    ok = [b for b in cross if b[2].split()[1] in SLACK]
    need = next(d for d in range(256) if all(((n + d) >> 8) == ((t + d) >> 8) for n, t, _, _ in br))
    print('%-12s %2d branches, %d cross%s' % (name, len(br), len(cross), '' if not cross else
          ': ' + ', '.join('%s at %04x' % (b[2], b[3]) for b in cross) + ' (%s + %d would clear them)' % (pad, need)))
    if ok: print('%-12s (%s: on a line with slack, allowed)' % ('', ', '.join(b[2] for b in ok)))
    bad += len(cross) - len(ok)
sys.exit(1 if bad else 0)
