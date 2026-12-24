"""Adds the speed bumps that no source shows to data/bumps.json, where such roads usually have them. ran asked for this: at intersections,
corners, gates, schools and mosques, on main roads too. Points already there as 'seen' (map data, Street View, ran) stay; those marked 'usual' are made anew.
kinds: bump, tall (Graha Raya, where ran says everyone nearly stops), rumble. usage: bump_places.py (needs /tmp/data)"""
import json,math,collections
import pyarrow.parquet as pq,shapely
from shapely.geometry import LineString,Point
from common import HERE,O,K,CX,R,areas
from roadnet import roadnet
OUT=HERE+'/../data/bumps.json';FAR={'trunk':600,'primary':600,'secondary':400,'tertiary':300}  # metres between two on the same road
SMALL,AREA_GAP=90,60
G,pos=roadnet();ox,oy=O[0]*K*CX,O[1]*K;P={k:(v[0]-ox,v[1]-oy) for k,v in pos.items()}
near=shapely.union_all([LineString(d['points']).buffer(70) for s in R['sections']+R['shortcuts']+R['rides'] for k in('roads','oncoming') for d in s.get(k,[])]+[a.buffer(20) for a in areas()]);shapely.prepare(near)
local=lambda lon,lat:(lon*K*CX-ox,lat*K-oy)
lights=shapely.STRtree([Point(local(*p)) for p in json.load(open(HERE+'/../data/signals.json'))])
# crossings of three or more roads, with the largest kind of road that meets there
order=['trunk','primary','secondary','tertiary','unclassified','residential','living_street','service'];meet=collections.defaultdict(dict)
for u,v,d in G.edges(data=True):
    if not near.intersects(Point(P[u])): continue
    for a,b in((u,v),(v,u)): meet[a][b]=min(meet[a].get(b,9),order.index(d['cls']))
crossing={k:sorted(m.values()) for k,m in meet.items() if len([c for c in m.values() if c<7])>2};ck=list(crossing);cross=shapely.STRtree([Point(P[k]) for k in ck])
# schools and places of worship
school={'preschool','elementary_school','middle_school','high_school','college_university'};mosque={'muslim_place_of_worship'};spots=[]
for r in pq.read_table('/tmp/data/place.parquet',columns=['basic_category','geometry','confidence','operating_status']).to_pylist():
    k='school' if r['basic_category'] in school else 'mosque' if r['basic_category'] in mosque else None
    if k and (r['confidence'] or 0)>=.6:
        g=shapely.from_wkb(r['geometry']);p=Point(local(g.x,g.y))
        if near.intersects(p): spots.append((p,k))
stree=shapely.STRtree([p for p,_ in spots])
# no bumps on bridges, in tunnels and on roundabouts
no=[]
for r in pq.read_table('/tmp/data/segment.parquet',columns=['geometry','road_flags','class']).to_pylist():
    if r['class'] not in order: continue
    g=shapely.transform(shapely.from_wkb(r['geometry']),lambda q:q*[K*CX,K]-[ox,oy])
    ring=g.is_ring and g.length<400
    if ring and near.intersects(g): no.append(shapely.Polygon(g).buffer(14))
    for f in r['road_flags'] or []:
        if set(f['values'] or [])&{'is_bridge','is_tunnel','is_under_construction'} and near.intersects(g):
            a,b=f['between'] or (0,1);no.append(shapely.ops.substring(g,a,b,normalized=True).buffer(12))
no=shapely.union_all(no);shapely.prepare(no)
old=json.load(open(OUT));seen=[b for b in old if len(b)<4 or b[3]=='seen'];done=[(b[0],b[1],None,None,True) for b in seen];new=[];why=collections.Counter()
def put(x,y,ux,uy,two,kind,gap,reason,own=None):
    p=Point(x,y)
    if no.intersects(p) or len(cross.query(p,predicate='dwithin',distance=9)) or len(lights.query(p,predicate='dwithin',distance=22)): return False
    for a,b,vx,vy,t in done:
        d=math.dist((a,b),(x,y))
        if vx is not None and d<gap*.45 and ux*vx+uy*vy>-.5: return False  # round a corner
        if d<gap and (d<30 and (t or two) or vx is None or abs(ux*vx+uy*vy)>.5 and (t or two or ux*vx+uy*vy>.5)): return False
    done.append((x,y,ux,uy,two));new.append([round(x,1),round(y,1),kind,'usual',reason]);why[kind,reason]+=1;return True
