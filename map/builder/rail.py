"""The commuter line from Jatake to Tanah Abang: tracks, stations, crossings and what stands beside them.
usage: rail.py --out FILE          builds the line on its own, for testing
or, from build_section.py:  line=rail.build(cx,cy)  returns the parts for the whole map.
Everything is in metres (x east, y north, h up) until part() turns it into studs. Real length only."""
import argparse,json,math,os,random,sys
import pyarrow.parquet as pq,shapely,shapely.ops,shapely.affinity
from shapely.geometry import LineString,Point,Polygon
from shapely.strtree import STRtree
from xml.sax.saxutils import escape
HERE=os.path.dirname(os.path.abspath(__file__));sys.path.insert(0,HERE)
import rail_stations,rail_areas,timetable,terrain,hills,refresh_scripts,brandnames
import numpy as np
SPM=1/0.28;K=111320;CX=math.cos(math.radians(6.22))
PLASTIC,CONCRETE,PEBBLE,GLASS,METAL,NEON,BRICK,GRASS=272,816,864,1568,1088,288,848,1280
RAIL=.4      # top of the rails above the track bed level
PLAT=1.45    # platform height
DECK=7.2     # floor of the halls that stand over the tracks: the overhead wire and its supports pass below
WIRE=5.35
CAR=20;CARS=10   # length of a car with its coupling, and cars in a train
HUB=430;DWELL=40;ACC=.8  # seconds at a stop, metres per second squared. The times come from data/timetable.csv
CLOCK='06:30'     # time of day in the game when a server starts
COVER=('roof','canopy','upper floor','hall band','louvre band','rounded end')  # over people's heads in a station: solid, so that nobody jumps through
SHADE={'Flyover','Hall floor','Skybridge deck'}  # flat parts that still cast a shadow
LOOK={  # Colours and roof shapes. Layout comes from the map data. Noted in words from photos of the real stations, nothing copied or traced.
 # Serpong (old photos only), Rawa Buntu and Pondok Ranji could not be confirmed, so those stay plain.
 # wall1: wall on the left of the line. band: strip under the roof. post, bench, trim: details that differ from the accent. upper: height of the storey over the hall. board: words on the front
 'Jatake':dict(wall=(160,70,56),band=(216,218,218),roof=(188,192,194),accent=(150,62,50),post=(168,172,176),canopy='flat',top='flat',floors=3),
 'Cicayur':dict(wall=(240,238,230),roof=(204,98,50),shelter=(150,154,156),accent=(204,98,50),post=(150,154,158),canopy='flat',top='hip',floors=1,board='Cicayur'),
 'Cisauk':dict(wall=(150,170,186),band=(56,64,74),roof=(92,96,100),accent=(58,76,98),canopy='flat',top='flat',floors=2,upper=3.4,board='Cisauk'),
 'Serpong':dict(wall=(222,224,222),roof=(134,128,120),accent=(50,124,130),post=(136,150,142),canopy='flat',top='flat',floors=2),
 'Rawa Buntu':dict(wall=(228,228,224),roof=(130,134,138),accent=(110,118,126),canopy='flat',top='flat',floors=1),
 'Sudimara':dict(wall=(206,206,202),roof=(74,80,86),shelter=(140,144,148),accent=(110,116,122),edge=(204,112,52),canopy='flat',top='flat',floors=1),
 'Jurangmangu':dict(wall=(230,228,222),roof=(128,132,134),accent=(196,54,44),post=(150,154,158),canopy='flat',top='gable',floors=1),
 'Pondok Ranji':dict(wall=(232,232,228),roof=(120,126,130),accent=(110,118,126),canopy='flat',top='flat',floors=1),
 'Kebayoran':dict(wall=(222,208,182),roof=(204,208,210),accent=(120,128,134),post=(184,188,192),canopy='flat',top='flat',floors=2,upper=4.2),
 'Palmerah':dict(wall=(232,235,236),wall1=(238,230,208),roof=(196,202,206),accent=(44,96,180),canopy='arch',top='lean',floors=2,rise=5.2,eaves=2.2),
 'Tanah Abang':dict(wall=(222,224,224),roof=(198,202,204),accent=(56,62,68),post=(150,156,160),canopy='flat',top='gable',floors=2,eaves=3.2,rise=5)}
WAY={'motorway':11,'trunk':11,'primary':9,'secondary':8,'tertiary':6.5,'unclassified':5,'residential':4.5,'living_street':3,'service':3.5}
def remains(a,b,holes):
    # what is left of a..b outside the holes
    o=[(a,b)]
    for x,y in holes: o=[q for p,r in o for q in((p,min(r,x)),(max(p,y),r)) if q[1]-q[0]>.3]
    return o
angle=lambda a,b:(b-a+math.pi)%(2*math.pi)-math.pi
parts_of=lambda g,t='LineString':[q for q in getattr(g,'geoms',[g]) if q.geom_type==t and not q.is_empty]

class Path:
    def __init__(s,c):
        s.c=[tuple(p) for p in c];s.d=[0];s.line=LineString(s.c)
        for a,b in zip(s.c,s.c[1:]): s.d.append(s.d[-1]+math.dist(a,b))
        s.length=s.d[-1]
    def at(s,d):
        import bisect
        i=min(max(bisect.bisect_right(s.d,d)-1,0),len(s.c)-2);a,b=s.c[i],s.c[i+1];n=s.d[i+1]-s.d[i];w=(d-s.d[i])/n;u=((b[0]-a[0])/n,(b[1]-a[1])/n)
        return a[0]+(b[0]-a[0])*w,a[1]+(b[1]-a[1])*w,u
    def on(s,d,t=0):  # t metres to the left of the direction of travel
        x,y,u=s.at(d);return x-u[1]*t,y+u[0]*t
    def side(s,d,l):  # how far to the left another line runs here
        x,y,u=s.at(d);ray=LineString([(x+u[1]*70,y-u[0]*70),(x-u[1]*70,y+u[0]*70)]);g=ray.intersection(l)
        o=[(q.x-x)*-u[1]+(q.y-y)*u[0] for q in getattr(g,'geoms',[g]) if q.geom_type=='Point']
        return min(o,key=abs) if o else None

