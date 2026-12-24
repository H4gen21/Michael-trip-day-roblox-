"""Finds the openings in the dividers where traffic can make a U-turn and writes them to src/shared/UTurns.lua.
python3 map/builder/uturns.py [places/world.rbxlx]     run it after every world build, then refresh_scripts.py and the checks

An opening counts when it is a gap of 7 m or more between two dividers, paved, not at a traffic light, with a road on each side
that goes the other way. Each turn is then moved until it stays clear of the dividers; an opening without room is left out.
The hand-made lines at the end of UTurns.lua (those with share = ...) are kept as they are."""
import math,os,re,sys
import lxml.etree as ET,numpy as np,shapely
from collections import Counter
from shapely.geometry import LineString,Point
HERE=os.path.dirname(os.path.abspath(__file__));OUT=HERE+'/../../src/shared/UTurns.lua'
M=1/.28  # studs in a metre
DIVIDERS={('12895422','816'),('5798466','1280')}  # colour and material of the kerb and the fence between the carriageways
CLEAR=1.12  # metres from the middle of a turning vehicle to the divider

def modules(f):
    out={}
    def walk(i,path):
        P=i.find('Properties');n=next((c.text for c in P if c.get('name')=='Name'),'')
        if i.get('class')=='ModuleScript': out[path+n]=next(c.text for c in P if c.get('name')=='Source')
        for c in i.findall('Item'): walk(c,path+n+'/')
    for i in ET.parse(f,ET.XMLParser(huge_tree=True)).getroot().findall('Item'): walk(i,'')
    return out

def box(p):
    ux,uz=math.cos(p[7]),-math.sin(p[7]);hx,hz=p[4]/2,p[6]/2
    return shapely.Polygon([(p[1]+s*ux*hx-t*uz*hz,-(p[3]+s*uz*hx+t*ux*hz)) for s,t in((1,1),(1,-1),(-1,-1),(-1,1))])

mods=modules(sys.argv[1] if len(sys.argv)>1 else HERE+'/../../places/world.rbxlx')
looks=re.findall(r'\n\t\{ "(\w)", (\d+), (\d+), ([\d.]+), (\w+), (\w+) \}',mods['ReplicatedStorage/Scenery'])
parts=[(int(q[0]),*map(float,q[1:8])) for k,v in mods.items() if '/Scenery/Part' in k for q in map(str.split,v.split('\n')) if len(q)>=8 and q[0].isdigit()]
look=lambda p:looks[p[0]-1]
divider=[box(p) for p in parts if look(p)[4]=='true' and look(p)[0]=='B' and look(p)[1:3] in DIVIDERS];dtree=shapely.STRtree(divider)
flat=[p for p in parts if look(p)[0]=='B' and p[5]<3 and min(p[4],p[6])>3];ftree=shapely.STRtree([box(p) for p in flat])
colours=lambda x,y:{look(flat[k])[1] for k in ftree.query(Point(x,y),predicate='intersects')}
assert divider,'no dividers found: did their colour or material change?'

# the ways of the rides; y is north, so -z
paths={}
for k,v in mods.items():
    q=re.fullmatch(r'ReplicatedStorage/RouteData/Path(\d+)',k)
    if not q: continue
    head=v[:v.index('points')]
    if 'ride = true' not in head: continue
    pts=[(float(a),-float(b),float(h),t=='true') for a,b,h,t in re.findall(r'x = ([-\d.]+), y = [-\d.]+, z = ([-\d.]+), hw = ([\d.]+), two = (\w+)',v)]
    paths[int(q[1])]=dict(line=LineString([p[:2] for p in pts]),pts=pts,stops=[float(x) for x in re.findall(r's = ([\d.]+)',head)],cum=np.r_[0,np.cumsum([math.dist(a[:2],b[:2]) for a,b in zip(pts,pts[1:])])])
o_=re.search(r'Origin = \{ x = ([-\d.]+), z = ([-\d.]+) \}',mods['ReplicatedStorage/RouteData']);X0,Y0=(float(o_[1]),-float(o_[2])) if o_ else paths[1]['pts'][0][:2]
at=lambda A,s:A['pts'][min(max(np.searchsorted(A['cum'],s,side='right')-1,0),len(A['pts'])-1)]
def frame(A,s,d=9):
    L=A['line'];p,a,b=(L.interpolate(min(max(t,0),L.length)) for t in(s,s-d,s+d));n=math.dist((a.x,a.y),(b.x,b.y)) or 1
    return p.x,p.y,(b.x-a.x)/n,(b.y-a.y)/n
def to_divider(x,y,rx,ry,far):  # how far the first divider is that way
    ray=LineString([(x+rx*.5,y+ry*.5),(x+rx*far*M,y+ry*far*M)])
    return min((Point(x,y).distance(divider[j].intersection(ray)) for j in dtree.query(ray,predicate='intersects')),default=1e9)/M,ray

