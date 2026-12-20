# Heights for Mirage Island (Route 130, layout 46), drawn from the tile ids: grass top at 4 courses (the stairs are four
# tiles long), one course per rock tile down to the beach, the blocked strip behind the plateau holds the north terraces.
# usage: mirage_island.py <grid.tsv: 'tag<TAB>y<TAB>mid/coll/elev ...' per row>  ->  claude_heightmaps/EM_ROUTE130_MIRAGE.json
import collections,json,sys,os
D=os.path.dirname(os.path.abspath(__file__))+'/claude_heightmaps/'
G=[[tuple(map(int,c.split('/'))) for c in r.split('\t')[2].split()] for r in open(sys.argv[1])]
j=json.load(open(D+'EM_ROUTE130.json'));W,H,TOP=j['width'],j['height'],4
N4=((1,0),(-1,0),(0,1),(0,-1))
def flood(s,ok):
    S={s};q=[s]
    while q:
        x,y=q.pop()
        for a,b in N4:
            n=(x+a,y+b)
            if n not in S and 0<=n[0]<W and 0<=n[1]<H and ok(n):S.add(n);q.append(n)
    return S
mid=lambda p:G[p[1]][p[0]][0]
TREE={0x0C6,0x016,0x00E};STAIR=0x204
isl=flood((40,10),lambda p:mid(p)!=0x170 and not 0x150<=mid(p)<=0x159) # 150-159: the loose stones in the sea keep their own heights
rock=lambda p:G[p[1]][p[0]][1]==7 and mid(p) not in TREE and mid(p)!=0x10C
top=flood((40,10),lambda p:p in isl and not rock(p) and mid(p)!=STAIR)
faces={p for p in isl if rock(p)}
low={p for p in isl if p not in top and p not in faces and mid(p)!=STAIR}
def around(x,y):return [(x-1,y-1),(x,y-1),(x-1,y),(x,y)]
V={};q=collections.deque()
vs={(x+a,y+b) for x,y in faces for a in(0,1) for b in(0,1)}
for v in vs:
    if any(p not in isl or p in low for p in around(*v)):V[v]=0;q.append(v)
while q:
    x,y=q.popleft()
    for a in(-1,0,1):
        for b in(-1,0,1):
            n=(x+a,y+b)
            if n in vs and n not in V:V[n]=min(TOP,V[x,y]+1);q.append(n)
for v in vs:
    if any(p in top for p in around(*v)):V[v]=TOP
def put(p,t,h,r):
    x,y=p;j['type'][y][x]=t;j['height_map'][y][x]=h;j['ramp'][y][x]=r;j['source'][y][x]='checked'
DIR={(1,1,0,0):'N',(0,0,1,1):'S',(0,1,1,0):'E',(1,0,0,1):'W',(1,0,0,0):'NW',(0,1,0,0):'NE',(0,0,1,0):'SE',(0,0,0,1):'SW',
 (1,1,0,1):'NW',(1,1,1,0):'NE',(0,1,1,1):'SE',(1,0,1,1):'SW'}
for p in isl:
    x,y=p;wet=G[y][x][1]==41
    if p in top:put(p,'flat',TOP,None)
    elif p in low:put(p,'water' if wet else 'flat',0,None)
    elif mid(p)==STAIR:put(p,'stairs',21.5-y,[21-y,22-y,'N'])
    else:
        c=[V[x,y],V[x+1,y],V[x+1,y+1],V[x,y+1]];lo,hi=min(c),max(c)
        d=DIR.get(tuple(int(v==hi) for v in c)) if hi-lo==1 else None
        if d:put(p,'ramp',(lo+hi)/2,[lo,hi,d])
        else:put(p,'flat',lo if hi==lo else max(1,round(sum(c)/4)),None)
# The high back of the island hides one row of blocked water. Keep all surfable sea at zero.
for y in range(H):
    for x in range(W):
        if mid((x,y))!=0x170:continue
        if G[y][x][1]==7 and (x,y+1) in isl:
            # At the two short headlands the stone corner already makes the slope.
            put((x,y),'flat',TOP if y==1 else 0,None)
        elif G[y][x][1]==41:put((x,y),'water',0,None)
j['name']='EM_ROUTE130_MIRAGE';j['user_marks']=[];j['warnings']=[];j['author']='mirage_island.py'
json.dump(j,open(D+'EM_ROUTE130_MIRAGE.json','w'),separators=(',',':'))
for y in range(0,31):print('%2d'%y,' '.join((lambda t,h,r:'  . ' if (x,y) not in isl else '%-4s'%(h if not r else f'{r[0]}{r[2]}'))(j['type'][y][x],j['height_map'][y][x],j['ramp'][y][x]) for x in range(24,60)))
