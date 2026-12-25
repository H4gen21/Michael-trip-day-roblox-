"""The Transjakarta trip from Flavor Bliss in Alam Sutera to Stasiun Palmerah: S61 over the toll road, then 9E from Petamburan.
usage: bus.py --out FILE
Course, stops and headways come from data/bus.json (sources/bus_data.py). The area around Stasiun Palmerah is the one from rail.py.
Everything is in metres (x east, y north, h up) until part() turns it into studs. Real length only."""
import argparse,bisect,collections,heapq,json,math,random
import numpy as np,networkx as nx,pyarrow.parquet as pq,shapely,shapely.ops
from shapely.geometry import LineString,Point,Polygon
from shapely.strtree import STRtree
import rail,rail_areas,terrain,hills,refresh_scripts,flavor_bliss,brandnames
from rail import HERE,SPM,CONCRETE,GLASS,METAL,NEON,GRASS,PLASTIC,K,CX,parts_of,script
sub=shapely.ops.substring
WIDTH={'motorway':12,'trunk':8,'primary':8,'secondary':8,'tertiary':6.5,'unclassified':5,'residential':4.5,'living_street':3,'service':4}
SLOPE={'motorway':.045,'trunk':.055,'primary':.06,'secondary':.06}   # how steep a ramp may be; smaller streets .08
CLEAR=6.4     # from one road up to the road that crosses over it
UP=.15        # top of the roads above the land
FLOOR=1.1     # bus floor, and platforms of the busway stations, above the road
KMH={'motorway':80,'trunk':45,'primary':42,'secondary':42};LINK=45;SLOW=22   # top speed of the bus by kind of road
ACC=.9;SIDE=1.3   # metres per second squared: speeding up and braking, and sideways in bends
BOARD=25;CLOCK='06:30'   # seconds at a stop; time of day when the game starts
TAR=(62,63,68);STREET=(84,84,88);GREY=(158,158,154);BLUE=(0,74,150);GREEN=(0,110,72)
TITLE={'s61e':('S61','Blok M'),'s61w':('S61','Alam Sutera'),'9ep':('9E','Kebayoran'),'9ek':('9E','Jelambar')}
unit=lambda a,b:((b[0]-a[0])/(math.dist(a,b) or 1),(b[1]-a[1])/(math.dist(a,b) or 1))
seconds=lambda t:sum(int(v)*k for v,k in zip((t+':00').split(':'),(3600,60,1)))

def to_kerb(tar,p,u,far=9):
    """How far the tarmac reaches to the left of p, seen along u; the middle one of five spots, so that a side street does not count."""
    n=(-u[1],u[0]);o=[]
    for a in(-8,-4,0,4,8):
        x,y=p[0]+u[0]*a,p[1]+u[1]*a;t=0
        while t<far and tar.contains(Point(x+n[0]*t,y+n[1]*t)): t+=.1
        o.append(t)
    return sorted(o)[2]
