"""Check trace.py's output for the turn gate and movement.

    python3 trace_turns.py TRACE.out [TRACE.out ...]

Per file: frames not 262 lines; player turns taken (white flash) and
refused (red); frames the board moved mid turn; turning frames outside the
rotated kernels' window; play frames whose tint disagrees with the turn
range; taken turns that didn't cost TURN_UNITS (a line: 4 units).
"""
import os, sys
from collections import Counter
for f in sys.argv[1:]:
    R=[list(map(float,l.split())) for l in open(f) if l[0].isdigit()]
    R=[[int(x) for x in r] for r in R]
    bad_lines=[r[0] for r in R[3:] if r[2]!=262]
    ok=no=drop=0; moved_in_turn=0; out_window=0; tint_bad=0; flash_ok=[]; pat=Counter(); drain_bad=0
    for a,b in zip(R,R[1:]):
        i,mode,_,lvl,t,x,y,rot,rd,hue,pl,ph,col,tank,st,fi=b
        _,amode,_,_,at,ax,ay,arot,ard,ahue,apl,aph,acol,atank,_,_=a
        if mode==0 and amode==0:
            turning = arot or ard
            if turning and (rot or rd) and (x,y)!=(ax,ay): moved_in_turn+=1
            if (rot or rd) and not (-25<=x<=13 and -3<=y<=4): out_window+=1
            inr = abs(ax)<=12 and abs(ay)<=3
            if (col==0x0f or col==0x0e) != (abs(x)<=12 and abs(y)<=3): tint_bad+=1
            if ph==40 and pl==0x0e and aph!=40 or (pl==0x0e and apl!=0x0e and ph==40):
                if hue==0: ok+=1; pat[lvl]+=1; drain_bad += (tank - atank != 4 and tank < 144)
                elif hue in (0x40,0x60): no+=1
    print(f, 'frames',len(R),'non-262',bad_lines[:5],len(bad_lines),'| taken',ok,'refused',no,'| moved mid turn',moved_in_turn,'outside window',out_window,'tint mismatches',tint_bad,'drain off',drain_bad,'taken by pattern',dict(pat))