class Builder:
    def __init__(s,cx,cy,avoid=None):
        s.cx,s.cy=cx,cy;s.n=0;s.prefix="L";s.f={};s.labels=[];s.avoid=avoid;s.sun=True;s.span=None  # span: draw only this stretch of the line, in metres along it
        s.R=json.load(open(HERE+'/data/rail.json',encoding='utf-8'));s.P={k:Path(v) for k,v in s.R['paths'].items()};s.E,s.W=s.P['east5'],s.P['west5']
        s.solid=[];s.gates=[];s.halls=[];s.stairwells=[];s.stations();s.profile();s.shape_land()
    # ---- heights: the track bed follows the land, evened out to slopes a train can climb and level through stations
    def profile(s):
        n=int(s.E.length//25)+2;at=[min(i*25,s.E.length) for i in range(n)];xy=np.array([s.E.on(d) for d in at]);g=terrain.ground(xy[:,0],xy[:,1])
        s.over=[]  # where the line stands on a bridge
        for b in s.R['bridges']:
            d=sorted(s.E.line.project(Point(b[k])) for k in(0,-1))
            if d[1]-d[0]>8 and not any(abs(d[0]-o[0])<25 for o in s.over): s.over.append(d)
        s.over.sort();s.grown=[]
        # the banks of a bridge stand clear of the streets below it, also where they pass at an angle
        for o in s.over:
            z=shapely.ops.substring(s.E.line,*o);a,b=o
            for r in s.R['roads']:
                l=LineString(r['points'])
                if r['bridge'] or r['tunnel'] or not l.intersects(z): continue
                sp=s.E.side((a+b)/2,s.W.line) or 4;x=l.intersection(z).centroid
                for far,most in((25,14),(60,48)):  # a street that crosses at a flat angle stays under the tracks for longer
                    q=l.intersection(shapely.ops.substring(s.E.line,max(0,o[0]-far-5),min(s.E.length,o[1]+far+5)).buffer(abs(sp)+6.5,cap_style='flat')).intersection(x.buffer(far+15)).buffer(s.width(r)/2+1)
                    band=Polygon([s.E.on(d,t) for d,t in((o[0]-far,min(0,sp)-6),(o[1]+far,min(0,sp)-6),(o[1]+far,max(0,sp)+6),(o[0]-far,max(0,sp)+6))]);q=q.intersection(band)
                    d=[s.E.line.project(Point(p)) for g in parts_of(q,'Polygon') for p in g.exterior.coords]
                    if d and min(d)>o[0]-most and max(d)<o[1]+most: a,b=min(a,min(d)-.5),max(b,max(d)+.5);break
            if (a,b)!=tuple(o): s.grown.append((*o,o[0]-a,b-o[1]));o[:]=[a,b]
        # a bridge starts and ends at the height of its banks, so valleys do not pull the track down
        for a,b in s.over:
            i,j=max(0,int(a//25)-3),min(n-1,int(b//25)+4);g[i:j+1]=np.linspace(g[i],g[j],j-i+1)
        for _ in range(3): g=np.array([g[max(0,i-8):i+9].mean() for i in range(n)])
        look=lambda d:float(np.interp(d,at,g));flat=[]
        for a,b in s.platspan: m=float(np.mean([look(d) for d in np.linspace(a,b,9)]));flat.append((a-30,b+30,m,m-look(a-30),m-look(b+30)))
        def h(d):
            v=look(d)
            for a,b,m,ca,cb in flat:
                if a<=d<=b: return m
                if a-450<d<a: v+=ca*(1-(a-d)/450)
                elif b<d<b+450: v+=cb*(1-(d-b)/450)
            return v
        rows=set(np.linspace(0,s.E.length,round(s.E.length/50)+1))
        for a,b,*_ in flat: rows={d for d in rows if not a-20<d<b+20}|set(np.linspace(a,b,round((b-a)/100)+1))
        for a,b in s.over: rows={d for d in rows if not a-25<d<b+25}|{a,b}
        s.rows=sorted(d for d in rows if 0<=d<=s.E.length)
        # straight and even stretches do with half the rows
        way=lambda d:s.E.at(d)[2];fine=[a-60 for a,b,*_ in flat]+[b+60 for a,b,*_ in flat];i=1
        while i<len(s.rows)-1:
            a,m,b=s.rows[i-1:i+2];(u,v),(p,q)=way(a),way(b)
            if b-a<=101 and abs(u*q-v*p)<.012 and abs(h(m)-h(a)-(h(b)-h(a))*(m-a)/(b-a))<.06 and not any(abs(m-f)<20 for o in s.over for f in o) and not any(x-31<m<y+31 for x,y,*_ in flat): del s.rows[i]
            i+=1
        s.rowh=[h(d) for d in s.rows];s.flat=flat
        k=max(abs(q-p)/(y-x) for p,q,x,y in zip(s.rowh,s.rowh[1:],s.rows,s.rows[1:]) if y-x>20);print('steepest track %.1f per thousand'%(k*1000))
    def bed_at(s,d): return float(np.interp(d,s.rows,s.rowh))
    def bed(s,x,y): return s.bed_at(s.E.line.project(Point(x,y)))  # height of the track bed beside the nearest point of the line
    def shape_land(s):
        """The land beside the line: the real ground, joined to a level strip under the tracks and a level yard at each station."""
        C=hills.Corners();wide=-999;s.strip=[];level=set();prev=None;yards=[(a+5,b-5) for a,b,*_ in s.flat];R_=[(d,h,0) for d,h in zip(s.rows,s.rowh)]
        for a,b in s.over: R_+=[(a+2.5,None,1),((a+b)/2,None,1),(b-2.5,None,1)]
        # wide rivers first: a bed below the water, and banks above it
        s.lakes=[];band=s.E.line.simplify(3).buffer(150,quad_segs=2)
        for r in s.R['water']:
            if 'area' not in r or len(r['area'])<4 or r['kind'] not in('river','canal','stream'): continue
            for g in parts_of(shapely.make_valid(Polygon(r['area'])).intersection(band),'Polygon'):
                if g.area<800: continue
                g=g.simplify(2);w=[g.exterior.interpolate(k) for k in np.arange(0,g.exterior.length,25)];lv=float(np.percentile([terrain.water_level(q.x,q.y) for q in w],20));s.lakes.append((g,lv))
                for q in w:
                    if s.E.line.distance(q)>7: C.add(q.x,q.y,max(lv+.8,terrain.ground(q.x,q.y)),12)
                for e in(-5,-22):
                    for z in parts_of(g.buffer(e),'Polygon'):
                        for k in np.arange(0,z.exterior.length,30): q=z.exterior.interpolate(k);C.add(q.x,q.y,lv-1.8,4)
        lake=shapely.union_all([g for g,_ in s.lakes]).buffer(4) if s.lakes else Point(0,0)
        s.underpasses(C)
        for d,h,bridge in sorted(R_,key=lambda r:r[0]):
            sp=s.E.side(d,s.W.line) or 4;yard=any(a-6<=d<=b+6 for a,b in yards);lo,hi=min(0,sp)-6,max(0,sp)+6
            if yard: lo,hi=-62,9 if d>s.E.length-600 else 74
            tt=[(lo,h),(hi,h)] if not bridge else [(lo-4,None),(hi+4,None),((lo+hi)/2,None)]
            if bridge: prev=None if d<(prev or (0,))[0]+3 else prev
            else:
                if prev and not any(a+1<(prev[0]+d)/2<b-1 for a,b in s.over): s.strip.append((*prev,d,h,lo,hi))
                prev=(d,h,lo,hi)
            odd=d-wide<145 and not yard and not bridge  # the land further out needs fewer rows
            if not odd and not yard and not bridge and d-wide<255:  # nor do they need this one where the land is even
                g=lambda e,o:float(terrain.ground(*s.E.on(min(max(e,0),s.E.length),o)));odd=all(abs(g(d,o)-(g(d-100,o)+g(d+100,o))/2)<.7 for o in(lo-28,hi+28,lo-130,hi+130))
            if not odd and not bridge: wide=d
            if not odd: tt+=[(lo-(45 if yard else 28),None),(hi+(45 if yard else 28),None),(lo-130,None),(hi+130,None)]
            if yard: tt.append((sp/2,h))
            for t,v in tt:
                x,y=s.E.on(d,t);far=v is None
                if far and abs(t-sp/2)>20 and s.E.line.distance(Point(x,y))<abs(t)*.6: continue
                if (far or abs(t)>12) and lake.contains(Point(x,y)): continue
                if bridge and s.pits.contains(Point(x,y)) or s.dug.contains(Point(x,y)): continue
                if not far: level.add((round(x,2),round(y,2)))
                C.add(x,y,float(terrain.ground(x,y)) if far else v,(1.5 if bridge and abs(t)<20 else 22 if abs(t)<100 else 60) if far else 1)
        # the whole neighbourhood of the two stations that are drawn in full
        hubs=[Point(st['at']).buffer(HUB,quad_segs=4) for st in s.R['stations'] if st['name'] in rail_areas.FULL]+[Point(st['at'][0]+x,st['at'][1]+y).buffer(r,quad_segs=3) for st in s.R['stations'] for x,y,r in rail_areas.EXTRA.get(st['name'],())];line=s.E.line.simplify(3)
        for g in hubs:
            x0,y0,x1,y1=g.bounds
            for x in np.arange(x0,x1+1,60):
                for y in np.arange(y0,y1+1,60):
                    if line.distance(Point(x,y))>115 and g.contains(Point(x,y)) and not lake.contains(Point(x,y)): C.add(x,y,float(terrain.ground(x,y)),30)
        s.corners=C.p;s.zone=shapely.union_all([line.buffer(125,quad_segs=2)]+hubs);s.land=hills.Net(C.p,s.zone);s.memo={}
        n=s.land;e=np.linalg.norm(n.co-np.roll(n.co,1,axis=1),axis=2).max(axis=1);ok=((e<330)|(shapely.area(shapely.intersection(n.tri,s.zone))>.5*shapely.area(n.tri)))&(shapely.area(n.tri)/e>.04);n.tri,n.co,n.h=n.tri[ok],n.co[ok],n.h[ok];n.tree=STRtree(n.tri)
        # the level strip itself is drawn as long slabs instead of triangles
        s.slabs=[]
        for a,ha,l0,h0,d,hb,l1,h1 in s.strip: s.slabs.append((a,ha,d,hb,min(l0,l1) if abs(l0-l1)<9 else max(l0,l1),max(h0,h1) if abs(h0-h1)<9 else min(h0,h1)))
        s.flatland=[LineString([s.E.on(a,(lo+hi)/2),s.E.on(d,(lo+hi)/2)]).buffer((hi-lo)/2+.1,cap_style='flat').buffer(.2) for a,_,d,_,lo,hi in s.slabs];s.yardtree=tr=STRtree(s.flatland);i,_=tr.query(n.tri,predicate='within');lv=np.array([all((round(x,2),round(y,2)) in level for x,y in t) for t in n.co]);s.drawn=np.ones(len(n.tri),bool);s.drawn[i]=False;s.drawn|=~lv
    def underpasses(s,C):
        """Streets dip under the railway bridges, so that a truck (or a motorbike, on small streets) fits below the deck."""
        def longer(l,x):
            # the ramps may run on into the next piece of the same way: take the one that goes straight on
            c=list(l.coords)
            for turn in(0,1):
                c=c[::-1]
                while LineString(c).length-LineString(c).project(x)<65:
                    p,q=c[-2],c[-1];best=[]
                    for o,_,_ in L:
                        for k in(list(o.coords),list(o.coords)[::-1]):
                            if math.dist(k[0],q)<.5 and math.dist(k[1],p)>.5 and o.length>1: best.append((abs(angle(math.atan2(k[1][1]-k[0][1],k[1][0]-k[0][0]),math.atan2(q[1]-p[1],q[0]-p[0]))),k))
                    best=min(best,key=lambda b:b[0],default=(9,))
                    if best[0]>.9 or len(c)>200: break
                    c+=best[1][1:]
            return LineString(c)
        s.under=[];L=[(LineString(r['points']),s.width(r),r) for r in s.R['roads'] if not r['bridge'] and not r['tunnel']];side=[]
        def dig(l,w,m,floor,level,name,d0,turns=2):
            g=lambda d:float(terrain.ground(*l.interpolate(d).coords[0]));dip=lambda d:floor+.08*max(0,abs(d-m)-level)
            if g(min(max(m,0),l.length))<=floor+.3: return
            at={max(0,m-level),min(l.length,m+level)}
            for way in(-1,1):  # the ramp up to where it meets the land
                d=m+way*level
                while 0<d<l.length and dip(d)<g(d)-.05: d+=way
                d=min(max(d,0),l.length);at|={d}|{q for q in(l.project(Point(q)) for q in l.simplify(.7).coords) if min(m,d)<q<max(m,d)}
                if turns and d in(0,l.length) and g(d)-dip(d)>.4:  # the way ends on another street before it is up again, so that one dips too
                    e=l.interpolate(d);o=min((o for o in L if o[0].distance(l.interpolate(abs(d-3)))>1),key=lambda o:o[0].distance(e),default=None)
                    if o and o[0].distance(e)<1: z=longer(o[0],e);todo.append((z,o[1],z.project(e),dip(d),1,name,d0,turns-1))
            at=sorted(at);at=sorted({q for q in at+[m-level-12,m-level-8,m-level-4,m+level+4,m+level+8,m+level+12] if at[0]<=q<=at[-1]});at=sorted({x+(y-x)*k/max(1,math.ceil((y-x)/8)) for x,y in zip(at,at[1:]) for k in range(math.ceil((y-x)/8)+1)});at=[v for i,v in enumerate(at) if i==0 or v-at[i-1]>1.5]
            s.under.append((name,d0,floor,w,l,m,max(0,*(g(d)-dip(d) for d in(min(at),max(at))))))
            for d in at:
                p,q=l.interpolate(max(0,d-1)),l.interpolate(min(l.length,d+1));n=math.dist((p.x,p.y),(q.x,q.y));u=((q.x-p.x)/n,(q.y-p.y)/n);o=l.interpolate(d);h=min(g(d),dip(d));near=abs(d-m)<level+3
                for i in(-1,1):
                    t=(w/2+(.5 if near else 1.2))*i;C.add(o.x-u[1]*t,o.y+u[0]*t,h,1)
                    if not near: t=(w/2+3+(g(d)-h))*i;side.append((o.x-u[1]*t,o.y+u[0]*t))
        todo=[]
        for l,w,r in L:
            for a,b in s.over:
                x=l.intersection(shapely.ops.substring(s.E.line,a,b))
                if x.is_empty: continue
                x=x.centroid;l=longer(l,x);m=l.project(x);d0=s.E.line.project(x);sp=s.E.side((a+b)/2,s.W.line) or 4;c=l.interpolate(min(l.length,m+1));e=s.E.at(d0)[2];n=math.dist((c.x,c.y),(x.x,x.y)) or 1
                k=((c.x-x.x)*-e[1]+(c.y-x.y)*e[0])/n;m+=sp/2/(k if abs(k)>.4 else math.copysign(.4,k))  # the middle between both tracks
                level=(abs(sp)/2+4)/max(.4,abs(k))
                # level until it is clear of both tracks, also where it runs along below one of them
                q=l.intersection(Polygon([s.E.on(d,t) for d,t in((a,min(0,sp)-2.2-w/2),(b,min(0,sp)-2.2-w/2),(b,max(0,sp)+2.2+w/2),(a,max(0,sp)+2.2+w/2))])).intersection(l.interpolate(m).buffer(60));level=max([level]+[abs(l.project(Point(p))-m)+1 for g in getattr(q,'geoms',[q]) if not g.is_empty for p in g.coords])
                todo.append((l,w,m,s.bed_at(d0)-(4.3 if WAY[r['kind']]>=6 else 3.5),level,r['name'] or r['kind'],d0))
        while todo: dig(*todo.pop(0))
        s.dug=shapely.union_all([shapely.ops.substring(l,max(0,m-25),m+25).buffer(w/2+.2) for _,_,_,w,l,m,_ in s.under]);s.pits=shapely.union_all([shapely.ops.substring(l,m-40,m+40).buffer(w/2+5) for _,_,_,w,l,m,_ in s.under]) if s.under else Point(0,0)
        for x,y in side:
            if all(l.distance(Point(x,y))>w/2+1.5 for _,_,_,w,l,*_ in s.under) and s.E.line.distance(Point(x,y))>13: C.add(x,y,float(terrain.ground(x,y)),2)
    def high(s,x,y):
        k=(round(x,1),round(y,1))
        if k not in s.memo: s.memo[k]=float(s.land.height(x,y,lambda a,b:terrain.ground(a,b))[0])
        return s.memo[k]
    def foot(s,c):
        """How deep the walls of a building with these corners go; past the edge of the land down to the plain, which lies 3 m under the lowest land nearby."""
        return min(s.high(*p) for p in c)-(.4 if all(len((s.soil or s.land).tree.query(Point(p),predicate='intersects')) for p in c) else 12)
    soil=None  # the land that is really drawn, set by world.py; s.land also covers places without any
    yardtree=None  # the level yards; the bus map has none
    def roadland(s,x,y):
        """The land, or the level yard beside the tracks where that lies higher."""
        h=s.high(x,y);p=Point(x,y)
        if not s.yardtree: return h
        for i in s.yardtree.query(p,predicate='intersects'): a,ha,d,hb,*_=s.slabs[i];h=max(h,ha+(hb-ha)*min(max((s.E.line.project(p)-a)/(d-a),0),1)-.02)
        return h
    def drape(s,a,b,tol=.16,over=False):
        """Points of a line laid over the land from a to b, with a bend wherever it crosses into another triangle."""
        l=LineString([a,b]);t={0,l.length}
        for i in s.land.tree.query(l,predicate='intersects'):
            z=l.intersection(s.land.tri[i])
            if z.geom_type=='LineString' and not z.is_empty: t|={l.project(Point(z.coords[k])) for k in(0,-1)}
        for i in s.yardtree.query(l,predicate='intersects') if over and s.yardtree else ():  # up onto the yard within a metre and a half
            for z in parts_of(l.intersection(s.flatland[i])): t|={min(max(l.project(Point(z.coords[k]))+e,0),l.length) for k,e in((0,0),(0,-1.5),(-1,0),(-1,1.5))}
        t=sorted(t);t=np.array([v for i,v in enumerate(t) if i==0 or v-t[i-1]>.3 or v==t[-1]]);p=[l.interpolate(v) for v in t];h=np.array([(s.roadland if over else s.high)(q.x,q.y) for q in p]);return [(p[i].x,p[i].y,float(h[i])) for i in hills.simplify(t,h,tol)]
    def lean(s,p,q,wide):
        """Rise of the land per metre to the left, across the middle of a piece from p to q."""
        L=math.dist(p[:2],q[:2])
        if L<.05: return 0
        n=(-(q[1]-p[1])/L,(q[0]-p[0])/L);x,y=(p[0]+q[0])/2,(p[1]+q[1])/2;w=wide*.45;v=(s.high(x+n[0]*w,y+n[1]*w)-s.high(x-n[0]*w,y-n[1]*w))/2/w;return max(-.12,min(.12,v))
    def lay(s,f,name,a,b,wide,thick,up,**k):
        # extend: metres added at each end for the bend there, a number or (start, end). Pieces of one straight only just overlap, so a change of slope leaves no edge
        ex=k.pop('extend',0);ex=ex if isinstance(ex,tuple) else (ex/2,ex/2);P=s.drape(a,b,.08,True) if name=='Road' else s.drape(a,b);L=math.dist(a,b)
        if L<.05: return
        u=((b[0]-a[0])/L,(b[1]-a[1])/L)
        for i,(p,q) in enumerate(zip(P,P[1:])):
            e,o=ex[0] if i==0 else .04,ex[1] if i==len(P)-2 else .04;l=math.dist(p[:2],q[:2]) or 1;g=(q[2]-p[2])/l
            if name=='Road' and wide>=2.8: k['roll']=math.atan(s.lean(p,q,wide))  # a road leans with the land, so that the land does not stick out on one side
            if name=='Road' and wide>=2.8:  # where the land bulges the whole piece lies a little higher, so that no grass comes through
                n=(-(q[1]-p[1])/l,(q[0]-p[0])/l);r_=math.tan(k['roll']);z=[s.roadland(p[0]+(q[0]-p[0])*t+n[0]*w*wide,p[1]+(q[1]-p[1])*t+n[1]*w*wide)-(p[2]+(q[2]-p[2])*t+r_*w*wide) for t in(.1,.5,.9) for w in(-.42,0,.42)];m=min(max(0,max(z)-up+.04),.2);p,q=(*p[:2],p[2]+m),(*q[:2],q[2]+m)
            s.beam(f,name,(p[0]-u[0]*e,p[1]-u[1]*e,p[2]-g*e+up-thick/2),(q[0]+u[0]*o,q[1]+u[1]*o,q[2]+g*o+up-thick/2),wide,thick,**k)
    # ---- parts
    def item(s,cls,props,kids=''):
        s.n+=1;return f'<Item class="{cls}" referent="{s.prefix}{s.n}"><Properties>{props}</Properties>{kids}</Item>'
    def part(s,f,name,x,y,h,size,u=(1,0),pitch=0,col=(200,200,200),mat=PLASTIC,solid=False,clear=0,shape=1,kids='',roll=0):
        # u is the direction the length points in, pitch tips it up
        if mat==GLASS: mat=PLASTIC  # real glass is slow to draw
        shade=solid and not clear and min(size[0],size[2])>=3 and size[1]>=2.5 or name in SHADE
        if f.startswith('Station ') and any(w in name.lower() for w in COVER) and not name.endswith(('brace','truss','edge','post')): solid=True
        n=math.hypot(*u);dx,dz=u[0]/n,-u[1]/n;cp,sp=math.cos(pitch),math.sin(pitch);ex,ey,ez=(dx*cp,sp,dz*cp),(-dx*sp,cp,-dz*sp),(-dz,0,dx)
        if roll: c,q=math.cos(roll),math.sin(roll);ey,ez=tuple(ey[i]*c+ez[i]*q for i in range(3)),tuple(ez[i]*c-ey[i]*q for i in range(3))
        m=''.join(f'<R{i}{j}>{v:.5g}</R{i}{j}>' for i in range(3) for j,v in enumerate((ex[i],ey[i],ez[i])))
        b=lambda v:'true' if v else 'false';c=0xFF000000|col[0]<<16|col[1]<<8|col[2];L,H,W=(max(.05,v*SPM) for v in size)
        X,Y,Z=(x-s.cx)*SPM,h*SPM,-(y-s.cy)*SPM
        s.f.setdefault(f,[]).append(s.item('Part',f'<string name="Name">{escape(name)}</string><CoordinateFrame name="CFrame"><X>{X:.2f}</X><Y>{Y:.3f}</Y><Z>{Z:.2f}</Z>{m}</CoordinateFrame><Vector3 name="size"><X>{L:.2f}</X><Y>{H:.2f}</Y><Z>{W:.2f}</Z></Vector3><Color3uint8 name="Color3uint8">{c}</Color3uint8>'
          +(f'<float name="Transparency">{clear}</float>' if clear else '')+f'<bool name="Anchored">true</bool><bool name="CanCollide">{b(solid)}</bool><bool name="CanQuery">{b(solid)}</bool><bool name="CanTouch">false</bool><bool name="CastShadow">{b(shade)}</bool><token name="Material">{mat}</token><token name="shape">{shape}</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>',kids))
        if solid: s.solid.append((name,x,y,h,size,u,pitch))
    def beam(s,f,name,p,q,wide,high,**k):  # a bar from p to q; h is the height of its middle
        L=math.hypot(q[0]-p[0],q[1]-p[1]);T=math.sqrt(L*L+(q[2]-p[2])**2);ex=k.pop('extend',0)
        if T<.05: return
        if (T+ex)*SPM>2000:  # Studio cuts parts at 2,048 studs
            m=tuple((v+w)/2 for v,w in zip(p,q));s.beam(f,name,p,m,wide,high,extend=ex,**k);s.beam(f,name,m,q,wide,high,extend=ex,**k);return
        u=((q[0]-p[0])/L,(q[1]-p[1])/L) if L>1e-6 else (1,0)
        s.part(f,name,(p[0]+q[0])/2,(p[1]+q[1])/2,(p[2]+q[2])/2,(T+ex,high,wide),u,math.atan2(q[2]-p[2],L),**k)
    def text(s,words,face,col=(255,255,255),back=None):
        rgb=lambda n,c:f'<Color3 name="{n}"><R>{c[0]/255:.3f}</R><G>{c[1]/255:.3f}</G><B>{c[2]/255:.3f}</B></Color3>'
        l=s.item('TextLabel',f'<string name="Name">Text</string><string name="Text">{escape(words)}</string><UDim2 name="Size"><XS>1</XS><XO>0</XO><YS>1</YS><YO>0</YO></UDim2><bool name="TextScaled">true</bool><token name="Font">19</token><float name="BackgroundTransparency">{0 if back else 1}</float>'+rgb('TextColor3',col)+(rgb('BackgroundColor3',back) if back else ''))
        return s.item('SurfaceGui',f'<string name="Name">Sign</string><token name="Face">{face}</token><token name="SizingMode">1</token><float name="PixelsPerStud">30</float><float name="MaxDistance">500</float>',l)
    both=lambda s,w,**k:s.text(w,2,**k)+s.text(w,5,**k)  # the two long upright faces of a part

    # ---- tracks
    def tracks(s):
        drawn=None;lines=[]
        if s.span: s.near_=shapely.ops.substring(s.E.line,*s.span).buffer(60,cap_style='flat')
        for l in [s.P[k].line for k in('east5','west5','east6','west6')]+[LineString(c) for c in s.R['sidings']]:
            if s.span: l=l.intersection(s.near_)
            for q in parts_of(l.difference(drawn) if drawn is not None else l):
                if q.length>8: lines.append(q)
            b=l.simplify(.05).buffer(.5,quad_segs=2);drawn=b if drawn is None else drawn.union(b)
        s.lines=lines
        for l in lines:
            q=l.simplify(.2);cut_=sorted({q.project(Point(p)) for p in q.coords}|{q.project(Point(s.E.on(d))) for d,h0,h1,h2 in zip(s.rows[1:],s.rowh,s.rowh[1:],s.rowh[2:]) if abs(h0-2*h1+h2)>.04 and Point(s.E.on(d)).distance(q)<9})
            c=[(p.x,p.y,s.bed(p.x,p.y)) for p in(q.interpolate(v) for v in cut_)]
            for a,b in zip(c,c[1:]):
                up=lambda p,h,t=0:(p[0]-uy*t,p[1]+ux*t,p[2]+h);L=math.dist(a[:2],b[:2])
                if L<.05: continue
                ux,uy=(b[0]-a[0])/L,(b[1]-a[1])/L
                s.beam('Track','Ballast',up(a,.12),up(b,.12),3.7,.24,col=(118,112,104),mat=PEBBLE,extend=.15)
                for t in(-.57,.57): s.beam('Track','Rail',up(a,.32,t),up(b,.32,t),.09,.16,col=(120,96,80),mat=METAL,extend=.03)
        s.allrun=shapely.union_all([p.line.simplify(.1).buffer(1.7,quad_segs=2) for p in s.P.values()]+[LineString(c).buffer(1.7,quad_segs=2) for c in s.R['sidings']]);shapely.prepare(s.allrun)
    def wires(s):
        # portals every 50 m over both tracks, left out where a station hall or a road is in the way
        E,W=s.E,s.W;d=s.span[0] if s.span else 20;last={};run={'e':[],'w':[]};lanes=s.streets_().buffer(-.6);shapely.prepare(lanes)
        while d<(s.span[1] if s.span else E.length-5):
            sp=(E.side(d,W.line) or 4);lo,hi=min(0,sp)-2.9,max(0,sp)+2.9;p=E.on(d);h=s.bed(*p);u=E.at(d)[2]
            inside=any(a-2<d<b+2 for a,b in s.platspan);road=any(s.crossroads and Point(E.on(d,t)).distance(s.crossroads)<3 or h-s.high(*E.on(d,t))<1.5 and lanes.intersects(Point(E.on(d,t))) for t in(lo,hi))
            clash=inside or any(s.allrun.intersects(Point(E.on(d,t))) for t in(lo,hi))
            if not clash and not road:
                for t in(lo,hi): s.beam('Wires','Portal post',(*E.on(d,t),h),(*E.on(d,t),h+6.3),.28,.28,col=(142,146,150),mat=METAL,solid=False)
                s.beam('Wires','Portal',(*E.on(d,lo),h+6.15),(*E.on(d,hi),h+6.15),.25,.3,col=(142,146,150),mat=METAL)
            for k,t in(('e',0),('w',sp)):
                q=(*E.on(d,t),h+WIRE)
                run[k].append(q)
            # shorter spans in bends, so the wire stays over the track
            d+=(62 if s.span is None else 50) if abs(angle(math.atan2(u[1],u[0]),math.atan2(*E.at(min(d+62,E.length))[2][::-1])))<.03 else 25
        for c in run.values():
            i=0  # one piece of wire for as long as it hangs straight
            while i<len(c)-1:
                j=i+1
                while j+1<len(c) and j-i<6 and all(math.dist(c[k],[a+(b-a)*math.dist(c[i],c[k])/math.dist(c[i],c[j+1]) for a,b in zip(c[i],c[j+1])])<.12 for k in range(i+1,j+1)): j+=1
                s.beam('Wires','Overhead wire',c[i],c[j],.03,.03,col=(60,56,52));i=j

    # ---- roads, crossings, flyovers and water
    def roads(s):
        s.cross=[];cr=[];halls=shapely.union_all([h.buffer(.8) for h in s.halls+s.taken]);ontrack=s.allrun.difference(shapely.union_all([shapely.ops.substring(l,max(0,m-20),m+20).buffer(w/2+1) for _,_,_,w,l,m,_ in s.under]))  # streets stop at the tracks, except below a bridge
        for r in s.R['roads']:
            l=LineString(r['points']);w=s.width(r)
            up=[LineString(b) for b in r['bridge'] if LineString(b).distance(s.E.line)<4];low=[LineString(b) for b in r['tunnel']]
            if up: s.flyover(l,up,w);continue
            if s.mapped(l): continue
            for b in low: l=l.difference(b.buffer(.5))
            if r['kind'] in('service','living_street') and not l.crosses(s.E.line) and min(l.distance(Point(q['at'])) for q in s.R['stations'])>170: continue
            level=any(q.crosses(s.E.line) for q in parts_of(l)) and not any(LineString(b).distance(l)<6 for b in s.R['bridges'])
            for q in parts_of(l):
                if not level: q=q.difference(ontrack)
                if r['kind'] in('service','living_street','residential') and len(parts_of(q.difference(halls)))<2: q=q.difference(halls)  # it ends at the door of a station
                for z in parts_of(q):
                    if z.length<1: continue
                    c=list(z.simplify(.7).coords);main=WAY[r['kind']]>=6
                    tips={tuple(r['points'][k]) for k in(0,-1)};turn=lambda i:0 if i in(0,len(c)-1) else abs(angle(math.atan2(c[i][1]-c[i-1][1],c[i][0]-c[i-1][0]),math.atan2(c[i+1][1]-c[i][1],c[i+1][0]-c[i][0])))
                    ends=[min(w*.5,w/2*math.tan(min(turn(i),2)/2)+.06) if 0<i<len(c)-1 else min(w*.175,1) if tuple(c[i]) in tips else .04 for i in range(len(c))]
                    for n_,(a,b) in enumerate(zip(c,c[1:])):
                        s.lay('Rail roads','Road',a,b,w,.5,.15 if main else .12,col=(62,63,68) if main else (84,84,88),extend=(ends[n_],ends[n_+1]))
            if level:
                x=l.intersection(s.E.line)
                for q in getattr(x,'geoms',[x]):
                    if q.geom_type!='Point': continue
                    i=l.project(q);a,b=l.interpolate(max(0,i-3)),l.interpolate(min(l.length,i+3));n=math.dist((a.x,a.y),(b.x,b.y)) or 1;u=((b.x-a.x)/n,(b.y-a.y)/n)
                    s.cross.append((q.x,q.y,u,w,r['kind'],s.E.line.project(q)));cr.append(Point(q.x,q.y).buffer(w/2+7))
        # one crossing where a street is drawn as two lines
        keep=[]
        for c in sorted(s.cross,key=lambda c:-c[3]):
            if all(abs(c[5]-k[5])>14 for k in keep) and not any(a-4<c[5]<b+4 for a,b in s.platspan): keep.append(c)
        s.cross=sorted(keep,key=lambda c:c[5])
        for x,y,u,w,kind,d in s.cross:
            sp=s.E.side(d,s.W.line) or 4;h=s.bed(x,y);tx,ty=s.E.at(d)[2];sgn=1 if u[0]*-ty+u[1]*tx>0 else -1;v=(u[0]*sgn,u[1]*sgn)  # points to the left of the line
            sin=max(.35,abs(v[0]*-ty+v[1]*tx));o=lambda k,t=0:(x+v[0]*k-v[1]*t,y+v[1]*k+v[0]*t)
            s.beam('Crossings','Crossing deck',(*o(-3.4/sin),h+.2),(*o((sp+3.4)/sin),h+.2),w+1,.36,col=(86,84,82),mat=CONCRETE)
            for k,e in((-4.6/sin,1),((sp+4.6)/sin,-1)):
                t=(w/2+.6)*e;P=o(k,-t);far=o(k,t);s.part('Crossings','Crossing post',*P,h+1.3,(.25,2.6,.25),v,col=(235,235,235))
                s.part('Crossings','Crossing cross',*P,h+2.8,(.15,1,.2),v,col=(200,30,30),roll=.8);s.part('Crossings','Crossing cross',*P,h+2.8,(.15,1,.2),v,col=(240,240,240),roll=-.8)
                s.gates.append((P,far,h,d,w+1.2))
        # one guard hut for each bigger crossing
        for x,y,u,w,kind,d in s.cross:
            if WAY[kind]<5: continue
            sp=s.E.side(d,s.W.line) or 4;q=next((q for q in(s.E.on(d+k*(w/2+o),t) for o in(4,6,9,13) for t in(max(sp,0)+6,min(sp,0)-6) for k in(1,-1)) if not s.taken_by(Point(q).buffer(1.9))),None)
            if q: s.part('Crossings','Guard hut',*q,s.bed(x,y)+1.4,(2.4,2.8,2.4),s.E.at(d)[2],col=(236,226,200),mat=CONCRETE,solid=True)
        s.crossroads=shapely.union_all(cr) if cr else None
    def streets_(s):
        """Everything the streets on the ground cover, without their bridges and tunnels."""
        if getattr(s,'lanes_of',None) is not s.R['roads']:
            s.lanes_of=s.R['roads'];z=[]
            for r in s.R['roads']:
                l=LineString(r['points'])
                for b in r['bridge']+r['tunnel']: l=l.difference(LineString(b).buffer(1))
                if not l.is_empty: z.append(l.buffer(s.width(r)/2+.3,quad_segs=2))
            s.lanes=shapely.union_all(z);shapely.prepare(s.lanes)
        return s.lanes
    def taken_by(s,g): return s.streets_().intersects(g) or s.avoid is not None and s.avoid.intersects(g)
    def flyover(s,l,up,w):
        twins=shapely.union_all([LineString(r['points']).buffer(s.width(r)/2-.1,cap_style='flat',quad_segs=2) for r in s.R['roads'] if any(LineString(b).distance(s.E.line)<4 for b in r['bridge']) and list(l.coords)!=[tuple(p) for p in r['points']]])  # the other direction, right beside this one
        # level over the railway, then down to the ground at 7 percent
        T=7.9;span=[(l.project(Point(b.coords[0])),l.project(Point(b.coords[-1]))) for b in up];x=l.project(shapely.ops.nearest_points(l,s.E.line)[0])
        a,b=min(min(p) for p in span),max(max(p) for p in span);a,b=max(a,x-60),min(b,x+60);base=s.bed(*l.interpolate(x).coords[0])
        def H(d): p=l.interpolate(min(max(d,0),l.length));return max(0,base+T-.07*max(a-d,d-b,0)-s.high(p.x,p.y))+s.high(p.x,p.y)-base
        c=list(l.simplify(.5).segmentize(58).coords);d=0
        for p,q in zip(c,c[1:]):
            L=math.dist(p,q);h1,h2=H(d),H(d+L);d+=L
            g1,g2=s.high(*p)-base,s.high(*q)-base
            if h1-g1<=.05 and h2-g2<=.05: s.lay('Rail roads','Road',p,q,w,.4,.09,col=(62,63,68),extend=1);continue
            t=1.1;s.beam('Flyovers','Flyover',(*p,base+h1-t/2),(*q,base+h2-t/2),w+.8,t,col=(150,150,146),mat=CONCRETE,solid=True,extend=.4)
            s.beam('Flyovers','Flyover road',(*p,base+h1+.02),(*q,base+h2+.02),w-.4,.05,col=(62,63,68),extend=.3)
            ux,uy=(q[0]-p[0])/L,(q[1]-p[1])/L
            for e in(-1,1):
                side=LineString([(p[0]-uy*e*(w/2+.2),p[1]+ux*e*(w/2+.2)),(q[0]-uy*e*(w/2+.2),q[1]+ux*e*(w/2+.2))])
                for z in parts_of(side.difference(twins)):  # no wall where the other direction runs on
                    if z.length<2: continue
                    (a1,a2),(b1,b2)=z.coords[0],z.coords[-1];k=lambda x,y:base+h1+(h2-h1)*side.project(Point(x,y))/L+.45;s.beam('Flyovers','Flyover wall',(a1,a2,k(a1,a2)),(b1,b2,k(b1,b2)),.25,.9,col=(182,182,178),mat=CONCRETE,solid=True,extend=.2)
            if w>8 and L>20:
                x,y=(p[0]+q[0])/2-uy*(w/2+.2),(p[1]+q[1])/2+ux*(w/2+.2);z=base+(h1+h2)/2;s.part('Flyovers','Street lamp',x,y,z+4,(.16,8,.16),(ux,uy),col=(226,228,228),mat=METAL);s.part('Flyovers','Street lamp',x+uy*1.3,y-ux*1.3,z+8,(.25,.12,2.8),(ux,uy),col=(226,228,228),mat=METAL)
            for v in(.5,.35,.65,.2,.8):  # a pillar off the tracks and the streets
                m=(p[0]+(q[0]-p[0])*v,p[1]+(q[1]-p[1])*v);low=g1+(g2-g1)*v-.5;hm=h1+(h2-h1)*v-1.1-low
                if hm<1.5 or Point(m).distance(s.allrun)<2 or s.taken_by(LineString([(m[0]-uy*min(w*.3,2.5),m[1]+ux*min(w*.3,2.5)),(m[0]+uy*min(w*.3,2.5),m[1]-ux*min(w*.3,2.5))]).buffer(.8)): continue
                s.part('Flyovers','Flyover pillar',*m,base+low+hm/2,(1.4,hm,min(w*.6,5)),(ux,uy),col=(158,158,154),mat=CONCRETE,solid=True);break
        s.flyspans.append(l.buffer(w/2+1.5))
    def bridges(s):
        for b in s.R['bridges']:
            a,c=b[0],b[-1];L=math.dist(a,c)
            if L<8: continue
            u=((c[0]-a[0])/L,(c[1]-a[1])/L);d1,d2=(s.E.line.project(Point(p)) for p in(a,c))
            for p,q,more,after in s.grown:
                if abs(min(d1,d2)-p)<25 and abs(max(d1,d2)-q)<25:
                    if d1>d2: more,after=after,more
                    a,c=(a[0]-u[0]*more,a[1]-u[1]*more),(c[0]+u[0]*after,c[1]+u[1]*after);L+=more+after
            h=s.bed(*a);h2=s.bed(*c)
            s.beam('Track','Bridge deck',(*a,h-.35),(*c,h2-.35),4.6,.7,col=(150,150,146),mat=CONCRETE,solid=True,extend=1)
            for k in range(1,round(L/30)):  # piers stand in the river or beside the road below
                x,y=a[0]+u[0]*L*k/round(L/30),a[1]+u[1]*L*k/round(L/30);g=s.high(x,y)-1;top=h+(h2-h)*k/round(L/30)-.7
                if top-g>1.5 and not s.dug.intersects(LineString([(x-u[1]*2,y+u[0]*2),(x+u[1]*2,y-u[0]*2)]).buffer(.8)): s.part('Track','Bridge pier',x,y,(top+g)/2,(1.6,top-g,4),u,col=(158,158,154),mat=CONCRETE,solid=True)
            for t in(-2.05,2.05): s.beam('Track','Bridge girder',(a[0]-u[1]*t,a[1]+u[0]*t,h+.75),(c[0]-u[1]*t,c[1]+u[0]*t,h2+.75),.3,1.1,col=(92,104,100),mat=METAL,solid=False)
            if L>40:  # long spans over a river carry steel trusses
                n=max(4,round(L/9))
                for t in(-2.35,2.35):
                    P=lambda i,z:(a[0]+u[0]*L*i/n-u[1]*t,a[1]+u[1]*L*i/n+u[0]*t,h+(h2-h)*i/n+z)
                    s.beam('Track','Truss top',P(1,6.7),P(n-1,6.7),.3,.3,col=(92,104,100),mat=METAL)
                    for i in range(n): s.beam('Track','Truss',P(i,1 if i%2==0 else 6.7),P(i+1,6.7 if i%2==0 else 1),.22,.22,col=(92,104,100),mat=METAL)
    def water(s):
        BLUE=(74,104,98)
        for r in s.R['water']:
            if 'line' in r:
                c=list(LineString(r['line']).simplify(1.5).coords);w={'river':10,'canal':8}.get(r['kind'],3)
                if any(LineString(r['line']).distance(g)<3 for g,_ in s.lakes): continue
                for z in parts_of(LineString(c).difference(s.pits.buffer(14))):  # piped below the streets that dip under the railway
                    c=list(z.coords)
                    for a,b in zip(c,c[1:]): s.lay('Rail water','River',a,b,w,.3,.05,col=BLUE,extend=w*.3)
        for g,lv in s.lakes:
            g=g.buffer(3).intersection(s.zone);x0,y0,x1,y1=g.bounds;tall=y1-y0>x1-x0;y=y0 if not tall else x0
            while y<(y1 if not tall else x1):
                z=g.intersection(LineString([(x0-1,y+5),(x1+1,y+5)]) if not tall else LineString([(y+5,y0-1),(y+5,y1+1)]))
                for q in parts_of(z):
                    if q.length>1.5: a,b=q.coords[0],q.coords[-1];s.beam('Rail water','River',(*a,lv-.1),(*b,lv-.1),10,.2,col=BLUE,extend=2)
                y+=10

    # ---- stations. s runs along the eastbound track, t is metres to the left of it
    def box(s,f,name,s0,s1,t0,t1,h0,h1,**k):
        a,b=s.E.on(s0,(t0+t1)/2),s.E.on(s1,(t0+t1)/2);z=s.hb+(h0+h1)/2;s.beam(f,name,(*a,z),(*b,z),abs(t1-t0),h1-h0,**k)
    def wall(s,f,name,axis,at,lo,hi,h0,h1,gaps=(),thick=.15,**k):
        # an upright wall along s (axis 's', at a fixed t) or across the tracks (axis 't', at a fixed s), open at the gaps
        cuts=sorted((max(lo,a),min(hi,b)) for a,b in gaps if b>lo and a<hi);x=lo
        for a,b in cuts+[(hi,hi)]:
            if a-x>.25:
                if axis=='s': s.box(f,name,x,a,at-thick/2,at+thick/2,h0,h1,**k)
                else: s.box(f,name,at-thick/2,at+thick/2,x,a,h0,h1,**k)
            x=max(x,b)
    def stairs(s,f,a,b,w,moving=False):
        # a walkable slope from a to b, both (s, t, h), with step edges drawn on it
        p,q=((*s.E.on(e[0],e[1]),s.hb+e[2]) for e in(a,b));L=math.hypot(q[0]-p[0],q[1]-p[1]);rise=q[2]-p[2];T=.3;c=T/2*math.sqrt(1+(rise/L)**2)
        s.beam(f,'Escalator' if moving else 'Stairs',(p[0],p[1],p[2]-c),(q[0],q[1],q[2]-c),w,T,col=(70,72,76) if moving else (176,174,168),mat=METAL if moving else CONCRETE,solid=True,extend=.12)
        n=max(3,round(abs(rise)/1.5));u=((q[0]-p[0])/L,(q[1]-p[1])/L)
        for i in range(n): w_=(i+.5)/n;s.part(f,'Step edge',p[0]+(q[0]-p[0])*w_,p[1]+(q[1]-p[1])*w_,p[2]+rise*w_+.02,(.12,.06,w-.1),u,col=(230,190,40) if moving else (120,118,112))
        for e in(-1,1): s.beam(f,'Handrail',(p[0]-u[1]*e*w/2,p[1]+u[0]*e*w/2,p[2]+.5),(q[0]-u[1]*e*w/2,q[1]+u[0]*e*w/2,q[2]+.5),.08,1,col=(40,42,46) if moving else (170,176,182),mat=METAL,solid=True)
    def triangle(s,f,name,A,B,C,thick,col,mat=METAL):
        # a sloping triangle out of two wedges; the corners are (x, y, height)
        for c,m,z in hills.wedges(*[((x-s.cx)*SPM,h*SPM,-(y-s.cy)*SPM) for x,y,h in(A,B,C)],thick*SPM):
            R=''.join(f'<R{i}{j}>{m[i][j]:.5g}</R{i}{j}>' for i in range(3) for j in range(3))
            s.f.setdefault(f,[]).append(s.item('WedgePart',f'<string name="Name">{name}</string><CoordinateFrame name="CFrame"><X>{c[0]:.2f}</X><Y>{c[1]:.3f}</Y><Z>{c[2]:.2f}</Z>{R}</CoordinateFrame><Vector3 name="size"><X>{z[0]:.2f}</X><Y>{z[1]+.1:.2f}</Y><Z>{z[2]+.1:.2f}</Z></Vector3><Color3uint8 name="Color3uint8">{0xFF000000+col[0]*65536+col[1]*256+col[2]}</Color3uint8><token name="Material">{mat}</token><bool name="Anchored">true</bool><bool name="CanCollide">true</bool><bool name="CanTouch">false</bool><bool name="CanQuery">false</bool><bool name="CastShadow">false</bool><token name="TopSurface">0</token><token name="BottomSurface">0</token>'))
    def roof(s,f,kind,s0,s1,t0,t1,h,col,rise=None):
        w=t1-t0;m=(t0+t1)/2;r=rise or min(2.2,w*.16);P=lambda d,t,z:(*s.E.on(d,t),s.hb+z);n=max(1,round((s1-s0)/60))
        if kind=='hip':  # tiles that slope down on all four sides
            r=rise or 2.6;k=min((s1-s0)/2-.5,w/2);a,b,c,e=P(s0,t0,h),P(s1,t0,h),P(s1,t1,h),P(s0,t1,h);p,q=P(s0+k,m,h+r),P(s1-k,m,h+r)
            for T in((a,b,q),(a,q,p),(c,e,p),(c,p,q),(b,c,q),(e,a,p)): s.triangle(f,'Tiled roof',*T,.25,col,BRICK)
            s.box(f,'Roof edge',s0,s1,t0,t1,h-.2,h-.02,col=(238,236,228),mat=METAL);return
        for i in range(n):
            a,b=s0+(s1-s0)*i/n,s0+(s1-s0)*(i+1)/n
            if kind=='flat': s.box(f,'Roof',a,b,t0,t1,h,h+.3,col=col,mat=METAL,solid=False);continue
            pts={'gable':[(0,0),(.5,1),(1,0)],'wing':[(0,1),(.4,.15),(1,.7)],'arch':[(0,0),(.17,.6),(.38,.95),(.62,.95),(.83,.6),(1,0)],'lean':[(0,0),(.12,.62),(.3,1),(1,0)]}[kind]
            for (u0,z0),(u1,z1) in zip(pts,pts[1:]):
                # each slope is one slab that spans the length; its own length runs across the tracks
                g=(a+b)/2;p,q=P(g,t0+w*u0,h+r*z0),P(g,t0+w*u1,h+r*z1);s.beam(f,'Roof',p,q,b-a,.2,col=col,mat=METAL,extend=.1)
    def sign(s,f,words,d,t,h,wide,high,across=False,col=(255,255,255),back=(24,70,130)):
        x,y=s.E.on(d,t);u=s.E.at(d)[2];u=(-u[1],u[0]) if across else u
        s.part(f,'Sign',x,y,s.hb+h,(wide,high,.12),u,col=back,kids=s.both(words,col=col))
    def platforms(s,st):
        # cross-sections of the mapped platforms, with the edge that faces a track moved to where a train's doors are
        o=[];tr=[p.line for p in s.P.values()]+[LineString(c) for c in s.R['sidings'] if LineString(c).distance(Point(st['at']))<300]
        polys=[Polygon(p) for p in st['platforms']]
        if st['name']=='Palmerah':  # not drawn in the map data: beside both tracks, as long as the others
            d=s.E.line.project(Point(st['at']));sp=s.E.side(d,s.W.line)
            polys=[Polygon([s.E.on(d+a,t) for a,t in((-75,t0),(145,t0),(145,t1),(-75,t1))]) for t0,t1 in((-6.6,-1.6),(sp+1.6,sp+8))]
        for g in polys:
            c=[s.E.line.project(Point(p)) for p in g.exterior.coords];a,b=min(c),max(c)
            if b-a<100: continue
            n=round((b-a)/20);cs=[]
            for i in range(n+1):
                d=a+(b-a)*i/n;x,y,u=s.E.at(min(max(d,a+1.5),b-1.5));z=g.intersection(LineString([(x+u[1]*60,y-u[0]*60),(x-u[1]*60,y+u[0]*60)]))
                if z.is_empty: continue
                v=[(p[0]-x)*-u[1]+(p[1]-y)*u[0] for q in getattr(z,'geoms',[z]) for p in q.coords];t0,t1=min(v),max(v);m=(t0+t1)/2
                k=[q for q in(s.E.side(d,l) for l in tr) if q is not None];r=[q for q in k if q<=m];l=[q for q in k if q>m]
                f0=bool(r) and t0-max(r)<4.2;f1=bool(l) and min(l)-t1<4.2
                if f0: t0=max(r)+1.6
                elif r: t0=max(t0,max(r)+2)
                if f1: t1=min(l)-1.6
                elif l: t1=min(t1,min(l)-2)
                if t1-t0<4.5 and not f0: t0=max(t1-4.5,(max(r)+2) if r else -99)
                if t1-t0<4.5 and not f1: t1=min(t0+4.5,(min(l)-2) if l else 99)
                cs.append((d,t0,t1,f0,f1))
            if len(cs)>4: o.append(cs)
        return o
    def platform(s,st,cs,look,holes,skip):
        f='Station '+st['name'];n=len(cs)
        f0=sum(c[3] for c in cs)>n/2;f1=sum(c[4] for c in cs)>n/2;gapd=lambda d:any(a-1<d<b+1 for a,b in skip)
        for i,(p,q) in enumerate(zip(cs,cs[1:])):
            a,b=p[0],q[0];E=s.E.on;w=min(p[2]-p[1],q[2]-q[1]);mid=lambda c:c[1]+w/2 if f0 and not f1 else c[2]-w/2 if f1 and not f0 else (c[1]+c[2])/2;z=s.hb
            B=lambda nm,ta,tb,w_,h0,h1,**k:s.beam(f,nm,(*E(a,ta),z+(h0+h1)/2),(*E(b,tb),z+(h0+h1)/2),w_,h1-h0,**k)
            B('Platform',mid(p),mid(q),w,0,PLAT,col=(186,182,174),mat=CONCRETE,solid=True,extend=.05)
            for on,sg,k in((f0,1,1),(f1,-1,2)):
                if on: B('Platform edge',p[k]+sg*.15,q[k]+sg*.15,.3,PLAT,PLAT+.02,col=look.get('edge',(240,240,236)));B('Yellow line',p[k]+sg*.95,q[k]+sg*.95,.4,PLAT,PLAT+.025,col=(244,196,40))
                else:  # the back of the platform is fenced, open where a hall or its steps join
                    t=(p[k]+q[k])/2+sg*.08;s.wall(f,'Platform fence','s',t,a,b,PLAT,PLAT+1.15,holes.get(k,()),.1,col=(208,212,216),mat=METAL,solid=True)
            tm=(mid(p)+mid(q))/2;m=(a+b)/2;isl=f0 and f1;back=tm if isl else (tm-w/2+.7 if f1 else tm+w/2-.7)
            # the roof is open over the stairs to the hall, and nothing stands in their way
            open_=[(lo,hi) for g,lo,hi,t0,t1 in s.stairwells if g==f and t0<tm+w/2 and t1>tm-w/2];hole=lambda lo,hi:any(lo<y and hi>x for x,y in open_)
            for a_,b_ in(remains(a,b,open_) if 0<i<n-2 else ()):
                s.roof(f,look['canopy'],a_,b_,tm-w/2+(.2 if f0 else -.3),tm+w/2-(.2 if f1 else -.3),PLAT+3.35,look.get('shelter',look['roof']),rise=.55)
            if 0<i<n-2:
                if not gapd(a) and not hole(a-.3,a+.3): s.part(f,'Canopy column',*E(a,back),z+PLAT+1.75,(.28,3.5,.28),s.E.at(a)[2],col=look.get('post',look['accent']),mat=METAL,solid=True)
            if not gapd(m):
                if i%2==0 and not hole(m-2,m+2): s.box(f,'Bench',m-2,m+2,back-.25,back+.25,PLAT+.38,PLAT+.5,col=look['accent'],mat=METAL,solid=True);s.box(f,'Bench leg',m-1.6,m+1.6,back-.06,back+.06,PLAT,PLAT+.38,col=(80,82,86),mat=METAL)
                if i%4==1 and not hole(m-5,m+5):
                    s.sign(f,st['name'].upper(),m,back,PLAT+2.55,3.2,.6);up=0 if look['canopy']=='flat' else .45;s.box(f,'Lamp',m-5,m+5,tm-.1,tm+.1,PLAT+3.24+up,PLAT+3.36+up,col=(255,250,232),mat=NEON)
                    for k in(-1.3,1.3): s.box(f,'Sign rod',m+k-.03,m+k+.03,back-.03,back+.03,PLAT+2.8,PLAT+3.37+up,col=(120,124,128),mat=METAL)
    def gateline(s,f,d,t0,t1,h,along=False):
        # ticket gates in a row, 1.1 m apart. along=True puts the row along the tracks
        k=t0+.4
        while k<t1-.3:
            if along: s.box(f,'Ticket gate',k-.1,k+.1,d-.7,d+.7,h,h+1.05,col=(70,74,80),mat=METAL,solid=True)
            else: s.box(f,'Ticket gate',d-.7,d+.7,k-.1,k+.1,h,h+1.05,col=(70,74,80),mat=METAL,solid=True)
            k+=1.1
    def concourse(s,st,look,s0,s1,t0,t1,plats,gaps_t0=(),gaps_t1=(),gaps_s0=(),gaps_s1=(),roof=True,both_ends=True):
        # a hall over the tracks, with stairs and an escalator down to every platform
        f='Station '+st['name'];g0=list(gaps_s0);g1=list(gaps_s1);s.keep(s0,s1,t0,t1)
        s.box(f,'Hall floor',s0,s1,t0,t1,DECK-.5,DECK,col=(196,196,194),mat=CONCRETE,solid=True)
        for cs in plats:
            c=min(cs,key=lambda c:abs(c[0]-(s0+s1)/2));side_=1.7 if c[2]-c[1]>5 else .75;a,b=c[1]+(side_ if c[3] else .3),c[2]-(side_ if c[4] else .3);w=min(1.7,(b-a)/2-.05) if b-a>2.4 else b-a
            run=(DECK-PLAT)/math.tan(math.radians(33));tt=[a+w/2,b-w/2] if b-a>2.4 else [(a+b)/2]
            for end,d,e,G in((1,s1,1,g1),(0,s0,-1,g0)):
                if not (end or both_ends) or not cs[0][0]<d+e*run<cs[-1][0]: continue
                for k,t in enumerate(tt): s.stairs(f,(d+e*run,t,PLAT),(d,t,DECK),w-.1,moving=k==0 and len(tt)>1)
                G.append((tt[0]-w/2,tt[-1]+w/2));low=d+e*(run-1.2);s.stairwells.append((f,min(d,low),max(d,low),a,b))
                # a roof of its own that climbs with the stairs, high enough to walk under
                z=lambda k,h:(*s.E.on(k,(a+b)/2),s.hb+h);rise=(DECK-PLAT)*1.2/run
                s.beam(f,'Stair roof',z(low,PLAT+rise+2.75),z(d+e*.2,DECK+2.75),b-a+.5,.15,col=look.get('shelter',look['roof']),mat=METAL)
                for t in(a-.1,b+.1): s.part(f,'Stair roof post',*s.E.on(low,t),s.hb+PLAT+(rise+2.7)/2,(.14,rise+2.7,.14),s.E.at(low)[2],col=look.get('post',look['accent']),mat=METAL)
            for d in(s0+.6,s1-.6): s.part(f,'Hall column',*s.E.on(d,(a+b)/2),s.hb+(PLAT+DECK-.5)/2,(.6,DECK-.5-PLAT,.6),s.E.at(d)[2],col=look['wall'],mat=CONCRETE,solid=True)
        # counters, small shops and signs along the walls, clear of the stairs and doors
        rnd=random.Random(int(s0));goods=[('LOKET',look['accent']),('TOILET',(60,90,130)),('MUSALA',(40,120,80)),('ROTI',(150,90,50)),('KOPI',(80,56,44)),('MINIMARKET',(200,50,46)),('INFORMASI',look['accent'])];i=0
        for t,e,G in((t0,1,gaps_t0),(t1,-1,gaps_t1)):
            d=s0+9
            while d<s1-9:
                if not any(a-4<d<c+4 for a,c in G):
                    w,c=goods[i%len(goods)];i+=1;s.box(f,'Kiosk',d-2,d+2,min(t+e*.2,t+e*1.7),max(t+e*.2,t+e*1.7),DECK,DECK+2.3,col=(228,226,220),solid=True);s.box(f,'Kiosk front',d-1.8,d+1.8,min(t+e*1.7,t+e*1.76),max(t+e*1.7,t+e*1.76),DECK+.9,DECK+1.8,col=(70,84,96),mat=GLASS);s.sign(f,w,d,t+e*1.8,DECK+2.2,3.6,.55,back=c)
                d+=11
        H=3.7;top=DECK+H+look.get('upper',0);side=lambda ax,at:look.get('wall1',look['wall']) if ax=='s' and at==t1 else look['wall']
        for ax,at,lo,hi,G in(('t',s0,t0,t1,g0),('t',s1,t0,t1,g1),('s',t0,s0,s1,gaps_t0),('s',t1,s0,s1,gaps_t1)):
            s.wall(f,'Hall wall',ax,at,lo,hi,DECK,DECK+1.1,G,.2,col=side(ax,at),mat=CONCRETE,solid=True)
            s.wall(f,'Hall window',ax,at,lo,hi,DECK+1.1,DECK+H-.5,G,.1,col=(150,190,210),mat=GLASS,clear=.55,solid=True)
            s.wall(f,'Hall band',ax,at,lo,hi,DECK+H-.6,DECK+H,(),.3,col=look['accent'],mat=METAL)
        if look.get('upper'): s.box(f,'Hall upper floor',s0,s1,t0,t1,DECK+H,top,col=look['wall'],mat=PLASTIC)
        if roof: s.roof(f,look['top'],s0-look.get('ends',1),s1+look.get('ends',1),t0-look.get('eaves',1),t1+look.get('eaves',1),top,look['roof'],rise=look.get('rise'))
        s.box(f,'Lamp',s0+1,s1-1,(t0+t1)/2-.15,(t0+t1)/2+.15,DECK+H-.25,DECK+H-.1,col=(255,250,232),mat=NEON)
        for d in(s0,s1): s.sign(f,'STASIUN '+st['name'].upper(),d+(-.25 if d==s0 else .25),(t0+t1)/2,DECK+H-.3,min(12,(t1-t0)*.7),1.1,across=True,back=look['accent'])
    def shell(s,f,look,s0,s1,t0,t1,base,floors,fh,doors):
        # outer walls, floor by floor. doors: (side, from, to, floor) with side s0, s1, t0 or t1
        for side,ax,at,lo,hi in(('s0','t',s0,t0,t1),('s1','t',s1,t0,t1),('t0','s',t0,s0,s1),('t1','s',t1,s0,s1)):
            for i in range(floors):
                h=base+fh*i;G=[(a,b) for sd,a,b,k in doors if sd==side and k==i]
                s.wall(f,'Hall wall',ax,at,lo,hi,h,h+.9,G,.25,col=look['wall'],mat=CONCRETE,solid=True)
                s.wall(f,'Hall window',ax,at,lo,hi,h+.9,h+2.8,G,.1,col=(150,190,210),mat=GLASS,clear=.5,solid=True)
                s.wall(f,'Hall wall',ax,at,lo,hi,h+2.8,h+fh,(),.3,col=look.get('band',look['wall']),mat=CONCRETE,solid=True)
        s.keep(s0,s1,t0,t1)
    def keep(s,s0,s1,t0,t1): s.halls.append(Polygon([s.E.on(a,t) for a,t in((s0,t0),(s1,t0),(s1,t1),(s0,t1))]))
    def hall(s,st,look,s0,s1,t0,t1,side,floors=1,joins=(),doors=None):
        # a building beside a platform, floor level with it. side is where the street is ('t0' or 't1'); joins are more openings
        f='Station '+st['name'];m=(s0+s1)/2;d=doors or [(m-3,m+3)];inner='t0' if side=='t1' else 't1';out=t1 if side=='t1' else t0;sg=1 if side=='t1' else -1
        s.box(f,'Hall floor',s0,s1,t0,t1,0,PLAT,col=(200,198,192),mat=CONCRETE,solid=True)
        s.shell(f,look,s0,s1,t0,t1,PLAT,floors,3.6,[(side,a,b,0) for a,b in d]+[(inner,m-5,m+5,0)]+list(joins))
        s.roof(f,look['top'],s0-1.2,s1+1.2,t0-(.1 if side=='t1' else 1),t1+(1 if side=='t1' else .1),PLAT+3.6*floors,look['roof'],rise=min(3.2,(t1-t0)*.2))
        for a,b in d:
            c=(a+b)/2;s.stairs(f,(c,out+sg*3.2,.05),(c,out,PLAT),b-a);s.keep(a-1,b+1,min(out,out+sg*5),max(out,out+sg*5))
        s.sign(f,look.get('board','STASIUN '+st['name'].upper()),m,out+sg*.3,PLAT+3.2,min(14,(s1-s0)*.7),1.2,back=look['accent'])
        s.gateline(f,(t0+t1)/2,s0+.4,s1-.4,PLAT,along=True) if t1-t0>6 else None
        if t1-t0>9:
            for k in(-1,1): s.box(f,'Ticket machine',m+k*5.5-.6,m+k*5.5+.6,out-sg*2,out-sg*1.4,PLAT,PLAT+1.8,col=look['accent'],mat=METAL,solid=True)
        s.box(f,'Lamp',s0+1,s1-1,(t0+t1)/2-.15,(t0+t1)/2+.15,PLAT+3.3,PLAT+3.42,col=(255,250,232),mat=NEON);return (m-5,m+5)
    def street_tower(s,st,look,d,t,sg,way=1,w=3.2):
        # a landing on the side of the hall over the tracks, with stairs and an escalator that run down along the street
        f='Station '+st['name'];a,b=(t,t+sg*w) if sg>0 else (t+sg*w,t);run=DECK/math.tan(math.radians(33));k=w/2-.1
        s.box(f,'Hall floor',d-2,d+2,a,b,DECK-.5,DECK,col=(196,196,194),mat=CONCRETE,solid=True);far=t+sg*w
        s.wall(f,'Hall wall','s',far,d-2,d+2,DECK,DECK+1.1,(),.15,col=look['wall'],mat=CONCRETE,solid=True);s.wall(f,'Hall wall','t',d-way*2,a,b,DECK,DECK+1.1,(),.15,col=look['wall'],mat=CONCRETE,solid=True)
        for i,mv in((0,True),(1,False)): q=a+k/2+.05+i*(k+.1);s.stairs(f,(d+way*(2+run),q,.05),(d+way*2,q,DECK),k,moving=mv)
        s.part(f,'Hall column',*s.E.on(d,far-sg*.4),s.hb+(DECK-.5)/2,(.5,DECK-.5,.5),s.E.at(d)[2],col=look['wall'],mat=CONCRETE,solid=True)
        s.box(f,'Roof',d-2.2,d+2.2,a,b,DECK+2.9,DECK+3.1,col=look['roof'],mat=METAL)
        e=sorted((d-way*2,d+way*(4+run)));s.keep(*e,a,b);return (d-1.9,d+1.9)
    def skywalk(s,st,look,pts,w=3,h=DECK,roof=True,end='stairs',posts=30,start=False,gaps=()):
        # a roofed footbridge along points of the map, from a hall to its far end
        f='Station '+st['name'];l=LineString(pts);c=list(l.coords);d=0
        for i,(p,q) in enumerate(zip(c,c[1:])):
            L=math.dist(p,q);u=((q[0]-p[0])/L,(q[1]-p[1])/L);z=s.hb+h;s.beam(f,'Skywalk',(*p,z-.2),(*q,z-.2),w,.4,col=(196,196,194),mat=CONCRETE,solid=True,extend=w*.5 if i<len(c)-2 else 0)
            for e in(-1,1):
                # railings stop short of a bend, so they do not block the way round it
                a,b=(w*.55 if i else 0),(w*.55 if i<len(c)-2 else 0);g=lambda k:(p[0]+u[0]*k-u[1]*e*(w/2-.05),p[1]+u[1]*k+u[0]*e*(w/2-.05),z+.55)
                if L-a-b>.5:
                    r=LineString([g(a)[:2],g(L-b)[:2]])
                    for o in gaps: r=r.difference(o)
                    for r in parts_of(r): s.beam(f,'Skywalk rail',(*r.coords[0],z+.55),(*r.coords[-1],z+.55),.1,1.1,col=look['accent'],mat=METAL,solid=True)
            if roof: s.beam(f,'Skywalk roof',(*p,z+3),(*q,z+3),w+.5,.15,col=look['roof'],mat=METAL,extend=w*.4)
            for k in range(1 if L>12 else 0,max(1,math.ceil(L/posts))):
                x,y=p[0]+u[0]*L*k/math.ceil(L/posts),p[1]+u[1]*L*k/math.ceil(L/posts)
                if not s.allrun.intersects(Point(x,y).buffer(1.2)) and not s.road_near(x,y): s.part(f,'Skywalk post',x,y,z-.4-(h-.4)/2,(.6,h-.4,.6),u,col=(170,172,174),mat=CONCRETE,solid=True)
            if roof:
                n=max(1,round(L/8))
                for k in range(n): x,y=p[0]+u[0]*L*(k+.5)/n,p[1]+u[1]*L*(k+.5)/n;s.part(f,'Skywalk frame',x-u[1]*(w/2-.1),y+u[0]*(w/2-.1),z+1.5,(.12,3,.12),u,col=(170,172,174),mat=METAL);s.part(f,'Skywalk frame',x+u[1]*(w/2-.1),y-u[0]*(w/2-.1),z+1.5,(.12,3,.12),u,col=(170,172,174),mat=METAL)
            s.halls.append(LineString([p,q]).buffer(w/2,cap_style='flat'))
        P=[(c[-1],c[-2])]*(end=='stairs')+[(c[0],c[1])]*start
        for q,o in P:
            u=((q[0]-o[0])/math.dist(q,o),(q[1]-o[1])/math.dist(q,o));run=h/math.tan(math.radians(33));r=(q[0]+u[0]*run,q[1]+u[1]*run)
            a=(*r,s.hb+.05);b=(*q,s.hb+h);c_=.15*math.sqrt(1+(h/run)**2);s.beam(f,'Stairs',(a[0],a[1],a[2]-c_),(b[0],b[1],b[2]-c_),w-.2,.3,col=(176,174,168),mat=CONCRETE,solid=True,extend=.12)
            n=9
            for i in range(n): v=(i+.5)/n;s.part(f,'Step edge',a[0]+(b[0]-a[0])*v,a[1]+(b[1]-a[1])*v,a[2]+h*v+.02,(.12,.06,w-.3),u,col=(120,118,112))
            for e in(-1,1): s.beam(f,'Handrail',(a[0]-u[1]*e*w/2,a[1]+u[0]*e*w/2,a[2]+.5),(b[0]-u[1]*e*w/2,b[1]+u[0]*e*w/2,b[2]+.5),.08,1,col=(170,176,182),mat=METAL,solid=True)
            s.halls.append(LineString([q,(q[0]+u[0]*(run+2),q[1]+u[1]*(run+2))]).buffer(w/2,cap_style='flat'))
    def width(s,r): return min(14,max(2.5,r['width'])) if r['width'] else WAY[r['kind']]*(.8 if r['one'] and WAY[r['kind']]>=8 else 1)
    def mapped(s,l): return s.avoid is not None and not s.avoid.is_empty and l.intersection(s.avoid).length>.5*l.length  # the road map draws this street itself
    def clear(s,s0,s1,t0,t1):
        # whether a spot on the ground is off the tracks, streets, platforms and halls
        g=Polygon([s.E.on(a,t) for a,t in((s0,t0),(s1,t0),(s1,t1),(s0,t1))]);s.road_near(*s.E.on(s0,t0))
        return s.allrun.distance(g)>1 and not len(s.rtree.query(g,predicate='intersects')) and not any(g.intersects(h) for h in s.halls+s.taken)
    def fence(s,f,name,s0,s1,t,high,col,post,step=6,gaps=(),thick=.12,mat=METAL):
        # a fence along the line, left out where a street, hall or gap is in the way
        n=max(1,round((s1-s0)/step))
        for i in range(n):
            a,b=s0+(s1-s0)*i/n,s0+(s1-s0)*(i+1)/n
            if any(a<e and b>c for c,e in gaps) or not s.clear(a,b,t-.2,t+.2): continue
            x,y=s.E.on((a+b)/2,t);z=s.high(x,y)-s.hb;s.box(f,name,a,b,t-thick/2,t+thick/2,z-.3,z+high,col=col,mat=mat,solid=True);s.part(f,'Fence post',*s.E.on(a,t),s.hb+z+high/2,(.16,high+.4,.2),s.E.at(a)[2],col=post,mat=METAL)
    def road_near(s,x,y):
        if not hasattr(s,'rtree'): s.rl=[LineString(r['points']).buffer((r['width'] or WAY[r['kind']])/2+.5,quad_segs=2) for r in s.R['roads']];s.rtree=STRtree(s.rl)
        return len(s.rtree.query(Point(x,y),predicate='intersects'))>0
    def crossing_path(s,st,plats,t0=None,t1=None):
        # a walkway over the rails at the end of the platforms. Three of these stations have a tunnel in real life, but the ground here is solid
        f='Station '+st['name'];e=min(len(plats),2);lo,hi=min(c[0][0] for c in plats),max(c[-1][0] for c in plats);far=hi+7
        for cs in plats:
            d,t0,t1,f0,f1=cs[-1];m=(t0+t1)/2+(.4 if f0 else -.4 if f1 else 0);w=min(2.6,t1-t0-.6)
            s.stairs(f,(d+6,m,.42),(d,m,PLAT),w);s.box(f,'Walkway',d+5.9,far+1.5,m-w/2,m+w/2,.02,.42,col=(150,148,142),mat=CONCRETE,solid=True)
        t0,t1=min(c[-1][1] for c in plats) if t0 is None else t0,max(c[-1][2] for c in plats) if t1 is None else t1;s.box(f,'Walkway',far-1.5,far+1.5,t0,t1,.02,.42,col=(150,148,142),mat=CONCRETE,solid=True)
        for t in(t0+1,t1-1): s.box(f,'Walkway stripe',far-1.5,far+1.5,t-.2,t+.2,.42,.44,col=(244,196,40))
    def stations(s):
        s.platspan=[];s.flyspans=[];s.above=[];s.taken=[]
        for st in s.R['stations']:
            d=s.E.line.project(Point(st['at']));pl=s.platforms(st);st['d']=d;st['pl']=pl;s.platspan.append((min(c[0][0] for c in pl),max(c[-1][0] for c in pl)))
            for cs in pl: s.taken.append(Polygon([s.E.on(c[0],c[1]-.4) for c in cs]+[s.E.on(c[0],c[2]+.4) for c in cs[::-1]]))
    def build_station(s,st):
        n=st['name'];d=st['d'];s.hb=s.bed(*st['at']);look=LOOK[n];st['pl'].sort(key=lambda c:c[len(c)//2][1])
        plan=rail_stations.PLANS[n](s,st,look,d) or {}
        for i,cs in enumerate(st['pl']): s.platform(st,cs,look,plan.get('holes',{}).get(i,{}),plan.get('skip',()))
        x,y=s.E.on(d,0);st['door']=st.get('door') or s.E.on(d,max(c[len(c)//2][2] for c in st['pl'])+14);s.labels.append((x,y,s.hb+15,'Stasiun '+n))

    # ---- buildings beside the line
    def buildings(s):
        O=json.load(open(HERE+'/../route.json',encoding='utf-8'))['origin_lonlat'];rnd=random.Random(5)
        s.built=[];s.fronts=[];s.block=block=shapely.union_all([s.allrun.buffer(1.5,quad_segs=2),*s.taken,*[h.buffer(1) for h in s.halls]]);shapely.prepare(block);fly=shapely.union_all(s.flyspans) if s.flyspans else Point(0,0);shapely.prepare(fly)
        road=[(LineString(r['points']),(r['width'] or WAY[r['kind']])/2) for r in s.R['roads'] if not r['bridge'] and not r['tunnel']];tar=shapely.union_all([l.buffer(min(w,5)*.8,quad_segs=2) for l,w in road]);shapely.prepare(tar)
        s.nogo=STRtree([q for r in s.R['roads'] for q in parts_of(shapely.difference(LineString(r['points']),shapely.union_all([LineString(b).buffer(1) for b in r['bridge']+r['tunnel']])).buffer(s.width(r)/2+.4,quad_segs=2),'Polygon')]+(parts_of(s.avoid,'Polygon') if s.avoid is not None else []))
        big={st['name']:Point(st['at']) for st in s.R['stations']};WALL=[(222,214,200),(205,196,180),(236,230,218),(190,198,200),(214,184,160),(200,210,190),(226,206,170),(188,176,164)];ROOF=[(150,78,56),(134,70,54),(164,92,66),(112,104,100),(128,84,66)]
        s.count=0;C=[];big_={n:s.E.line.project(p) for n,p in big.items()};big_.setdefault('Kebayoran',9e9)
        for b in pq.read_table(HERE+'/data/rail_buildings.parquet').to_pylist():
            g=shapely.transform(shapely.from_wkb(b['geometry']),lambda q:(q-O)*[K*CX,K])
            if b['class']=='train_station' or not g.is_valid: continue
            d=s.E.line.distance(g);near=min((g.distance(p),n) for n,p in big.items());C.append((d,b,g,near))
        for d,b,g,(ds,sn) in sorted(C,key=lambda c:c[0]):
            nm=(b['names'] or {}).get('primary');area=g.area;hub=ds<(HUB-10 if sn in rail_areas.FULL else 130)
            k=s.E.line.project(g.centroid) if 34<d<=60 else 0;wide=big_['Kebayoran']+100<k<big_['Palmerah']-100  # two rows deep between Kebayoran and Palmerah, where the land looked bare
            if not hub and (d>(60 if wide else 34) or area<45): continue
            if hub and area<(30 if ds<150 else 80 if ds<300 else 150): continue
            if s.avoid is not None and s.avoid.intersects(g): continue
            q=g if g.geom_type=='Polygon' else max(g.geoms,key=lambda z:z.area)
            if q.intersects(block):
                if q.intersection(block).area>.25*area: continue
                q=q.difference(block);q=max(parts_of(q,'Polygon'),key=lambda z:z.area,default=None)
                if q is None: continue
            if q.intersection(tar).area>.45*area or q.intersects(fly) and area<2000: continue
            c=q.centroid;H=b['height'] or (b['num_floors'] or 0)*3.5 or b.get('measured_height') or rnd.choice([4,4,4,7,7,8] if area<400 else [8,10,12]);base=s.high(c.x,c.y)
            if any((x:=q.minimum_rotated_rectangle.intersection(z.minimum_rotated_rectangle).area)>.2*min(q.area,z.area) for z in s.built if z.distance(q)<.5): q=q.buffer(-.15,join_style='mitre')  # a tower on its own lower floors: walls in one plane would flicker
            if hub and rail_areas.landmark(s,b,q,H,base,nm,sn):
                s.count+=1;s.built.append(q)
                if nm: s.labels.append((c.x,c.y,base+H+4,nm))
                continue
            wall,roof=rnd.choice(WALL),rnd.choice(ROOF);s.count+=1
            for z in blocks(q) if hub or area>300 else [q.minimum_rotated_rectangle]:
                z=trim(z,s.nogo)
                if z is None: continue
                r=list(z.exterior.coords);l1,l2=math.dist(r[0],r[1]),math.dist(r[1],r[2]);m=z.centroid
                if min(l1,l2)<2 or z.intersects(s.allrun): continue
                u=((r[1][0]-r[0][0])/l1,(r[1][1]-r[0][1])/l1);s.built.append(z);low=s.foot(r[:4]);s.fronts.append((z,H,base)) if hub and area<500 else None;s.part('Rail buildings',nm or 'Building',m.x,m.y,(low+base+H)/2,(l1,base+H-low,l2),u,col=wall,mat=CONCRETE,solid=True)
                if hub and H<9.5 and area<500 and (ds<250 or area>120): s.part('Rail buildings','Tiled roof',m.x,m.y,base+H+.2,(l1+.8,.45,l2+.8),u,col=roof,mat=BRICK)
                if hub and H>30:  # floors of a tower
                    for k in range(1,int(H//10)): s.part('Rail buildings','Window band',m.x,m.y,base+k*10,(l1+.15,4.5,l2+.15),u,col=(96,122,138),mat=GLASS)
            if nm and (hub or area>300): s.labels.append((c.x,c.y,base+H+3,nm))
    def fences(s):
        # the wall that keeps people off the line, except at stations, crossings and bridges
        stop=[(a-15,b+15) for a,b in s.platspan]+[(c[5]-c[3]/2-7,c[5]+c[3]/2+7) for c in s.cross]
        for b in s.R['bridges']: p=[s.E.line.project(Point(b[k])) for k in(0,-1)];stop.append((min(p)-3,max(p)+3))
        bl=shapely.union_all([s.streets_()]+s.flyspans+[LineString(c).buffer(2.5,quad_segs=2) for c in s.R['sidings']]);shapely.prepare(bl);d=30
        while d<s.E.length-60:
            sp=s.E.side(d,s.W.line) or 4;sp2=s.E.side(min(d+50,s.E.length),s.W.line) or 4;k=50
            for lo,hi in((-5.2,-5.2),(max(sp,0)+5.2,max(sp2,0)+5.2)):
                a,b=s.E.on(d,lo),s.E.on(d+k,hi)
                if any(x<d+k and y>d for x,y in stop) or bl.intersects(LineString([a,b])) or s.allrun.distance(LineString([a,b]))<.4: continue
                s.beam('Fences','Track wall',(*a,s.bed(*a)+.85),(*b,s.bed(*b)+.85),.18,1.7,col=(190,188,180),mat=CONCRETE,solid=True)
            d+=k
    # ---- what the trains need to know
    def start(s,st,cs):
        # a free spot near the middle of the platform, away from the stairs
        f='Station '+st['name'];m=cs[len(cs)//2][0]
        return min(cs[2:-2],key=lambda c:abs(c[0]-m-12)+(500 if any(g==f and a-4<c[0]<b+4 and t0<c[2] and t1>c[1] for g,a,b,t0,t1 in s.stairwells) else 0))
    def data(s):
        X=lambda x,y,h:(round((x-s.cx)*SPM,2),round(h*SPM,2),round(-(y-s.cy)*SPM,2));mods={}
        q=lambda t:json.dumps(t,ensure_ascii=False)
        bends=[s.E.on(d) for d,h0,h1,h2 in zip(s.rows[1:],s.rowh,s.rowh[1:],s.rowh[2:]) if abs(h0-2*h1+h2)>.01]+[s.E.on(d) for f in s.flat for d in f[:2]]
        for k,p in s.P.items():
            at=sorted(p.d+[p.line.project(Point(q)) for q in bends]);at=[d for i,d in enumerate(at) if i==0 or d-at[i-1]>.5]
            mods['Track_'+k]='return {'+','.join('%g,%g,%g'%X(x,y,s.bed(x,y)+RAIL) for x,y,_ in map(p.at,at))+'}\n'
        lines=[];board={}  # the platform where a player starts: the one of the trains to Tanah Abang, where the button brings the next one
        for k,p in sorted(s.P.items()):
            stops=[]
            for st in s.R['stations'] if k[:4]=='east' else s.R['stations'][::-1]:
                # stop in the middle of the platform beside this track; its doors open on that side
                o=[]
                for cs in st['pl']:
                    c=min(cs,key=lambda c:abs(c[0]-min(max(st['d'],cs[0][0]+101),max(cs[-1][0]-101,(cs[0][0]+cs[-1][0])/2))));x,y=s.E.on(c[0],(c[1]+c[2])/2);d=p.line.project(Point(x,y));px,py,u=p.at(d);t=(x-px)*-u[1]+(y-py)*u[0]
                    if abs(t)-(c[2]-c[1])/2<2.2: o.append((t>0,d,cs))
                assert o,(k,st['name']);left,d,cs=min(o,key=lambda q:q[:2]);board.setdefault(st['name'],cs);stops.append(f'{{ name = {q(st["name"])}, s = {d*SPM:.1f}, left = {str(left).lower()} }}')
            lines.append(f'\t{k} = {{ track = require(script:WaitForChild("Track_{k}")), stops = {{ {", ".join(stops)} }} }},\n')
        sta=[]
        for st in s.R['stations']:
            c=s.start(st,board[st['name']]);sta.append('\t{ name = %s, x = %g, y = %g, z = %g, px = %g, py = %g, pz = %g },\n'%(q(st['name']),*X(*s.E.on(st['d']),s.bed(*st['at'])),*X(*s.E.on(c[0],(c[1]+c[2])/2),s.bed(*st['at'])+PLAT+1)))
        gt=''.join('\t{ x = %g, y = %g, z = %g, tx = %g, tz = %g, length = %g, s = %.1f },\n'%(*X(*a,h+1.05),X(*b,0)[0],X(*b,0)[2],w*SPM,d*SPM) for a,b,h,d,w in s.gates)
        lab=''.join('\t{ x = %g, y = %g, z = %g, text = %s },\n'%(*X(x,y,h),q(t)) for x,y,h,t in s.labels)
        mods['Timetable']=timetable.lua([st['d'] for st in s.R['stations']],DWELL,ACC);mods['Gates']='return {\n'+gt+'}\n';mods['Labels']='return {\n'+lab+'}\n'
        main=f'-- {s.R["attribution"]}\nreturn {{\n\tStudsPerMetre = {SPM:.4f}, CarLength = {CAR*SPM:.3f}, Cars = {CARS}, ClockStart = {(int(CLOCK[:2])*60+int(CLOCK[3:]))*60}, MoveSun = {str(s.sun).lower()}, Acceleration = {ACC*SPM:.3f},\n\tPlatformHeight = {(PLAT-RAIL)*SPM:.3f},\n\tLines = {{\n'+''.join('\t'+l for l in lines)+'\t},\n\tStations = {\n'+''.join('\t'+l for l in sta)+'\t},\n\tTimetable = require(script:WaitForChild("Timetable")),\n\tGates = require(script:WaitForChild("Gates")),\n\tLabels = require(script:WaitForChild("Labels")),\n}\n'
        assert max(map(len,mods.values()))<190000
        return main,mods
    def build(s):
        s.tracks()
        for st in s.R['stations']: s.build_station(st)
        s.roads();s.bridges();s.water();s.wires()  # after the stations: a street ends at the door of a hall
        s.buildings();s.fences();rail_areas.build(s);return s

def blocks(m,depth=0):
    # one block per simple outline; L and U shapes are cut in half until blocks fit them
    q=m.minimum_rotated_rectangle
    if q.geom_type!='Polygon': return []
    c=list(q.exterior.coords);a,b=math.dist(c[0],c[1]),math.dist(c[1],c[2])
    if depth>2 or max(a,b)<10 or m.area>.8*q.area: return [q]
    if a<b: c=c[1:]+c[1:2]
    m1=((c[0][0]+c[1][0])/2,(c[0][1]+c[1][1])/2);m2=((c[2][0]+c[3][0])/2,(c[2][1]+c[3][1])/2);o=[]
    for h in shapely.ops.split(m,shapely.affinity.scale(LineString([m1,m2]),1.2,1.2)).geoms: o+=blocks(h,depth+1)
    return o
def trim(z,roads,least=2.5):
    """A box without the strip on one side that stands in a road; None when too little is left. roads: an STRtree of areas."""
    for _ in range(4):
        near=roads.geometries[roads.query(z,predicate='intersects')]
        if not len(near): return z
        x=z.intersection(shapely.union_all(near))
        if x.area<.05: return z
        c=list(z.exterior.coords);o=c[0];L,W=math.dist(c[0],c[1]),math.dist(c[1],c[2]);u=((c[1][0]-o[0])/L,(c[1][1]-o[1])/L);v=((c[2][0]-c[1][0])/W,(c[2][1]-c[1][1])/W)
        q=shapely.get_coordinates(x)-o;a,b=q@u,q@v;gap=.1
        a0,a1,b0,b1=max([(0,a.min()-gap,0,W),(a.max()+gap,L,0,W),(0,L,0,b.min()-gap),(0,L,b.max()+gap,W)],key=lambda t:max(0,t[1]-t[0])*max(0,t[3]-t[2]))
        if min(a1-a0,b1-b0)<least: return None
        z=Polygon([(o[0]+u[0]*i+v[0]*j,o[1]+u[1]*i+v[1]*j) for i,j in((a0,b0),(a1,b0),(a1,b1),(a0,b1))])
    return None
def script(b,cls,name,src,kids=''): return b.item(cls,f'<string name="Name">{name}</string><ProtectedString name="Source">{escape(src)}</ProtectedString>',kids)
def pack(b):
    """Folders for Workspace, and the RailData module, as file text."""
    main,mods=b.data();return ''.join(b.item('Folder',f'<string name="Name">{escape(k)}</string>',''.join(v)) for k,v in b.f.items()),script(b,'ModuleScript','RailData',main,''.join(script(b,'ModuleScript',k,v) for k,v in mods.items()))
def far(b):
    # flat land out to the haze, a little below the real surface. Only for the line's own place file
    c=b.land.co.mean(axis=1);d=250
    while d<b.E.length+250:
        x,y=b.E.on(min(d,b.E.length));near=np.hypot(c[:,0]-x,c[:,1]-y)<650;h=float(b.land.h[near].min())-2.5
        for t in(-560,0,560): b.part('Rail ground','Far ground',*b.E.on(min(d,b.E.length-1),t),h-1,(570,2,570),b.E.at(min(d,b.E.length-1))[2],col=(118,140,98))
        d+=500
    x,y=b.E.on(b.E.length);u=b.E.at(b.E.length)[2]  # and behind the last station
    for t in(-560,0,560): b.part('Rail ground','Far ground',x+u[0]*415-u[1]*t,y+u[1]*415+u[0]*t,h-1.05,(570,2,570),u,col=(118,140,98))
def ground(b):
    for a,ha,d,hb,lo,hi in b.slabs: t=(lo+hi)/2;b.beam('Rail ground','Ground',(*b.E.on(a,t),ha-1.02),(*b.E.on(d,t),hb-1.02),hi-lo+.2,2,col=(152,149,140) if hi-lo>40 else (118,140,98),solid=True,extend=.3)
    city=shapely.union_all([Point(st['at']).buffer(r) for st in b.R['stations'] for n,r in rail_areas.CITY.items() if st['name']==n]);shapely.prepare(city)
    for t,h in zip(b.land.co[b.drawn],b.land.h[b.drawn]):
        tone=0xFF848672 if city.contains(Point(t.mean(axis=0))) else 0xFF768C62
        r=[((x-b.cx)*SPM,z*SPM,-(y-b.cy)*SPM) for (x,y),z in zip(t,h)]
        for c,m,z in hills.wedges(*r,4):  # a little larger than the triangle, so that no hair-wide seam stays open
            m=np.asarray(m);c=c+m@np.array([0,.03,-.03]);R=''.join(f'<R{i}{j}>{m[i][j]:.5g}</R{i}{j}>' for i in range(3) for j in range(3))
            b.f.setdefault('Rail ground',[]).append(b.item('WedgePart',f'<string name="Name">Ground</string><CoordinateFrame name="CFrame"><X>{c[0]:.2f}</X><Y>{c[1]:.3f}</Y><Z>{c[2]:.2f}</Z>{R}</CoordinateFrame><Vector3 name="size"><X>{z[0]:.2f}</X><Y>{z[1]+.1:.2f}</Y><Z>{z[2]+.1:.2f}</Z></Vector3><Color3uint8 name="Color3uint8">{tone}</Color3uint8><bool name="Anchored">true</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool><token name="Material">272</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'))
if __name__=='__main__':
    A=argparse.ArgumentParser();A.add_argument('--out',required=True);a=A.parse_args()
    b=Builder(8500,-2500).build();ground(b);far(b);cnt={k:len(v) for k,v in b.f.items()};w,d=pack(b);rd=lambda n:open(f'{HERE}/../../src/{n}',encoding='utf-8').read()
    st=b.R['stations'][0];cs=st['pl'][0];x,y=b.E.on(cs[4][0],(cs[4][1]+cs[4][2])/2);s_h=b.bed(x,y);b.f={}
    b.part('S','Start',x,y,s_h+PLAT+.15,(3,.3,3),col=(66,133,244),solid=True);sp=b.f['S'][0].replace('class="Part"','class="SpawnLocation"').replace('</Properties>','<bool name="Neutral">true</bool><int name="Duration">0</int></Properties>',1)
    P=lambda n,*k:f'<string name="Name">{n}</string>'+''.join(k)
    xml='<roblox version="4">'+b.item('Workspace',P('Workspace','<bool name="StreamingEnabled">true</bool><int name="StreamingMinRadius">128</int><int name="StreamingTargetRadius">640</int><float name="FallenPartsDestroyHeight">-200</float>'),w+sp)\
     +b.item('Lighting',P('Lighting','<string name="TimeOfDay">07:00:00</string><float name="Brightness">2</float>'),b.item('Atmosphere',P('Haze','<float name="Density">0.36</float><float name="Offset">0.1</float><float name="Haze">1.8</float><Color3 name="Color"><R>0.78</R><G>0.8</G><B>0.82</B></Color3><Color3 name="Decay"><R>0.55</R><G>0.57</G><B>0.6</B></Color3>')))+b.item('ReplicatedStorage',P('ReplicatedStorage'),d+''.join(script(b,'ModuleScript',n,rd(f'shared/{n}.lua')) for n in refresh_scripts.shared()))\
     +b.item('ServerScriptService',P('ServerScriptService'),script(b,'Script','RailServer',rd('server/RailServer.server.lua')))\
     +b.item('StarterPlayer',P('StarterPlayer','<token name="DevCameraOcclusionMode">1</token>'),b.item('StarterPlayerScripts',P('StarterPlayerScripts'),script(b,'LocalScript','Trains',rd('client/Trains.client.lua'))))+'</roblox>'
    open(a.out,'w',encoding='utf-8',newline='\n').write(brandnames.apply(xml));print('parts',sum(cnt.values()),cnt,'crossings',len(b.cross),'buildings',b.count,f'{len(xml)/1e6:.1f} MB')
