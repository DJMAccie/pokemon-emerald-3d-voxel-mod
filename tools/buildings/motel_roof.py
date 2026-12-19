#!/usr/bin/env python3
"""Cove Lily Motel (Lilycove City): the baked model was a flat box with a lid, and roof planks painted its side and back walls.
Rebuild all of it behind the facade: a stepped gable roof on the centre block, the same roof 16 px lower on both wings, and side
and back walls painted from the ground-floor art. The facade (south quads at z 0) stays, cut to the new wall tops.
A new quad reads the art by position and never the grass corners (px<17 or px>78 above row 16). Safe to run twice."""
SRC='mod/data/buildings/b045_lilycovecity_covelilymotel.lua'
NOTE='gable roof and side and back walls rebuilt by tools/buildings/motel_roof.py'
D=64                         # depth of the footprint in px
X0,XA,XB,X1=1,17,79,95       # west wing | centre block | east wing
WING,MID=29,45               # wall tops; the wing art is the centre art 16 rows lower
GOLD,TRIM,SLATE=(72,20),(76,20),(40,44)

def roof(t):                 # cell t lies t px behind the facade: rise above the wall top, art row on the centre block
    if t<24: return (t+1)*10//24,34-t*20//24           # front planks, rows 34..15
    if t<30: return 11,38-t                             # ridge beam, rows 14..9
    s=t-30;return 10-(s+1)*14//34,16+s*18//34           # back slope: the front planks once more, rows 16..33
def wall(x): return MID if XA<=x<XB else WING
def lift(x): return 0 if XA<=x<XB else 16
def plank(x): return 80 if x==XB else x                 # px 79 holds the shadow that the centre block casts on the east wing
def floor(u,h): return min(max(u,2),93),79-h            # ground-floor art; the wall itself is px 2..93
def back(x,h):
    if h<24: return floor(x if x<16 or x>=48 else 95-x,h)  # the east half of the front, mirrored: no door at the back
    if h<29: return 40,79-h                             # band and eave line, the same in every column
    if h<31: return SLATE
    return x,76-h                                       # upper floor of the centre: slate, window strip, slate (rows 45..36)
def side(t,h,top):           # outer wall of a wing
    if h>=WING: return TRIM if h==top-1 else GOLD       # gable
    if h>=24: return 40,79-h
    if t<8: return floor(80+t,h)                        # corner pillar
    if t>=D-8: return floor(80+D-1-t,h)
    return floor((48 if t//8 in (2,5) else 56)+t%8,h)   # panels, with a window in the second and the fifth
def upper(h,top):            # side of the centre block above a wing roof
    if h>=MID: return TRIM if h==top-1 else GOLD
    return (40,79-h) if h>=34 else SLATE

s=open(SRC).read()
a=s.index('quads={')+7;b=s.index('}',a)
n=[int(float(v)) for v in s[a:b].split(',') if v.strip()]
W={}                         # (face, plane, plane 2, row) -> {position along the run: texel}
def put(f,p,p2,row,at,tex): W.setdefault((f,p,p2,row),{})[at]=tex

front={}
for i in range(0,len(n),10):
    q=n[i:i+10]
    if q[0]==1 and q[5]==0:
        for x in range(q[1],q[2]):
            for h in range(q[3],q[4]): front[x,h]=(q[7],q[8])
for h in range(28): front[X0,h]=floor(X0,h);front[X1-1,h]=floor(X1-1,h)  # both end columns were grass and shadow
for (x,h),tex in front.items():
    if X0<=x<X1 and h<wall(x): put(1,0,0,h,x,tex)

for x in range(X0,X1):
    w,dy,px=wall(x),lift(x),plank(x)
    for t in range(D):
        dh,py=roof(t);put(3,w+dh,-t-1,0,x,(px,py+dy))
        if t+1<D:
            eh,ey=roof(t+1)
            for h in range(w+dh,w+eh): put(1,-t-1,0,h,x,(px,ey+dy))   # riser of the front slope
            for h in range(w+eh,w+dh): put(2,-t-1,0,h,x,(px,py+dy))   # riser of the back slope
    for h in range(w+roof(D-1)[0]): put(2,-D,0,h,x,back(x,h))
for t in range(D):
    dh=roof(t)[0]
    for h in range(WING+dh):
        put(5,X0,0,h,-t-1,side(t,h,WING+dh));put(4,X1,0,h,-t-1,side(t,h,WING+dh))
    for h in range(WING+dh,MID+dh):
        put(5,XA,0,h,-t-1,upper(h,MID+dh));put(4,XB,0,h,-t-1,upper(h,MID+dh))

out=[]
for (f,p,p2,row),cells in sorted(W.items()):
    at=sorted(cells);i=0
    while i<len(at):
        j=i
        while j+1<len(at) and at[j+1]==at[j]+1 and cells[at[j+1]]==cells[at[i]]: j+=1
        px,py=cells[at[i]]
        assert 0<=px<96 and 0<=py<80 and not (py<16 and not XA<=px<XB),(f,p,row,px,py)
        if f==3: out+=[3,at[i],at[j]+1,p,p,p2,p2+1,px,py,0]
        elif f<3: out+=[f,at[i],at[j]+1,row,row+1,p,p,px,py,0]
        else: out+=[f,p,p,row,row+1,at[i],at[j]+1,px,py,0]
        i=j+1
head=s[:a]
if NOTE not in head:
    line=head[:head.index('\n')]
    head=line[:line.index('(geometry only)')+15]+'; '+NOTE+head[len(line):]
rows=[','.join(map(str,out[i:i+60])) for i in range(0,len(out),60)]
open(SRC,'w').write(head+'\n '+',\n  '.join(rows)+s[b:])
print(len(out)//10,'quads')