class Bus(rail.Builder):
    def __init__(s,cx,cy):
        s.cx,s.cy=cx,cy;s.prefix='L';s.span=None;s.n=0;s.f={};s.labels=[];s.avoid=None;s.solid=[];s.gates=[];s.halls=[];s.stairwells=[]
        s.R=s.around_palmerah();s.P={k:rail.Path(v) for k,v in s.R['paths'].items()};s.E,s.W=s.P['east5'],s.P['west5'];s.stations();s.profile();s.shape_land()
        s.B=json.load(open(HERE+'/data/bus.json',encoding='utf-8'));s.hub=Point(s.R['stations'][0]['at']).buffer(415);shapely.prepare(s.hub)
        s.loop();s.network();s.join_land();s.lifts();s.courses()
    def around_palmerah(s):
        R=json.load(open(HERE+'/data/rail.json',encoding='utf-8'));st=[q for q in R['stations'] if q['name']=='Palmerah'];p=Point(st[0]['at']);near=lambda c,r=470:LineString(c).distance(p)<r;o=dict(R,stations=st)
        for k,c in R['paths'].items(): l=LineString(c);d=l.project(p);o['paths']={**(o['paths'] if o['paths'] is not R['paths'] else {}),k:[list(q) for q in sub(l,d-480,d+480).coords]}
        for k in('sidings','bridges'): o[k]=[c for c in R[k] if near(c)]
        o['footbridges']=[f for f in R['footbridges'] if near(f['points'])];o['roads']=[r for r in R['roads'] if near(r['points'],418)];o['water']=[w for w in R['water'] if near(w.get('line') or w['area'])]
        o['spots']=[q for q in R['spots'] if p.distance(Point(q['at']) if 'at' in q else Polygon(q['area']))<470];return o
    def part(s,f,name,x,y,h,size,u=(1,0),*a,**k):
        if k.get('solid') and size[0]<4 and getattr(s,'buses',None) and s.in_way((x,y),h,min(size[0],size[2])/2,size[1]/2): return  # posts, benches and the like
        if s.spare(name,x,y,size,k.get('col')): return
        if name in('Window band','Hall window') and k.get('mat')==GLASS: k['mat']=PLASTIC  # glass is slow to draw, and there is much of it at Slipi
        super().part(f,name,x,y,h,size,u,*a,**k)
        if k.get('solid') and name not in('Flyover','Skybridge deck') and (min(size[0],size[2])<3 or size[1]<2.5): s.f[f][-1]=s.f[f][-1].replace('"CastShadow">true','"CastShadow">false',1)
    def spare(s,name,x,y,size,col):
        # small things of the rail map around Stasiun Palmerah that a bus passenger does not miss
        if name=='Roof brace' or name=='Step edge' and col==(120,118,112) or name=='Tree crown' and col==(66,110,52) or name=='Parliament fence' and size[0]<1: return True
        if name in('Parked bike','Lane mark') and (int(x*10)+int(y*10))%2: return True
        far={'Shutter':45,'Awning':45,'Guide line':40,'Wheels':40,'Gable':60,'Tiled roof':70}.get(name)
        if far is None or name=='Tiled roof' and size[0]>14: return False
        if not hasattr(s,'way_all'): s.way_all=shapely.union_all([LineString(q['P']) for q in s.buses]);shapely.prepare(s.way_all)
        return s.way_all.distance(Point(x,y))>far
    def in_way(s,p,h,r=.3,half=.5):
        # whether something at p, h would be hit by a bus
        if not hasattr(s,'way'): s.way=STRtree([LineString(c) for q in s.buses for c in zip(q['P'],q['P'][1:])]);s.way_h=[c for q in s.buses for c in zip(q['H'],q['H'][1:])]
        for i in s.way.query(Point(p),predicate='dwithin',distance=1.4+r):
            g=s.way.geometries[i];a,b=s.way_h[i];z=a+(b-a)*g.project(Point(p))/g.length
            if h+half>z+.2 and h-half<z+3.7: return True
        return False
    def loop(s):
        # S61 ends where it starts, so both ways run on a little and halt at the same spot
        a,b=(next(q for q in s.B['lines'] if q['id']==k) for k in('s61e','s61w'));A,Z=[tuple(p) for p in a['path']],[tuple(p) for p in b['path']];at=a['stops'][0]['at']
        n=next(i for i in range(len(Z)) if LineString(Z[i:]).length<70);m=next(i for i in range(2,len(A)) if LineString(A[:i]).length>60)
        r=next(r['points'] for r in s.B['roads'] if r.get('one') and list(Z[-1]) in r['points'] and list(A[0]) in r['points']);A=[tuple(p) for p in r[r.index(list(Z[-1]))+1:r.index(list(A[0]))]]+A
        more=LineString(Z[n:]+A[:next(i for i,p in enumerate(A) if p==tuple(a['path'][0]))+1]).length
        for st in a['stops']: st['d']+=more
        a['path'],b['path']=Z[n:]+A,Z+A[:m];a['stops'][0]['d']=LineString(a['path'][:len(Z)-n+m]).project(Point(at));b['stops'][-1]['d']=LineString(b['path'][n:]).project(Point(at))+LineString(b['path'][:n+1]).length
    # ---- the roads as a network of short pieces, so that ramps can rise along them
    def network(s):
        s.edges=[];s.runs=[]
        for r in s.B['roads']:
            if r['kind']=='service' and flavor_bliss.SITE.contains(LineString(r['points'])): continue  # its car park is drawn there
            w=r.get('width') or WIDTH[r['kind']]*(.55 if r['kind']=='motorway' and r.get('link') else .8 if r.get('link') else 1);r['w']=w=min(14.5,max(2.8,w if w>3.6 or r['kind'] not in KMH else 5.5));c=[tuple(p) for p in r['points']];d=0;run=[]
            for a,b in zip(c,c[1:]):
                L=math.dist(a,b);n=max(1,math.ceil(L/32));q=[a]+[(round(a[0]+(b[0]-a[0])*i/n,3),round(a[1]+(b[1]-a[1])*i/n,3)) for i in range(1,n)]+[b]
                for u,v in zip(q,q[1:]):
                    m=d+L*(q.index(u)+.5)/n;lv=next((x[2] for x in r.get('level',()) if x[0]-.5<=m<=x[1]+.5),0);run.append(len(s.edges));s.edges.append(dict(a=u,b=v,r=r,w=w,lv=lv,len=math.dist(u,v)))
                d+=L
            s.runs.append((r,run))
        s.lines_=[LineString([e['a'],e['b']]) for e in s.edges];s.etree=STRtree(s.lines_);s.at_node={}
        for i,e in enumerate(s.edges): s.at_node.setdefault(e['a'],[]).append(i);s.at_node.setdefault(e['b'],[]).append(i)
        s.of={}
        for i,e in enumerate(s.edges): s.of[e['a'],e['b']]=i;s.of.setdefault((e['b'],e['a']),i)
    # ---- the land: level from side to side under the bus's roads, the real ground beyond
    def join_land(s):
        near=s.zone.buffer(6);shapely.prepare(near);C=hills.Corners();s.axes=[]
        L={q['id']:LineString(q['path']) for q in s.B['lines']};used=None
        for k,lo,hi in(('s61w',-60,36),('s61e',-30,30),('9ek',-40,30),('9ep',-34,30)):
            l=L[k].simplify(2);n=int(l.length//15)+1;at=np.linspace(0,l.length,n+1);p=[l.interpolate(d) for d in at];g=terrain.ground(np.array([q.x for q in p]),np.array([q.y for q in p]));m=6
            for _ in range(2): g=np.array([g[max(0,i-m):i+m+1].mean() for i in range(len(g))])
            d=0
            while d<=l.length:
                q=l.interpolate(d)
                if not(used is not None and used.distance(q)<48) and not near.contains(q): s.axes.append((l,d,lo,hi,float(np.interp(d,at,g))))
                a,b=l.interpolate(max(0,d-30)),l.interpolate(min(l.length,d+30));d+=24 if a.distance(b)<54 else 46
            used=l if used is None else used.union(l)
        rows=[]
        for l,d,lo,hi,h in s.axes:
            q=l.interpolate(d);u=unit(l.interpolate(max(0,d-2)).coords[0],l.interpolate(min(l.length,d+2)).coords[0]);rows.append((q,u,l,d,lo,hi,h));C.add(q.x,q.y,h,9)
        s.axis=shapely.union_all([l for l,*_ in s.axes[::200]]+list(L.values()))
        for far in(0,1):
            for q,u,l,d,lo,hi,h in rows:
                for t in((lo,hi,lo/2,hi/2) if not far else (lo-28,hi+28,-128,128)):
                    x,y=q.x-u[1]*t,q.y+u[0]*t
                    if near.contains(Point(x,y)): continue
                    if not far and l.distance(Point(x,y))<abs(t)*.8 or far and s.axis.distance(Point(x,y))<(36 if abs(t)<110 else 90): continue
                    C.add(x,y,h if not far else float(terrain.ground(x,y)),16 if not far else 34)
        s.path_zone=shapely.union_all([l.simplify(3).buffer(122,quad_segs=2) for l in L.values()]+[flavor_bliss.SITE.buffer(40)])
        # corners on a grid wherever those are too few, so that no triangle is so long that it is left out
        wide=s.path_zone.buffer(100);shapely.prepare(wide);x0,y0,x1,y1=wide.bounds;X,Y=(v.ravel() for v in np.meshgrid(np.arange(x0,x1,70),np.arange(y0,y1,70)));q=shapely.points(X,Y);m=shapely.contains(wide,q)&~shapely.intersects(near,q)&(shapely.distance(s.axis,q)>80)
        for x,y,h in zip(X[m],Y[m],terrain.ground(X[m],Y[m])): C.add(x,y,float(h),75)
        old=shapely.union_all(s.flatland).buffer(-.45) if s.flatland else Point(0,0);shapely.prepare(old);zone0=s.zone
        s.zone=zone0.union(s.path_zone);s.land=hills.Net(list(s.corners)+C.p,s.zone);s.memo={};n=s.land
        e=np.linalg.norm(n.co-np.roll(n.co,1,axis=1),axis=2).max(axis=1);ok=(e<330)&(shapely.area(n.tri)/e>.3);n.tri,n.co,n.h=n.tri[ok],n.co[ok],n.h[ok];n.tree=STRtree(n.tri)
        # the station yard is drawn as slabs, so the triangles on top of it are left out
        s.drawn=np.array([not(old.contains(t) and all(abs(h-s.bed(*p))<.25 for p,h in zip(c,hh))) for t,c,hh in zip(n.tri,n.co,n.h)])
    # ---- how far each point of the roads stands above the land
    steep={}    # edge: how much steeper its ramp may be (set by world.py)
    standing=None  # streets below the flyovers, of the road map and the railway (set by world.py)
    streets=None  # tar that is there already, on the ground (set by world.py)
    def lifts(s):
        need=collections.defaultdict(float);E=s.edges;up_nodes=set()
        for i,e in enumerate(E):
            if e['lv']>0: up_nodes|={e['a'],e['b']}
        # long bridges climb from their ends
        start=[(0,p) for p in up_nodes if any(E[i]['lv']<=0 for i in s.at_node[p])];far=dict((p,0) for _,p in start);heapq.heapify(start);top={p:max(E[i]['lv'] for i in s.at_node[p]) for p in up_nodes}
        while start:
            d,p=heapq.heappop(start)
            if d>far[p]: continue
            for i in s.at_node[p]:
                e=E[i];q=e['b'] if e['a']==p else e['a']
                if e['lv']>0 and d+e['len']<far.get(q,1e9): far[q]=d+e['len'];heapq.heappush(start,(far[q],q))
        base={p:min(5.8*top[p],.05*far.get(p,400)) for p in up_nodes}
        pairs=[]
        for i,l in enumerate(s.lines_):
            for j in s.etree.query(l,predicate='crosses'):
                if E[i]['lv']>E[j]['lv'] and not s.hub.contains(l): pairs.append((i,int(j),l.intersection(s.lines_[j])))
        # lanes that lie side by side, such as a slip road that joins, have one height
        beside=[];way=lambda e:unit(e['a'],e['b'])
        for p,I in s.at_node.items():
            for j in s.etree.query(Point(p),predicate='dwithin',distance=11):
                a=E[j];i=I[0]
                if j in I or p in up_nodes or a['lv']!=E[i]['lv'] or not any(abs(way(a)[0]*way(E[k])[0]+way(a)[1]*way(E[k])[1])>.9 for k in I): continue
                if s.lines_[j].distance(Point(p))<(a['w']+E[i]['w'])/2-.3: beside.append((p,a,s.lines_[j].project(Point(p))/a['len']))
        s.lift=dict(base)
        for _ in range(12):
            want=dict(base)
            for i,j,p in pairs:
                a=E[j];w=s.lines_[j].project(p)/a['len'];low=s.lift.get(a['a'],0)*(1-w)+s.lift.get(a['b'],0)*w if E[j]['lv']>=0 else 0
                for q in(E[i]['a'],E[i]['b']): want[q]=max(want.get(q,0),low+CLEAR)
            for p,a,w in beside: want[p]=max(want.get(p,0),s.rise(a,w))
            for i,h in getattr(s,'least',()):  # over the railway, in the map with everything
                for q in(E[i]['a'],E[i]['b']): want[q]=max(want.get(q,0),h)
            heap=[(-v,p) for p,v in want.items() if v>.05];heapq.heapify(heap);got={}
            while heap:
                v,p=heapq.heappop(heap)
                if p in got: continue
                got[p]=-v
                for i in s.at_node[p]:
                    e=E[i];q=e['b'] if e['a']==p else e['a'];n=-v-e['len']*SLOPE.get(e['r']['kind'],.08)*s.steep.get(i,1)
                    if q not in got and n>.05: heapq.heappush(heap,(-n,q))
            change=max([abs(got.get(p,0)-s.lift.get(p,0)) for p in set(got)|set(s.lift)] or [0]);s.lift=got
            if change<.02: break
        for i,j,p in pairs:
            t=lambda e:s.lift.get(e['a'],0)+(s.lift.get(e['b'],0)-s.lift.get(e['a'],0))*LineString([e['a'],e['b']]).project(p)/e['len']
            if E[i]['r']['kind'] in SLOPE and t(E[i])-(t(E[j]) if E[j]['lv']>=0 else 0)<5.6: print('  low crossing',E[i]['r'].get('name'),E[j]['r'].get('name'),round(p.x),round(p.y),round(t(E[i]),1),round(t(E[j]),1))
    def rise(s,e,w): return s.lift.get(e['a'],0)*(1-w)+s.lift.get(e['b'],0)*w
    def surface(s,p,skip=(),band=None):
        """Roads under or over a point: (edge, height above the land there)."""
        o=[]
        for i in s.etree.query(Point(p).buffer(8.5),predicate='intersects'):
            if i in skip: continue
            l=s.lines_[i];d=l.distance(Point(p));e=s.edges[i]
            if d<e['w']/2+(band or 0): o.append((int(i),s.rise(e,l.project(Point(p))/e['len'])))
        return o
    # ---- the course of each bus: where in the road it drives, how high, and how fast
    def courses(s):
        s.buses=[]
        for q in s.B['lines']:
            l=LineString(q['path']);c=[tuple(p) for p in q['path']];D=[0]
            for a,b in zip(c,c[1:]): D.append(D[-1]+math.dist(a,b))
            edge=lambda d:s.edge_at(q,c,D,d);n=int(l.length//4)+1;at=np.linspace(0,l.length,n+1)
            for st in q['stops']:  # two lines that share a stop halt at the same spot
                for o in s.buses:
                    for z in o['stops']:
                        if z['name']==st['name'] and l.distance(Point(z['p']))<9 and abs(l.project(Point(z['p']))-st['d'])<26: st['d']=l.project(Point(z['p']))
                at=np.r_[at[np.abs(at-st['d'])>2],st['d']]
            at.sort();w=np.array([edge(d)[0]['w'] for d in at]);kind=[edge(d)[0]['r'] for d in at]
            # keeps to the left lane; to the right one, along the middle of the road, where the stop is a busway station
            t=np.where(w>10,w/2-2,np.where(w>6.2,w/2-1.75,0.));t=np.where([k['kind']=='motorway' and not k.get('link') and v>9 for k,v in zip(kind,w)],w/2-2.2,t)
            for st in q['stops']:
                j=np.abs(at-st['d'])<(230 if st['hall'] else 60);t[j]=-(w[j]/2-1.65) if st['hall'] else np.maximum(0,w[j]/2-1.55)
            for st in q['stops']: j=np.abs(at-st['d'])<46;t[j]=np.interp(st['d'],at,t)
            for _ in range(3): t=np.array([t[max(0,i-4):i+5].mean() for i in range(len(t))])
            P=[]
            for d,o in zip(at,t): a,b=l.interpolate(max(0,d-7)),l.interpolate(min(l.length,d+7));u=unit(a.coords[0],b.coords[0]);m=((a.x+b.x)/2*.5+l.interpolate(d).x*.5,(a.y+b.y)/2*.5+l.interpolate(d).y*.5);P.append((m[0]-u[1]*o,m[1]+u[0]*o))
            for _ in range(2): P=[P[0]]+[((a[0]+2*b[0]+c_[0])/4,(a[1]+2*b[1]+c_[1])/4) for a,b,c_ in zip(P,P[1:],P[2:])]+[P[-1]]
            keep=[0]
            for i in range(1,len(P)):
                if math.dist(P[i],P[keep[-1]])>1.2: keep.append(i)
            P=[P[i] for i in keep];at=at[keep];kind=[kind[i] for i in keep]
            H=[]
            for p,d in zip(P,at): e,v=edge(d);r=s.rise(e,v);H.append(s.high(*p)+max([r]+[z for _,z in s.surface(p,band=1) if r<z<r+.5])+UP)  # on the highest of roads that meet
            H=np.array(H)
            for _ in range(2): H=np.array([H[max(0,i-1):i+2].mean() for i in range(len(H))])
            # stops become points of the course
            for st in q['stops']:
                j=int(np.argmin([math.dist(P[i],l.interpolate(st['d']).coords[0]) if abs(at[i]-st['d'])<40 else 1e9 for i in range(len(P))]))
                if st is q['stops'][0] and j<2: j=2
                j=min(j,len(P)-3);st['i']=j;a,b=P[max(0,j-2)],P[min(len(P)-1,j+2)];st['u']=unit(a,b);st['p']=P[j];st['h']=float(H[j]);st['road']=kind[j]
            ds=np.array([math.dist((*a,x),(*b,y)) for a,b,x,y in zip(P,P[1:],H,H[1:])]);S=np.r_[0,np.cumsum(ds)]
            vm=np.array([(KMH.get(k['kind'],SLOW) if not k.get('link') else LINK)/3.6 for k in kind])
            for i in range(3,len(P)-3):
                a,b=unit(P[i-3],P[i]),unit(P[i],P[i+3]);turn=abs(rail.angle(math.atan2(a[1],a[0]),math.atan2(b[1],b[0])));r=math.dist(P[i-3],P[i+3])/2/max(turn,1e-4);vm[i]=min(vm[i],max(3.2,math.sqrt(SIDE*r)))
            for st in q['stops']: vm[st['i']]=0
            # the feed's lines go on beyond the map, so a bus there is already moving
            V=vm.copy()
            for i in range(1,len(V)): V[i]=min(V[i],math.sqrt(V[i-1]**2+2*ACC*ds[i-1]))
            for i in range(len(V)-2,-1,-1): V[i]=min(V[i],math.sqrt(V[i+1]**2+2*ACC*ds[i]))
            T=np.r_[0,np.cumsum(2*ds/np.maximum(V[:-1]+V[1:],.3))]
            fixed={st['i'] for st in q['stops']}|{0,len(P)-1};k=[0]  # leave out points that a straight line and an even change of speed replace
            for i in range(1,len(P)):
                a=k[-1]
                if i in fixed: k.append(i);continue
                j=i+1;g=LineString([P[a],P[j]]);w_=(S[a+1:j]-S[a])/(S[j]-S[a]);span=S[j]-S[a]
                dv=np.abs(np.sqrt(V[a]**2+(V[j]**2-V[a]**2)*w_)-V[a+1:j]).max()
                if span>38 or max(g.distance(Point(p)) for p in P[a+1:j])>.05 or np.abs(H[a]+(H[j]-H[a])*w_-H[a+1:j]).max()>.04 or dv>.35: k.append(i)
            P2=[P[i] for i in k];H2=[float(H[i]) for i in k];V2=[float(V[i]) for i in k];S2=[0];T2=[0]
            for a,b,x,y,v0,v1 in zip(P2,P2[1:],H2,H2[1:],V2,V2[1:]): d=math.dist((*a,x),(*b,y));S2.append(S2[-1]+d);T2.append(T2[-1]+2*d/max(v0+v1,.3))
            for st in q['stops']: st['n']=k.index(st['i']);st['s']=S2[st['n']]
            s.buses.append(dict(q,P=P2,H=H2,V=V2,S=S2,T=T2,line=LineString(P2)));print(q['id'],f'{S2[-1]/1000:.1f} km, {T2[-1]/60:.0f} min of driving, {len(P2)} points, steepest {max(abs(y-x)/max(b-a,1) for x,y,a,b in zip(H2,H2[1:],S2,S2[1:]))*100:.1f}%')
    def edge_at(s,q,c,D,d):
        i=min(max(bisect.bisect_right(D,d)-1,0),len(c)-2);k=(q['id'],i)
        if not hasattr(s,'cut_'): s.cut_={}
        if k not in s.cut_:  # the short pieces between two points of the course
            a,b=c[i],c[i+1];o=[];p=a
            while p!=b:
                j=next(j for j in s.at_node[p] if LineString([a,b]).distance(Point(s.other(j,p)))<.02 and math.dist(s.other(j,p),b)<math.dist(p,b));o.append((p,j));p=s.other(j,p)
            s.cut_[k]=o
        x=d-D[i]
        for p,j in s.cut_[k]:
            e=s.edges[j]
            if x<=e['len']+1e-6 or (p,j)==s.cut_[k][-1]: w=min(max(x/e['len'],0),1);return e,w if e['a']==p else 1-w
            x-=e['len']
    def other(s,j,p): e=s.edges[j];return e['b'] if e['a']==p else e['a']
    # ---- drawing the roads
    def draw_roads(s):
        s.tar=[];hub=s.hub;E=s.edges;main={'motorway','trunk','primary','secondary'}
        on=shapely.union_all([LineString(q['path']) for q in s.B['lines']]).buffer(1);shapely.prepare(on)
        for r,run in s.runs:
            w=r['w'];col=TAR if r['kind'] in main or r['kind']=='tertiary' else STREET;flat=[]
            def lay():
                if len(flat)>1:
                    g=LineString(flat)
                    if getattr(s,'houses',None) is not None and w<=5 and not on.intersects(g): g=g.difference(s.houses)  # a lane ends at the wall of a building
                    for z in parts_of(g.difference(hub)):
                        c=list(z.simplify(.35).coords)
                        for a,b in zip(c,c[1:]): s.lay('Roads','Road',a,b,w,.5,UP if r['kind'] in main else UP-.03,col=col,extend=min(w*.3,2))
                        if r['kind'] in main and w>=6: s.marks(z,r,w,c)
                flat.clear()
            for i in run:
                e=E[i];x,y=s.lift.get(e['a'],0),s.lift.get(e['b'],0)
                if max(x,y)<.06: flat.extend([e['a'],e['b']] if not flat else [e['b']])
                else:
                    lay()
                    if not hub.contains(s.lines_[i]): s.deck(i,x,y,col)
            lay()
        s.barriers()
    def patches(s):
        # where a bus cuts a corner or changes from one road to the next, a strip of tar fills what the roads leave open
        s.patched=0;laid=[]
        for q in s.buses:
            for a,b,ha,hb in zip(q['P'],q['P'][1:],q['H'],q['H'][1:]):
                gap=s.streets is not None and any(LineString([a,b]).distance(Point(p))<2 for p in((3592.4,838.1),(2879.5,-393.2)))  # two bends of S61 where the pieces of the street leave 0.8 m open
                L=math.dist(a,b);u=unit(a,b);m=((a[0]+b[0])/2,(a[1]+b[1])/2)
                inside=s.hub.contains(Point(m))
                if inside and s.streets is None or any(math.dist(m,o)<1 and abs((ha+hb)/2-h)<.1 for o,h in laid): continue
                if s.streets is not None and max(abs(z-s.high(*c)-UP) for z,c in((ha,a),(hb,b)))<.15 and s.streets.distance(Point(m))<(1.5 if inside else 12):
                    # on or beside a street of the road map: thin tar without an edge that a motorbike could hit
                    if gap or not s.tarred.contains(LineString([a,b]).buffer(1.3,cap_style='flat')): laid.append((m,(ha+hb)/2));s.patched+=1;s.lay('Roads','Road',a,b,3.4,.5,UP-.09,col=TAR,extend=.5)
                    continue
                if inside: continue
                def open_(d,t):
                    x,y=a[0]+u[0]*d-u[1]*t,a[1]+u[1]*d+u[0]*t;h=ha+(hb-ha)*d/L-s.high(x,y)-UP;p=Point(x,y)
                    for i in s.etree.query(p,predicate='dwithin',distance=8):
                        e,l=s.edges[i],s.lines_[i];v=l.project(p)
                        if l.distance(p)<e['w']/2-.05 and (.01<v<e['len']-.01 or l.distance(p)<e['w']*.3) and abs(s.rise(e,v/e['len'])-h)<.15: return False
                    return True
                if any(open_(L*(j+.5)/max(1,round(L/1.5)),t) for j in range(max(1,round(L/1.5))) for t in(-1.4,0,1.4)):
                    laid.append((m,(ha+hb)/2));s.patched+=1;s.beam('Roads','Road patch',(*a,ha-.115),(*b,hb-.115),3.4,.2,col=TAR,solid=True,extend=.5)
    def deck(s,i,x,y,col):
        e=s.edges[i];a,b,w,r=e['a'],e['b'],e['w'],e['r'];ga,gb=s.high(*a),s.high(*b);u=unit(a,b);n=(-u[1],u[0]);T=.9;m=((a[0]+b[0])/2,(a[1]+b[1])/2)
        s.beam('Flyovers','Flyover road',(*a,ga+x+UP-.1),(*b,gb+y+UP-.1),w,.2,col=col,solid=True,extend=min(w*.12,.8))
        low=min(x,y);under=[q for q in s.surface(m,(i,)) if q[1]<(x+y)/2-3]
        if max(x,y)<3.4 and not under:  # a ramp between walls
            h0=min(ga,gb)-.6;top=(ga+x+gb+y)/2+UP-.22;s.beam('Flyovers','Ramp',(*a,(h0+ga+x)/2),(*b,(h0+gb+y)/2),w+.5,max(.3,top-h0-abs(x+ga-y-gb)/2),col=GREY,mat=CONCRETE,solid=True,extend=.3)
        else:
            s.beam('Flyovers','Flyover',(*a,ga+x+UP-.2-T/2),(*b,gb+y+UP-.2-T/2),w+.6,T,col=GREY,mat=CONCRETE,solid=True,extend=.4)
            # a pillar where no street runs below, in the middle or a little further along
            spot=next(((v,p) for v in(.5,.3,.7,.15,.85) for p in[(a[0]+(b[0]-a[0])*v,a[1]+(b[1]-a[1])*v)] if not s.surface(p,(i,),1.2) and not(s.standing is not None and s.standing.intersects(Point(p).buffer(1)))),None) if low>1.2 and e['len']>14 else None
            if spot: v,m=spot;z=s.high(*m);t=(ga+x)*(1-v)+(gb+y)*v-1;s.part('Flyovers','Flyover pillar',*m,(z-.5+t)/2,(1.5,t-z+.5,min(w*.55,5)),u,col=GREY,mat=CONCRETE,solid=True)
        for sg in(-1,1):
            c=max(1,round(e['len']/5));t=sg*(w/2+.12);run=None
            for j in range(c+1):
                v=(j+.5)/c;p=(a[0]+(b[0]-a[0])*v+n[0]*(t+sg*.4),a[1]+(b[1]-a[1])*v+n[1]*(t+sg*.4));here=x+(y-x)*v
                free=j<c and not any(abs(h-here)<2.6 for _,h in s.surface(p,(i,),.2)) and not any(s.in_way((a[0]+(b[0]-a[0])*g+n[0]*t,a[1]+(b[1]-a[1])*g+n[1]*t),ga+x+(gb+y-ga-x)*g+UP+.45,.35) for g in(j/c,v,(j+1)/c))
                if free and run is None: run=j/c
                if not free and run is not None:
                    P=lambda v:(a[0]+(b[0]-a[0])*v+n[0]*t,a[1]+(b[1]-a[1])*v+n[1]*t,ga+x+(gb+y-ga-x)*v+UP+.45);s.beam('Flyovers','Flyover wall',P(run),P(j/c),.24,.9,col=(186,186,180),mat=CONCRETE,solid=True,extend=.1);run=None
    def marks(s,z,r,w,c):
        # c: the corners of the road as drawn; the lines take their height from its pieces, not from the land, which may rise a little above them
        P=[s.drape(a,b) for a,b in zip(c,c[1:])];P=[p for i,q in enumerate(P) for p in(q if i==0 else q[1:])];at=np.r_[0,np.cumsum([math.dist(a[:2],b[:2]) for a,b in zip(P,P[1:])])];road=LineString([p[:2] for p in P]);lean=[s.lean(p,q,w) for p,q in zip(P,P[1:])]
        def up(q,t): d=road.project(Point(q));return float(np.interp(d,at,[p[2] for p in P]))+t*lean[min(max(bisect.bisect_right(at,d)-1,0),len(lean)-1)]+UP+.02
        lanes=max(2,round(w/3.6));d=8;two=not r.get('one')
        while d<z.length-8:
            for k in range(1,lanes):
                t=(k/lanes-.5)*w;a,b=z.interpolate(d-2.6),z.interpolate(d+2.6);u=unit(a.coords[0],b.coords[0])
                p,q=(a.x-u[1]*t,a.y+u[0]*t),(b.x-u[1]*t,b.y+u[0]*t);s.beam('Markings','Dash',(*p,up(p,t)),(*q,up(q,t)),.16,.03,col=(236,236,230))
            d+=34
    def barriers(s):
        # walls along the edges of the toll road, open where a ramp joins
        for r,run in s.runs:
            if r['kind']!='motorway' or r.get('link'): continue
            c=[s.edges[run[0]]['a']]+[s.edges[i]['b'] for i in run];own=set(run)|{i for p in(c[0],c[-1]) for i in s.at_node[p] if s.edges[i]['r']['kind']=='motorway' and not s.edges[i]['r'].get('link')};l=LineString(c)
            for sg in(-1,1):
                d=0;start=None
                while d<=l.length:
                    e=s.edges[run[min(len(run)-1,bisect.bisect_right(np.cumsum([s.edges[i]['len'] for i in run]),d))]];a,b=l.interpolate(max(0,d-1)),l.interpolate(min(l.length,d+1));u=unit(a.coords[0],b.coords[0]);q=l.interpolate(d);t=sg*(r['w']/2+.35);p=(q.x-u[1]*t,q.y+u[0]*t)
                    up=max(s.lift.get(e['a'],0),s.lift.get(e['b'],0))>.05;free=not up and not s.surface(p,own,.3) and not s.hub.contains(q) and not s.in_way(p,s.high(*p)+.5,.5)
                    bend=start and abs(rail.angle(math.atan2(start[1][1],start[1][0]),math.atan2(u[1],u[0])))>.02
                    if start and (not free or bend or d-start[2]>70 or d+5>l.length) and d-start[2]>9:
                        A=start[0];E_=p if free else end;s.lay('Barriers','Toll road wall',A,E_,.35 if sg<0 else .16,.85,.95 if sg<0 else .85,col=(190,190,184) if sg<0 else (196,202,206),mat=CONCRETE if sg<0 else METAL,solid=True,extend=.2)
                        start=(p,u,d) if free else None
                    elif free and not start: start=(p,u,d)
                    elif not free: start=None
                    if free: end=p
                    d+=5
    def rivers(s):
        for r in s.B['water']:
            w={'river':14,'canal':8}.get(r['kind'],4)
            for z in parts_of(LineString(r['points']).intersection(s.path_zone).difference(s.hub)):
                c=list(z.coords)
                for a,b in zip(c,c[1:]): s.lay('River','River',a,b,w,.3,.04,col=(74,104,98),extend=w*.3)
            if r.get('name'): q=LineString(r['points']);p=shapely.ops.nearest_points(q,s.axis)[0];s.labels.append((p.x,p.y,s.high(p.x,p.y)+5,r['name'] if 'Kali' in r['name'] else 'Kali '+r['name']))
    # ---- what is around
    def buildings2(s):
        rnd=random.Random(3);A=rail_areas;s.allrun=s.allrun.union(shapely.union_all([q['line'].buffer(1.7) for q in s.buses]))
        road=shapely.union_all([l.buffer(e['w']/2+.7,quad_segs=2) for l,e in zip(s.lines_,s.edges)]+[Polygon(b) for b in s.stop_areas]);s.built2=[];s.done2=0;s.nogo=STRtree(parts_of(road,'Polygon')+[z for m in parts_of(road,'MultiPolygon') for z in m.geoms]+(parts_of(s.streets,'Polygon')+[z for m in parts_of(s.streets,'MultiPolygon') for z in m.geoms] if s.streets is not None else []))
        WALL=[(222,214,200),(205,196,180),(236,230,218),(190,198,200),(214,184,160),(200,210,190),(226,206,170),(188,176,164)];ROOF=[(150,78,56),(134,70,54),(164,92,66),(112,104,100)]
        T=pq.read_table(HERE+'/data/bus_buildings.parquet').to_pylist();todo=[];hub=s.hub.buffer(5);shapely.prepare(hub)
        for b in T:
            g=shapely.make_valid(shapely.from_wkb(b['geometry']));g=max(parts_of(g,'Polygon')+[z for m in parts_of(g,'MultiPolygon') for z in m.geoms],key=lambda z:z.area,default=None)
            if g is None or hub.intersects(g) or g.intersection(flavor_bliss.AREA).area>.3*g.area: continue
            todo.append((g,b))
        tr=STRtree([road]) if road.geom_type=='Polygon' else STRtree(list(road.geoms));geo=tr.geometries
        for g,b in sorted(todo,key=lambda t:-t[0].area):
            area=g.area;nm=b['name'] or b['place'];hit=shapely.union_all(geo[tr.query(g,predicate='intersects')]) if len(tr.query(g,predicate='intersects')) else None;cl=b['class'] or '';c=g.centroid;base=s.high(c.x,c.y);H=b['height'] or (b['num_floors'] or 0)*3.6 or b['measured_height'] or rnd.choice([4,4,7]);H=max(3.2,H)
            if cl=='roof' or nm in('Pertamina',) or nm and 'Shell' in nm:
                fuel='Pertamuani' if not nm or 'Shell' not in nm else 'Shell'
                if area>150 and A.canopy(s,g if hit is None else g,5,base,'Fuel station roof' if nm else 'Canopy',h=5,col=(206,44,44) if nm else (190,194,196)) and nm: Z=A.boxes(s,g);A.words(s,Z[0],fuel.upper(),base+5.8,1.1,(206,44,44) if fuel!='Shell' else (236,190,30),sides=4);s.labels.append((c.x,c.y,base+8,fuel))
                continue
            if hit is not None:
                if g.intersection(hit).area>.3*area: continue
                g=max(parts_of(g.difference(hit),'Polygon')+[z for m in parts_of(g.difference(hit),'MultiPolygon') for z in m.geoms],key=lambda z:z.area,default=None)
                if g is None or g.area<35: continue
            if any(g.minimum_rotated_rectangle.intersection(z.minimum_rotated_rectangle).area>.2*min(g.area,z.area) for z in s.built2 if z.distance(g)<.5): g=g.buffer(-.15,join_style='mitre')  # a tower on its own lower floors: walls in one plane would flicker
            s.done2+=1;s.built2.append(g);col=rnd.choice(WALL);big=area>700
            word=sum(1 for _ in (nm or ''))>0
            if nm and any(w in nm for w in('IKEA','Decathlon')): ok=A.low(s,g,max(H,12),base,nm,wall=(0,82,156),roof=(0,70,140),bands=False);back,ink=(0,82,156),(255,218,40) if 'IKEA' in nm else (255,255,255)
            elif cl in('retail','supermarket') and area>4000 or nm and any(w in nm for w in('Mall','Living World','Plaza','Outlets')): ok=A.low(s,g,max(H,14),base,nm or 'Mall',wall=(232,228,220),roof=(150,120,96));back,ink=(140,46,40),(255,255,255)
            elif cl=='hospital' or nm and any(w in nm for w in('RS ','Rumah Sakit','Siloam','Hospital','Eye Center')): ok=A.low(s,g,H,base,nm or 'Hospital',wall=(242,244,244),roof=(0,130,120)) if H<26 else A.tower(s,g,H,base,nm or 'Hospital',style='office',accent=(0,130,120));back,ink=(0,120,110),(255,255,255)
            elif cl=='mosque': ok=A.mosque(s,g,H,base,nm or 'Masjid');back,ink=(40,110,70),(255,255,255)
            elif cl=='church': ok=A.church(s,g,H,base,nm or 'Gereja');back,ink=(110,80,60),(255,255,255)
            elif H>24: ok=A.tower(s,g,H,base,nm or 'Tower',style='flats' if cl=='apartments' or cl=='residential' else rnd.choice(['office','glass']),accent=rnd.choice([(200,120,70),(180,186,190),(150,120,96),(110,130,150)]));back,ink=(40,60,90),(255,255,255)
            elif area>500: ok=A.low(s,g,H,base,nm or 'Building',wall=col,roof=rnd.choice(ROOF),hip=H<9 and area<900);back,ink=(40,60,90),(255,255,255)
            else:
                q=rail.trim(g.minimum_rotated_rectangle,s.nogo)
                if q is None: continue
                m,u,L,_=A.face(q,0);W=A.face(q,1)[2];q_=q.centroid;low=s.foot(list(q.exterior.coords)[:4]);ok=False
                if min(L,W)<2.5 or q.intersects(s.allrun) or hit is not None and q.intersection(hit).area>.12*q.area: continue
                s.part('Buildings',nm or 'Building',q_.x,q_.y,(low+base+H)/2,(L,base+H-low,W),u,col=col,mat=CONCRETE,solid=True)
                if H<9.5 and s.axis.distance(q_)<62: s.part('Buildings','Tiled roof',q_.x,q_.y,base+H+.2,(L+.8,.45,W+.8),u,col=rnd.choice(ROOF),mat=rail.BRICK)
            if nm:
                if ok and big: s.name_board(A.boxes(s,g),nm.upper(),base,H,area if cl!='hospital' else 9999,back,ink)
                if ok or big: s.labels.append((c.x,c.y,base+H+4,nm))
        flavor_bliss.build(s);s.built2.append(flavor_bliss.AREA)
    def name_board(s,Z,text,base,H,area,back,ink):
        # on the wall that faces the road of the bus, where no other part of the building covers it
        best=None
        for z in Z:
            for i in range(4):
                m,u,L,n=rail_areas.face(z,i);p=Point(m[0]+n[0]*.5,m[1]+n[1]*.5);q=Point(m[0]+n[0]*6,m[1]+n[1]*6);d=s.axis.distance(p)
                if L<6 or s.axis.distance(q)>d or any(o is not z and (o.intersects(p) or o.intersects(q)) for o in Z): continue
                w=d-min(L,30)*.7
                if best is None or w<best[0]: best=(w,m,u,L,n)
        if not best: best=(0,*rail_areas.face(Z[0],0))
        _,m,u,L,n=best;hi=1.8 if area<4000 else 3;hi=min(hi,L*.9/(len(text)*.62)*1.6);s.part('Buildings','Sign',m[0]+n[0]*.3,m[1]+n[1]*.3,base+(max(2.2,min(H-hi/2-.4,16)) if H<24 else 12),(min(L*.9,hi*len(text)*.62),hi,.25),u,col=back,kids=s.both(text,col=ink))
    def tower_clock(s):
        for q in json.load(open(HERE+'/../route.json',encoding='utf-8'))['landmarks']:
            if q['kind']!='clock_tower': continue
            x,y=q['at'];h=s.high(x,y) if s.zone.contains(Point(x,y)) else terrain.ground(x,y);f='Landmarks'
            s.part(f,'Clock tower base',x,y,h+.5,(8,1.4,8),col=(190,186,176),mat=CONCRETE,solid=True);s.part(f,'Clock tower',x,y,h+10,(2.6,20,2.6),col=(232,224,206),mat=CONCRETE,solid=True);s.part(f,'Clock tower head',x,y,h+21.5,(3.6,3.6,3.6),col=(214,200,170),mat=CONCRETE);s.part(f,'Clock tower roof',x,y,h+23.8,(2.4,1.2,2.4),col=(120,72,58),mat=CONCRETE)
            for u in((1,0),(0,1)): s.part(f,'Clock face',x,y,h+21.5,(3.75,2.7,2.7),u,col=(250,250,245),shape=2)
            s.labels.append((x,y,h+27,q['name']))
    def plants(s):
        hub=s.hub.buffer(10);shapely.prepare(hub);rnd=random.Random(9);road=STRtree([l.buffer(e['w']/2+1.3,quad_segs=2) for l,e in zip(s.lines_,s.edges)]);house=STRtree(s.built2+[Polygon(b) for b in s.stop_areas]);trees=[]
        for q in s.B['lines']:
            l=LineString(q['path']);d=20
            while d<l.length:
                p=l.interpolate(d);u=unit(l.interpolate(max(0,d-2)).coords[0],l.interpolate(min(l.length,d+2)).coords[0]);city=p.x<4350;far=p.x>18000
                for t in((-1,10.5) if city else (13,) if far else (rnd.uniform(15,30),)):
                    if t<0: t=-(rnd.uniform(9.5,11))
                    t+=rnd.uniform(-1,1);x,y=p.x-u[1]*t,p.y+u[0]*t;z=Point(x,y)
                    if hub.contains(z) or len(road.query(z.buffer(.9),predicate='intersects')) or len(house.query(z.buffer(1.5),predicate='intersects')) or any(math.dist((x,y),o)<9 for o in trees[-40:]): continue
                    if len(trees)>40 and s.axis.distance(z)<5: continue
                    trees.append((x,y));h=s.high(x,y);k=rnd.uniform(.8,1.25);palm=city and rnd.random()<.3
                    s.part('Trees','Trunk',x,y,h+(3 if palm else 1.5)*k,(.3*k,(6 if palm else 3.2)*k,.3*k),col=(112,88,64),mat=rail_areas.WOOD);s.part('Trees','Leaves',x,y,h+(6.2 if palm else 4.4)*k,(3.8*k,(.5 if palm else 3.4)*k,3.8*k),(math.cos(d),math.sin(d)),col=(84,128,66) if rnd.random()<.6 else (70,112,60),mat=GRASS,shape=1 if palm else 0)
                d+=17 if city else 30 if far else 38
        s.trees=len(trees)
    def lamps(s):
        for q in s.buses[:3]:
            l=LineString(q['path']);D=0;blocked=STRtree(s.built2+[Polygon(b) for b in s.stop_areas])
            while D<l.length:
                d=D;D+=62;p=l.interpolate(d);u=unit(l.interpolate(max(0,d-2)).coords[0],l.interpolate(min(l.length,d+2)).coords[0])
                if s.hub.contains(p): continue
                e=min(s.surface(p.coords[0],band=.5),key=lambda t:s.lines_[t[0]].distance(p),default=None)
                if e is None: continue
                fly=e[1]>.5;w=s.edges[e[0]]['w']/2+(.12 if fly else .9);x,y=p.x-u[1]*w,p.y+u[0]*w  # on a flyover they stand on its wall
                if s.surface((x,y),band=0 if fly else .3) or len(blocked.query(Point(x,y))): continue
                h=s.high(x,y)+e[1];s.part('Street lamps','Street lamp',x,y,h+(4.2 if fly else 3.9),(.18,8.6 if fly else 9.2,.18),u,col=(206,210,212),mat=METAL);s.part('Street lamps','Street lamp',x+u[1]*1.1,y-u[0]*1.1,h+8.4,(.3,.14,2.6),u,col=(226,228,226),mat=METAL)
    def toll(s):
        # a gate stands wherever the map data has a booth on or beside the way of the bus
        done=[]
        for x,y in s.B['spots']['booths']:
            o=[(q['line'].distance(Point(x,y)),q) for q in s.buses];d,q=min(o,key=lambda t:t[0])
            if d>9 or any(math.dist((x,y),z)<16 for z in done): continue
            done.append((x,y));l=q['line'];d=l.project(Point(x,y));p=l.interpolate(d);u=unit(l.interpolate(d-3).coords[0],l.interpolate(d+3).coords[0]);n=(-u[1],u[0]);i=bisect.bisect_right(q['S'],d*q['S'][-1]/l.length)-1;h=q['H'][min(i+1,len(q['H'])-1)]-UP
            f='Toll gates';word=('GERBANG TOL '+('' if x>18000 else 'KEBON JERUK' if x>13000 else 'KARANG TENGAH' if x>7500 else 'KUNCIRAN')).strip();P=lambda a,t,z:(p.x+u[0]*a+n[0]*t,p.y+u[1]*a+n[1]*t,h+z)
            s.part(f,'Toll gate roof',*P(0,0,6.2),(9,.7,15),u,col=(236,238,238),mat=METAL);s.part(f,'Toll gate sign',*P(-4.6,0,7.2),(13,1.5,.3),n,col=BLUE,kids=s.both(word))
            for t in(-2.6,2.6):
                s.part(f,'Booth',*P(0,t,1.35),(2.6,2.6,1.2),u,col=(226,190,60),mat=METAL,solid=True);s.part(f,'Booth window',*P(0,t,1.8),(2.7,1,1.24),u,col=(96,124,140),mat=GLASS);s.part(f,'Toll island',*P(0,t,.15),(11,.35,1.4),u,col=(214,210,60),mat=CONCRETE,solid=True)
                s.part(f,'Toll gate post',*P(3.4,t,3.1),(.35,6,.35),u,col=GREY,mat=METAL)
            s.part(f,'Lane light',*P(-4.7,0,5.6),(.2,.5,.5),u,col=(60,230,90),mat=NEON);s.stop_areas.append([P(a,t,0)[:2] for a,t in((-6,-8),(6,-8),(6,8),(-6,8))]);s.labels.append((p.x,p.y,h+10,word.title()))
        s.gates_made=len(done)
    def gantries(s):
        # green signs over the toll road, 500 m before each exit; exits are where the map data has them
        for k,x0,words in(('s61e',8100,'KARANG TENGAH'),('s61e',11500,'MERUYA'),('s61e',14850,'KEBON JERUK'),('s61e',17850,'SLIPI / TOMANG'),('s61w',16150,'KEBON JERUK'),('s61w',13500,'MERUYA'),('s61w',9350,'KARANG TENGAH'),('s61w',5150,'ALAM SUTERA')):
            q=next(q for q in s.buses if q['id']==k);l=LineString(q['path']);d=min(np.arange(0,l.length,12),key=lambda d:abs(l.interpolate(d).x-x0));p=l.interpolate(d);u=unit(l.interpolate(d-3).coords[0],l.interpolate(d+3).coords[0]);n=(-u[1],u[0]);e=min(s.surface(p.coords[0],band=1),key=lambda t:s.lines_[t[0]].distance(p));w=s.edges[e[0]]['w']/2+1.2;h=s.high(p.x,p.y)+e[1]
            for t in(-w,w): s.part('Signs','Gantry',p.x+n[0]*t,p.y+n[1]*t,h+3.6,(.35,7.2,.35),u,col=(176,180,184),mat=METAL,solid=True)
            s.part('Signs','Gantry',p.x,p.y,h+7,(2*w,.35,.35),n,col=(176,180,184),mat=METAL);s.part('Signs','Toll sign',p.x,p.y,h+8.4,(min(2*w,11),2.4,.18),n,col=GREEN,kids=s.both(words))
    def footbridges(s):
        s.over=0;decks=[]
        for c in s.B['footbridges']:
            l=LineString(c)
            if s.hub.intersects(l): continue
            top=max([h for d in np.arange(0,l.length,4) for _,h in s.surface(l.interpolate(d).coords[0])]+[0]);h=max(s.high(*p) for p in c)+top+6;s.over+=1;P=list(l.simplify(.5).coords);decks+=[(a,b,h,LineString([a,b]).buffer(1.2,cap_style='flat')) for a,b in zip(P,P[1:])]
        for k,(a,b,h,_) in enumerate(decks):
            u=unit(a,b);s.beam('Footbridges','Footbridge',(*a,h),(*b,h),2.6,.4,col=(190,192,190),mat=CONCRETE,solid=True,extend=.6);s.beam('Footbridges','Footbridge roof',(*a,h+2.9),(*b,h+2.9),3,.14,col=(70,130,180),mat=METAL,extend=.6)
            cross=shapely.union_all([g for j,(_,_,h_,g) in enumerate(decks) if j!=k and abs(h-h_)<2.5]+[Polygon()])  # no rail across the way onto the next one
            for t in(-1.25,1.25):
                for q in parts_of(LineString([(a[0]-u[1]*t,a[1]+u[0]*t),(b[0]-u[1]*t,b[1]+u[0]*t)]).difference(cross)): p,z=q.coords[0],q.coords[-1];s.beam('Footbridges','Footbridge rail',(*p,h+.75),(*z,h+.75),.08,1.1,col=(66,120,170),mat=METAL,solid=True)
            L=math.dist(a,b)
            for i in range(max(1,round(L/18))+1):
                v=i/max(1,round(L/18));x,y=a[0]+(b[0]-a[0])*v,a[1]+(b[1]-a[1])*v
                if not s.surface((x,y),band=.8): g=s.high(x,y);s.part('Footbridges','Footbridge post',x,y,(g+h)/2-.1,(.5,h-g-.2,.5),u,col=(150,152,156),mat=CONCRETE,solid=True)
    # ---- the stops
    def make_stops(s):
        s.stop_areas=[];s.places=[];seen={}
        for q in s.buses:
            route,to=TITLE[q['id']]
            for st in q['stops']:
                (x,y),u,h=st['p'],st['u'],st['h']-UP;n=(-u[1],u[0]);sg=-1 if st['hall'] else 1;key=(st['name'],round(x/30),round(y/30),st['hall']);P=lambda a,t,z,x=x,y=y,h=h,u=u,n=n,sg=sg:(x+u[0]*a+n[0]*t*sg,y+u[1]*a+n[1]*t*sg,h+z);st['right']=st['hall']
                near=next((v for v in seen.values() if v['name']==st['name'] and math.dist(v['p'],(x,y))<26 and v['u'][0]*u[0]+v['u'][1]*u[1]>.8),None)
                if near:  # two lines at one stop: share it, and halt at the same spot
                    near['routes'].append((route,to));st['place']=near;continue
                me=dict(name=st['name'],p=(x,y),u=u,routes=[(route,to)],hall=st['hall'],stand=P(-1,(3.2 if st['hall'] else 2.8),(FLOOR if st['hall'] else .2)));seen[q['id'],st['id']]=me;st['place']=me;s.places.append(me);me['make']=(P,u,n,sg,st)
        for me in s.places:
            P,u,n,sg,st=me.pop('make');(s.hall_stop if me['hall'] else s.kerb_stop)(me,P,u,n,st)
            a,b=(-19,17) if me['hall'] else (-8,8);s.stop_areas.append([P(d,t,0)[:2] for d,t in((a,1.3),(b,1.3),(b,7),(a,7))]);x,y,h=P(0,3.4,7 if me['hall'] else 5);s.labels.append((x,y,h,('Halte ' if me['hall'] else '')+me['name']))
    def kerb_stop(s,me,P,u,n,st):
        f='Bus stops';t=1.62  # the pavement begins where the bus's side ends
        s.part(f,'Stop pavement',*P(0,t+1.7,.0),(15,.4,3.4),u,col=(178,174,166),mat=CONCRETE,solid=True);s.part(f,'Kerb line',*P(0,t+.15,.2),(15,.03,.3),u,col=(244,196,40))
        names=' / '.join(dict.fromkeys(r for r,_ in me['routes']));bx,by,bh=P(6.4,t+.7,1.12);s.part(f,'Stop pole',bx,by,bh,(.12,2.24,.12),u,col=(120,124,128),mat=METAL,solid=True);s.part(f,'Stop sign',*P(6.4,t+.7,3.08),(1.1,.8,.08),n,col=BLUE,kids=s.both('BUS\n'+names));s.part(f,'Stop name',*P(6.4,t+.7,2.45),(1.7,.42,.08),n,col=(245,245,245),kids=s.both(me['name'],col=(20,40,90)))
        if not st['shelter']: s.part(f,'Bench',*P(-1,t+2.6,.62),(2.6,.1,.45),u,col=(150,110,70),mat=METAL,solid=True);s.part(f,'Bench leg',*P(-1,t+2.6,.4),(2.2,.4,.12),u,col=(80,82,86),mat=METAL);return
        s.part(f,'Shelter roof',*P(-1.5,t+2,2.95),(7,.14,2.4),u,col=(44,96,160),mat=METAL,solid=True);s.part(f,'Shelter name',*P(-1.5,t+.8,2.72),(6.4,.5,.1),u,col=BLUE,kids=s.both(me['name'].upper()))
        for a in(-4.6,1.6): s.part(f,'Shelter post',*P(a,t+2.9,1.55),(.14,2.7,.14),u,col=(150,154,158),mat=METAL,solid=True)
        s.part(f,'Shelter back',*P(-1.5,t+3,1.5),(6.2,1.7,.06),u,col=(170,200,214),mat=GLASS,clear=.45,solid=True);s.part(f,'Bench',*P(-1.5,t+2.55,.65),(5,.1,.45),u,col=(190,194,198),mat=METAL,solid=True)
        for a in(-3.4,.4): s.part(f,'Bench leg',*P(a,t+2.55,.42),(.12,.44,.35),u,col=(80,82,86),mat=METAL)
    def hall_stop(s,me,P,u,n,st):
        # a busway station: a high platform beside the right-hand lane, with openings where the bus doors are
        f='Busway stations';t0,t1=1.45,5.1;m=(t0+t1)/2;W=t1-t0;G=lambda a,t:s.high(*P(a,t,0)[:2]);box=lambda nm,a0,a1,q0,q1,z0,z1,**k:s.part(f,nm,*P((a0+a1)/2,(q0+q1)/2,(z0+z1)/2),(a1-a0,z1-z0,q1-q0),u,**k)
        box('Platform',-13,13,t0,t1,-.6,FLOOR,col=(186,182,174),mat=CONCRETE,solid=True);box('Platform edge',-13,13,t0,t0+.35,FLOOR,FLOOR+.02,col=(244,196,40))
        x=-13
        for a,b in((-6.3,-2.95),(-2.1,1.3),(13,13)):  # front wall, open at the two doors of the bus and a little to both sides
            if a-x>.3: box('Station wall',x,a,t0+.4,t0+.5,FLOOR,FLOOR+1,col=(222,226,228),mat=METAL,solid=True);box('Station window',x,a,t0+.42,t0+.48,FLOOR+1,FLOOR+2.3,col=(160,190,204),mat=GLASS,clear=.5,solid=True)
            x=b
        box('Station wall',-13,13,t1-.12,t1,FLOOR,FLOOR+1,col=(222,226,228),mat=METAL,solid=True);box('Station window',-13,13,t1-.1,t1-.04,FLOOR+1,FLOOR+2.3,col=(160,190,204),mat=GLASS,clear=.5,solid=True);box('Station wall',12.9,13,t0+.4,t1,FLOOR,FLOOR+2.3,col=(222,226,228),mat=METAL,solid=True)
        box('Station roof',-14,14,t0-.1,t1+.5,FLOOR+2.95,FLOOR+3.15,col=(214,218,222),mat=METAL,solid=True);box('Station lamp',-11,11,m-.1,m+.1,FLOOR+2.75,FLOOR+2.85,col=(255,250,232),mat=NEON)
        for a in(-12.6,-9,9,12.6): box('Station post',a-.1,a+.1,t1-.35,t1-.15,FLOOR,FLOOR+2.9,col=(120,126,132),mat=METAL,solid=True)
        s.part(f,'Station name',*P(0,t0,FLOOR+2.62),(13,.62,.12),u,col=BLUE,kids=s.both('HALTE '+me['name'].upper()));s.part(f,'Station name',*P(0,t1+.15,FLOOR+2.62),(13,.62,.12),u,col=BLUE,kids=s.both('HALTE '+me['name'].upper()))
        s.part(f,'Line board',*P(-10,m,FLOOR+2.3),(2.6,.7,.1),n,col=(245,245,245),kids=s.both('   '.join(f'{r} {to}' for r,to in dict.fromkeys(me['routes'])),col=(20,40,90)))
        for a in(-11,8.5): box('Bench',a-1.2,a+1.2,t1-.75,t1-.3,FLOOR+.38,FLOOR+.48,col=(44,96,160),mat=METAL,solid=True)
        for t in(t0+.9,t0+1.9,t0+2.9): box('Ticket gate',-12.4,-11.4,t-.08,t+.08,FLOOR,FLOOR+1,col=(70,74,80),mat=METAL,solid=True)
        # a ramp from the road behind the platform
        a,b=P(-19,m,.12),P(-13,m,FLOOR);c=.15*math.sqrt(1+(FLOOR/6)**2);s.beam(f,'Station ramp',(a[0],a[1],a[2]-c),(b[0],b[1],b[2]-c),W-.4,.3,col=(170,168,162),mat=CONCRETE,solid=True,extend=.1)
        for t in(t0+.25,t1-.15): p,q=P(-19,t,.12+.55),P(-13,t,FLOOR+.55);s.beam(f,'Station rail',p,q,.07,1,col=(150,156,162),mat=METAL,solid=True)
    # ---- cars that share the road, on lanes the bus does not use
    def car_lanes(s):
        o=[];G=nx.DiGraph()
        for r,run in s.runs:
            if r['kind']=='motorway' and (r.get('name') or '').startswith('Jalan Tol') and r.get('one'):
                for i in run: e=s.edges[i];G.add_edge(e['a'],e['b'],w=e['len'],i=i)
        def chain(p,q):
            p,q=(min(G,key=lambda n:math.dist(n,z)) for z in(p,q));c=nx.shortest_path(G,p,q,weight='w');return c,[G[a][b]['i'] for a,b in zip(c,c[1:])]
        at=lambda k,x,lo,hi:min((p for p in next(q for q in s.B['lines'] if q['id']==k)['path'] if lo<p[0]<hi),key=lambda p:abs(p[0]-x))
        tolls=[]
        for k,a,b in(('s61e',5050,18150),('s61w',18050,5000)):
            try: tolls.append(chain(at(k,a,4600,18400),at(k,b,4600,18400)))
            except nx.NetworkXNoPath: print('  no car lane along',k)
        for c,ix in tolls:
            for f in(-.02,-.36): o.append((c,ix,f,86 if f<-.1 else 76))
        for q in s.B['lines']:
            c=[tuple(p) for p in q['path']];lo,hi={'s61e':(60,4150),'s61w':(18900,23900),'9ep':(0,1750),'9ek':(1500,3200)}[q['id']];l=LineString(c);p=[];ix=[]
            for i,(a,b) in enumerate(zip(c,c[1:])):
                if lo<l.project(Point(a))<hi: z=a;s.edge_at(q,c,[0]+list(np.cumsum([math.dist(m,n) for m,n in zip(c,c[1:])])),0);k=(q['id'],i);s.edge_at(q,c,[0]+list(np.cumsum([math.dist(m,n) for m,n in zip(c,c[1:])])),sum(math.dist(m,n) for m,n in zip(c[:i],c[1:i+1]))+.01);p+=[t for t,_ in s.cut_[k]];ix+=[j for _,j in s.cut_[k]]
            p.append(s.other(ix[-1],p[-1]));o.append((p,ix,.27 if q['id'][0]=='9' else -.24,38))
        s.lanes=[]
        for c,ix,f,v in o:
            P=[]
            for j,(a,i) in enumerate(zip(c,ix)):
                e=s.edges[i];b=c[j+1];z=c[max(0,j-1)];u=unit(z,b);t=f*e['w'];x,y=a[0]-u[1]*t,a[1]+u[0]*t
                if not P or math.dist(P[-1][:2],(x,y))>6: P.append((x,y,s.high(x,y)+s.lift.get(a,0)+UP))
            q=LineString([p[:2] for p in P]).simplify(.12);keep=[]
            for p in P:
                if p[:2] in set(q.coords) or not keep or math.dist(keep[-1][:2],p[:2])>70 or abs(p[2]-keep[-1][2])>.25: keep.append(p)
            s.lanes.append((keep,v))
        print('car lanes',[(round(LineString([p[:2] for p in P]).length),v,len(P)) for P,v in s.lanes])
    def build2(s):
        s.make_stops();s.toll();s.build();s.draw_roads();s.patches();s.rivers();s.buildings2();s.tower_clock();s.footbridges();s.gantries();s.lamps();s.plants();s.car_lanes();s.land2();return s
    def land2(s):
        for a,ha,d,hb,lo,hi in s.slabs: t=(lo+hi)/2;s.beam('Land','Ground',(*s.E.on(a,t),ha-1.02),(*s.E.on(d,t),hb-1.02),hi-lo+.2,2,col=(152,149,140) if hi-lo>40 else (118,140,98),solid=True,extend=.3)
        n=s.land;pal=s.hub.buffer(45)
        for t,h in zip(n.co[s.drawn],n.h[s.drawn]):
            m=t.mean(axis=0);tone=0xFF848672 if m[0]>18450 or pal.contains(Point(m)) else 0xFF7E8E6A if m[0]>15900 else 0xFF6F9457 if m[0]<4400 else 0xFF768C62
            for c,r,z in hills.wedges(*[((x-s.cx)*SPM,v*SPM,-(y-s.cy)*SPM) for (x,y),v in zip(t,h)],4):
                r=np.asarray(r);c=c+r@np.array([0,.03,-.03]);R=''.join(f'<R{i}{j}>{r[i][j]:.5g}</R{i}{j}>' for i in range(3) for j in range(3))
                s.f.setdefault('Land',[]).append(s.item('WedgePart',f'<string name="Name">Ground</string><CoordinateFrame name="CFrame"><X>{c[0]:.2f}</X><Y>{c[1]:.3f}</Y><Z>{c[2]:.2f}</Z>{R}</CoordinateFrame><Vector3 name="size"><X>{z[0]:.2f}</X><Y>{z[1]+.1:.2f}</Y><Z>{z[2]+.1:.2f}</Z></Vector3><Color3uint8 name="Color3uint8">{tone}</Color3uint8><bool name="Anchored">true</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool><token name="Material">272</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'))
        # (each piece of land is a little larger than its triangle, so that no hair-wide seam stays open)
        # flat land out to the haze, a little below the real surface
        c=n.co.mean(axis=1);done=set();l=shapely.union_all([LineString(q['path']) for q in s.B['lines']])
        for q in s.B['lines']:
            z=LineString(q['path'])
            for d in np.arange(0,z.length,200):
                p=z.interpolate(d);done|={(int(p.x//500)+i,int(p.y//500)+j) for i in(-1,0,1) for j in(-1,0,1)}
        for i,j in sorted(done): x,y=i*500+250,j*500+250;near=np.hypot(c[:,0]-x,c[:,1]-y)<520;h=(float(n.h[near].min()) if near.any() else float(terrain.ground(x,y)))-3;s.part('Land','Far ground',x,y,h-1,(502,2,502),col=(118,140,98) if x<15900 else (134,136,116))
    # ---- what the game needs to know
    def data2(s):
        # Where two lines share stops their headways differ by 100 s. Starting the 9E up to a minute earlier or later keeps its buses 50 s from the S61's
        def comes(q,name): i=next(i for i,z in enumerate(q['stops']) if z['name']==name);a=q['stops'][0];return seconds(q['first'])+a['feed']+q['T'][q['stops'][i]['n']]-q['T'][a['n']]+i*BOARD
        for k,o,at in(('9ep','s61e','Kota Bambu Arah Selatan'),('9ek','s61w','Kemanggisan Arah Utara')):
            q,o=(next(z for z in s.buses if z['id']==k) for k in(k,o));q['shift']=round((comes(o,at)-comes(q,at)+50+50)%100-50)
        J=lambda t:json.dumps(t,ensure_ascii=False);X=lambda x,y,h:(round((x-s.cx)*SPM,2),round(h*SPM,2),round(-(y-s.cy)*SPM,2));mods={};L=[]
        for i,q in enumerate(s.buses):
            mods['Track_'+q['id']]='return {'+','.join('%g,%g,%g,%.2f,%.3f,%.2f'%(*X(x,y,h),S*SPM,T,V*SPM) for (x,y),h,S,T,V in zip(q['P'],q['H'],q['S'],q['T'],q['V']))+'}\n'
            route,to=TITLE[q['id']];first=q['stops'][0]['feed']+q.get('shift',0);st=''.join('\t\t{ name = %s, point = %d, right = %s, place = %d },\n'%(J(z['name']),z['n']+1,str(z['hall']).lower(),s.places.index(z['place'])+1) for z in q['stops'])
            L.append(f'\t{{ id = "{q["id"]}", route = "{route}", to = {J(to)}, first = {seconds(q["first"])+first}, last = {seconds(q["last"])+first}, headway = {q["headway"]}, track = require(script:WaitForChild("Track_{q["id"]}")), starts = {str(q["stops"][0]["n"]<6).lower()}, ends = {str(q["id"]=="s61w").lower()}, stops = {{\n{st}\t}} }},\n')
        pl=''.join('\t{ name = %s, x = %g, y = %g, z = %g, hall = %s, routes = %s },\n'%(J(m['name']),*X(m['stand'][0],m['stand'][1],m['stand'][2]),str(m['hall']).lower(),J(', '.join(f'{r} to {to}' for r,to in dict.fromkeys(m['routes'])))) for m in s.places)
        mods['Labels']='return {\n'+''.join('\t{ x = %g, y = %g, z = %g, text = %s },\n'%(*X(x,y,h),J(t)) for x,y,h,t in s.labels)+'}\n'
        mods['Lanes']='return {\n'+''.join('\t{ speed = %.2f, points = {'%(v/3.6*SPM)+','.join('%g,%g,%g'%X(*p) for p in P)+'} },\n' for P,v in s.lanes)+'}\n'
        assert max(map(len,mods.values()))<190000,{k:len(v) for k,v in mods.items()}
        return f'-- {s.B["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f}, Floor = {FLOOR-UP:.2f}, Dwell = {BOARD}, Start = {seconds(CLOCK)},\n\tLines = {{\n{"".join(L)}\t}},\n\tPlaces = {{\n{pl}\t}},\n\tLabels = require(script:WaitForChild("Labels")),\n\tLanes = require(script:WaitForChild("Lanes")),\n}}\n',mods
if __name__=='__main__':
    A=argparse.ArgumentParser();A.add_argument('--out',required=True);a=A.parse_args()
    b=Bus(10900,2900).build2();cnt={k:len(v) for k,v in b.f.items()};main,mods=b.data2();rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
    w=''.join(b.item('Folder',f'<string name="Name">{k}</string>',''.join(v)) for k,v in b.f.items());b.f={};x,y,h=b.places[0]['stand'];b.part('S','Start',x,y,h+.08,(2,.2,2),col=(66,133,244),solid=True)
    sp=b.f['S'][0].replace('class="Part"','class="SpawnLocation"').replace('</Properties>','<bool name="Neutral">true</bool><int name="Duration">0</int></Properties>',1);P=lambda n,*k:f'<string name="Name">{n}</string>'+''.join(k)
    data=script(b,'ModuleScript','BusData',main,''.join(script(b,'ModuleScript',k,v) for k,v in mods.items()))
    xml='<roblox version="4">'+b.item('Workspace',P('Workspace','<bool name="StreamingEnabled">true</bool><int name="StreamingMinRadius">160</int><int name="StreamingTargetRadius">750</int><float name="FallenPartsDestroyHeight">-200</float>'),w+sp)\
     +b.item('Lighting',P('Lighting','<string name="TimeOfDay">07:00:00</string><float name="Brightness">2</float>'),b.item('Atmosphere',P('Haze','<float name="Density">0.36</float><float name="Offset">0.1</float><float name="Haze">1.8</float><Color3 name="Color"><R>0.78</R><G>0.8</G><B>0.82</B></Color3><Color3 name="Decay"><R>0.55</R><G>0.57</G><B>0.6</B></Color3>')))+b.item('ReplicatedStorage',P('ReplicatedStorage'),data+''.join(script(b,'ModuleScript',n,rd(f'shared/{n}.lua')) for n in refresh_scripts.shared()))\
     +b.item('ServerScriptService',P('ServerScriptService'),script(b,'Script','BusServer',rd('server/BusServer.server.lua')))\
     +b.item('StarterPlayer',P('StarterPlayer'),b.item('StarterPlayerScripts',P('StarterPlayerScripts'),script(b,'LocalScript','Bus',rd('client/Bus.client.lua'))))+'</roblox>'
    open(a.out,'w',encoding='utf-8',newline='\n').write(brandnames.apply(xml));print('parts',sum(cnt.values()),cnt,'buildings',b.done2+b.count,'trees',b.trees,'gates',b.gates_made,'footbridges',b.over,'patches',b.patched,f'{len(xml)/1e6:.1f} MB')