def along(roads):
    # one ride: its line and, by metre, the kind of road
    pts=[tuple(p) for d in roads for p in d['points']];pts=[p for i,p in enumerate(pts) if not i or p!=pts[i-1]];l=LineString(pts);at=[];s=0
    for d in roads: s+=LineString(d['points']).length if len(set(map(tuple,d['points'])))>1 else 0;at.append((s,d))
    kind=lambda s:next((d for e,d in at if s<=e),at[-1][1]);want=[]
    for i in lights.query(l,predicate='dwithin',distance=20): want.append((0,l.project(lights.geometries[i])-55,'intersection'))
    for i,(p,k) in ((i,spots[i]) for i in stree.query(l,predicate='dwithin',distance=45)): want.append((1 if k=='school' else 2,l.project(p)-22,k))
    s=20
    while s<l.length-20:
        a,b,c,d=(l.interpolate(v) for v in(s-14,s-9,s+9,s+14));t=abs((math.atan2(d.y-c.y,d.x-c.x)-math.atan2(b.y-a.y,b.x-a.x)+math.pi)%(2*math.pi)-math.pi)
        if t>.95: want.append((3,s-30,'corner'));s+=40
        s+=4
    for i in cross.query(l,predicate='dwithin',distance=3):
        c=crossing[ck[i]];s=l.project(cross.geometries[i]);own=order.index(kind(s-20)['road_class']) if kind(s-20)['road_class'] in order else 5
        if c[2]<=max(3,own-1) or own>3: want.append((4+c[2],s-(28 if own<4 else 14),'intersection'))
    for _,s,reason in sorted(want):
        if not 25<s<l.length-5: continue
        d=kind(s);p,q=l.interpolate(s-1),l.interpolate(s+1);m=l.interpolate(s);L=math.dist((p.x,p.y),(q.x,q.y)) or 1;c=d['road_class']
        put(m.x,m.y,(q.x-p.x)/L,(q.y-p.y)/L,d['two_way'],'tall' if 'Graha Raya' in (d['name'] or '') else 'bump',FAR.get(c,SMALL),reason)
chain=lambda k,o:[d for s in R['sections'][::o] for d in s[k]]
along(chain('roads',1));along(chain('oncoming',-1))
for r in R['rides']: along(r['roads']);along(r['oncoming'])
for r in R['shortcuts']: along(r['roads'])
# small streets of the neighbourhoods that are built whole: before the crossings at their ends, or once in a short one
for a,g in zip(R['areas'],areas()):
    shapely.prepare(g);n0=len(new);dense=a.get('only')!='world'
    for u,v,d in sorted(G.edges(data=True),key=lambda e:-e[2]['len']):
        if d['cls'] not in('unclassified','residential','living_street'): continue
        l=LineString([(x-ox,y-oy) for x,y in d['g']])
        if not g.contains(l.centroid) or l.length<(60 if dense else 150): continue
        for s in ([l.length/2] if l.length<(130 if dense else 260) else [15,l.length-15]+([l.length/2] if l.length>240 else [])):
            m,p,q=l.interpolate(s),l.interpolate(max(0,s-1)),l.interpolate(min(l.length,s+1));L=p.distance(q) or 1
            put(m.x,m.y,(q.x-p.x)/L,(q.y-p.y)/L,True,'bump',AREA_GAP if dense else 150,'street')
    print(a['name'],len(new)-n0)
json.dump([[*b[:3],'seen'] for b in seen]+sorted(new),open(OUT,'w',newline='\n'),separators=(',',':'))
print(len(seen),'seen,',len(new),'by what is usual:',dict(why))