def gaps():
    """Every stretch with a road going the other way on the right and no divider between, with a divider before and after it"""
    out=[]
    for i,A in paths.items():
        state='';info=[]
        for k in range(int(A['line'].length/M)):
            s=k*M;c='N';found=None
            if not at(A,s)[3]:
                x,y,tx,ty=frame(A,s,3);d,ray=to_divider(x,y,ty,-tx,38);best=None
                for j,B in paths.items():
                    X=B['line'].intersection(ray)
                    for q in getattr(X,'geoms',[X]):
                        if q.geom_type!='Point': continue
                        sb=B['line'].project(q);_,_,ux,uy=frame(B,sb,3)
                        if ux*tx+uy*ty<-.9 and not at(B,sb)[3]:
                            e=math.dist((x,y),(q.x,q.y))/M
                            if best is None or e<best[0]-.5: best=(e,j,sb)
                if best and best[0]>4: c='D' if d<best[0] else 'G';found=(*best,x,y,ty,-tx)
            state+=c;info.append(found)
        for g in re.finditer('G+',state):
            a,b=g.span()
            if b-a>=7 and 'D' in state[max(a-4,0):a] and 'D' in state[b:b+4]: out.append((A,(a+b)/2*M,b-a,info[(a+b)//2]))
    return out

def openings():
    seen=Counter()
    for i in sorted(paths)[:2]:
        for s in range(0,25000,37): p=paths[i]['line'].interpolate(s*M);seen.update(colours(p.x,p.y))
    tar={k for k,_ in seen.most_common(2)};out=[]
    for A,mid,n,(d,j,sb,x,y,rx,ry) in gaps():
        if not 7.8<=d<=26: continue
        if min([abs(q-mid) for q in A['stops']]+[abs(q-sb) for q in paths[j]['stops']]+[1e9])<35*M: continue  # at a light
        cx,cy=x+rx*d/2*M,y+ry*d/2*M
        if any(math.dist((cx,cy),o[:2])<14*M for o in out): continue
        if sum(bool(tar&colours(x+rx*t*M,y+ry*t*M)) for t in np.linspace(1,d-1,9))<8: continue
        out.append((cx,cy,n))
    return out

def sides(x,y):
    """The two carriageways beside a spot: the nearest pair of ways in opposite directions that both have it on their right"""
    near=[];P=Point(x,y)
    for A in paths.values():
        loc=A['line'].intersection(P.buffer(16*M))
        for g in getattr(loc,'geoms',[loc]):
            if g.is_empty: continue
            q=g.interpolate(g.project(P));s=A['line'].project(q);X,Y,dx,dy=frame(A,s);a=at(A,s)
            if not a[3]: near.append(dict(A=A,s=s,away=P.distance(q),dx=dx,dy=dy,hw=a[2],right=(x-X)*dy-(y-Y)*dx))
    near.sort(key=lambda a:a['away'])
    for k,a in enumerate(near):
        for b in near[k+1:]:
            if a['dx']*b['dx']+a['dy']*b['dy']<-.9 and a['right']>0 and b['right']>0: return a,b

def turn(a,b,shift,inset):
    """The line of a turn from a to b, laid the way Roads.lua lays it"""
    apart=(a['right']+b['right'])/M;out=a['hw']-inset;ex=min(max(apart-out-8.5,1.2-b['hw']),b['hw']-inset);wide=apart-out-ex;r=min(wide/2,6)
    X,Y,dx,dy=frame(a['A'],a['s']);x,y=X+dy*out*M,Y-dx*out*M;put=lambda f,q:(x+(dx*f+dy*q)*M,y+(dy*f-dx*q)*M);t=math.pi/10
    return LineString([put(r*math.sin(k*t)-r-shift,r-r*math.cos(k*t)) for k in range(6)]+[put(r*math.cos(k*t)-r-shift,wide-r+r*math.sin(k*t)) for k in range(0 if wide>2*r+.1 else 1,6)]+[put(-r-shift-4,wide)])
clear=lambda l:min(divider[j].distance(l) for j in dtree.query_nearest(l))/M
def inset(a):
    """How far from the edge of the road at the divider they have to drive on the 45 m before the turn"""
    m=1.2
    for u in np.arange(-45,3,1.5):
        p=at(a['A'],a['s']+u*M)
        if p[3]: continue
        x,y,dx,dy=frame(a['A'],a['s']+u*M);m=max(m,a['hw']-(to_divider(x,y,dy,-dx,12)[0]-1.2))
    return m
def fit(x,y,gap):
    ab=sides(x,y)
    if not ab: return
    dx,dy=ab[0]['dx'],ab[0]['dy'];spots=[]
    for off in sorted(np.arange(-gap/2,gap/2+.1,.5),key=abs):
        q=(x+dx*off*M,y+dy*off*M);c=sides(*q)
        if c and (i:=max(inset(c[0]),inset(c[1])))<=3: spots.append((q,c,round(i+.04,1)))
    for shift in(1.7,1.3,.9,.4,0):
        for q,(a,b),i in spots:
            if min(clear(turn(a,b,shift,i)),clear(turn(b,a,shift,i)))>=CLEAR: return *q,gap,shift,i

if __name__=='__main__':
    old=open(OUT,encoding='utf-8').read();lines=old.split('\n');row=re.compile(r'\t\{ x = ([-\d.]+), z = ([-\d.]+)');was=[tuple(map(float,m.groups())) for l in lines if (m:=row.match(l))]
    found=openings();kept=[f for o in found if (f:=fit(*o))]
    if not kept: sys.exit('no openings found, UTurns.lua left as it was')
    rows=[((x-X0)/M,(Y0-y)/M,g,s,i) for x,y,g,s,i in kept]
    text=['\t{ x = %.1f, z = %.1f, gap = %d, shift = %g, inset = %g },'%r for r in rows]
    first=next(i for i,l in enumerate(lines) if row.match(l));rest=[l for l in lines[first:] if not row.match(l)]
    open(OUT,'w',encoding='utf-8').write('\n'.join(lines[:first]+text+rest))
    far=lambda p,qs:all(math.dist(p,q[:2])>14 for q in qs)
    print(f'{len(found)} openings, {len(rows)} with room for a U-turn; new',[tuple(round(v) for v in r[:2]) for r in rows if far(r[:2],was)],'gone',[p for p in was if far(p,rows)])
